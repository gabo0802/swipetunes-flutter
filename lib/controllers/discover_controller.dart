import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/services/library_storage.dart';
import 'package:swipetunes/services/preview_player.dart';
import 'package:swipetunes/services/recommendation_engine.dart';
import 'package:swipetunes/utils/errors.dart';
import 'package:url_launcher/url_launcher.dart';

enum DiscoverStatus { idle, needsSeed, loading, ready, exhausted, error }

/// The swipe deck: queue, swipes, undo, and preview playback.
class DiscoverController extends ChangeNotifier {
  DiscoverController({
    required this._auth,
    required this._youtube,
    required this._library,
    required this._engine,
    required this._player,
    required this._storage,
    Future<bool> Function(Uri uri)? launcher,
  }) : _launcher = launcher ?? _defaultLauncher {
    _playingSub = _player.playingStream.listen((playing) {
      if (playing != _isPlaying) {
        _isPlaying = playing;
        notifyListeners();
      }
    });
    _auth.addListener(_onAuthChanged);
  }

  static const int _prefetchThreshold = 5;
  static const int _maxUndo = 20;

  final AuthController _auth;
  final YouTubeController _youtube;
  final LibraryController _library;
  final RecommendationEngine _engine;
  final PreviewPlayer _player;
  final LibraryStorage _storage;
  final Future<bool> Function(Uri uri) _launcher;
  late final StreamSubscription<bool> _playingSub;

  final List<SongTrack> _queue = [];

  /// Seed playlist and batch each queued track came from.
  final Map<String, (String, String)> _origin = {};
  final List<SwipeLogEntry> _undoStack = [];
  bool _discoveryOnly = false;
  int _index = 0;
  DiscoverStatus _status = DiscoverStatus.idle;
  String? _errorMessage;
  bool _isFetchingMore = false;
  int _batchGeneration = 0;

  bool _autoplay = true;
  bool _isPlaying = false;
  bool _isPreviewLoading = false;
  String? _previewError;
  int _previewToken = 0;
  bool _disposed = false;

  DiscoverStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get isFetchingMore => _isFetchingMore;
  SongTrack? get currentTrack => _index < _queue.length ? _queue[_index] : null;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get autoplay => _autoplay;
  bool get isPlaying => _isPlaying;
  bool get isPreviewLoading => _isPreviewLoading;
  String? get previewError => _previewError;
  Stream<Duration> get positionStream => _player.positionStream;
  Duration get previewDuration =>
      _player.duration ?? const Duration(seconds: 30);

  /// The next few tracks, used to pre-cache artwork.
  List<SongTrack> upcoming(int count) =>
      _queue.skip(_index + 1).take(count).toList();

  /// Skip artists already in the seed playlist (off by default, so the
  /// playlist's own artists can come up too).
  bool get discoveryOnly => _discoveryOnly;

  Future<void> init() async {
    _autoplay = await _storage.loadAutoplay();
    _discoveryOnly = await _storage.loadDiscoveryOnly();
    notifyListeners();
  }

  /// Changes discovery mode and rebuilds the deck with the new rule.
  Future<void> setDiscoveryOnly(bool value) async {
    if (value == _discoveryOnly) {
      return;
    }
    _discoveryOnly = value;
    notifyListeners();
    await _storage.saveDiscoveryOnly(value);
    if (_youtube.seedPlaylistId != null) {
      await loadBatch(reset: true);
    }
  }

  /// Loads the first batch if nothing is queued yet.
  Future<void> ensureLoaded() async {
    if (currentTrack == null && _status != DiscoverStatus.loading) {
      await loadBatch(reset: true);
    }
  }

