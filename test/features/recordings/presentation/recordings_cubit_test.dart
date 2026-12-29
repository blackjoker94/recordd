import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/features/call_recorder/domain/entity/call_state.dart';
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

  test('setSearchQuery filters by name, number, and audio source with activeFilter',
      () async {
    await cubit.loadRecordings();

    cubit.setSearchQuery('sarah');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['dev_1'],
    );

    cubit.setSearchQuery('0194');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['dev_1'],
    );

    cubit.setSearchQuery('voice_recognition');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['dev_1'],
    );

    cubit.setFilter(RecordingsFilter.oemNative);
    expect((cubit.state as RecordingsLoaded).filteredRecordings, isEmpty);

    cubit.setSearchQuery('marcus');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['oem_1'],
    );
  });

  test('renameRecording saves trimmed label, clears blank label, and preserves filter/search',
      () async {
    await cubit.loadRecordings();
    cubit.setFilter(RecordingsFilter.onDevice);
    cubit.setSearchQuery('0194');

    await cubit.renameRecording(onDeviceRec, '  Sarah Work  ');
    var loaded = cubit.state as RecordingsLoaded;
    expect(recordingsRepo.storage['dev_1']?.callerName, 'Sarah Work');
    expect(loaded.activeFilter, RecordingsFilter.onDevice);
    expect(loaded.searchQuery, '0194');
    expect(loaded.notice, isA<RecordingRenamedNotice>());

    await cubit.renameRecording(recordingsRepo.storage['dev_1']!, '   ');
    loaded = cubit.state as RecordingsLoaded;
    expect(recordingsRepo.storage['dev_1']?.callerName, isNull);
    expect(loaded.activeFilter, RecordingsFilter.onDevice);
    expect(loaded.searchQuery, '0194');
  });

  test('loadRecordings drains and persists queued native recordings before loading list',
      () async {
    callRepo.queuedEvents = [
      CompletedRecordingEvent(
        id: 'queued_99',
        filePath: '/storage/queued_99.m4a',
        timestamp: DateTime(2026, 12, 24, 7, 0),
        durationMs: 22000,
        callerName: 'Nadia',
        source: 'oem_native',
      ),
    ];

    await cubit.loadRecordings();
    final loaded = cubit.state as RecordingsLoaded;
    expect(recordingsRepo.storage.containsKey('queued_99'), isTrue);
    expect(loaded.recordings.any((r) => r.id == 'queued_99'), isTrue);
  });

  test('setSearchQuery matches formatted phone numbers with unformatted digits',
      () async {
    await cubit.loadRecordings();
    cubit.setSearchQuery('5550194');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['dev_1'],
    );
  });

  test('setSearchQuery matches Eastern Arabic digits and plain source labels',
      () async {
    recordingsRepo.storage['hd_1'] = RecordingEntity(
      id: 'hd_1',
      filePath: '/storage/hd_1.m4a',
      timestamp: DateTime(2026, 12, 24, 9, 0),
      durationMs: 30000,
      source: RecordingSource.onDevice,
      audioSourceUsed: 'DIGITAL: VOICE_CALL',
    );
    await cubit.loadRecordings();

    cubit.setSearchQuery('٥٥٥٠١٩٤');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['dev_1'],
    );

    cubit.setSearchQuery('hd');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['hd_1'],
    );

    cubit.setSearchQuery('phone');
    expect(
      (cubit.state as RecordingsLoaded).filteredRecordings.map((e) => e.id).toList(),
      ['oem_1'],
    );
  });

  test('reloading already-loaded RecordingsCubit does not flash RecordingsLoading',
      () async {
    await cubit.loadRecordings();
    final states = <RecordingsState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);

    await cubit.loadRecordings();
    await Future<void>.delayed(Duration.zero);
    expect(states.any((s) => s is RecordingsLoading), isFalse);
    expect(states.last, isA<RecordingsLoaded>());
  });
}
