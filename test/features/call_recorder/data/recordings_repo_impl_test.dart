import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:recordd/core/result/api_result.dart';
import 'package:recordd/features/call_recorder/data/datasource/hive_recordings_datasource.dart';
import 'package:recordd/features/call_recorder/data/model/recording_metadata_model.dart';
import 'package:recordd/features/call_recorder/data/repo/recordings_repo_impl.dart';
import 'package:recordd/features/call_recorder/domain/entity/recording_entity.dart';

void main() {
  late Directory tempDir;
  late RecordingsRepoImpl repo;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('recordd_hive_test_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(RecordingMetadataModelAdapter());
    }
    await Hive.openBox<RecordingMetadataModel>('recordings_box');
    repo = RecordingsRepoImpl(HiveRecordingsDataSource());
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('deleteRecording without explicit filePath still deletes file on disk',
      () async {
    final audioFile = File('${tempDir.path}${Platform.pathSeparator}call_1.m4a');
    await audioFile.writeAsBytes(const <int>[1, 2, 3, 4]);
    expect(audioFile.existsSync(), isTrue);

    final entity = RecordingEntity(
      id: 'rec_disk_1',
      filePath: audioFile.path,
      timestamp: DateTime(2026, 12, 24, 12, 0),
      durationMs: 15000,
      callerName: 'Alice',
      source: RecordingSource.onDevice,
    );
    await repo.saveRecording(entity);

    final deleteResult = await repo.deleteRecording('rec_disk_1');
    expect(deleteResult, isA<Success<void>>());
    expect(audioFile.existsSync(), isFalse);

    final allResult = await repo.getAllRecordings();
    expect((allResult as Success<List<RecordingEntity>>).data, isEmpty);
  });

  test('saveRecording and getAllRecordings return items sorted newest-first',
      () async {
    final older = RecordingEntity(
      id: 'old',
      filePath: '${tempDir.path}/old.m4a',
      timestamp: DateTime(2026, 12, 20, 10, 0),
      durationMs: 10000,
      callerName: 'Older',
      source: RecordingSource.onDevice,
    );
    final newer = RecordingEntity(
      id: 'new',
      filePath: '${tempDir.path}/new.m4a',
      timestamp: DateTime(2026, 12, 24, 10, 0),
      durationMs: 20000,
      callerName: 'Newer',
      source: RecordingSource.oemNative,
    );

    await repo.saveRecording(older);
    await repo.saveRecording(newer);

    final allResult = await repo.getAllRecordings();
    final items = (allResult as Success<List<RecordingEntity>>).data;
    expect(items.map((e) => e.id).toList(), ['new', 'old']);
  });
}
