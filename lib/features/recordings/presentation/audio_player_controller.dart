import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum PlaybackOutcome { started, paused, resumed, fileNotFound, playbackError }

/// Manages playback of a single audio file.
class AudioPlayerController {
  static const List<double> supportedRates = <double>[1.0, 1.5, 2.0];

  final AudioPlayer _player = AudioPlayer();

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  PlayerState state = PlayerState.stopped;
  double playbackRate = 1.0;
  String? _loadedPath;

  late final StreamSubscription<Duration> _posSub;
  late final StreamSubscription<Duration> _durSub;
  late final StreamSubscription<PlayerState> _stateSub;

  VoidCallback? onStateChanged;

  AudioPlayerController() {
    _posSub = _player.onPositionChanged.listen((p) {
      if (_loadedPath == null) return;
      position = p;
      onStateChanged?.call();
    });

    _durSub = _player.onDurationChanged.listen((d) {
      if (_loadedPath == null) return;
      duration = d;
      onStateChanged?.call();
    });

    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (_loadedPath == null) return;
      state = s;
      if (s == PlayerState.completed) {
        position = Duration.zero;
        state = PlayerState.stopped;
        _loadedPath = null;
      }
      onStateChanged?.call();
    });
  }

  bool get isPlaying => state == PlayerState.playing;

  Future<PlaybackOutcome> play(String path) async {
    if (!await File(path).exists()) {
      return PlaybackOutcome.fileNotFound;
    }
    try {
      _loadedPath = path;
      await _player.play(DeviceFileSource(path));
      if (playbackRate != 1.0) {
        await _player.setPlaybackRate(playbackRate);
      }
      return PlaybackOutcome.started;
    } catch (_) {
      _loadedPath = null;
      state = PlayerState.stopped;
      onStateChanged?.call();
      return PlaybackOutcome.playbackError;
    }
  }

  Future<void> pause() async {
    try {
      await _player.pause();
    } catch (_) {
      // Ignore platform errors when already stopped.
    }
  }

  Future<PlaybackOutcome> toggle(String path) async {
    if (isPlaying) {
      await pause();
      return PlaybackOutcome.paused;
    }
    if (state == PlayerState.paused && _loadedPath == path) {
      if (!await File(path).exists()) {
        _loadedPath = null;
        state = PlayerState.stopped;
        onStateChanged?.call();
        return PlaybackOutcome.fileNotFound;
      }
      try {
        await _player.resume();
        if (playbackRate != 1.0) {
          await _player.setPlaybackRate(playbackRate);
        }
        return PlaybackOutcome.resumed;
      } catch (_) {
        _loadedPath = null;
        state = PlayerState.stopped;
        onStateChanged?.call();
        return PlaybackOutcome.playbackError;
      }
    }
    return play(path);
  }

  Future<PlaybackOutcome> seekTo(
    String path,
    Duration target, {
    Duration? fallbackDuration,
  }) async {
    final effective = duration > Duration.zero
        ? duration
        : (fallbackDuration ?? Duration.zero);
    final clampedMs = effective > Duration.zero
        ? target.inMilliseconds.clamp(0, effective.inMilliseconds)
        : (target.inMilliseconds < 0 ? 0 : target.inMilliseconds);
    final clamped = Duration(milliseconds: clampedMs);

    try {
      if (_loadedPath != path) {
        if (!await File(path).exists()) {
          return PlaybackOutcome.fileNotFound;
        }
        _loadedPath = path;
        await _player.setSource(DeviceFileSource(path));
        await _player.seek(clamped);
        position = clamped;
        onStateChanged?.call();
        return PlaybackOutcome.paused;
      }
      await _player.seek(clamped);
      position = clamped;
      onStateChanged?.call();
      return isPlaying ? PlaybackOutcome.started : PlaybackOutcome.paused;
    } catch (_) {
      return PlaybackOutcome.playbackError;
    }
  }

  Future<PlaybackOutcome> skipBy(
    String path,
    Duration delta, {
    required Duration fallbackDuration,
  }) {
    return seekTo(
      path,
      position + delta,
      fallbackDuration: fallbackDuration,
    );
  }

  Future<void> cyclePlaybackRate() async {
    final idx = supportedRates.indexOf(playbackRate);
    playbackRate = supportedRates[(idx + 1) % supportedRates.length];
    onStateChanged?.call();
    if (_loadedPath != null) {
      try {
        await _player.setPlaybackRate(playbackRate);
      } catch (_) {
        // Ignore platform errors when player source is not ready.
      }
    }
  }

  Future<void> stop() async {
    position = Duration.zero;
    duration = Duration.zero;
    state = PlayerState.stopped;
    _loadedPath = null;
    onStateChanged?.call();
    try {
      await _player.stop();
    } catch (_) {
      // Ignore platform errors when stopping an idle player.
    }
  }

  void dispose() {
    _posSub.cancel();
    _durSub.cancel();
    _stateSub.cancel();
    _player.dispose();
  }
}
