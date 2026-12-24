import 'dart:io';

import '../../../../core/error/failure.dart';
import '../../../../core/result/api_result.dart';
import '../../domain/entity/recording_entity.dart';
import '../../domain/repo/recordings_repo.dart';
import '../datasource/hive_recordings_datasource.dart';
import '../model/recording_metadata_model.dart';

class RecordingsRepoImpl implements RecordingsRepo {
  const RecordingsRepoImpl(this._dataSource);

  final HiveRecordingsDataSource _dataSource;

  @override
  Future<ApiResult<List<RecordingEntity>>> getAllRecordings() async {
    try {
      final models = _dataSource.getAll();
      return Success(models.map((m) => m.toEntity()).toList());
    } catch (e) {
      return Error(StorageFailure('Failed to load recordings: $e'));
    }
  }

  @override
  Future<ApiResult<void>> saveRecording(RecordingEntity recording) async {
    try {
      await _dataSource.save(RecordingMetadataModel.fromEntity(recording));
      return const Success(null);
    } catch (e) {
      return Error(StorageFailure('Failed to save recording: $e'));
    }
  }

  @override
  Future<ApiResult<void>> deleteRecording(String id, {String? filePath}) async {
    try {
      await _dataSource.delete(id, filePath: filePath);
      return const Success(null);
    } on FileSystemException catch (e) {
      return Error(StorageFailure('Could not delete audio file: ${e.message}'));
    } catch (e) {
      return Error(StorageFailure('Failed to delete recording: $e'));
    }
  }
}
