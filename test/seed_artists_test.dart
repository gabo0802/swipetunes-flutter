import 'package:flutter_test/flutter_test.dart';
import 'package:swipetunes/services/seed_artists.dart';
import 'package:swipetunes/services/youtube_data_service.dart';

YouTubePlaylistItem item(String title, String channel) =>
    YouTubePlaylistItem(videoId: 'id', title: title, channelTitle: channel);

void main() {
  group('artistFromPlaylistItem', () {
    test('uses YouTube Music "- Topic" channels', () {
      expect(
        artistFromPlaylistItem(item('Let It Happen', 'Tame Impala - Topic')),
        'Tame Impala',
      );
    });

    test('parses "Artist - Title" video titles', () {
      expect(
        artistFromPlaylistItem(
          item('Steve Lacy - Dark Red (Official Video)', 'SteveLacyVEVO'),
        ),
        'Steve Lacy',
      );
    });

    test('drops featured artists', () {
      expect(
        artistFromPlaylistItem(
          item('Masego feat. FKJ - Tadow', 'Random Uploader'),
        ),
        'Masego',
      );
    });

    test('falls back to the channel without VEVO/Official suffixes', () {
      expect(artistFromPlaylistItem(item('Midnight City', 'M83VEVO')), 'M83');
      expect(
        artistFromPlaylistItem(item('Electric Feel', 'MGMT Official')),
        'MGMT',
      );
    });

    test('ignores placeholder artists', () {
      expect(
        artistFromPlaylistItem(item('Some Song', 'Various Artists - Topic')),
        isNull,
      );
    });
  });

  test('extractSeedArtists orders by frequency, then first appearance', () {
    final artists = extractSeedArtists([
      item('A1', 'Alpha - Topic'),
      item('B1', 'Beta - Topic'),
      item('B2', 'beta - Topic'),
      item('C1', 'Gamma - Topic'),
    ]);
    expect(artists, ['Beta', 'Alpha', 'Gamma']);
  });
}
