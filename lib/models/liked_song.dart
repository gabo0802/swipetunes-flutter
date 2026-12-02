import 'package:swipetunes/models/song_track.dart';

class LikedSong {
  const LikedSong({
    required this.track,
    required this.likedAt,
    this.syncedPlaylistId,
    this.seedPlaylistId,
  });

  final SongTrack track;
  final DateTime likedAt;

  /// YouTube playlist this song was added to, if any.
  final String? syncedPlaylistId;

  /// Seed playlist active when the song was liked (null for v1 likes).
  final String? seedPlaylistId;

  bool isSyncedTo(String? playlistId) =>
      playlistId != null && syncedPlaylistId == playlistId;

  LikedSong copyWith({SongTrack? track, String? syncedPlaylistId}) => LikedSong(
    track: track ?? this.track,
    likedAt: likedAt,
    syncedPlaylistId: syncedPlaylistId ?? this.syncedPlaylistId,
    seedPlaylistId: seedPlaylistId,
  );

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'likedAt': likedAt.toIso8601String(),
    'syncedPlaylistId': syncedPlaylistId,
    'seedPlaylistId': seedPlaylistId,
  };

  factory LikedSong.fromJson(Map<String, dynamic> json) {
    return LikedSong(
      track: SongTrack.fromJson(json['track'] as Map<String, dynamic>? ?? {}),
      likedAt:
          DateTime.tryParse(json['likedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      syncedPlaylistId: json['syncedPlaylistId'] as String?,
      seedPlaylistId: json['seedPlaylistId'] as String?,
    );
  }
}
