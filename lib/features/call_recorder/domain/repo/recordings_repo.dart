import '../../../../core/result/api_result.dart';
import '../entity/recording_entity.dart';

abstract interface class RecordingsRepo {
  Future<ApiResult<List<RecordingEntity>>> getAllRecordings();

  Future<ApiResult<void>> saveRecording(RecordingEntity recording);

  Future<ApiResult<void>> deleteRecording(String id, {String? filePath});
}
