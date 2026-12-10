import 'dart:math';

import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/utils/text_normalize.dart';

/// What the user's swipes have taught us, scoped to the current seed
/// playlist (see `LibraryController.tasteFor`).
class TasteProfile {
  const TasteProfile({
    this.blockedArtistKeys = const {},
    this.likedArtistIds = const [],
  });

  /// [SongTrack.artistKey]s the user has repeatedly skipped and never liked.
  final Set<String> blockedArtistKeys;

  /// Catalog artist ids liked *under this seed playlist*, most recent first.
  final List<String> likedArtistIds;

  static const TasteProfile empty = TasteProfile();
}

class RecommendationException implements Exception {
  const RecommendationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _Candidate {
  _Candidate(this.track, this.score);

  final SongTrack track;
  final double score;
}

/// Builds a batch of swipeable tracks from two pools:
///
/// * **Playlist pool (≥ 75%)**: Deezer artist radio for each seed artist,
///   plus deeper cuts from related artists (two hops when one is too thin).
/// * **Taste pool (≤ 25%)**: more from artists liked *under this playlist*.
///
/// Tracks are ranked by how strongly they connect to the seeds, capped at
/// two per artist, de-duplicated by title, and ordered best-first.
class RecommendationEngine {
  RecommendationEngine(this._catalog, {Random? random})
    : _random = random ?? Random();

  final MusicCatalog _catalog;
  final Random _random;

  final Map<String, DeezerArtist?> _artistByName = {};
  final Map<String, List<DeezerArtist>> _relatedById = {};
  final Map<String, List<SongTrack>> _topById = {};

  static const int playlistSeedCount = 6;
  static const int likedSeedCount = 3;
  static const int maxPerArtist = 2;
  static const double tasteShare = 0.25;
  static const int relatedArtistsToMine = 10;
  static const int minCandidateArtists = 10;

  Future<List<SongTrack>> recommend({
    required List<String> seedArtistNames,
    Set<String> excludedTrackIds = const {},
    TasteProfile taste = TasteProfile.empty,
    int batchSize = 20,
    bool discoveryOnly = false,
  }) async {
    Object? lastError;
    Future<T?> attempt<T>(Future<T> Function() task) async {
      try {
        return await task();
      } catch (error) {
        lastError = error;
        return null;
      }
    }

    // 1. Seeds: most frequent playlist artists plus a random sample of the
    //    rest, each verified by exact (normalised) name match.
    final playlistNames = {
      for (final name in seedArtistNames) normalizeArtistName(name),
    }..remove('');
    final resolved = await Future.wait(
      _pickSeeds(seedArtistNames).map((name) => attempt(() => _resolve(name))),
    );
    final seeds = resolved.whereType<DeezerArtist>().toList();
    final seedIds = {for (final seed in seeds) seed.id};
    final likedSeeds = _sample(
      taste.likedArtistIds.take(12).toList(),
      likedSeedCount,
    );

    if (seeds.isEmpty && likedSeeds.isEmpty) {
      if (lastError != null) {
        throw lastError!;
      }
      throw const RecommendationException(
        'Couldn\'t match any artists from this playlist in the music catalog. '
        'Try a playlist with more well-known artists.',
      );
    }

    bool isBlocked(String? artistId, String artistName) =>
        (artistId != null &&
            taste.blockedArtistKeys.contains('id:$artistId')) ||
        taste.blockedArtistKeys.contains('name:${artistName.toLowerCase()}');

    // Discovery: skip artists the user already has in this playlist.
    bool isAllowedArtist(String? artistId, String artistName) {
      if (isBlocked(artistId, artistName)) {
        return false;
      }
      if (!discoveryOnly) {
        return true;
      }
      return !seedIds.contains(artistId) &&
          !playlistNames.contains(normalizeArtistName(artistName));
    }

    bool isEligible(SongTrack track) =>
        track.hasPreview &&
        !excludedTrackIds.contains(track.id) &&
        isAllowedArtist(track.artistId, track.artist);

    // 2. Playlist pool: related artists (scored by how many seeds point at
    //    them) and each seed's radio mix.
    final artistScore = <String, double>{};
    final radioTracks = <SongTrack>[];

    await Future.wait(
      seeds.map((seed) async {
        final related = await attempt(() => _related(seed.id));
        for (final artist in related ?? const <DeezerArtist>[]) {
          if (isAllowedArtist(artist.id, artist.name)) {
            artistScore[artist.id] = (artistScore[artist.id] ?? 0) + 1;
          }
        }
        final radio = await attempt(() => _catalog.artistRadio(seed.id));
        for (final track in radio ?? const <SongTrack>[]) {
          radioTracks.add(track);
          final id = track.artistId;
          if (id != null && isAllowedArtist(id, track.artist)) {
            artistScore[id] = (artistScore[id] ?? 0) + 0.5;
          }
        }
      }),
    );

    // Second hop when one hop yields too few artists (e.g. an album seed).
    if (artistScore.isNotEmpty && artistScore.length < minCandidateArtists) {
      final hubs = _ranked(artistScore).take(3).toList();
      await Future.wait(
        hubs.map((hubId) async {
          final related = await attempt(() => _related(hubId));
          for (final artist in related ?? const <DeezerArtist>[]) {
            if (isAllowedArtist(artist.id, artist.name)) {
              artistScore.putIfAbsent(artist.id, () => 0.5);
            }
          }
        }),
      );
    }

    final playlistCandidates = <_Candidate>[];
    final mined = _ranked(
      artistScore,
      jitter: true,
    ).take(relatedArtistsToMine).toList();
    final deepTracks = await Future.wait(
      mined.map((id) => attempt(() => _top(id))),
    );
    for (var i = 0; i < mined.length; i++) {
      final picks = _freshPicks(deepTracks[i], isEligible, take: 3);
      for (final track in picks) {
        playlistCandidates.add(
          _Candidate(track, artistScore[mined[i]]! + _jitter()),
        );
      }
    }
    for (final track in radioTracks.where(isEligible)) {
      final base = artistScore[track.artistId] ?? 0.5;
      playlistCandidates.add(_Candidate(track, base + 0.25 + _jitter()));
    }

    // 3. Taste pool: deeper tracks and radio from artists liked under this
    //    playlist. Liked artists are boosted, never excluded.
    final tasteCandidates = <_Candidate>[];
    await Future.wait(
      likedSeeds.map((artistId) async {
        final own = await attempt(() => _top(artistId));
        for (final track in _freshPicks(own, isEligible, take: 2)) {
          tasteCandidates.add(_Candidate(track, 1.5 + _jitter()));
        }
        final radio = await attempt(() => _catalog.artistRadio(artistId));
        for (final track in _freshPicks(radio, isEligible, take: 3)) {
          tasteCandidates.add(_Candidate(track, 1.0 + _jitter()));
        }
      }),
    );

    // 4. Select: playlist first (taste reserved at most 25%), then let taste
    //    fill any gap the playlist couldn't.
    final perArtist = <String, int>{};
    final usedKeys = <String>{};
    final reserve = min(
      (batchSize * tasteShare).floor(),
      tasteCandidates.length,
    );
    final picks = <_Candidate>[
      ..._select(playlistCandidates, batchSize - reserve, perArtist, usedKeys),
    ];
    picks.addAll(
      _select(tasteCandidates, batchSize - picks.length, perArtist, usedKeys),
    );

    if (picks.isEmpty && lastError != null) {
      throw lastError!;
    }
    return _orderBestFirst(picks);
  }

