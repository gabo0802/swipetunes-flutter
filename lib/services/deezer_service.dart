import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:swipetunes/models/song_track.dart';

class DeezerArtist {
  const DeezerArtist({required this.id, required this.name, this.fans = 0});

  final String id;
  final String name;
  final int fans;
}

class DeezerException implements Exception {
  const DeezerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Catalog used for recommendations, cover art and 30s audio previews.
abstract class MusicCatalog {
  /// Artist search results, best match first.
  Future<List<DeezerArtist>> searchArtists(String name, {int limit});
  Future<List<DeezerArtist>> relatedArtists(String artistId, {int limit});

  /// The artist's tracks by popularity (deeper with a higher [limit]).
  Future<List<SongTrack>> topTracks(String artistId, {int limit});

  /// A fresh mix of songs similar to the artist; varies between calls.
  Future<List<SongTrack>> artistRadio(String artistId, {int limit});
}

/// Deezer's public API. No authentication and no daily quota, but a rate
/// limit of 50 requests / 5 seconds, so requests are throttled here.
class DeezerService implements MusicCatalog {
  DeezerService({http.Client? client, this._maxConcurrent = 6})
    : _client = client ?? http.Client();

  final http.Client _client;
  final int _maxConcurrent;
  int _active = 0;
  final Queue<Completer<void>> _waiting = Queue();

  @override
  Future<List<DeezerArtist>> searchArtists(String name, {int limit = 5}) async {
    final json = await _get('/search/artist', {'q': name, 'limit': '$limit'});
    return _artists(json);
  }

  @override
  Future<List<DeezerArtist>> relatedArtists(
    String artistId, {
    int limit = 20,
  }) async {
    return _artists(
      await _get('/artist/$artistId/related', {'limit': '$limit'}),
    );
  }

  @override
  Future<List<SongTrack>> topTracks(String artistId, {int limit = 50}) async {
    return _tracks(await _get('/artist/$artistId/top', {'limit': '$limit'}));
  }

  @override
  Future<List<SongTrack>> artistRadio(String artistId, {int limit = 25}) async {
    return _tracks(await _get('/artist/$artistId/radio', {'limit': '$limit'}));
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query,
  ) async {
    await _acquire();
    try {
      try {
        return await _send(path, query);
      } on _RateLimited {
        // Back off once; the limit window is 5 seconds.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        try {
          return await _send(path, query);
        } on _RateLimited {
          throw const DeezerException(
            'Too many requests to the music catalog. Wait a moment and retry.',
          );
        }
      }
    } finally {
      _release();
    }
  }

  Future<Map<String, dynamic>> _send(
    String path,
    Map<String, String> query,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.https('api.deezer.com', path, query))
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const DeezerException('The music catalog did not respond in time.');
    } catch (_) {
      throw const DeezerException(
        'Could not reach the music catalog. Check your connection.',
      );
    }

    if (response.statusCode != 200) {
      throw DeezerException('Music catalog error (${response.statusCode}).');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    // Deezer reports errors with HTTP 200 and an `error` object.
    final error = json['error'];
    if (error is Map<String, dynamic>) {
      final code = error['code'];
      if (code == 4) {
        throw const _RateLimited();
      }
      if (code == 800) {
        // "no data": treat as empty.
        return const {'data': <dynamic>[]};
      }
      throw DeezerException(
        'Music catalog error: ${error['message'] ?? 'unknown'}',
      );
    }
    return json;
  }

  Future<void> _acquire() async {
    if (_active < _maxConcurrent) {
      _active++;
      return;
    }
    final waiter = Completer<void>();
    _waiting.add(waiter);
    await waiter.future; // slot is handed over by _release
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _active--;
    }
  }

  static List<DeezerArtist> _artists(Map<String, dynamic> json) {
    return (json['data'] as List<dynamic>? ?? const [])
        .map((raw) => _artistFromJson(raw as Map<String, dynamic>))
        .whereType<DeezerArtist>()
        .toList();
  }

  static List<SongTrack> _tracks(Map<String, dynamic> json) {
    return (json['data'] as List<dynamic>? ?? const [])
        .map((raw) => trackFromJson(raw as Map<String, dynamic>))
        .whereType<SongTrack>()
        .toList();
  }

  static DeezerArtist? _artistFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'] as String?;
    if (id == null || name == null) {
      return null;
    }
    return DeezerArtist(
      id: '$id',
      name: name,
      fans: (json['nb_fan'] as num?)?.toInt() ?? 0,
    );
  }

  static SongTrack? trackFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title_short'] as String? ?? json['title'] as String?;
    final readable = json['readable'] as bool? ?? true;
    if (id == null || title == null || !readable) {
      return null;
    }
    final artist = json['artist'] as Map<String, dynamic>?;
    final album = json['album'] as Map<String, dynamic>?;
    final preview = json['preview'] as String?;

    return SongTrack(
      id: 'dz:$id',
      name: title,
      artist: artist?['name'] as String? ?? 'Unknown Artist',
      artistId: artist?['id'] == null ? null : '${artist!['id']}',
      albumArtUrl:
          album?['cover_xl'] as String? ?? album?['cover_big'] as String? ?? '',
      previewUrl: (preview == null || preview.isEmpty) ? null : preview,
      externalUrl: json['link'] as String?,
    );
  }
}

class _RateLimited implements Exception {
  const _RateLimited();
}
