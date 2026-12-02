import 'package:swipetunes/services/youtube_data_service.dart';

final RegExp _channelSuffix = RegExp(
  r'(\s*-\s*Topic|VEVO|\s+Official(\s+(Channel|Music|YouTube))?|\s+Music)$',
  caseSensitive: false,
);
final RegExp _titleSeparator = RegExp(r'\s+[-–—]\s+');
final RegExp _featuring = RegExp(
  r'\s+(feat\.?|ft\.?|featuring|x)\s+.*$',
  caseSensitive: false,
);
final RegExp _bracketed = RegExp(r'\s*[\(\[][^\)\]]*[\)\]]');

const Set<String> _ignoredArtists = {
  '',
  'various artists',
  'release',
  'unknown artist',
};

/// Best guess at the artist behind a YouTube playlist entry.
///
/// YouTube Music uploads come from "`<Artist> - Topic`" channels, which are the
/// most reliable signal. Otherwise fall back to the "Artist - Title" naming
/// convention, then to the uploading channel.
String? artistFromPlaylistItem(YouTubePlaylistItem item) {
  final channel = item.channelTitle.trim();

  String? candidate;
  if (RegExp(r'\s*-\s*Topic$', caseSensitive: false).hasMatch(channel)) {
    candidate = channel.replaceFirst(_channelSuffix, '');
  } else {
    final parts = item.title.split(_titleSeparator);
    if (parts.length >= 2 && parts.first.trim().isNotEmpty) {
      candidate = parts.first;
    } else if (channel.isNotEmpty) {
      candidate = channel.replaceFirst(_channelSuffix, '');
    }
  }

  if (candidate == null) {
    return null;
  }
  final cleaned = candidate
      .replaceAll(_bracketed, '')
      .replaceFirst(_featuring, '')
      .trim();
  return _ignoredArtists.contains(cleaned.toLowerCase()) ? null : cleaned;
}

/// Distinct artists from a playlist, most frequent first.
List<String> extractSeedArtists(List<YouTubePlaylistItem> items) {
  final counts = <String, int>{};
  final displayNames = <String, String>{};
  final firstSeen = <String, int>{};

  for (var i = 0; i < items.length; i++) {
    final artist = artistFromPlaylistItem(items[i]);
    if (artist == null) {
      continue;
    }
    final key = artist.toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
    displayNames.putIfAbsent(key, () => artist);
    firstSeen.putIfAbsent(key, () => i);
  }

  final keys = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : firstSeen[a]!.compareTo(firstSeen[b]!);
    });
  return keys.map((key) => displayNames[key]!).toList();
}
