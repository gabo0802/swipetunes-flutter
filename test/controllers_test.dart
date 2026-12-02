import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/library_storage.dart';

import 'support/fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('LibraryController', () {
    test('persists likes, history and seen ids across instances', () async {
      final library = LibraryController(LibraryStorage());
      await library.load();
      library.recordSwipe(fakeTrack('1'), SwipeAction.liked);
      library.recordSwipe(fakeTrack('2'), SwipeAction.dismissed);
      await Future<void>.delayed(Duration.zero);
      await pumpEventQueue();

      final reloaded = LibraryController(LibraryStorage());
      await reloaded.load();
      expect(reloaded.likedSongs.map((s) => s.track.id), ['dz:1']);
      expect(reloaded.history, hasLength(2));
      expect(reloaded.seenTrackIds, containsAll(['dz:1', 'dz:2']));
    });

    test('undo reverts the like, history entry and seen id', () async {
      final library = LibraryController(LibraryStorage());
      await library.load();
      final entry = library.recordSwipe(fakeTrack('1'), SwipeAction.liked);
      library.undoSwipe(entry);
      expect(library.likedSongs, isEmpty);
      expect(library.history, isEmpty);
      expect(library.seenTrackIds, isEmpty);
    });

    group('taste', () {
      void skip(LibraryController l, String id, String artist, String batch) =>
          l.recordSwipe(
            fakeTrack(id, artistId: artist),
            SwipeAction.dismissed,
            seedPlaylistId: 'PL1',
            batchId: batch,
          );

      test('blocks after 3 skips across 2+ batches, never liked', () async {
        final library = LibraryController(LibraryStorage());
        await library.load();
        skip(library, '1', '5', 'b1');
        skip(library, '2', '5', 'b1');
        skip(library, '3', '5', 'b2');
        expect(library.tasteFor('PL1').blockedArtistKeys, {'id:5'});
      });

      test('skipping both cards of one batch does not block', () async {
        final library = LibraryController(LibraryStorage());
        await library.load();
        skip(library, '1', '5', 'b1');
        skip(library, '2', '5', 'b1');
        skip(library, '3', '5', 'b1');
        expect(library.tasteFor('PL1').blockedArtistKeys, isEmpty);
      });

      test('a like anywhere protects an artist from blocking', () async {
        final library = LibraryController(LibraryStorage());
        await library.load();
        skip(library, '1', '6', 'b1');
        skip(library, '2', '6', 'b2');
        skip(library, '3', '6', 'b3');
        library.recordSwipe(
          fakeTrack('4', artistId: '6'),
          SwipeAction.liked,
          seedPlaylistId: 'PL2',
        );
        expect(library.tasteFor('PL1').blockedArtistKeys, isEmpty);
      });

      test('skips older than 30 days are forgotten', () async {
        final old = DateTime.now().subtract(const Duration(days: 45));
        SharedPreferences.setMockInitialValues({
          'swipe_history_v1': jsonEncode([
            for (var i = 0; i < 3; i++)
              {
                'track': fakeTrack('$i', artistId: '5').toJson(),
                'action': 'dismissed',
                'timestamp': old.toIso8601String(),
                'batchId': 'b$i',
              },
          ]),
        });
        final library = LibraryController(LibraryStorage());
        await library.load();
        expect(library.tasteFor('PL1').blockedArtistKeys, isEmpty);
      });

      test('likes only seed the playlist they were made under', () async {
        // Regression: salsa likes leaked into a techno playlist.
        final library = LibraryController(LibraryStorage());
        await library.load();
        library.recordSwipe(
          fakeTrack('1', artistId: '8650'),
          SwipeAction.liked,
          seedPlaylistId: 'SALSA',
        );
        expect(library.tasteFor('SALSA').likedArtistIds, ['8650']);
        expect(library.tasteFor('TECHNO').likedArtistIds, isEmpty);
      });

      test(
        'v1 likes without a seed playlist are not used for seeding',
        () async {
          SharedPreferences.setMockInitialValues({
            'liked_songs_v1': jsonEncode([
              {
                'track': fakeTrack('1', artistId: '12544').toJson(),
                'likedAt': DateTime.now().toIso8601String(),
              },
            ]),
          });
          final library = LibraryController(LibraryStorage());
          await library.load();
          expect(library.likedSongs, hasLength(1));
          expect(library.tasteFor('ANY').likedArtistIds, isEmpty);
        },
      );
    });

    test('unlike can be undone at the same position', () async {
      final library = LibraryController(LibraryStorage());
      await library.load();
      library
        ..recordSwipe(fakeTrack('1'), SwipeAction.liked)
        ..recordSwipe(fakeTrack('2'), SwipeAction.liked);
      final (index, song) = library.unlike('dz:1')!;
      expect(library.likedSongs.map((s) => s.track.id), ['dz:2']);
      library.restoreLiked(index, song);
      expect(library.likedSongs.map((s) => s.track.id), ['dz:2', 'dz:1']);
    });
  });

  group('AuthController', () {
    test('restores a saved session without showing the login screen', () async {
      final auth = AuthController(
        GoogleAuthService(testOAuthConfig()),
        InMemoryTokenStore(validSession()),
      );
      await auth.restore();
      expect(auth.status, AuthStatus.signedIn);
      expect(await auth.accessToken(), 'access-token');
    });

    test('refreshes an expired session on launch', () async {
      final expired = GoogleAuthSession(
        accessToken: 'old',
        refreshToken: 'refresh-token',
        expiry: DateTime.now().subtract(const Duration(minutes: 5)),
        scopes: const [],
      );
      final store = InMemoryTokenStore(expired);
      final auth = AuthController(
        GoogleAuthService(
          testOAuthConfig(),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'access_token': 'fresh', 'expires_in': 3600}),
              200,
            ),
          ),
        ),
        store,
      );
      await auth.restore();
      expect(auth.status, AuthStatus.signedIn);
      expect(await auth.accessToken(), 'fresh');
      expect((await store.load())!.accessToken, 'fresh');
    });

    test('a revoked refresh token signs the user out with a reason', () async {
      final expired = GoogleAuthSession(
        accessToken: 'old',
        refreshToken: 'revoked',
        expiry: DateTime.now().subtract(const Duration(minutes: 5)),
        scopes: const [],
      );
      final store = InMemoryTokenStore(expired);
      final auth = AuthController(
        GoogleAuthService(
          testOAuthConfig(),
          client: MockClient(
            (_) async =>
                http.Response(jsonEncode({'error': 'invalid_grant'}), 400),
          ),
        ),
        store,
      );
      await auth.restore();
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.errorMessage, contains('sign in again'));
      expect(await store.load(), isNull);
    });

    test('concurrent token requests share one refresh', () async {
      var refreshCalls = 0;
      final auth = AuthController(
        GoogleAuthService(
          testOAuthConfig(),
          client: MockClient((_) async {
            refreshCalls++;
            return http.Response(
              jsonEncode({'access_token': 'fresh', 'expires_in': 3600}),
              200,
            );
          }),
        ),
        InMemoryTokenStore(validSession()),
      );
      await auth.restore();
      await Future.wait([
        auth.accessToken(forceRefresh: true),
        auth.accessToken(forceRefresh: true),
      ]);
      expect(refreshCalls, 1);
    });
  });

  group('DiscoverController', () {
    Future<(DiscoverController, LibraryController, FakePlayer)> setUpDeck({
      Map<String, Object> prefs = const {'seed_playlist_id_v1': 'PL1'},
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final player = FakePlayer();
      final c = testControllers(session: validSession(), player: player);
      await c.bootstrap();
      return (c.discover, c.library, player);
    }

    test('asks for a seed playlist when none is selected', () async {
      final (discover, _, _) = await setUpDeck(prefs: {});
      await discover.loadBatch(reset: true);
      expect(discover.status, DiscoverStatus.needsSeed);
    });

    test('loads a batch and autoplays the first preview', () async {
      final (discover, _, player) = await setUpDeck();
      await discover.loadBatch(reset: true);
      await pumpEventQueue();

      expect(discover.status, DiscoverStatus.ready);
      expect(discover.currentTrack, isNotNull);
      expect(player.loaded, [discover.currentTrack!.previewUrl]);
      expect(discover.isPlaying, isTrue);
    });

    test('swipes record the seed playlist and batch they came from', () async {
      final (discover, library, _) = await setUpDeck();
      await discover.loadBatch(reset: true);
      discover.swipe(SwipeAction.liked);

      final entry = library.history.single;
      expect(entry.seedPlaylistId, 'PL1');
      expect(entry.batchId, isNotNull);
      expect(library.likedSongs.single.seedPlaylistId, 'PL1');
      expect(library.tasteFor('PL1').likedArtistIds, isNotEmpty);
      expect(library.tasteFor('OTHER').likedArtistIds, isEmpty);
    });

    test('turning discovery off rebuilds the deck', () async {
      final (discover, _, _) = await setUpDeck();
      await discover.loadBatch(reset: true);
      final before = discover.currentTrack;
      await discover.setDiscoveryOnly(false);
      expect(discover.discoveryOnly, isFalse);
      expect(discover.status, DiscoverStatus.ready);
      expect(discover.currentTrack, isNotNull);
      expect(before, isNotNull);
    });

    test('swipe records the like; undo brings the card back', () async {
      final (discover, library, _) = await setUpDeck();
      await discover.loadBatch(reset: true);
      final first = discover.currentTrack!;

      discover.swipe(SwipeAction.liked);
      expect(library.isLiked(first.id), isTrue);
      expect(discover.currentTrack, isNot(first));
      expect(discover.canUndo, isTrue);

      discover.undo();
      expect(discover.currentTrack, first);
      expect(library.isLiked(first.id), isFalse);
      expect(discover.canUndo, isFalse);
    });

    test('reaching the end shows the exhausted state', () async {
      final (discover, _, _) = await setUpDeck();
      await discover.loadBatch(reset: true);
      while (discover.currentTrack != null) {
        discover.swipe(SwipeAction.dismissed);
        await pumpEventQueue();
      }
      await pumpEventQueue();
      // Every candidate is now seen, so a new batch finds nothing.
      expect(discover.status, DiscoverStatus.exhausted);
    });

    test('a preview that fails to load shows a message', () async {
      final (discover, _, player) = await setUpDeck();
      player.failLoads = true;
      await discover.loadBatch(reset: true);
      await pumpEventQueue();
      expect(discover.previewError, isNotNull);
      expect(discover.isPreviewLoading, isFalse);
    });

    test('autoplay off loads without playing', () async {
      final (discover, _, player) = await setUpDeck();
      await discover.setAutoplay(false);
      await discover.loadBatch(reset: true);
      await pumpEventQueue();
      expect(player.loaded, isNotEmpty);
      expect(discover.isPlaying, isFalse);
    });
  });
}
