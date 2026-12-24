import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/features/recordings/presentation/audio_player_controller.dart';

class _FakeAudioPlayerAdapter implements AudioPlayerAdapter {
  final StreamController<Duration> positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> durationController =
      StreamController<Duration>.broadcast();
  final StreamController<PlayerState> stateController =
      StreamController<PlayerState>.broadcast();

  final List<String> calls = <String>[];
  Duration? lastSeek;
  double? lastRate;
  bool disposed = false;

  @override
  Stream<Duration> get onPositionChanged => positionController.stream;

  @override
  Stream<Duration> get onDurationChanged => durationController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => stateController.stream;

  @override
  Future<void> playFile(String path) async {
    calls.add('play:$path');
  }

  @override
  Future<void> setSourceFile(String path) async {
    calls.add('setSource:$path');
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
    calls.add('seek:${position.inMilliseconds}');
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    lastRate = rate;
    calls.add('rate:$rate');
  }

  @override
  void dispose() {
    disposed = true;
    positionController.close();
    durationController.close();
    stateController.close();
  }
}

void main() {
  late _FakeAudioPlayerAdapter adapter;
  late AudioPlayerController controller;

  setUp(() {
    adapter = _FakeAudioPlayerAdapter();
    controller = AudioPlayerController(
      adapter: adapter,
      fileExists: (_) async => true,
    );
  });

  tearDown(() {
    controller.dispose();
  });

  test('seekTo before first play prepares paused state and toggle resumes from sought position',
      () async {
    final seekOutcome = await controller.seekTo(
      '/storage/call_a.m4a',
      const Duration(seconds: 30),
      fallbackDuration: const Duration(minutes: 2),
    );

    expect(seekOutcome, PlaybackOutcome.paused);
    expect(controller.position, const Duration(seconds: 30));
    expect(controller.state, PlayerState.paused);
    expect(adapter.calls, ['setSource:/storage/call_a.m4a', 'seek:30000']);

    final toggleOutcome = await controller.toggle('/storage/call_a.m4a');
    expect(toggleOutcome, PlaybackOutcome.resumed);
    expect(controller.isPlaying, isTrue);
    expect(adapter.calls.last, 'resume');
  });

  test('completion event resets position, duration, and state for clean replay',
      () async {
    await controller.play('/storage/call_a.m4a');
    adapter.durationController.add(const Duration(seconds: 90));
    adapter.positionController.add(const Duration(seconds: 89));
    await Future<void>.delayed(Duration.zero);

    adapter.stateController.add(PlayerState.completed);
    await Future<void>.delayed(Duration.zero);

    expect(controller.position, Duration.zero);
    expect(controller.duration, Duration.zero);
    expect(controller.state, PlayerState.stopped);
    expect(controller.isPlaying, isFalse);

    adapter.calls.clear();
    final replayOutcome = await controller.toggle('/storage/call_a.m4a');
    expect(replayOutcome, PlaybackOutcome.started);
    expect(adapter.calls, ['play:/storage/call_a.m4a']);
  });

  test('switching from track A to track B resets cached duration immediately',
      () async {
    await controller.play('/storage/call_a.m4a');
    adapter.durationController.add(const Duration(minutes: 5));
    await Future<void>.delayed(Duration.zero);
    expect(controller.duration, const Duration(minutes: 5));

    await controller.play('/storage/call_b.m4a');
    expect(controller.duration, Duration.zero);
    expect(controller.position, Duration.zero);
  });

  test('skipBy clamps within bounds and cyclePlaybackRate updates prepared player',
      () async {
    await controller.play('/storage/call_a.m4a');

    await controller.skipBy(
      '/storage/call_a.m4a',
      const Duration(seconds: -10),
      fallbackDuration: const Duration(seconds: 45),
    );
    expect(controller.position, Duration.zero);

    await controller.skipBy(
      '/storage/call_a.m4a',
      const Duration(seconds: 120),
      fallbackDuration: const Duration(seconds: 45),
    );
    expect(controller.position, const Duration(seconds: 45));

    await controller.cyclePlaybackRate();
    expect(controller.playbackRate, 1.5);
    expect(adapter.lastRate, 1.5);

    await controller.cyclePlaybackRate();
    expect(controller.playbackRate, 2.0);
    expect(adapter.lastRate, 2.0);

    await controller.cyclePlaybackRate();
    expect(controller.playbackRate, 1.0);
    expect(adapter.lastRate, 1.0);
  });
}
