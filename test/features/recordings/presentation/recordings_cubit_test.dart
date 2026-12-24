import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/features/call_recorder/domain/entity/recording_entity.dart';
import 'package:recordd/features/recordings/presentation/cubit/recordings_cubit.dart';
import 'package:recordd/features/recordings/presentation/cubit/recordings_state.dart';

import '../../call_recorder/presentation/call_recorder_cubit_test.dart';

void main() {
  late FakeCallRecorderRepo callRepo;
  late FakeRecordingsRepo recordingsRepo;
  late RecordingsCubit cubit;

  final onDeviceRec = RecordingEntity(
    id: 'dev_1',
    filePath: '/storage/dev_1.m4a',
    timestamp: DateTime(2026, 12, 24, 3, 12),
    durationMs: 258000,
    callerName: 'Sarah Jenkins',
    callerNumber: '+1 555-0194',
    source: RecordingSource.onDevice,
    audioSourceUsed: 'VOICE_RECOGNITION',
  );

  final oemRec = RecordingEntity(
    id: 'oem_1',
    filePath: '/storage/oem_1.m4a',
    timestamp: DateTime(2026, 12, 23, 16, 45),
    durationMs: 664000,
    callerName: 'Marcus Vance',
    source: RecordingSource.oemNative,
  );

  setUp(() {
    callRepo = FakeCallRecorderRepo();
    recordingsRepo = FakeRecordingsRepo();
    recordingsRepo.storage[onDeviceRec.id] = onDeviceRec;
    recordingsRepo.storage[oemRec.id] = oemRec;
    cubit = RecordingsCubit(
      recordingsRepo: recordingsRepo,
      callRecorderRepo: callRepo,
    );
  });

  tearDown(() async {
    await cubit.close();
    await callRepo.controller.close();
  });

  test('loads all recordings and filters by OEM Native and On-Device',
      () async {
    await cubit.loadRecordings();
    final initial = cubit.state as RecordingsLoaded;
    expect(initial.activeFilter, RecordingsFilter.all);
    expect(initial.filteredRecordings.length, 2);

    cubit.setFilter(RecordingsFilter.oemNative);
    final oemOnly = cubit.state as RecordingsLoaded;
    expect(oemOnly.filteredRecordings.map((e) => e.id).toList(), ['oem_1']);

    cubit.setFilter(RecordingsFilter.onDevice);
    final deviceOnly = cubit.state as RecordingsLoaded;
    expect(deviceOnly.filteredRecordings.map((e) => e.id).toList(), ['dev_1']);
  });

  test('preserves active filter after OEM sync', () async {
    await cubit.loadRecordings();
    cubit.setFilter(RecordingsFilter.oemNative);

    final newOem = RecordingEntity(
      id: 'oem_2',
      filePath: '/storage/oem_2.m4a',
      timestamp: DateTime(2026, 12, 24, 4, 0),
      durationMs: 45000,
      source: RecordingSource.oemNative,
    );
    callRepo.oemSyncItems = [newOem];

    await cubit.syncOemNow();
    final loaded = cubit.state as RecordingsLoaded;
    expect(loaded.activeFilter, RecordingsFilter.oemNative);
    expect(loaded.filteredRecordings.length, 2);
  });

  test('deleteRecording removes item and reloads list', () async {
    await cubit.loadRecordings();
    await cubit.deleteRecording(onDeviceRec);

    final loaded = cubit.state as RecordingsLoaded;
    expect(loaded.recordings.map((e) => e.id).toList(), ['oem_1']);
  });

  test('closing RecordingsCubit during in-flight syncOemNow does not throw StateError',
      () async {
    await cubit.loadRecordings();
    final syncCompleter = Completer<void>();
    callRepo.syncCompleter = syncCompleter;

    final syncFuture = cubit.syncOemNow();
    await cubit.close();
    syncCompleter.complete();

    await expectLater(syncFuture, completes);
  });
}