  /// Fetches a batch of recommendations. With [reset] the queue is replaced
  /// (e.g. after picking a new seed playlist); otherwise tracks are appended.
  Future<void> loadBatch({bool reset = false}) async {
    if (_youtube.seedPlaylistId == null) {
      _setStatus(DiscoverStatus.needsSeed);
      return;
    }

    final generation = reset ? ++_batchGeneration : _batchGeneration;
    final background = !reset && currentTrack != null;
    if (background) {
      if (_isFetchingMore) {
        return;
      }
      _isFetchingMore = true;
      notifyListeners();
    } else {
      if (reset) {
        await _clearQueue();
      }
      _errorMessage = null;
      _setStatus(DiscoverStatus.loading);
    }

    final seedId = _youtube.seedPlaylistId!;
    final batchId = DateTime.now().microsecondsSinceEpoch.toString();
    try {
      final seedArtists = await _youtube.seedArtists();
      final tracks = await _engine.recommend(
        seedArtistNames: seedArtists,
        excludedTrackIds: {
          ..._library.seenTrackIds,
          ..._queue.map((track) => track.id),
        },
        taste: _library.tasteFor(seedId),
        discoveryOnly: _discoveryOnly,
      );
      if (_disposed || generation != _batchGeneration) {
        return; // superseded by a newer reset
      }

      final hadCurrent = currentTrack != null;
      for (final track in tracks) {
        _origin[track.id] = (seedId, batchId);
      }
      _queue.addAll(tracks);
      if (currentTrack == null) {
        _status = DiscoverStatus.exhausted;
      } else {
        _status = DiscoverStatus.ready;
        if (!hadCurrent) {
          unawaited(_onTrackChanged());
        }
      }
    } catch (error) {
      if (_disposed || generation != _batchGeneration) {
        return;
      }
      if (background && currentTrack != null) {
        // Keep swiping what's queued; retry on the next swipe.
        debugPrint('SwipeTunes: prefetch failed: $error');
      } else {
        _errorMessage = describeError(error);
        _status = DiscoverStatus.error;
      }
    } finally {
      if (background) {
        _isFetchingMore = false;
      }
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  void swipe(SwipeAction action) {
    final track = currentTrack;
    if (track == null) {
      return;
    }
    final origin = _origin[track.id];
    final entry = _library.recordSwipe(
      track,
      action,
      seedPlaylistId: origin?.$1,
      batchId: origin?.$2,
    );
    _undoStack.add(entry);
    if (_undoStack.length > _maxUndo) {
      _undoStack.removeAt(0);
    }
    _index++;

    if (currentTrack == null) {
      _status = _isFetchingMore
          ? DiscoverStatus.loading
          : DiscoverStatus.exhausted;
    }
    notifyListeners();
    unawaited(_onTrackChanged());

    if (_queue.length - _index <= _prefetchThreshold) {
      unawaited(loadBatch());
    }
  }

  /// Brings back the last swiped card and reverts its like/dismiss.
  void undo() {
    if (_undoStack.isEmpty || _index == 0) {
      return;
    }
    final entry = _undoStack.removeLast();
    _library.undoSwipe(entry);
    _index--;
    _status = DiscoverStatus.ready;
    notifyListeners();
    unawaited(_onTrackChanged());
  }

  Future<void> togglePlayback() async {
    final track = currentTrack;
    if (track == null || !track.hasPreview) {
      return;
    }
    if (_isPlaying) {
      await _player.pause();
    } else {
      if (_previewError != null) {
        await _onTrackChanged(forcePlay: true);
        return;
      }
      _player.play();
    }
  }

  Future<void> setAutoplay(bool value) async {
    _autoplay = value;
    notifyListeners();
    if (!value && _isPlaying) {
      await _player.pause();
    }
    await _storage.saveAutoplay(value);
  }

  /// Opens [track] (or the current one) on YouTube Music.
  Future<bool> openExternally([SongTrack? track]) async {
    final target = track ?? currentTrack;
    if (target == null) {
      return false;
    }
    if (_isPlaying) {
      await _player.pause();
    }
    return _launcher(target.listenUri);
  }

  Future<void> _onTrackChanged({bool forcePlay = false}) async {
    final token = ++_previewToken;
    _previewError = null;
    await _player.stop();

    final track = currentTrack;
    if (track == null || !track.hasPreview) {
      _isPreviewLoading = false;
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }

    _isPreviewLoading = true;
    notifyListeners();
    try {
      await _player.load(track.previewUrl!);
      if (token != _previewToken || _disposed) {
        return; // the user already swiped past this track
      }
      if (_autoplay || forcePlay) {
        _player.play();
      }
    } catch (_) {
      if (token == _previewToken) {
        _previewError = 'Preview unavailable for this song.';
      }
    } finally {
      if (token == _previewToken && !_disposed) {
        _isPreviewLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _clearQueue() async {
    _queue.clear();
    _origin.clear();
    _undoStack.clear();
    _index = 0;
    _previewToken++;
    _previewError = null;
    await _player.stop();
  }

  void _onAuthChanged() {
    if (_auth.status == AuthStatus.signedOut &&
        _status != DiscoverStatus.idle) {
      _batchGeneration++;
      unawaited(_clearQueue());
      _status = DiscoverStatus.idle;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void _setStatus(DiscoverStatus status) {
    _status = status;
    notifyListeners();
  }

  static Future<bool> _defaultLauncher(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    unawaited(_playingSub.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }
}
