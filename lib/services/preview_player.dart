import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Minimal audio surface the app needs, so controllers can be tested
/// without platform audio plugins.
abstract class PreviewPlayer {
  Stream<bool> get playingStream;
  Stream<Duration> get positionStream;
  bool get isPlaying;
  Duration? get duration;

  /// Loads [url]. Throws if the source can't be loaded.
  Future<void> load(String url);

  /// Starts playback without waiting for it to finish.
  void play();
  Future<void> pause();
  Future<void> stop();
  Future<void> dispose();
}

class JustAudioPreviewPlayer implements PreviewPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Stream<bool> get playingStream => _player.playerStateStream.map(
    (state) =>
        state.playing && state.processingState != ProcessingState.completed,
  );

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  bool get isPlaying =>
      _player.playing && _player.processingState != ProcessingState.completed;

  @override
  Duration? get duration => _player.duration;

  @override
  Future<void> load(String url) async {
    await _player.setUrl(url);
  }

  @override
  void play() {
    if (_player.processingState == ProcessingState.completed) {
      _player.seek(Duration.zero);
    }
    // just_audio's play() future only completes when playback stops, so it
    // must not be awaited.
    unawaited(_player.play().catchError((_) {}));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
