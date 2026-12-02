import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/services/library_storage.dart';
import 'package:swipetunes/services/recommendation_engine.dart';

/// The user's persisted music library: likes, swipe history and the set of
/// tracks already shown (so recommendations don't repeat across launches).
class LibraryController extends ChangeNotifier {
  LibraryController(this._storage);

  final LibraryStorage _storage;

  final List<SwipeLogEntry> _history = [];
  final List<LikedSong> _liked = [];
  // Insertion-ordered so the oldest ids are dropped first when capped.
  final LinkedHashSet<String> _seen = LinkedHashSet();
  Future<void> _writes = Future.value();

  List<SwipeLogEntry> get history => List.unmodifiable(_history);
  List<LikedSong> get likedSongs => List.unmodifiable(_liked);
  Set<String> get seenTrackIds => UnmodifiableSetView(_seen);

  bool isLiked(String trackId) =>
      _liked.any((song) => song.track.id == trackId);

  Future<void> load() async {
    final results = await Future.wait([
      _storage.loadHistory(),
      _storage.loadLikedSongs(),
      _storage.loadSeenIds(),
    ]);
    _history
      ..clear()
      ..addAll(results[0] as List<SwipeLogEntry>);
    _liked
      ..clear()
      ..addAll(results[1] as List<LikedSong>);
    _seen
      ..clear()
      ..addAll(results[2] as List<String>)
      ..addAll(_history.map((entry) => entry.track.id));
    notifyListeners();
  }

  /// Records a swipe and returns the history entry (needed for undo).
  SwipeLogEntry recordSwipe(
    SongTrack track,
    SwipeAction action, {
    String? seedPlaylistId,
    String? batchId,
  }) {
    final entry = SwipeLogEntry(
      track: track,
      action: action,
      timestamp: DateTime.now(),
      seedPlaylistId: seedPlaylistId,
      batchId: batchId,
    );
    _history.insert(0, entry);
    if (_history.length > LibraryStorage.maxHistoryEntries) {
      _history.removeRange(LibraryStorage.maxHistoryEntries, _history.length);
    }
    _seen
      ..remove(track.id)
      ..add(track.id);

    final likedChanged = action == SwipeAction.liked && !isLiked(track.id);
    if (likedChanged) {
      _liked.insert(
        0,
        LikedSong(
          track: track,
          likedAt: entry.timestamp,
          seedPlaylistId: seedPlaylistId,
        ),
      );
    }

    notifyListeners();
    _persist(history: true, seen: true, liked: likedChanged);
    return entry;
  }

  /// Reverts [entry] as if the swipe never happened.
  void undoSwipe(SwipeLogEntry entry) {
    _history.remove(entry);
    _seen.remove(entry.track.id);
    var likedChanged = false;
    if (entry.isLike) {
      final before = _liked.length;
      // Only remove the like created by this swipe, not an older one.
      _liked.removeWhere(
        (song) =>
            song.track.id == entry.track.id && song.likedAt == entry.timestamp,
      );
      likedChanged = _liked.length != before;
    }
    notifyListeners();
    _persist(history: true, seen: true, liked: likedChanged);
  }

  /// Removes a song from likes. Returns it (with its position) for undo.
  (int, LikedSong)? unlike(String trackId) {
    final index = _liked.indexWhere((song) => song.track.id == trackId);
    if (index < 0) {
      return null;
    }
    final removed = _liked.removeAt(index);
    notifyListeners();
    _persist(liked: true);
    return (index, removed);
  }

  void restoreLiked(int index, LikedSong song) {
    _liked.insert(index.clamp(0, _liked.length), song);
    notifyListeners();
    _persist(liked: true);
  }

  void updateLiked(LikedSong updated) {
    final index = _liked.indexWhere(
      (song) => song.track.id == updated.track.id,
    );
    if (index < 0) {
      return;
    }
    _liked[index] = updated;
    notifyListeners();
    _persist(liked: true);
  }

  Future<void> clearHistory() async {
    _history.clear();
    notifyListeners();
    await _enqueue(_storage.clearHistory);
  }

  /// Skips older than this stop counting towards a block.
  static const Duration skipMemory = Duration(days: 30);
  static const int skipsToBlock = 3;
  static const int batchesToBlock = 2;

  /// Taste for recommendations seeded by [seedPlaylistId]:
  ///
  /// * **Blocked artists** (global): skipped at least [skipsToBlock] times
  ///   across at least [batchesToBlock] different batches in the last
  ///   [skipMemory], and never liked.
  /// * **Liked artists** (per playlist): only likes made while this playlist
  ///   was the seed, so salsa likes don't leak into a techno playlist.
  ///   Likes from before seeds were recorded are not used for seeding.
  TasteProfile tasteFor(String? seedPlaylistId, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(skipMemory);
    final likedKeys = <String>{};
    final skipCounts = <String, int>{};
    final skipBatches = <String, Set<String>>{};

    for (final entry in _history) {
      final key = entry.track.artistKey;
      if (entry.isLike) {
        likedKeys.add(key);
      } else if (entry.timestamp.isAfter(cutoff)) {
        skipCounts[key] = (skipCounts[key] ?? 0) + 1;
        (skipBatches[key] ??= {}).add(entry.batchId ?? 'legacy');
      }
    }
    for (final song in _liked) {
      likedKeys.add(song.track.artistKey);
    }

    final blocked = {
      for (final MapEntry(:key, :value) in skipCounts.entries)
        if (value >= skipsToBlock &&
            skipBatches[key]!.length >= batchesToBlock &&
            !likedKeys.contains(key))
          key,
    };

    final likedArtistIds = <String>[];
    for (final song in _liked) {
      final id = song.track.artistId;
      if (seedPlaylistId != null &&
          song.seedPlaylistId == seedPlaylistId &&
          id != null &&
          id.isNotEmpty &&
          !likedArtistIds.contains(id)) {
        likedArtistIds.add(id);
      }
    }

    return TasteProfile(
      blockedArtistKeys: blocked,
      likedArtistIds: likedArtistIds,
    );
  }

  void _persist({bool history = false, bool seen = false, bool liked = false}) {
    // Snapshot now so later in-memory changes don't race the write.
    final historySnapshot = history ? List.of(_history) : null;
    final seenSnapshot = seen ? List.of(_seen) : null;
    final likedSnapshot = liked ? List.of(_liked) : null;

    unawaited(
      _enqueue(() async {
        if (historySnapshot != null) {
          await _storage.saveHistory(historySnapshot);
        }
        if (seenSnapshot != null) {
          await _storage.saveSeenIds(seenSnapshot);
        }
        if (likedSnapshot != null) {
          await _storage.saveLikedSongs(likedSnapshot);
        }
      }),
    );
  }

  /// Serialises writes so they land in order.
  Future<void> _enqueue(Future<void> Function() write) {
    return _writes = _writes.then((_) => write()).catchError((Object error) {
      debugPrint('SwipeTunes: failed to save library: $error');
    });
  }
}
