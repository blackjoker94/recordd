import '../../../../core/result/api_result.dart';
import '../entity/call_state.dart';
import '../entity/device_diagnostics.dart';
import '../entity/recorder_settings.dart';
import '../entity/recording_entity.dart';

sealed class RecorderStreamEvent {
  const RecorderStreamEvent();
}

final class SnapshotStreamEvent extends RecorderStreamEvent {
  const SnapshotStreamEvent(this.snapshot);
  final CallRecorderSnapshot snapshot;
}

final class CompletedRecordingStreamEvent extends RecorderStreamEvent {
  const CompletedRecordingStreamEvent(this.recording);
  final CompletedRecordingEvent recording;
}

class LinkedOemFolder {
  const LinkedOemFolder({required this.uri, required this.label});
  final String uri;
  final String label;
}

abstract interface class CallRecorderRepo {
  Stream<RecorderStreamEvent> watchEvents();

  Future<ApiResult<DeviceDiagnostics>> getDiagnostics();

  Future<ApiResult<RecorderSettings>> getSettings();

  Future<ApiResult<RecorderSettings>> updateSettings(RecorderSettings settings);

  Future<ApiResult<void>> requestCorePermissions();

  Future<ApiResult<void>> armService();

  Future<ApiResult<void>> disarmService();

  Future<ApiResult<void>> startRecordingNow();

  Future<ApiResult<void>> stopRecordingNow();

  Future<ApiResult<void>> setSpeakerphoneOn(bool enabled);

  Future<ApiResult<void>> openAppInfoSettings();

  Future<ApiResult<void>> openAccessibilitySettings();

  Future<ApiResult<void>> requestIgnoreBatteryOptimizations();

  Future<ApiResult<bool>> requestShizukuPermission();

  Future<ApiResult<void>> openShizukuApp();

  Future<ApiResult<LinkedOemFolder?>> pickOemFolder();

  Future<ApiResult<void>> clearOemFolder();

  Future<ApiResult<List<RecordingEntity>>> syncOemRecordingsNow();

  Future<ApiResult<List<CompletedRecordingEvent>>> drainCompletedRecordings();

  Future<ApiResult<bool>> deleteRecordingFile(String path);
}
