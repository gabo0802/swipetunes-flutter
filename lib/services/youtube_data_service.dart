import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:swipetunes/models/youtube_playlist.dart';

/// Quota cost reference (YouTube Data API v3, default 10,000 units/day):
/// - playlists.list / playlistItems.list: 1 unit per page
/// - playlists.insert / playlistItems.insert: 50 units
/// - search.list: 100 units
class YouTubeQuotaCost {
  static const int search = 100;
  static const int insert = 50;
}

class YouTubeApiException implements Exception {
  const YouTubeApiException({
    required this.statusCode,
    required this.message,
    this.reason = '',
  });

  final int statusCode;
  final String message;
  final String reason;

  bool get isUnauthorized => statusCode == 401;

  bool get isQuotaExceeded =>
      statusCode == 403 &&
      (reason.contains('quota') ||
          reason == 'dailyLimitExceeded' ||
          reason == 'rateLimitExceeded' ||
          message.toLowerCase().contains('quota'));

  bool get isInsufficientScope =>
      statusCode == 403 &&
      (reason == 'insufficientPermissions' ||
          message.toLowerCase().contains('insufficient'));

  /// A message suitable for showing to the user.
  String get friendlyMessage {
    if (isQuotaExceeded) {
      return 'YouTube\'s daily API quota is used up. Try again tomorrow '
          '(quota resets at midnight Pacific time).';
    }
    if (isInsufficientScope) {
      return 'SwipeTunes needs permission to manage your YouTube playlists. '
          'Sign out and sign in again to grant it.';
    }
    if (isUnauthorized) {
      return 'Your Google session expired. Please sign in again.';
    }
    return 'YouTube error ($statusCode): $message';
  }

  @override
  String toString() => 'YouTubeApiException($statusCode, $reason): $message';
}

class YouTubePlaylistItem {
  const YouTubePlaylistItem({
    required this.videoId,
    required this.title,
    required this.channelTitle,
  });

  final String videoId;
  final String title;
  final String channelTitle;
}

class YouTubeDataService {
  YouTubeDataService({http.Client? client}) : _client = client ?? http.Client();

  static const String _host = 'www.googleapis.com';
  static const String _basePath = '/youtube/v3';

  final http.Client _client;

