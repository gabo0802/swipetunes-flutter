import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/services/recommendation_engine.dart';

import 'support/fakes.dart';

/// [count] tracks for one artist, ids `<artistId>01`, `<artistId>02`, …
List<SongTrack> tracksFor(String artistId, int count, {String? name}) => [
  for (var i = 1; i <= count; i++)
    fakeTrack(
      '$artistId${i.toString().padLeft(2, '0')}',
      artistId: artistId,
      artist: name,
    ),
];

RecommendationEngine engineFor(FakeCatalog catalog) =>
    RecommendationEngine(catalog, random: Random(7));

/// Seed "Seed Artist" (1) whose radio spans artists 100–129 (1 track each)
/// and whose related artists 2 and 3 have 6 tracks each.
FakeCatalog richCatalog() => FakeCatalog(
  artists: {'seed artist': const DeezerArtist(id: '1', name: 'Seed Artist')},
  related: {
    '1': const [
      DeezerArtist(id: '2', name: 'Artist 2'),
      DeezerArtist(id: '3', name: 'Artist 3'),
    ],
  },
  top: {'2': tracksFor('2', 6), '3': tracksFor('3', 6)},
  radio: {
    '1': [
      for (var a = 100; a < 130; a++) ...tracksFor('$a', 1),
      ...tracksFor('1', 3), // radio includes the seed's own songs
    ],
  },
);

