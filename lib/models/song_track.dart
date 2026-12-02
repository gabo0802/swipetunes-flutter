/// A single swipeable song.
///
/// Tracks come from Deezer (recommendations + 30s previews). [youtubeVideoId]
/// is filled in once a liked song has been matched on YouTube during sync.
class SongTrack {
  const SongTrack({
    required this.id,
    required this.name,
    required this.artist,
    required this.albumArtUrl,
    this.previewUrl,
    this.artistId,
    this.externalUrl,
    this.youtubeVideoId,
  });

  /// Stable, source-prefixed identifier, e.g. `dz:3135556`.
  final String id;
  final String name;
  final String artist;
  final String albumArtUrl;
  final String? previewUrl;

  /// Source artist id (Deezer artist id) used to learn taste.
  final String? artistId;

  /// Link to the track on its source service.
  final String? externalUrl;
  final String? youtubeVideoId;

  bool get hasPreview => previewUrl != null && previewUrl!.isNotEmpty;

  /// Key used to group taste signals per artist.
  String get artistKey => artistId != null && artistId!.isNotEmpty
      ? 'id:$artistId'
      : 'name:${artist.toLowerCase()}';

  /// Where "open externally" should go. Users of this app listen on
  /// YouTube Music, so prefer a direct video link, then a YT Music search.
  Uri get listenUri {
    final videoId = youtubeVideoId;
    if (videoId != null && videoId.isNotEmpty) {
      return Uri.https('music.youtube.com', '/watch', {'v': videoId});
    }
    return Uri.https('music.youtube.com', '/search', {'q': '$artist $name'});
  }

  SongTrack copyWith({String? youtubeVideoId, String? previewUrl}) {
    return SongTrack(
      id: id,
      name: name,
      artist: artist,
      albumArtUrl: albumArtUrl,
      previewUrl: previewUrl ?? this.previewUrl,
      artistId: artistId,
      externalUrl: externalUrl,
      youtubeVideoId: youtubeVideoId ?? this.youtubeVideoId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'artist': artist,
    'albumArtUrl': albumArtUrl,
    'previewUrl': previewUrl,
    'artistId': artistId,
    'externalUrl': externalUrl,
    'youtubeVideoId': youtubeVideoId,
  };

  factory SongTrack.fromJson(Map<String, dynamic> json) {
    // v1 history stored the id in `spotifyUri` (`yt:<videoId>` or a
    // `spotify:track:` uri); keep reading it so old history survives.
    final legacyUri = json['spotifyUri'] as String? ?? '';
    final legacyVideoId = legacyUri.startsWith('yt:')
        ? legacyUri.substring(3)
        : null;

    return SongTrack(
      id: json['id'] as String? ?? legacyUri,
      name: json['name'] as String? ?? '',
      artist: json['artist'] as String? ?? 'Unknown Artist',
      albumArtUrl: json['albumArtUrl'] as String? ?? '',
      previewUrl: json['previewUrl'] as String?,
      artistId: json['artistId'] as String?,
      externalUrl: json['externalUrl'] as String?,
      youtubeVideoId: json['youtubeVideoId'] as String? ?? legacyVideoId,
    );
  }

  @override
  bool operator ==(Object other) => other is SongTrack && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