  Future<List<YouTubePlaylist>> fetchUserPlaylists({
    required String accessToken,
    int maxPlaylists = 100,
  }) async {
    final playlists = <YouTubePlaylist>[];
    String? pageToken;

    do {
      final json = await _get(accessToken, 'playlists', {
        'part': 'snippet,contentDetails',
        'mine': 'true',
        'maxResults': '50',
        'pageToken': ?pageToken,
      });

      for (final raw in json['items'] as List<dynamic>? ?? const []) {
        final item = raw as Map<String, dynamic>;
        final id = item['id'] as String? ?? '';
        if (id.isEmpty) {
          continue;
        }
        final snippet = item['snippet'] as Map<String, dynamic>?;
        final contentDetails = item['contentDetails'] as Map<String, dynamic>?;
        playlists.add(
          YouTubePlaylist(
            id: id,
            title: snippet?['title'] as String? ?? 'Untitled playlist',
            description: snippet?['description'] as String? ?? '',
            thumbnailUrl: bestThumbnail(
              snippet?['thumbnails'] as Map<String, dynamic>?,
            ),
            itemCount: (contentDetails?['itemCount'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null &&
        pageToken.isNotEmpty &&
        playlists.length < maxPlaylists);

    return playlists;
  }

  /// Reads up to [maxItems] songs from a playlist (1 quota unit per 50).
  Future<List<YouTubePlaylistItem>> fetchPlaylistItems({
    required String accessToken,
    required String playlistId,
    int maxItems = 150,
  }) async {
    final items = <YouTubePlaylistItem>[];
    String? pageToken;

    do {
      final json = await _get(accessToken, 'playlistItems', {
        'part': 'snippet',
        'playlistId': playlistId,
        'maxResults': '50',
        'pageToken': ?pageToken,
      });

      for (final raw in json['items'] as List<dynamic>? ?? const []) {
        final snippet =
            (raw as Map<String, dynamic>)['snippet'] as Map<String, dynamic>?;
        final videoId =
            (snippet?['resourceId'] as Map<String, dynamic>?)?['videoId']
                as String?;
        final title = (snippet?['title'] as String? ?? '').trim();
        if (videoId == null || videoId.isEmpty || _isUnavailable(title)) {
          continue;
        }
        items.add(
          YouTubePlaylistItem(
            videoId: videoId,
            title: title,
            channelTitle: (snippet?['videoOwnerChannelTitle'] as String? ?? '')
                .trim(),
          ),
        );
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null &&
        pageToken.isNotEmpty &&
        items.length < maxItems);

    return items;
  }

  Future<YouTubePlaylist> createPlaylist({
    required String accessToken,
    required String title,
    String description = '',
  }) async {
    final json = await _send(
      accessToken,
      'POST',
      'playlists',
      {'part': 'snippet,status'},
      body: {
        'snippet': {'title': title, 'description': description},
        'status': {'privacyStatus': 'private'},
      },
    );

    final snippet = json['snippet'] as Map<String, dynamic>?;
    return YouTubePlaylist(
      id: json['id'] as String? ?? '',
      title: snippet?['title'] as String? ?? title,
      description: snippet?['description'] as String? ?? description,
      thumbnailUrl: bestThumbnail(
        snippet?['thumbnails'] as Map<String, dynamic>?,
      ),
      itemCount: 0,
    );
  }

  /// Finds the best matching music video. Costs 100 quota units.
  Future<String?> searchMusicVideoId({
    required String accessToken,
    required String query,
  }) async {
    final json = await _get(accessToken, 'search', {
      'part': 'id',
      'type': 'video',
      'videoCategoryId': '10',
      'maxResults': '1',
      'q': query,
    });
    final items = json['items'] as List<dynamic>? ?? const [];
    if (items.isEmpty) {
      return null;
    }
    final id = (items.first as Map<String, dynamic>)['id'];
    return id is Map<String, dynamic> ? id['videoId'] as String? : null;
  }

  /// Adds a video to a playlist. Costs 50 quota units.
  Future<void> addToPlaylist({
    required String accessToken,
    required String playlistId,
    required String videoId,
  }) async {
    await _send(
      accessToken,
      'POST',
      'playlistItems',
      {'part': 'snippet'},
      body: {
        'snippet': {
          'playlistId': playlistId,
          'resourceId': {'kind': 'youtube#video', 'videoId': videoId},
        },
      },
    );
  }

  Future<Map<String, dynamic>> _get(
    String accessToken,
    String resource,
    Map<String, String> query,
  ) => _send(accessToken, 'GET', resource, query);

  Future<Map<String, dynamic>> _send(
    String accessToken,
    String method,
    String resource,
    Map<String, String> query, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.https(_host, '$_basePath/$resource', query);
    final headers = {
      'Authorization': 'Bearer $accessToken',
      if (body != null) 'Content-Type': 'application/json',
    };

    final http.Response response;
    try {
      response =
          await (method == 'POST'
                  ? _client.post(uri, headers: headers, body: jsonEncode(body))
                  : _client.get(uri, headers: headers))
              .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const YouTubeApiException(
        statusCode: 0,
        message: 'YouTube did not respond in time.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw parseError(response.statusCode, response.body);
    }
    if (response.body.isEmpty) {
      return const {};
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  static YouTubeApiException parseError(int statusCode, String body) {
    var message = 'Unknown error';
    var reason = '';
    try {
      final error = (jsonDecode(body) as Map<String, dynamic>)['error'];
      if (error is Map<String, dynamic>) {
        message = error['message'] as String? ?? message;
        final errors = error['errors'];
        if (errors is List && errors.isNotEmpty && errors.first is Map) {
          reason = (errors.first as Map)['reason'] as String? ?? '';
        }
      }
    } catch (_) {
      final compact = body.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (compact.isNotEmpty) {
        message = compact.length > 220
            ? '${compact.substring(0, 220)}…'
            : compact;
      }
    }
    return YouTubeApiException(
      statusCode: statusCode,
      message: message,
      reason: reason,
    );
  }

  static bool _isUnavailable(String title) {
    final normalized = title.toLowerCase();
    return normalized == 'deleted video' || normalized == 'private video';
  }

  static String bestThumbnail(Map<String, dynamic>? thumbnails) {
    if (thumbnails == null) {
      return '';
    }
    const preferenceOrder = ['maxres', 'standard', 'high', 'medium', 'default'];
    for (final key in preferenceOrder) {
      final url = (thumbnails[key] as Map<String, dynamic>?)?['url'] as String?;
      if (url != null && url.isNotEmpty) {
        return url.replaceFirst('http://', 'https://');
      }
    }
    return '';
  }
}
