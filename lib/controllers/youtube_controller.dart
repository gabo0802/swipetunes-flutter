import 'package:flutter/foundation.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/models/youtube_playlist.dart';
import 'package:swipetunes/services/library_storage.dart';
import 'package:swipetunes/services/seed_artists.dart';
import 'package:swipetunes/services/youtube_data_service.dart';
import 'package:swipetunes/utils/errors.dart';

/// The user's YouTube account: playlists, the seed playlist used for
/// recommendations, and syncing liked songs back into a playlist.
class YouTubeController extends ChangeNotifier {
  YouTubeController(this._auth, this._youtube, this._library, this._storage) {
    _auth.addListener(_onAuthChanged);
  }

  static const String defaultSyncPlaylistTitle = 'SwipeTunes Likes';

  final AuthController _auth;
  final YouTubeDataService _youtube;
  final LibraryController _library;
  final LibraryStorage _storage;

  final List<YouTubePlaylist> _playlists = [];
  final Map<String, List<String>> _seedArtistCache = {};
  bool _wasSignedIn = false;
  bool _isLoadingPlaylists = false;
  bool _hasLoadedPlaylists = false;
  String? _playlistsError;
  String? _seedPlaylistId;
  String? _syncPlaylistId;

  bool _isSyncing = false;
  bool _cancelSync = false;
  int _syncDone = 0;
  int _syncTotal = 0;

  List<YouTubePlaylist> get playlists => List.unmodifiable(_playlists);
  bool get isLoadingPlaylists => _isLoadingPlaylists;
  bool get hasLoadedPlaylists => _hasLoadedPlaylists;
  String? get playlistsError => _playlistsError;
  String? get seedPlaylistId => _seedPlaylistId;
  YouTubePlaylist? get seedPlaylist => _find(_seedPlaylistId);
  String? get syncPlaylistId => _syncPlaylistId;
  YouTubePlaylist? get syncPlaylist => _find(_syncPlaylistId);
  bool get isSyncing => _isSyncing;
  int get syncDone => _syncDone;
  int get syncTotal => _syncTotal;

  List<LikedSong> get unsyncedSongs => _library.likedSongs
      .where((song) => !song.isSyncedTo(_syncPlaylistId))
      .toList();

  /// Worst-case YouTube quota cost of syncing [unsyncedSongs].
  int get estimatedSyncQuota => unsyncedSongs.fold(
    0,
    (total, song) =>
        total +
        YouTubeQuotaCost.insert +
        (song.track.youtubeVideoId == null ? YouTubeQuotaCost.search : 0),
  );

  Future<void> init() async {
    _seedPlaylistId = await _storage.loadSeedPlaylistId();
    _syncPlaylistId = await _storage.loadSyncPlaylistId();
    notifyListeners();
  }

  Future<void> loadPlaylists() async {
    if (_isLoadingPlaylists) {
      return;
    }
    _isLoadingPlaylists = true;
    _playlistsError = null;
    notifyListeners();

    try {
      final playlists = await _auth.withToken(
        (token) => _youtube.fetchUserPlaylists(accessToken: token),
      );
      _playlists
        ..clear()
        ..addAll(playlists);
      _hasLoadedPlaylists = true;
    } catch (error) {
      _playlistsError = describeError(error);
    } finally {
      _isLoadingPlaylists = false;
      notifyListeners();
    }
  }

  Future<void> selectSeedPlaylist(String playlistId) async {
    _seedPlaylistId = playlistId;
    notifyListeners();
    await _storage.saveSeedPlaylistId(playlistId);
  }

  /// Artists found in the seed playlist, most frequent first.
  Future<List<String>> seedArtists() async {
    final playlistId = _seedPlaylistId;
    if (playlistId == null) {
      return const [];
    }
    final cached = _seedArtistCache[playlistId];
    if (cached != null) {
      return cached;
    }
    final items = await _auth.withToken(
      (token) => _youtube.fetchPlaylistItems(
        accessToken: token,
        playlistId: playlistId,
      ),
    );
    return _seedArtistCache[playlistId] = extractSeedArtists(items);
  }

  /// Creates a private playlist. Throws with a user-facing message on error.
  Future<YouTubePlaylist> createPlaylist({
    required String title,
    String description = '',
  }) async {
    final created = await _auth.withToken(
      (token) => _youtube.createPlaylist(
        accessToken: token,
        title: title,
        description: description,
      ),
    );
    _playlists.insert(0, created);
    notifyListeners();
    return created;
  }

