import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';

/// Local persistence for everything the user builds up while swiping.
class LibraryStorage {
  static const String _historyKey = 'swipe_history_v1';
  static const String _likedKey = 'liked_songs_v1';
  static const String _seenKey = 'seen_track_ids_v1';
  static const String _seedPlaylistKey = 'seed_playlist_id_v1';
  static const String _syncPlaylistKey = 'sync_playlist_id_v1';
  static const String _autoplayKey = 'autoplay_previews_v1';
  static const String _discoveryOnlyKey = 'discovery_only_v1';

  Future<bool> loadDiscoveryOnly() async =>
      (await _prefs).getBool(_discoveryOnlyKey) ?? false;

  Future<void> saveDiscoveryOnly(bool value) async =>
      (await _prefs).setBool(_discoveryOnlyKey, value);

  static const int maxHistoryEntries = 500;
  static const int maxSeenIds = 5000;

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<List<SwipeLogEntry>> loadHistory() async {
    return _decodeList(
      (await _prefs).getString(_historyKey),
      SwipeLogEntry.fromJson,
    ).take(maxHistoryEntries).toList();
  }

  Future<void> saveHistory(List<SwipeLogEntry> history) async {
    await (await _prefs).setString(
      _historyKey,
      jsonEncode(
        history.take(maxHistoryEntries).map((e) => e.toJson()).toList(),
      ),
    );
  }

  Future<List<LikedSong>> loadLikedSongs() async {
    return _decodeList((await _prefs).getString(_likedKey), LikedSong.fromJson);
  }

  Future<void> saveLikedSongs(List<LikedSong> liked) async {
    await (await _prefs).setString(
      _likedKey,
      jsonEncode(liked.map((song) => song.toJson()).toList()),
    );
  }

  /// Track ids already shown, oldest first.
  Future<List<String>> loadSeenIds() async {
    return (await _prefs).getStringList(_seenKey) ?? const [];
  }

  Future<void> saveSeenIds(Iterable<String> ids) async {
    final list = ids.toList();
    final capped = list.length > maxSeenIds
        ? list.sublist(list.length - maxSeenIds)
        : list;
    await (await _prefs).setStringList(_seenKey, capped);
  }

  Future<String?> loadSeedPlaylistId() async =>
      (await _prefs).getString(_seedPlaylistKey);

  Future<void> saveSeedPlaylistId(String? id) =>
      _setOrRemove(_seedPlaylistKey, id);

  Future<String?> loadSyncPlaylistId() async =>
      (await _prefs).getString(_syncPlaylistKey);

  Future<void> saveSyncPlaylistId(String? id) =>
      _setOrRemove(_syncPlaylistKey, id);

  Future<bool> loadAutoplay() async =>
      (await _prefs).getBool(_autoplayKey) ?? true;

  Future<void> saveAutoplay(bool value) async =>
      (await _prefs).setBool(_autoplayKey, value);

  Future<void> clearHistory() async => (await _prefs).remove(_historyKey);

  /// Removes per-account data on sign-out. Liked songs and history stay,
  /// since they're useful regardless of which Google account syncs them.
  Future<void> clearAccountData() async {
    final prefs = await _prefs;
    await prefs.remove(_seedPlaylistKey);
    await prefs.remove(_syncPlaylistKey);
  }

  Future<void> _setOrRemove(String key, String? value) async {
    final prefs = await _prefs;
    if (value == null || value.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  static List<T> _decodeList<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((entry) => fromJson(entry as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