  List<String> _pickSeeds(List<String> names) {
    if (names.length <= playlistSeedCount) {
      return names;
    }
    final top = names.take(3).toList();
    return [...top, ..._sample(names.skip(3).toList(), playlistSeedCount - 3)];
  }

  List<T> _sample<T>(List<T> items, int count) {
    final copy = List<T>.from(items)..shuffle(_random);
    return copy.take(count).toList();
  }

  double _jitter() => _random.nextDouble() * 0.75;

  List<String> _ranked(Map<String, double> scores, {bool jitter = false}) {
    final keyed = {
      for (final entry in scores.entries)
        entry.key: entry.value + (jitter ? _jitter() : 0),
    };
    return keyed.keys.toList()..sort((a, b) => keyed[b]!.compareTo(keyed[a]!));
  }

  /// Up to [take] eligible tracks from the most popular unseen ones, so the
  /// app naturally digs deeper into an artist as their hits get swiped.
  List<SongTrack> _freshPicks(
    List<SongTrack>? tracks,
    bool Function(SongTrack) isEligible, {
    required int take,
  }) {
    final fresh = (tracks ?? const <SongTrack>[])
        .where(isEligible)
        .take(take * 3)
        .toList();
    fresh.shuffle(_random);
    return fresh.take(take).toList();
  }

  List<_Candidate> _select(
    List<_Candidate> candidates,
    int limit,
    Map<String, int> perArtist,
    Set<String> usedKeys,
  ) {
    final sorted = List.of(candidates)
      ..sort((a, b) => b.score.compareTo(a.score));
    final selected = <_Candidate>[];
    for (final candidate in sorted) {
      if (selected.length >= limit) {
        break;
      }
      final track = candidate.track;
      final artistKey = normalizeArtistName(track.artist);
      final songKey = '$artistKey|${normalizeTitle(track.name)}';
      if ((perArtist[artistKey] ?? 0) >= maxPerArtist ||
          usedKeys.contains(songKey) ||
          usedKeys.contains(track.id)) {
        continue;
      }
      perArtist[artistKey] = (perArtist[artistKey] ?? 0) + 1;
      usedKeys
        ..add(songKey)
        ..add(track.id);
      selected.add(candidate);
    }
    return selected;
  }

  /// Highest score first, but never the same artist twice in a row when
  /// another option exists.
  List<SongTrack> _orderBestFirst(List<_Candidate> picks) {
    final remaining = List.of(picks)
      ..sort((a, b) => b.score.compareTo(a.score));
    final ordered = <SongTrack>[];
    String? lastArtist;
    while (remaining.isNotEmpty) {
      var index = remaining.indexWhere(
        (c) => normalizeArtistName(c.track.artist) != lastArtist,
      );
      if (index < 0) {
        index = 0;
      }
      final next = remaining.removeAt(index);
      ordered.add(next.track);
      lastArtist = normalizeArtistName(next.track.artist);
    }
    return ordered;
  }

  /// Resolves a playlist artist name to a catalog artist, accepting only an
  /// exact normalised name match (most fans wins among duplicates).
  Future<DeezerArtist?> _resolve(String name) async {
    final key = normalizeArtistName(name);
    if (key.isEmpty) {
      return null;
    }
    if (_artistByName.containsKey(key)) {
      return _artistByName[key];
    }
    final results = await _catalog.searchArtists(name, limit: 5);
    final exact =
        results.where((a) => normalizeArtistName(a.name) == key).toList()
          ..sort((a, b) => b.fans.compareTo(a.fans));
    return _artistByName[key] = exact.firstOrNull;
  }

  Future<List<DeezerArtist>> _related(String artistId) async {
    return _relatedById[artistId] ??= await _catalog.relatedArtists(
      artistId,
      limit: 20,
    );
  }

  Future<List<SongTrack>> _top(String artistId) async {
    return _topById[artistId] ??= await _catalog.topTracks(artistId, limit: 50);
  }
}
