import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/youtube_data_service.dart';
import 'package:swipetunes/utils/text_normalize.dart';

import 'support/fakes.dart';

void main() {
  group('SongTrack', () {
    test('round-trips through JSON', () {
      final track = fakeTrack('1').copyWith(youtubeVideoId: 'abc');
      final decoded = SongTrack.fromJson(
        jsonDecode(jsonEncode(track.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.id, track.id);
      expect(decoded.artistId, track.artistId);
      expect(decoded.youtubeVideoId, 'abc');
      expect(decoded.previewUrl, track.previewUrl);
    });

    test('reads v1 history entries that stored ids in spotifyUri', () {
      final entry = SwipeLogEntry.fromJson({
        'track': {
          'name': 'Take On Me',
          'artist': 'a-ha',
          'albumArtUrl': '',
          'previewUrl': null,
          'spotifyUri': 'yt:djV11Xbc914',
        },
        'action': 'liked',
        'timestamp': '2025-01-01T00:00:00.000',
      });
      expect(entry.track.id, 'yt:djV11Xbc914');
      expect(entry.track.youtubeVideoId, 'djV11Xbc914');
      expect(entry.isLike, isTrue);
    });

    test('listenUri prefers a matched video, otherwise searches YT Music', () {
      final track = fakeTrack('1', artist: 'M83');
      expect(
        track.listenUri.toString(),
        'https://music.youtube.com/search?q=M83+Song+1',
      );
      expect(
        track.copyWith(youtubeVideoId: 'xyz').listenUri.toString(),
        'https://music.youtube.com/watch?v=xyz',
      );
    });
  });

  test('LikedSong tracks which playlist it was synced to', () {
    final song = LikedSong(track: fakeTrack('1'), likedAt: DateTime(2026));
    expect(song.isSyncedTo('PL1'), isFalse);
    final synced = song.copyWith(syncedPlaylistId: 'PL1');
    expect(synced.isSyncedTo('PL1'), isTrue);
    expect(synced.isSyncedTo('PL2'), isFalse);
    expect(LikedSong.fromJson(synced.toJson()).syncedPlaylistId, 'PL1');
  });

  group('DeezerService', () {
    test('parses tracks and skips unreadable ones', () async {
      final service = DeezerService(
        client: MockClient((request) async {
          expect(request.url.path, '/artist/27/top');
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 3135556,
                  'title': 'Harder, Better, Faster, Stronger',
                  'title_short': 'Harder, Better, Faster, Stronger',
                  'readable': true,
                  'preview': 'https://cdn.test/p.mp3',
                  'link': 'https://www.deezer.com/track/3135556',
                  'artist': {'id': 27, 'name': 'Daft Punk'},
                  'album': {'cover_xl': 'https://cdn.test/cover.jpg'},
                },
                {'id': 1, 'title': 'Blocked', 'readable': false},
              ],
            }),
            200,
          );
        }),
      );

      final tracks = await service.topTracks('27');
      expect(tracks, hasLength(1));
      expect(tracks.single.id, 'dz:3135556');
      expect(tracks.single.artistId, '27');
      expect(tracks.single.albumArtUrl, 'https://cdn.test/cover.jpg');
      expect(tracks.single.hasPreview, isTrue);
    });

    http.Response rateLimited() => http.Response(
      jsonEncode({
        'error': {'code': 4, 'message': 'Quota limit exceeded'},
      }),
      200,
    );

    test('retries once after a rate limit, then succeeds', () async {
      var calls = 0;
      final service = DeezerService(
        client: MockClient((_) async {
          calls++;
          return calls == 1
              ? rateLimited()
              : http.Response(
                  jsonEncode({
                    'data': [
                      {'id': 1, 'name': 'Ghost', 'nb_fan': 5},
                    ],
                  }),
                  200,
                );
        }),
      );
      final artists = await service.searchArtists('Ghost');
      expect(calls, 2);
      expect(artists.single.fans, 5);
    });

    test('a persistent rate limit becomes a friendly error', () async {
      final service = DeezerService(
        client: MockClient((_) async => rateLimited()),
      );
      expect(
        () => service.searchArtists('x'),
        throwsA(
          isA<DeezerException>().having(
            (e) => e.message,
            'message',
            contains('Too many requests'),
          ),
        ),
      );
    });

    test('never runs more than the allowed concurrent requests', () async {
      var inFlight = 0;
      var peak = 0;
      final service = DeezerService(
        maxConcurrent: 3,
        client: MockClient((_) async {
          inFlight++;
          peak = inFlight > peak ? inFlight : peak;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          inFlight--;
          return http.Response(jsonEncode({'data': []}), 200);
        }),
      );
      await Future.wait([
        for (var i = 0; i < 12; i++) service.relatedArtists('$i'),
      ]);
      expect(peak, 3);
    });
  });

  group('text normalisation', () {
    test('artist names ignore accents, punctuation, "the" and "&"', () {
      expect(normalizeArtistName("Oscar D'León"), 'oscar dleon');
      expect(normalizeArtistName('The Beatles'), 'beatles');
      expect(
        normalizeArtistName('Simon & Garfunkel'),
        normalizeArtistName('Simon and Garfunkel'),
      );
    });

    test('titles drop versions and features', () {
      expect(normalizeTitle('Hit Song (Remastered 2020)'), 'hit song');
      expect(normalizeTitle('Hit Song - Live at Wembley'), 'hit song');
      expect(normalizeTitle('Hit Song [feat. Someone]'), 'hit song');
    });
  });

  group('YouTubeApiException', () {
    test('recognises quota and scope errors', () {
      final quota = YouTubeDataService.parseError(
        403,
        jsonEncode({
          'error': {
            'message': 'The request cannot be completed because you have exceeded your quota.',
            'errors': [
              {'reason': 'quotaExceeded'},
            ],
          },
        }),
      );
      expect(quota.isQuotaExceeded, isTrue);
      expect(quota.friendlyMessage, contains('quota'));

      final scope = YouTubeDataService.parseError(
        403,
        jsonEncode({
          'error': {
            'message': 'Request had insufficient authentication scopes.',
            'errors': [
              {'reason': 'insufficientPermissions'},
            ],
          },
        }),
      );
      expect(scope.isInsufficientScope, isTrue);
      expect(scope.isQuotaExceeded, isFalse);
    });
  });

  group('GoogleAuthService', () {
    test('detects malformed client IDs from copy/paste mistakes', () {
      bool valid(String id) => GoogleOAuthConfig(
        clientId: id,
        clientSecret: '',
        scopes: const [],
      ).hasValidClientIdFormat;

      expect(
        valid('123456789012-abc123def.apps.googleusercontent.com'),
        isTrue,
      );
      expect(
        valid(' 123456789012-abc123def.apps.googleusercontent.com '),
        isTrue,
      );
      expect(
        valid(
          '123456789012-abc123def.apps.googleusercontent.com '
          '.apps.googleusercontent.com',
        ),
        isFalse,
      );
      expect(
        valid('your_google_client_id_here.apps.googleusercontent.com'),
        isFalse,
      );
    });

    test('PKCE challenge is base64url(sha256(verifier)) without padding', () {
      expect(
        GoogleAuthService.codeChallengeFor(
          'dBjftJeZ4CVP-mJ92K9b2WGtBOEHAhq7qwj_X4ZLl1E',
        ),
        // Cross-checked with: printf %s <verifier> | openssl dgst -sha256 -binary | base64
        'QcRxw6_fQ_RKUPSPM3fdpUCrPqGWu-CCqcLC5d4lC70',
      );
    });

    test('state tokens are random, not timestamps', () {
      final service = GoogleAuthService(testOAuthConfig(), random: Random(42));
      final a = service.randomUrlSafeToken(32);
      final b = service.randomUrlSafeToken(32);
      expect(a, isNot(b));
      expect(a.length, greaterThanOrEqualTo(43));
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(a), isTrue);
    });

    test('refresh keeps the old refresh token when Google omits it', () async {
      late Map<String, String> sentBody;
      final service = GoogleAuthService(
        testOAuthConfig(),
        client: MockClient((request) async {
          sentBody = request.bodyFields;
          return http.Response(
            jsonEncode({'access_token': 'new', 'expires_in': 3600}),
            200,
          );
        }),
      );
      final refreshed = await service.refresh(validSession());
      expect(sentBody['grant_type'], 'refresh_token');
      expect(sentBody['refresh_token'], 'refresh-token');
      expect(refreshed.accessToken, 'new');
      expect(refreshed.refreshToken, 'refresh-token');
    });

    test('invalid_grant is reported as needing a new sign-in', () async {
      final service = GoogleAuthService(
        testOAuthConfig(),
        client: MockClient(
          (_) async =>
              http.Response(jsonEncode({'error': 'invalid_grant'}), 400),
        ),
      );
      expect(
        () => service.refresh(validSession()),
        throwsA(
          isA<GoogleAuthException>().having(
            (e) => e.isInvalidGrant,
            'isInvalidGrant',
            isTrue,
          ),
        ),
      );
    });
  });
}
