import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:swipetunes/app_controllers.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/library_storage.dart';
import 'package:swipetunes/services/preview_player.dart';
import 'package:swipetunes/services/youtube_data_service.dart';

class FakePlayer implements PreviewPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final List<String> loaded = [];
  bool _isPlaying = false;
  bool failLoads = false;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  bool get isPlaying => _isPlaying;

  @override
  Duration? get duration => const Duration(seconds: 30);

  @override
  Future<void> load(String url) async {
    if (failLoads) {
      throw Exception('cannot load');
    }
    loaded.add(url);
  }

  @override
  void play() => _set(true);

  @override
  Future<void> pause() async => _set(false);

  @override
  Future<void> stop() async => _set(false);

  void _set(bool value) {
    _isPlaying = value;
    _playing.add(value);
  }

  @override
  Future<void> dispose() async {
    await _playing.close();
    await _position.close();
  }
}

SongTrack fakeTrack(String id, {String artistId = '1', String? artist}) =>
    SongTrack(
      id: 'dz:$id',
      name: 'Song $id',
      artist: artist ?? 'Artist $artistId',
      artistId: artistId,
      albumArtUrl: '',
      previewUrl: 'https://preview.test/$id.mp3',
    );

/// In-memory Deezer stand-in.
class FakeCatalog implements MusicCatalog {
  FakeCatalog({
    this.artists = const {},
    Map<String, List<DeezerArtist>>? searchResults,
    this.related = const {},
    this.top = const {},
    this.radio = const {},
  }) : searchResults = searchResults ?? {};

  /// lower-case name -> artist (search returns it as the only hit)
  final Map<String, DeezerArtist> artists;

  /// lower-case query -> full result list (overrides [artists])
  final Map<String, List<DeezerArtist>> searchResults;
  final Map<String, List<DeezerArtist>> related;
  final Map<String, List<SongTrack>> top;
  final Map<String, List<SongTrack>> radio;
  final Map<String, int> callsByEndpoint = {};
  final List<String> topRequests = [];
  Object? error;

  int get calls => callsByEndpoint.values.fold(0, (a, b) => a + b);

  void _count(String endpoint) =>
      callsByEndpoint[endpoint] = (callsByEndpoint[endpoint] ?? 0) + 1;

  @override
  Future<List<DeezerArtist>> searchArtists(String name, {int limit = 5}) async {
    _count('search');
    if (error != null) {
      throw error!;
    }
    final key = name.toLowerCase();
    return searchResults[key] ?? [?artists[key]];
  }

  @override
  Future<List<DeezerArtist>> relatedArtists(
    String artistId, {
    int limit = 20,
  }) async {
    _count('related');
    return related[artistId] ?? const [];
  }

  @override
  Future<List<SongTrack>> topTracks(String artistId, {int limit = 50}) async {
    _count('top');
    topRequests.add(artistId);
    return top[artistId] ?? const [];
  }

  @override
  Future<List<SongTrack>> artistRadio(String artistId, {int limit = 25}) async {
    _count('radio');
    return radio[artistId] ?? const [];
  }
}

/// A catalog where "Seed Artist" (1) relates to artists 2 and 3, each with
/// three tracks.
FakeCatalog standardCatalog() => FakeCatalog(
  artists: {'seed artist': const DeezerArtist(id: '1', name: 'Seed Artist')},
  related: {
    '1': const [
      DeezerArtist(id: '2', name: 'Artist 2'),
      DeezerArtist(id: '3', name: 'Artist 3'),
    ],
  },
  top: {
    '2': [
      fakeTrack('21', artistId: '2'),
      fakeTrack('22', artistId: '2'),
      fakeTrack('23', artistId: '2'),
    ],
    '3': [
      fakeTrack('31', artistId: '3'),
      fakeTrack('32', artistId: '3'),
      fakeTrack('33', artistId: '3'),
    ],
  },
);

GoogleAuthSession validSession() => GoogleAuthSession(
  accessToken: 'access-token',
  refreshToken: 'refresh-token',
  expiry: DateTime.now().add(const Duration(hours: 1)),
  scopes: const ['https://www.googleapis.com/auth/youtube'],
);

GoogleOAuthConfig testOAuthConfig({String clientId = 'client-id'}) =>
    GoogleOAuthConfig(
      clientId: clientId,
      clientSecret: '',
      scopes: const ['openid'],
    );

/// YouTube API stand-in: one playlist "Favorites" whose items are by
/// "Seed Artist".
MockClient fakeYouTubeClient({List<http.Request>? log}) {
  return MockClient((request) async {
    log?.add(request);
    final path = request.url.path;
    if (path.endsWith('/playlists') && request.method == 'GET') {
      return _json({
        'items': [
          {
            'id': 'PL1',
            'snippet': {
              'title': 'Favorites',
              'description': '',
              'thumbnails': {},
            },
            'contentDetails': {'itemCount': 2},
          },
        ],
      });
    }
    if (path.endsWith('/playlistItems') && request.method == 'GET') {
      return _json({
        'items': [
          for (final id in ['v1', 'v2'])
            {
              'snippet': {
                'title': 'Track $id',
                'videoOwnerChannelTitle': 'Seed Artist - Topic',
                'resourceId': {'videoId': id},
              },
            },
        ],
      });
    }
    return http.Response('not found', 404);
  });
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

AppControllers testControllers({
  GoogleAuthSession? session,
  FakeCatalog? catalog,
  FakePlayer? player,
  http.Client? youtubeClient,
  http.Client? authClient,
  bool configured = true,
}) {
  return AppControllers(
    authService: GoogleAuthService(
      testOAuthConfig(clientId: configured ? 'client-id' : ''),
      client: authClient ?? MockClient((_) async => http.Response('{}', 500)),
    ),
    tokenStore: InMemoryTokenStore(session),
    youtubeService: YouTubeDataService(
      client: youtubeClient ?? fakeYouTubeClient(),
    ),
    catalog: catalog ?? standardCatalog(),
    player: player ?? FakePlayer(),
    storage: LibraryStorage(),
  );
}