  Future<void> setSyncPlaylist(String playlistId) async {
    _syncPlaylistId = playlistId;
    notifyListeners();
    await _storage.saveSyncPlaylistId(playlistId);
  }

  void cancelSync() {
    _cancelSync = true;
  }

  /// Adds every liked song that isn't in the sync playlist yet. Returns a
  /// summary for the user. Stops cleanly when the daily quota runs out;
  /// progress is saved per song, so the next sync picks up where it left off.
  Future<String> syncLikedSongs() async {
    if (_isSyncing) {
      return 'A sync is already running.';
    }
    _isSyncing = true;
    _cancelSync = false;
    _syncDone = 0;
    _syncTotal = 0;
    notifyListeners();

    try {
      final playlistId = await _ensureSyncPlaylist();
      final pending = unsyncedSongs.reversed.toList(); // oldest likes first
      _syncTotal = pending.length;
      notifyListeners();

      if (pending.isEmpty) {
        return 'Everything is already in your YouTube playlist.';
      }

      var notFound = 0;
      for (final song in pending) {
        if (_cancelSync) {
          return 'Sync stopped. Added $_syncDone of $_syncTotal songs.';
        }

        var current = song;
        var videoId = current.track.youtubeVideoId;
        if (videoId == null) {
          videoId = await _auth.withToken(
            (token) => _youtube.searchMusicVideoId(
              accessToken: token,
              query: '${song.track.artist} ${song.track.name}',
            ),
          );
          if (videoId == null) {
            notFound++;
            _syncDone++;
            notifyListeners();
            continue;
          }
          // Save the match right away so a later failure doesn't re-spend
          // 100 quota units searching for it again.
          current = current.copyWith(
            track: current.track.copyWith(youtubeVideoId: videoId),
          );
          _library.updateLiked(current);
        }

        await _auth.withToken(
          (token) => _youtube.addToPlaylist(
            accessToken: token,
            playlistId: playlistId,
            videoId: videoId!,
          ),
        );
        _library.updateLiked(current.copyWith(syncedPlaylistId: playlistId));
        _syncDone++;
        notifyListeners();
      }

      final added = _syncDone - notFound;
      final title = syncPlaylist?.title ?? defaultSyncPlaylistTitle;
      return notFound == 0
          ? 'Added $added songs to "$title".'
          : 'Added $added songs to "$title". $notFound couldn\'t be found on YouTube.';
    } on YouTubeApiException catch (error) {
      if (error.statusCode == 404) {
        _syncPlaylistId = null;
        await _storage.saveSyncPlaylistId(null);
        return 'The sync playlist no longer exists. Sync again to create a new one.';
      }
      if (error.isQuotaExceeded) {
        return 'Added $_syncDone of $_syncTotal songs before YouTube\'s daily '
            'quota ran out. Sync again tomorrow to add the rest.';
      }
      return describeError(error);
    } catch (error) {
      return describeError(error);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<String> _ensureSyncPlaylist() async {
    final existingId = _syncPlaylistId;
    if (existingId != null) {
      return existingId;
    }
    if (!_hasLoadedPlaylists) {
      await loadPlaylists();
    }
    final match = _playlists
        .where((playlist) => playlist.title == defaultSyncPlaylistTitle)
        .firstOrNull;
    final playlist =
        match ??
        await createPlaylist(
          title: defaultSyncPlaylistTitle,
          description: 'Songs I liked while swiping in SwipeTunes.',
        );
    await setSyncPlaylist(playlist.id);
    return playlist.id;
  }

  YouTubePlaylist? _find(String? id) {
    if (id == null) {
      return null;
    }
    return _playlists.where((playlist) => playlist.id == id).firstOrNull;
  }

  void _onAuthChanged() {
    final wasSignedIn = _wasSignedIn;
    _wasSignedIn = _auth.isSignedIn;
    if (wasSignedIn && _auth.status == AuthStatus.signedOut) {
      _playlists.clear();
      _seedArtistCache.clear();
      _hasLoadedPlaylists = false;
      _playlistsError = null;
      _seedPlaylistId = null;
      _syncPlaylistId = null;
      _cancelSync = true;
      notifyListeners();
      _storage.clearAccountData();
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