void main() {
  group('candidates', () {
    test(
      'discovery only uses related artists and radio, never the seed',
      () async {
        final tracks = await engineFor(richCatalog())
            .recommend(seedArtistNames: ['Seed Artist'], discoveryOnly: true);

        expect(tracks, hasLength(20));
        expect(tracks.map((t) => t.artistId), isNot(contains('1')));
        expect(
          tracks.map((t) => t.artistId).toSet().intersection({'2', '3'}),
          isNotEmpty,
        );
        expect(tracks.any((t) => int.parse(t.artistId!) >= 100), isTrue);
      },
    );

    test('caps every artist at two cards per batch', () async {
      final tracks = await engineFor(richCatalog())
          .recommend(seedArtistNames: ['Seed Artist']);
      final perArtist = <String, int>{};
      for (final t in tracks) {
        perArtist[t.artistId!] = (perArtist[t.artistId!] ?? 0) + 1;
      }
      expect(perArtist.values.every((n) => n <= 2), isTrue);
    });

    test('discovery only skips every artist already in the playlist', () async {
      final catalog = richCatalog();
      catalog.radio['1']!.addAll(tracksFor('900', 2, name: "Oscar D'León"));
      final tracks = await engineFor(catalog).recommend(
        // Accents and punctuation differ from the catalog's spelling.
        seedArtistNames: ['Seed Artist', "Oscar D'Leon", 'Artist 2'],
        discoveryOnly: true,
      );
      final artists = tracks.map((t) => t.artist).toSet();
      expect(artists, isNot(contains("Oscar D'León")));
      expect(artists, isNot(contains('Artist 2')));
    });

    test('by default, playlist artists can appear', () async {
      final tracks = await engineFor(richCatalog())
          .recommend(seedArtistNames: ['Seed Artist']);
      expect(tracks.map((t) => t.artistId), contains('1'));
    });

    test('a thin first hop expands to a second hop', () async {
      final catalog = FakeCatalog(
        artists: {
          'album artist': const DeezerArtist(id: '1', name: 'Album Artist'),
        },
        related: {
          '1': const [DeezerArtist(id: '2', name: 'Artist 2')],
          '2': const [
            DeezerArtist(id: '4', name: 'Artist 4'),
            DeezerArtist(id: '5', name: 'Artist 5'),
          ],
        },
        top: {
          '2': tracksFor('2', 3),
          '4': tracksFor('4', 3),
          '5': tracksFor('5', 3),
        },
      );
      final tracks = await engineFor(catalog)
          .recommend(seedArtistNames: ['Album Artist']);
      expect(tracks.map((t) => t.artistId).toSet(), {'2', '4', '5'});
    });

    test('skips seen tracks, missing previews and blocked artists', () async {
      final catalog = richCatalog();
      catalog.top['3']!.add(
        fakeTrack('399', artistId: '3').copyWith(previewUrl: ''),
      );
      final tracks = await engineFor(catalog).recommend(
        seedArtistNames: ['Seed Artist'],
        excludedTrackIds: {'dz:201', 'dz:202'},
        taste: const TasteProfile(blockedArtistKeys: {'id:3'}),
      );
      final ids = tracks.map((t) => t.id).toSet();
      expect(ids, isNot(contains('dz:201')));
      expect(ids, isNot(contains('dz:202')));
      expect(tracks.map((t) => t.artistId), isNot(contains('3')));
      expect(tracks.every((t) => t.hasPreview), isTrue);
    });

    test('de-duplicates the same song released twice', () async {
      final catalog = FakeCatalog(
        artists: {
          'seed artist': const DeezerArtist(id: '1', name: 'Seed Artist'),
        },
        radio: {
          '1': [
            const SongTrack(
              id: 'dz:1',
              name: 'Hit Song',
              artist: 'Other',
              artistId: '9',
              albumArtUrl: '',
              previewUrl: 'p1',
            ),
            const SongTrack(
              id: 'dz:2',
              name: 'Hit Song (Remastered 2020)',
              artist: 'Other',
              artistId: '9',
              albumArtUrl: '',
              previewUrl: 'p2',
            ),
          ],
        },
      );
      final tracks = await engineFor(catalog)
          .recommend(seedArtistNames: ['Seed Artist']);
      expect(tracks, hasLength(1));
    });

    test(
      'orders best-first without repeating an artist back to back',
      () async {
        final tracks = await engineFor(richCatalog())
            .recommend(seedArtistNames: ['Seed Artist']);
        for (var i = 1; i < tracks.length; i++) {
          expect(tracks[i].artist, isNot(tracks[i - 1].artist));
        }
      },
    );
  });

  group('taste', () {
    FakeCatalog withLikedArtist() => richCatalog()
      ..top['50'] = tracksFor('50', 10)
      ..radio['50'] = [for (var a = 60; a < 70; a++) ...tracksFor('$a', 1)];

    test('liked artists keep appearing instead of being excluded', () async {
      final catalog = richCatalog();
      final tracks = await engineFor(catalog).recommend(
        seedArtistNames: ['Seed Artist'],
        taste: const TasteProfile(likedArtistIds: ['2']),
      );
      expect(tracks.map((t) => t.artistId), contains('2'));
    });

    test('taste fills at most a quarter of the batch', () async {
      final tracks = await engineFor(withLikedArtist()).recommend(
        seedArtistNames: ['Seed Artist'],
        taste: const TasteProfile(likedArtistIds: ['50']),
      );
      final fromTaste = tracks.where((t) {
        final id = int.parse(t.artistId!);
        return id == 50 || (id >= 60 && id < 70);
      });
      expect(tracks, hasLength(20));
      expect(fromTaste.length, inInclusiveRange(1, 5));
    });

    test('taste fills the gap when the playlist pool runs short', () async {
      final catalog = FakeCatalog(
        artists: {
          'seed artist': const DeezerArtist(id: '1', name: 'Seed Artist'),
        },
        radio: {'1': tracksFor('7', 2)},
        top: {'50': tracksFor('50', 10)},
      );
      final tracks = await engineFor(catalog).recommend(
        seedArtistNames: ['Seed Artist'],
        taste: const TasteProfile(likedArtistIds: ['50']),
      );
      expect(tracks.where((t) => t.artistId == '7'), hasLength(2));
      expect(tracks.where((t) => t.artistId == '50'), isNotEmpty);
    });
  });

  group('artist matching', () {
    test(
      'accepts only an exact name match, preferring the most fans',
      () async {
        final catalog = FakeCatalog(
          searchResults: {
            'ghost': const [
              DeezerArtist(id: '10', name: 'Marilyn Manson', fans: 1700000),
              DeezerArtist(id: '11', name: 'Ghost', fans: 10),
              DeezerArtist(id: '12', name: 'Ghost', fans: 600000),
            ],
          },
          radio: {'12': tracksFor('70', 1), '11': tracksFor('71', 1)},
        );
        final tracks = await engineFor(catalog)
            .recommend(seedArtistNames: ['Ghost']);
        expect(tracks.single.artistId, '70');
      },
    );

    test('a playlist with no recognisable artists explains why', () async {
      final catalog = FakeCatalog(
        searchResults: {
          'nobody': const [DeezerArtist(id: '1', name: 'Somebody Else')],
        },
      );
      expect(
        () => engineFor(catalog).recommend(seedArtistNames: ['Nobody']),
        throwsA(isA<RecommendationException>()),
      );
    });

    test('catalog errors surface instead of an empty batch', () async {
      final catalog = richCatalog()..error = const DeezerException('offline');
      expect(
        () => engineFor(catalog).recommend(seedArtistNames: ['Seed Artist']),
        throwsA(isA<DeezerException>()),
      );
    });
  });

  test('caches lookups but fetches a fresh radio mix every batch', () async {
    final catalog = richCatalog();
    final engine = engineFor(catalog);
    await engine.recommend(seedArtistNames: ['Seed Artist']);
    final before = Map.of(catalog.callsByEndpoint);
    await engine.recommend(seedArtistNames: ['Seed Artist']);

    int delta(String endpoint) =>
        (catalog.callsByEndpoint[endpoint] ?? 0) - (before[endpoint] ?? 0);
    expect(delta('search'), 0);
    expect(delta('related'), 0);
    // New artists may be mined, but no artist's tracks are fetched twice.
    expect(catalog.topRequests.toSet(), hasLength(catalog.topRequests.length));
    expect(delta('radio'), 1);
  });
}
