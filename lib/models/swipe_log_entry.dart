import 'package:swipetunes/models/song_track.dart';

enum SwipeAction { liked, dismissed }

class SwipeLogEntry {
  const SwipeLogEntry({
    required this.track,
    required this.action,
    required this.timestamp,
    this.seedPlaylistId,
    this.batchId,
  });

  final SongTrack track;
  final SwipeAction action;
  final DateTime timestamp;

  /// Seed playlist active when the swipe happened (null for v1 history).
  /// Likes only shape recommendations for the playlist they came from.
  final String? seedPlaylistId;

  /// Batch the card belonged to; skips within one batch count once when
  /// deciding whether to block an artist.
  final String? batchId;

  bool get isLike => action == SwipeAction.liked;

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'action': action.name,
    'timestamp': timestamp.toIso8601String(),
    'seedPlaylistId': seedPlaylistId,
    'batchId': batchId,
  };

  factory SwipeLogEntry.fromJson(Map<String, dynamic> json) {
    final actionName = json['action'] as String? ?? SwipeAction.dismissed.name;
    final action = SwipeAction.values.firstWhere(
      (value) => value.name == actionName,
      orElse: () => SwipeAction.dismissed,
    );

    return SwipeLogEntry(
      track: SongTrack.fromJson(json['track'] as Map<String, dynamic>? ?? {}),
      action: action,
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      seedPlaylistId: json['seedPlaylistId'] as String?,
      batchId: json['batchId'] as String?,
    );
  }
}
