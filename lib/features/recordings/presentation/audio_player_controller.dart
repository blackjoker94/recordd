import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Manages playback of a single audio file.
class AudioPlayerController {
  final AudioPlayer _player = AudioPlayer();

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  PlayerState state = PlayerState.stopped;

  late final StreamSubscription _posSub;
  late final StreamSubscription _durSub;
  late final StreamSubscription _stateSub;

  VoidCallback? onStateChanged;

  AudioPlayerController() {
    _posSub = _player.onPositionChanged.listen((p) {
      position = p;
      onStateChanged?.call();
    });
    
    _durSub = _player.onDurationChanged.listen((d) {
      duration = d;
      onStateChanged?.call();
    });
    
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      state = s;
      if (s == PlayerState.completed) {
        position = Duration.zero;
        state = PlayerState.stopped;
      }
      onStateChanged?.call();
    });
  }

  bool get isPlaying => state == PlayerState.playing;

  Future<void> play(String path) async {
    await _player.play(DeviceFileSource(path));
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> toggle(String path) async {
    if (isPlaying) {
      await pause();
    } else {
      await play(path);
    }
  }

  Future<void> seek(Duration p) async {
    await _player.seek(p);
  }
  
  Future<void> stop() async {
    await _player.stop();
  }

  void dispose() {
    _posSub.cancel();
    _durSub.cancel();
    _stateSub.cancel();
    _player.dispose();
  }
}
