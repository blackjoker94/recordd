import 'package:flutter/services.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/result/api_result.dart';
import '../../domain/entity/call_state.dart';
import '../../domain/entity/device_diagnostics.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';
import '../../domain/repo/call_recorder_repo.dart';
import '../datasource/native_call_recorder_datasource.dart';

class CallRecorderRepoImpl implements CallRecorderRepo {
  const CallRecorderRepoImpl(this._dataSource);

  final NativeCallRecorderDataSource _dataSource;

  @override
  Stream<RecorderStreamEvent> watchEvents() => _dataSource.watchEvents();

  @override
  Future<ApiResult<DeviceDiagnostics>> getDiagnostics() =>
      _guard(() => _dataSource.getDiagnostics());

  @override
  Future<ApiResult<RecorderSettings>> getSettings() =>
      _guard(() => _dataSource.getSettings());

  @override
  Future<ApiResult<RecorderSettings>> updateSettings(
    RecorderSettings settings,
  ) =>
      _guard(() => _dataSource.updateSettings(settings));

  @override
  Future<ApiResult<void>> requestCorePermissions() =>
      _guard(() => _dataSource.requestCorePermissions());

  @override
  Future<ApiResult<void>> armService() =>
      _guard(() => _dataSource.armService());

  @override
  Future<ApiResult<void>> disarmService() =>
      _guard(() => _dataSource.disarmService());

  @override
  Future<ApiResult<void>> startRecordingNow() =>
      _guard(() => _dataSource.startRecordingNow());

  @override
  Future<ApiResult<void>> stopRecordingNow() =>
      _guard(() => _dataSource.stopRecordingNow());

  @override
  Future<ApiResult<void>> setSpeakerphoneOn(bool enabled) =>
      _guard(() => _dataSource.setSpeakerphoneOn(enabled));

  @override
  Future<ApiResult<void>> openAppInfoSettings() =>
      _guard(() => _dataSource.openAppInfoSettings());

  @override
  Future<ApiResult<void>> openAccessibilitySettings() =>
      _guard(() => _dataSource.openAccessibilitySettings());

  @override
  Future<ApiResult<void>> requestIgnoreBatteryOptimizations() =>
      _guard(() => _dataSource.requestIgnoreBatteryOptimizations());

  @override
  Future<ApiResult<void>> startWirelessPairing() =>
      _guard(() => _dataSource.startWirelessPairing());

  @override
  Future<ApiResult<void>> stopWirelessPairing() =>
      _guard(() => _dataSource.stopWirelessPairing());

  @override
  Future<ApiResult<bool>> pairWirelessManual({
    required int port,
    required String pairingCode,
  }) =>
      _guard(
        () => _dataSource.pairWirelessManual(
          port: port,
          pairingCode: pairingCode,
        ),
      );

  @override
  Future<ApiResult<void>> startWirelessEngine({int? port}) =>
      _guard(() => _dataSource.startWirelessEngine(port: port));

  @override
  Future<ApiResult<void>> stopWirelessEngine() =>
      _guard(() => _dataSource.stopWirelessEngine());

  @override
  Future<ApiResult<void>> openDeveloperOptions() =>
      _guard(() => _dataSource.openDeveloperOptions());

  @override
  Future<ApiResult<void>> openWifiSettings() =>
      _guard(() => _dataSource.openWifiSettings());

  @override
  Future<ApiResult<void>> openAboutPhoneSettings() =>
      _guard(() => _dataSource.openAboutPhoneSettings());

  @override
  Future<ApiResult<void>> setAppLanguage(String languageCode) =>
      _guard(() => _dataSource.setAppLanguage(languageCode));

  @override
  Future<ApiResult<String?>> consumePendingLaunchAction() =>
      _guard(() => _dataSource.consumePendingLaunchAction());

  @override
  Future<ApiResult<void>> clearRebootReminder() =>
      _guard(() => _dataSource.clearRebootReminder());

  @override
  Future<ApiResult<LinkedOemFolder?>> pickOemFolder() =>
      _guard(() => _dataSource.pickOemFolder());

  @override
  Future<ApiResult<void>> clearOemFolder() =>
      _guard(() => _dataSource.clearOemFolder());

  @override
  Future<ApiResult<List<RecordingEntity>>> syncOemRecordingsNow() =>
      _guard(() => _dataSource.syncOemRecordingsNow());

  @override
  Future<ApiResult<List<CompletedRecordingEvent>>> drainCompletedRecordings() =>
      _guard(() => _dataSource.drainCompletedRecordings());

  @override
  Future<ApiResult<bool>> deleteRecordingFile(String path) =>
      _guard(() => _dataSource.deleteRecordingFile(path));

  Future<ApiResult<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } on PlatformException catch (e) {
      return Error(_mapPlatformException(e));
    } on MissingPluginException {
      return const Error(
        PlatformFailure('Call recording is only supported on Android devices.'),
      );
    } catch (e) {
      return Error(UnexpectedFailure(e.toString()));
    }
  }

  Failure _mapPlatformException(PlatformException e) {
    final msg = e.message ?? 'Unexpected Android platform error.';
    return switch (e.code) {
      'PERMISSION_DENIED' ||
      'WIRELESS_PAIRING_REQUIRED' ||
      'WIRELESS_DEBUGGING_OFF' ||
      'WIRELESS_UNSUPPORTED' ||
      'WIRELESS_WIFI_REQUIRED' =>
        PermissionFailure(msg),
      'RECORDING_FAILED' || 'STOP_FAILED' => RecordingFailure(msg),
      'OEM_IMPORT_FAILED' => OemImportFailure(msg),
      'INVALID_PATH' => StorageFailure(msg),
      _ => PlatformFailure(msg),
    };
  }
}
