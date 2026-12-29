import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/error/failure.dart';
import 'package:recordd/core/result/api_result.dart';
import 'package:recordd/features/call_recorder/data/datasource/native_call_recorder_datasource.dart';
import 'package:recordd/features/call_recorder/data/repo/call_recorder_repo_impl.dart';
import 'package:recordd/features/call_recorder/domain/entity/call_state.dart';
import 'package:recordd/features/call_recorder/domain/entity/device_diagnostics.dart';
import 'package:recordd/features/call_recorder/domain/entity/recorder_settings.dart';
import 'package:recordd/features/call_recorder/domain/entity/recording_entity.dart';
import 'package:recordd/features/call_recorder/domain/repo/call_recorder_repo.dart';

class _ThrowingDataSource implements NativeCallRecorderDataSource {
  _ThrowingDataSource(this.errorToThrow);
  final Object errorToThrow;

  @override
  Future<void> armService() async => throw errorToThrow;

  @override
  Future<void> clearOemFolder() async => throw errorToThrow;

  @override
  Future<bool> deleteRecordingFile(String path) async => throw errorToThrow;

  @override
  Future<void> disarmService() async => throw errorToThrow;

  @override
  Future<List<CompletedRecordingEvent>> drainCompletedRecordings() async =>
      throw errorToThrow;

  @override
  Future<DeviceDiagnostics> getDiagnostics() async => throw errorToThrow;

  @override
  Future<RecorderSettings> getSettings() async => throw errorToThrow;

  @override
  Future<void> openAccessibilitySettings() async => throw errorToThrow;

  @override
  Future<void> openAppInfoSettings() async => throw errorToThrow;

  @override
  Future<LinkedOemFolder?> pickOemFolder() async => throw errorToThrow;

  @override
  Future<void> requestCorePermissions() async => throw errorToThrow;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async => throw errorToThrow;

  @override
  Future<void> startWirelessPairing() async => throw errorToThrow;

  @override
  Future<void> stopWirelessPairing() async => throw errorToThrow;

  @override
  Future<bool> pairWirelessManual({
    required int port,
    required String pairingCode,
  }) async =>
      throw errorToThrow;

  @override
  Future<void> startWirelessEngine({int? port}) async => throw errorToThrow;

  @override
  Future<void> stopWirelessEngine() async => throw errorToThrow;

  @override
  Future<void> openDeveloperOptions() async => throw errorToThrow;

  @override
  Future<void> openWifiSettings() async => throw errorToThrow;

  @override
  Future<void> openAboutPhoneSettings() async => throw errorToThrow;

  @override
  Future<void> setAppLanguage(String languageCode) async => throw errorToThrow;

  @override
  Future<String?> consumePendingLaunchAction() async => throw errorToThrow;

  @override
  Future<void> clearRebootReminder() async => throw errorToThrow;

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async => throw errorToThrow;

  @override
  Future<void> startRecordingNow() async => throw errorToThrow;

  @override
  Future<void> stopRecordingNow() async => throw errorToThrow;

  @override
  Future<List<RecordingEntity>> syncOemRecordingsNow() async =>
      throw errorToThrow;

  @override
  Future<RecorderSettings> updateSettings(RecorderSettings settings) async =>
      throw errorToThrow;

  @override
  Stream<RecorderStreamEvent> watchEvents() => const Stream.empty();
}

void main() {
  test('maps PERMISSION_DENIED to PermissionFailure', () async {
    final repo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(code: 'PERMISSION_DENIED', message: 'Missing mic'),
      ),
    );
    final result = await repo.armService();
    expect(result, isA<Error<void>>());
    expect((result as Error<void>).failure, isA<PermissionFailure>());
  });

  test('maps RECORDING_FAILED to RecordingFailure', () async {
    final repo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(code: 'RECORDING_FAILED', message: 'Audio failed'),
      ),
    );
    final result = await repo.startRecordingNow();
    expect(result, isA<Error<void>>());
    expect((result as Error<void>).failure, isA<RecordingFailure>());
  });

  test('maps OEM_IMPORT_FAILED to OemImportFailure', () async {
    final repo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(code: 'OEM_IMPORT_FAILED', message: 'SAF error'),
      ),
    );
    final result = await repo.syncOemRecordingsNow();
    expect(result, isA<Error<List<RecordingEntity>>>());
    expect(
      (result as Error<List<RecordingEntity>>).failure,
      isA<OemImportFailure>(),
    );
  });

  test('maps WIRELESS_PAIRING_REQUIRED and WIRELESS_DEBUGGING_OFF to PermissionFailure',
      () async {
    final pairingRepo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(
          code: 'WIRELESS_PAIRING_REQUIRED',
          message: 'Pair first',
        ),
      ),
    );
    final pairingResult = await pairingRepo.startWirelessEngine();
    expect(pairingResult, isA<Error<void>>());
    expect((pairingResult as Error<void>).failure, isA<PermissionFailure>());

    final offRepo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(
          code: 'WIRELESS_DEBUGGING_OFF',
          message: 'Turn on Wireless Debugging',
        ),
      ),
    );
    final offResult = await offRepo.startWirelessEngine();
    expect(offResult, isA<Error<void>>());
    expect((offResult as Error<void>).failure, isA<PermissionFailure>());
  });

  test('maps WIRELESS_START_FAILED to PlatformFailure', () async {
    final repo = CallRecorderRepoImpl(
      _ThrowingDataSource(
        PlatformException(
          code: 'WIRELESS_START_FAILED',
          message: 'Daemon timeout',
        ),
      ),
    );
    final result = await repo.startWirelessEngine();
    expect(result, isA<Error<void>>());
    expect((result as Error<void>).failure, isA<PlatformFailure>());
  });
}
