import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum PlaybackOutcome { started, paused, resumed, fileNotFound, playbackError }

/// Thin adapter over [AudioPlayer] so playback state transitions can be
/// unit-tested deterministically without platform channels.
abstract interface class AudioPlayerAdapter {
  Stream<Duration> get onPositionChanged;
  Stream<Duration> get onDurationChanged;
  Stream<PlayerState> get onPlayerStateChanged;
  Future<void> playFile(String path);
  Future<void> setSourceFile(String path);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setPlaybackRate(double rate);
  void dispose();
}

class _AudioplayersBackend implements AudioPlayerAdapter {
  final AudioPlayer _player = AudioPlayer();

  @override
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;

  @override
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _player.onPlayerStateChanged;

  @override
  Future<void> playFile(String path) => _player.play(DeviceFileSource(path));

  @override
  Future<void> setSourceFile(String path) =>
      _player.setSource(DeviceFileSource(path));

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setPlaybackRate(double rate) => _player.setPlaybackRate(rate);

  @override
  void dispose() {
    _player.dispose();
  }
}

/// Manages playback of a single audio file.
class AudioPlayerController {
  static const List<double> supportedRates = <double>[1.0, 1.5, 2.0];

  final AudioPlayerAdapter _backend;
  final Future<bool> Function(String path) _fileExists;

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  PlayerState state = PlayerState.stopped;
  double playbackRate = 1.0;
  String? _loadedPath;
  bool _isSourcePrepared = false;
  int _opGeneration = 0;

  late final StreamSubscription<Duration> _posSub;
  late final StreamSubscription<Duration> _durSub;
  late final StreamSubscription<PlayerState> _stateSub;

  VoidCallback? onStateChanged;

  AudioPlayerController({
    @visibleForTesting AudioPlayerAdapter? adapter,
    @visibleForTesting Future<bool> Function(String path)? fileExists,
  })  : _backend = adapter ?? _AudioplayersBackend(),
        _fileExists = fileExists ?? _defaultFileExists {
    _posSub = _backend.onPositionChanged.listen((p) {
      if (_loadedPath == null) return;
      position = p;
      onStateChanged?.call();
    });

    _durSub = _backend.onDurationChanged.listen((d) {
      if (_loadedPath == null) return;
      duration = d;
      onStateChanged?.call();
    });

    _stateSub = _backend.onPlayerStateChanged.listen((s) {
      if (_loadedPath == null) return;
      state = s;
      if (s == PlayerState.completed) {
        position = Duration.zero;
        duration = Duration.zero;
        state = PlayerState.stopped;
        _loadedPath = null;
        _isSourcePrepared = false;
      }
      onStateChanged?.call();
    });
  }

  static Future<bool> _defaultFileExists(String path) => File(path).exists();

  bool get isPlaying => state == PlayerState.playing;

  Future<PlaybackOutcome> play(String path) async {
    if (!await _fileExists(path)) {
      return PlaybackOutcome.fileNotFound;
    }
    final gen = ++_opGeneration;
    try {
      if (_loadedPath != path) {
        position = Duration.zero;
        duration = Duration.zero;
      }
      _loadedPath = path;
      _isSourcePrepared = false;
      await _backend.playFile(path);
      if (gen != _opGeneration) {
        return PlaybackOutcome.started;
      }
      _isSourcePrepared = true;
      state = PlayerState.playing;
      if (playbackRate != 1.0) {
        await _backend.setPlaybackRate(playbackRate);
      }
      onStateChanged?.call();
      return PlaybackOutcome.started;
    } catch (_) {
      if (gen == _opGeneration) {
        _loadedPath = null;
        _isSourcePrepared = false;
        state = PlayerState.stopped;
        onStateChanged?.call();
      }
      return PlaybackOutcome.playbackError;
    }
  }

  Future<void> pause() async {
    try {
      await _backend.pause();
    } catch (_) {
      // Ignore platform errors when already stopped.
    }
  }

  Future<PlaybackOutcome> toggle(String path) async {
    if (isPlaying && _loadedPath == path) {
      await pause();
      state = PlayerState.paused;
      onStateChanged?.call();
      return PlaybackOutcome.paused;
    }
    if (_loadedPath == path &&
        _isSourcePrepared &&
        state == PlayerState.paused) {
      if (!await _fileExists(path)) {
        _loadedPath = null;
        _isSourcePrepared = false;
        position = Duration.zero;
        duration = Duration.zero;
        state = PlayerState.stopped;
        onStateChanged?.call();
        return PlaybackOutcome.fileNotFound;
      }
      try {
        await _backend.resume();
        state = PlayerState.playing;
        if (playbackRate != 1.0) {
          await _backend.setPlaybackRate(playbackRate);
        }
        onStateChanged?.call();
        return PlaybackOutcome.resumed;
      } catch (_) {
        _loadedPath = null;
        _isSourcePrepared = false;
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
      if (_loadedPath != path || !_isSourcePrepared) {
        if (!await _fileExists(path)) {
          return PlaybackOutcome.fileNotFound;
        }
        final gen = ++_opGeneration;
        duration = Duration.zero;
        _loadedPath = path;
        _isSourcePrepared = false;
        await _backend.setSourceFile(path);
        if (gen != _opGeneration) {
          return PlaybackOutcome.paused;
        }
        _isSourcePrepared = true;
        await _backend.seek(clamped);
        position = clamped;
        state = PlayerState.paused;
        onStateChanged?.call();
        return PlaybackOutcome.paused;
      }
      await _backend.seek(clamped);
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
    if (_loadedPath != null && _isSourcePrepared) {
      try {
        await _backend.setPlaybackRate(playbackRate);
      } catch (_) {
        // Ignore platform errors when player source is not ready.
      }
    }
  }

  Future<void> stop() async {
    ++_opGeneration;
    position = Duration.zero;
    duration = Duration.zero;
    state = PlayerState.stopped;
    _loadedPath = null;
    _isSourcePrepared = false;
    onStateChanged?.call();
    try {
      await _backend.stop();
    } catch (_) {
      // Ignore platform errors when stopping an idle player.
    }
  }

  void dispose() {
    _posSub.cancel();
    _durSub.cancel();
    _stateSub.cancel();
    _backend.dispose();
  }
}
