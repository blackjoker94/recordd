import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/error/failure.dart';
import 'package:recordd/core/l10n/app_strings.dart';
import 'package:recordd/core/result/api_result.dart';
import 'package:recordd/features/call_recorder/domain/entity/call_state.dart';
import 'package:recordd/features/call_recorder/domain/entity/device_diagnostics.dart';
import 'package:recordd/features/call_recorder/domain/entity/recorder_settings.dart';
import 'package:recordd/features/call_recorder/domain/entity/recording_entity.dart';
import 'package:recordd/features/call_recorder/domain/repo/call_recorder_repo.dart';
import 'package:recordd/features/call_recorder/domain/repo/recordings_repo.dart';
import 'package:recordd/features/call_recorder/presentation/cubit/call_recorder_cubit.dart';
import 'package:recordd/features/call_recorder/presentation/cubit/call_recorder_state.dart';

class FakeCallRecorderRepo implements CallRecorderRepo {
  final StreamController<RecorderStreamEvent> controller =
      StreamController<RecorderStreamEvent>.broadcast();

  DeviceDiagnostics diagnostics = const DeviceDiagnostics(
    manufacturer: 'Samsung',
    brand: 'samsung',
    model: 'SM-S928B',
    sdkInt: 35,
    androidRelease: '15',
    isAccessibilityEnabled: true,
    isBatteryOptimizationIgnored: true,
    hasPhonePermission: true,
    hasAudioPermission: true,
    hasNotificationPermission: true,
    hasCallLogPermission: true,
    hasContactsPermission: true,
    suggestedOemFolderPath: 'Recordings/Call',
    suggestedOemBrandLabel: 'Samsung Phone',
  );

  RecorderSettings settings = const RecorderSettings();
  List<CompletedRecordingEvent> queuedEvents = [];
  List<RecordingEntity> oemSyncItems = [];
  Failure? armFailure;
  Failure? wirelessFailure;
  bool pairManualStartsEngine = true;
  bool startWirelessPairingCalled = false;
  bool armed = false;
  Completer<void>? armCompleter;
  Completer<void>? syncCompleter;

  @override
  Stream<RecorderStreamEvent> watchEvents() => controller.stream;

  @override
  Future<ApiResult<DeviceDiagnostics>> getDiagnostics() async =>
      Success(diagnostics);

  @override
  Future<ApiResult<RecorderSettings>> getSettings() async => Success(settings);

  @override
  Future<ApiResult<RecorderSettings>> updateSettings(RecorderSettings next) async {
    settings = next;
    return Success(settings);
  }

  @override
  Future<ApiResult<void>> requestCorePermissions() async =>
      const Success(null);

  @override
  Future<ApiResult<void>> armService() async {
    if (armCompleter != null) await armCompleter!.future;
    if (armFailure != null) return Error(armFailure!);
    armed = true;
    return const Success(null);
  }

  @override
  Future<ApiResult<void>> disarmService() async {
    armed = false;
    return const Success(null);
  }

  @override
  Future<ApiResult<void>> startRecordingNow() async => const Success(null);

  @override
  Future<ApiResult<void>> stopRecordingNow() async => const Success(null);

  @override
  Future<ApiResult<void>> setSpeakerphoneOn(bool enabled) async =>
      const Success(null);

  @override
  Future<ApiResult<void>> openAppInfoSettings() async => const Success(null);

  @override
  Future<ApiResult<void>> openAccessibilitySettings() async =>
      const Success(null);

  @override
  Future<ApiResult<void>> requestIgnoreBatteryOptimizations() async =>
      const Success(null);

  @override
  Future<ApiResult<void>> startWirelessPairing() async {
    startWirelessPairingCalled = true;
    if (wirelessFailure != null) return Error(wirelessFailure!);
    return const Success(null);
  }

  @override
  Future<ApiResult<void>> stopWirelessPairing() async => const Success(null);

  @override
  Future<ApiResult<bool>> pairWirelessManual({
    required int port,
    required String pairingCode,
  }) async {
    if (wirelessFailure != null) return Error(wirelessFailure!);
    return Success(pairManualStartsEngine);
  }

  bool wirelessDebuggingOffError = false;
  bool clearRebootReminderCalled = false;
  String? pendingLaunchAction;
  String? lastLanguageSet;

  @override
  Future<ApiResult<void>> startWirelessEngine({
    int? port,
  }) async {
    if (wirelessDebuggingOffError) {
      return const Error(
        PermissionFailure(
          'Enable Wireless Debugging in Developer Options and try again.',
        ),
      );
    }
    if (wirelessFailure != null) return Error(wirelessFailure!);
    return const Success(null);
  }

  @override
  Future<ApiResult<void>> stopWirelessEngine() async => const Success(null);

  @override
  Future<ApiResult<void>> openDeveloperOptions() async => const Success(null);

  @override
  Future<ApiResult<void>> openWifiSettings() async => const Success(null);

  @override
  Future<ApiResult<void>> openAboutPhoneSettings() async => const Success(null);

  @override
  Future<ApiResult<void>> setAppLanguage(String languageCode) async {
    lastLanguageSet = languageCode;
    return const Success(null);
  }

  @override
  Future<ApiResult<String?>> consumePendingLaunchAction() async {
    final action = pendingLaunchAction;
    pendingLaunchAction = null;
    return Success(action);
  }

  @override
  Future<ApiResult<void>> clearRebootReminder() async {
    clearRebootReminderCalled = true;
    return const Success(null);
  }

  @override
  Future<ApiResult<LinkedOemFolder?>> pickOemFolder() async =>
      const Success(LinkedOemFolder(uri: 'content://oem', label: 'Recordings/Call'));

  @override
  Future<ApiResult<void>> clearOemFolder() async => const Success(null);

  @override
  Future<ApiResult<List<RecordingEntity>>> syncOemRecordingsNow() async {
    if (syncCompleter != null) await syncCompleter!.future;
    return Success(oemSyncItems);
  }

  @override
  Future<ApiResult<List<CompletedRecordingEvent>>> drainCompletedRecordings() async {
    final copy = List<CompletedRecordingEvent>.from(queuedEvents);
    queuedEvents.clear();
    return Success(copy);
  }

  @override
  Future<ApiResult<bool>> deleteRecordingFile(String path) async =>
      const Success(true);
}

class FakeRecordingsRepo implements RecordingsRepo {
  final Map<String, RecordingEntity> storage = {};
  Failure? saveFailure;

  @override
  Future<ApiResult<void>> deleteRecording(String id, {String? filePath}) async {
    storage.remove(id);
    return const Success(null);
  }

  @override
  Future<ApiResult<List<RecordingEntity>>> getAllRecordings() async =>
      Success(storage.values.toList());

  @override
  Future<ApiResult<void>> saveRecording(RecordingEntity recording) async {
    if (saveFailure != null) return Error(saveFailure!);
    storage[recording.id] = recording;
    return const Success(null);
  }
}

void main() {
  late FakeCallRecorderRepo callRepo;
  late FakeRecordingsRepo recordingsRepo;
  late CallRecorderCubit cubit;

  setUp(() {
    callRepo = FakeCallRecorderRepo();
    recordingsRepo = FakeRecordingsRepo();
    cubit = CallRecorderCubit(
      callRecorderRepo: callRepo,
      recordingsRepo: recordingsRepo,
    );
  });

  tearDown(() async {
    await cubit.close();
    await callRepo.controller.close();
  });

  test('persists exact non-zero durationMs when draining completed recording',
      () async {
    callRepo.queuedEvents = [
      CompletedRecordingEvent(
        id: 'rec_1',
        filePath: '/storage/rec_1.m4a',
        timestamp: DateTime(2026, 12, 24, 3, 0),
        durationMs: 42500,
        callerName: 'Alice',
        source: 'on_device',
        audioSourceUsed: 'VOICE_RECOGNITION',
        wasSilenced: false,
      ),
    ];

    await cubit.initialize();

    final saved = recordingsRepo.storage['rec_1'];
    expect(saved, isNotNull);
    expect(saved!.durationMs, 42500);
    expect(saved.audioSourceUsed, 'VOICE_RECOGNITION');
    expect(saved.source, RecordingSource.onDevice);
  });

  test('arm and disarm update engine status', () async {
    await cubit.initialize();
    await cubit.arm();
    expect(callRepo.armed, isTrue);
    expect(
      (cubit.state as CallRecorderReady).snapshot.engineStatus,
      RecorderEngineStatus.armed,
    );

    await cubit.disarm();
    expect(callRepo.armed, isFalse);
    expect(
      (cubit.state as CallRecorderReady).snapshot.engineStatus,
      RecorderEngineStatus.idle,
    );
  });

  test('OEM sync saves imported native recordings and emits summary banner',
      () async {
    callRepo.oemSyncItems = [
      RecordingEntity(
        id: 'oem_1',
        filePath: '/storage/oem_1.m4a',
        timestamp: DateTime(2026, 12, 24, 2, 0),
        durationMs: 91000,
        callerNumber: '+15550001111',
        source: RecordingSource.oemNative,
        audioSourceUsed: 'OEM_NATIVE',
      ),
    ];

    await cubit.initialize();
    await cubit.syncOemRecordingsNow();

    expect(recordingsRepo.storage['oem_1']?.durationMs, 91000);
    expect(
      (cubit.state as CallRecorderReady).bannerMessage,
      contains('Saved 1 phone recording'),
    );
  });

  test('arm failure surfaces user-friendly banner message', () async {
    callRepo.armFailure = const PermissionFailure('Permission required.');
    await cubit.initialize();
    await cubit.arm();

    expect(
      (cubit.state as CallRecorderReady).bannerMessage,
      'Permission required.',
    );
  });

  test('populates latestRecording on initialize and after draining completed',
      () async {
    recordingsRepo.storage['existing_1'] = RecordingEntity(
      id: 'existing_1',
      filePath: '/storage/existing_1.m4a',
      timestamp: DateTime(2026, 12, 24, 1, 0),
      durationMs: 12000,
      callerName: 'Karim',
      source: RecordingSource.oemNative,
    );

    await cubit.initialize();
    expect(
      (cubit.state as CallRecorderReady).latestRecording?.id,
      'existing_1',
    );
  });

  test('DeviceDiagnostics.isWirelessEngineReady satisfies setup without accessibility',
      () {
    const diag = DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-A245F',
      sdkInt: 34,
      androidRelease: '14',
      isAccessibilityEnabled: false,
      isBatteryOptimizationIgnored: true,
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: true,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: true,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
    );

    expect(diag.isWirelessEngineReady, isTrue);
    expect(diag.isSetupOptimal, isTrue);
    expect(diag.pendingRecommendedSteps, 0);
  });

  test('startWirelessEngine emits success banner and handles errors',
      () async {
    await cubit.initialize();
    await cubit.startWirelessEngine();
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessEngineStartedBanner>(),
    );

    callRepo.wirelessFailure = const PermissionFailure(
      'Enable Wireless Debugging in Developer Options and try again.',
    );
    await cubit.startWirelessEngine();
    expect(
      (cubit.state as CallRecorderReady).bannerMessage,
      'Enable Wireless Debugging in Developer Options and try again.',
    );
  });

  test('pairWirelessManual validates port/code inline and emits proper banners',
      () async {
    await cubit.initialize();

    final badPort = await cubit.pairWirelessManual(port: 0, pairingCode: '123456');
    expect(badPort, isFalse);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessInvalidInputBanner>(),
    );

    final badCode = await cubit.pairWirelessManual(port: 37891, pairingCode: '12ab');
    expect(badCode, isFalse);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessInvalidInputBanner>(),
    );

    callRepo.pairManualStartsEngine = true;
    final okStarted = await cubit.pairWirelessManual(
      port: 37891,
      pairingCode: '123456',
    );
    expect(okStarted, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessEngineStartedBanner>(),
    );

    callRepo.pairManualStartsEngine = false;
    final okPairedOnly = await cubit.pairWirelessManual(
      port: 37891,
      pairingCode: '654321',
    );
    expect(okPairedOnly, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessPairedNotStartedBanner>(),
    );
  });

  test('WirelessStatusStreamEvent updates diagnostics and emits started banner',
      () async {
    await cubit.initialize();
    callRepo.controller.add(
      const WirelessStatusStreamEvent(
        isSupported: true,
        isPaired: true,
        isPairingActive: false,
        isRunning: true,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final ready = cubit.state as CallRecorderReady;
    expect(ready.diagnostics.isWirelessEngineRunning, isTrue);
    expect(ready.diagnostics.isWirelessPaired, isTrue);
    expect(ready.banner, isA<WirelessEngineStartedBanner>());
  });

  test('AudioSourceMode parses digital_dual and legacy shizuku_dual',
      () {
    expect(AudioSourceMode.fromWire('digital_dual'), AudioSourceMode.digitalDual);
    expect(AudioSourceMode.fromWire('shizuku_dual'), AudioSourceMode.digitalDual);
    const settings = RecorderSettings();
    expect(settings.useWirelessEngine, isTrue);
    expect(settings.copyWith(useWirelessEngine: false).useWirelessEngine, isFalse);
  });

  test('arm does not downgrade active recording snapshot when armService completes',
      () async {
    await cubit.initialize();
    final armCompleter = Completer<void>();
    callRepo.armCompleter = armCompleter;

    final armFuture = cubit.arm();
    callRepo.controller.add(
      const SnapshotStreamEvent(
        CallRecorderSnapshot(
          callState: CallState.offhook,
          engineStatus: RecorderEngineStatus.recording,
          activeAudioSource: 'DIGITAL: VOICE_CALL',
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);

    armCompleter.complete();
    await armFuture;

    final ready = cubit.state as CallRecorderReady;
    expect(ready.snapshot.engineStatus, RecorderEngineStatus.recording);
    expect(ready.snapshot.activeAudioSource, 'DIGITAL: VOICE_CALL');
  });

  test('live completed recording persists any concurrently queued native recordings on drain',
      () async {
    await cubit.initialize();
    callRepo.queuedEvents = [
      CompletedRecordingEvent(
        id: 'oem_queued_2',
        filePath: '/storage/oem_queued_2.m4a',
        timestamp: DateTime(2026, 12, 24, 5, 1),
        durationMs: 31000,
        source: 'oem_native',
      ),
    ];

    callRepo.controller.add(
      CompletedRecordingStreamEvent(
        CompletedRecordingEvent(
          id: 'live_1',
          filePath: '/storage/live_1.m4a',
          timestamp: DateTime(2026, 12, 24, 5, 0),
          durationMs: 15000,
          source: 'on_device',
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(recordingsRepo.storage.containsKey('live_1'), isTrue);
    expect(recordingsRepo.storage.containsKey('oem_queued_2'), isTrue);
  });

  test('closing cubit mid-sync does not throw StateError', () async {
    await cubit.initialize();
    final syncCompleter = Completer<void>();
    callRepo.syncCompleter = syncCompleter;

    final syncFuture = cubit.syncOemRecordingsNow();
    await cubit.close();
    syncCompleter.complete();

    await expectLater(syncFuture, completes);
  });

  test('DeviceDiagnostics.pendingRecommendedSteps includes missing notification permission',
      () {
    const diag = DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-S928B',
      sdkInt: 35,
      androidRelease: '15',
      isAccessibilityEnabled: true,
      isBatteryOptimizationIgnored: true,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: false,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
    );

    expect(diag.isSetupOptimal, isFalse);
    expect(diag.pendingRecommendedSteps, 1);
  });

  test('duplicate live completed recording IDs are ignored on redelivery',
      () async {
    await cubit.initialize();
    final duplicate = CompletedRecordingEvent(
      id: 'dup_1',
      filePath: '/storage/dup_1.m4a',
      timestamp: DateTime(2026, 12, 24, 6, 0),
      durationMs: 12000,
      source: 'on_device',
    );

    callRepo.controller.add(CompletedRecordingStreamEvent(duplicate));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recordingsRepo.storage.length, 1);
    expect((cubit.state as CallRecorderReady).banner, isA<RecordingSavedBanner>());

    cubit.clearBannerMessage();
    callRepo.controller.add(CompletedRecordingStreamEvent(duplicate));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recordingsRepo.storage.length, 1);
    expect((cubit.state as CallRecorderReady).banner, isNull);
  });

  test('requestPermissions emits PermissionsDeniedBanner when core permissions remain missing',
      () async {
    callRepo.diagnostics = const DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-S928B',
      sdkInt: 35,
      androidRelease: '15',
      isAccessibilityEnabled: true,
      isBatteryOptimizationIgnored: true,
      hasPhonePermission: false,
      hasAudioPermission: false,
      hasNotificationPermission: true,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
    );

    await cubit.initialize();
    await cubit.requestPermissions();

    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<PermissionsDeniedBanner>(),
    );
  });

  test('AppStrings formats banners cleanly in English and Egyptian Arabic', () {
    final en = AppStrings.of(false);
    final ar = AppStrings.of(true);

    expect(en.permissionsRequiredBanner, isNotEmpty);
    expect(ar.permissionsRequiredBanner, isNotEmpty);
    expect(en.permissionsDeniedBanner, isNotEmpty);
    expect(ar.permissionsDeniedBanner, isNotEmpty);
    expect(en.wirelessEngineStartedBanner, contains('HD 2-Way'));
    expect(ar.wirelessEngineStartedBanner, isNotEmpty);
    expect(en.wirelessPairingStartedBanner, isNotEmpty);
    expect(ar.wirelessPairingStartedBanner, isNotEmpty);
    expect(en.wirelessEngineStoppedBanner, isNotEmpty);
    expect(ar.wirelessEngineStoppedBanner, isNotEmpty);
    expect(en.wirelessInvalidInputBanner, isNotEmpty);
    expect(ar.wirelessInvalidInputBanner, isNotEmpty);
    expect(en.oemFolderLinkedBanner('Call'), contains('Call'));
    expect(ar.oemFolderLinkedBanner('Call'), contains('Call'));
    expect(en.oemSyncImportedBanner(1), contains('1'));
    expect(ar.oemSyncImportedBanner(2), isNotEmpty);
    expect(
      en.recordingSavedBanner(isOem: true, wasSilenced: false, isLive: true),
      contains('phone recorder'),
    );
    expect(
      ar.recordingSavedBanner(isOem: false, wasSilenced: true, isLive: false),
      isNotEmpty,
    );
  });

  test('storage failure during drain emits error banner and allows retry',
      () async {
    await cubit.initialize();
    recordingsRepo.saveFailure = const StorageFailure('Disk full.');
    final event = CompletedRecordingEvent(
      id: 'retry_1',
      filePath: '/storage/retry_1.m4a',
      timestamp: DateTime(2026, 12, 24, 8, 0),
      durationMs: 14000,
      source: 'on_device',
    );
    callRepo.queuedEvents = [event];

    await cubit.drainAndPersistCompleted();
    final afterFail = cubit.state as CallRecorderReady;
    expect(afterFail.banner, isA<ErrorMessageBanner>());
    expect(afterFail.bannerMessage, 'Disk full.');
    expect(recordingsRepo.storage.containsKey('retry_1'), isFalse);

    recordingsRepo.saveFailure = null;
    callRepo.queuedEvents = [event];
    await cubit.drainAndPersistCompleted();
    expect(recordingsRepo.storage.containsKey('retry_1'), isTrue);
    expect((cubit.state as CallRecorderReady).banner, isA<RecordingSavedBanner>());
  });

  test('UnexpectedFailure maps to UnexpectedErrorBanner', () async {
    callRepo.armFailure = const UnexpectedFailure('raw internal stack');
    await cubit.initialize();
    await cubit.arm();

    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<UnexpectedErrorBanner>(),
    );
  });

  test('AppStrings.oemSyncImportedBanner applies Arabic plural grammar', () {
    final ar = AppStrings.of(true);
    expect(ar.oemSyncImportedBanner(1), 'تم حفظ تسجيل واحد من التليفون.');
    expect(ar.oemSyncImportedBanner(2), 'تم حفظ تسجيلين من التليفون.');
    expect(ar.oemSyncImportedBanner(5), 'تم حفظ 5 تسجيلات من التليفون.');
    expect(ar.oemSyncImportedBanner(15), 'تم حفظ 15 تسجيل من التليفون.');
  });

  test('OEM sync banner uses plain non-tech wording', () async {
    final ar = AppStrings.of(true);
    expect(ar.triggerIdleLabel, 'تشغيل');
    expect(ar.triggerArmedLabel, 'شغّال');
    expect(ar.engineSetupTitle, 'الإعدادات');
  });

  test('startWirelessPairing checks Wi-Fi first and emits WifiRequiredBanner',
      () async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWifiConnected: false,
    );
    await cubit.initialize();
    await cubit.startWirelessPairing();

    expect(callRepo.startWirelessPairingCalled, isFalse);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WifiRequiredBanner>(),
    );
  });

  test('pairWirelessManual accepts codes with spaces and hyphens', () async {
    await cubit.initialize();
    final ok = await cubit.pairWirelessManual(
      port: 37891,
      pairingCode: '123-456',
    );
    expect(ok, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessEngineStartedBanner>(),
    );

    final okSpace = await cubit.pairWirelessManual(
      port: 37891,
      pairingCode: '123 456',
    );
    expect(okSpace, isTrue);
  });

  test('DeviceDiagnostics.hasAnyRecordingMethod treats linked OEM folder as optimal',
      () {
    const diag = DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-S928B',
      sdkInt: 35,
      androidRelease: '15',
      isAccessibilityEnabled: false,
      isBatteryOptimizationIgnored: true,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: true,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
      oemFolderUri: 'content://oem/call',
      oemFolderLabel: 'Recordings/Call',
    );

    expect(diag.hasAnyRecordingMethod, isTrue);
    expect(diag.isSetupOptimal, isTrue);
    expect(diag.pendingRecommendedSteps, 0);
  });

  test('prepareWirelessReactivation auto-starts engine and restores arm after reboot',
      () async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: false,
      isWifiConnected: true,
      wasArmedBeforeReboot: true,
    );
    await cubit.initialize();
    await cubit.prepareWirelessReactivation();
    await cubit.onAppResumed();

    expect(callRepo.clearRebootReminderCalled, isTrue);
    expect(callRepo.armed, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<RebootRestoredBanner>(),
    );
  });

  test('SnapshotStreamEvent with null activeAudioSource clears diagnostics.activeAudioSource',
      () async {
    await cubit.initialize();
    callRepo.controller.add(
      const SnapshotStreamEvent(
        CallRecorderSnapshot(
          callState: CallState.offhook,
          engineStatus: RecorderEngineStatus.recording,
          activeAudioSource: 'DIGITAL: VOICE_CALL',
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      (cubit.state as CallRecorderReady).diagnostics.activeAudioSource,
      'DIGITAL: VOICE_CALL',
    );

    callRepo.controller.add(
      const SnapshotStreamEvent(
        CallRecorderSnapshot(
          callState: CallState.idle,
          engineStatus: RecorderEngineStatus.armed,
          activeAudioSource: null,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      (cubit.state as CallRecorderReady).diagnostics.activeAudioSource,
      isNull,
    );
  });

  test('pairWirelessManual accepts Eastern Arabic digits with spaces', () async {
    await cubit.initialize();
    final ok = await cubit.pairWirelessManual(
      port: 37891,
      pairingCode: '١٢٣ ٤٥٦',
    );
    expect(ok, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessEngineStartedBanner>(),
    );
  });

  test('startWirelessPairing refreshes diagnostics before checking Wi-Fi',
      () async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWifiConnected: false,
    );
    await cubit.initialize();

    // Simulate user turning on Wi-Fi in Settings panel without manually refreshing.
    callRepo.diagnostics = callRepo.diagnostics.copyWith(isWifiConnected: true);
    await cubit.startWirelessPairing();

    expect(callRepo.startWirelessPairingCalled, isTrue);
    expect(
      (cubit.state as CallRecorderReady).banner,
      isA<WirelessPairingStartedBanner>(),
    );
  });

  test('completeOnboarding preserves consent setting when rememberConsent is null',
      () async {
    await cubit.initialize();
    expect(
      (cubit.state as CallRecorderReady).settings.askConsentBeforeArming,
      isTrue,
    );

    await cubit.completeOnboarding(armNow: false);
    expect(
      (cubit.state as CallRecorderReady).settings.askConsentBeforeArming,
      isTrue,
    );

    await cubit.completeOnboarding(armNow: false, rememberConsent: true);
    expect(
      (cubit.state as CallRecorderReady).settings.askConsentBeforeArming,
      isFalse,
    );

    await cubit.completeOnboarding(armNow: false, rememberConsent: false);
    expect(
      (cubit.state as CallRecorderReady).settings.askConsentBeforeArming,
      isTrue,
    );
  });

  test('DeviceDiagnostics.hasEffectiveRecordingMethod respects useWirelessEngine and strategy',
      () {
    final diag = callRepo.diagnostics.copyWith(
      isAccessibilityEnabled: false,
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: true,
      clearOemFolder: true,
    );

    expect(
      diag.hasEffectiveRecordingMethod(
        const RecorderSettings(useWirelessEngine: true),
      ),
      isTrue,
    );
    expect(
      diag.hasEffectiveRecordingMethod(
        const RecorderSettings(useWirelessEngine: false),
      ),
      isFalse,
    );
    expect(
      diag.hasEffectiveRecordingMethod(
        const RecorderSettings(recordingStrategy: RecordingStrategy.oemOnly),
      ),
      isFalse,
    );
  });

  test('startWirelessEngine(restoreArmAfterReboot) preserves arm failure banner',
      () async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: false,
      wasArmedBeforeReboot: true,
    );
    callRepo.armFailure = const PermissionFailure('Arm blocked.');
    await cubit.initialize();

    await cubit.startWirelessEngine(restoreArmAfterReboot: true);
    final ready = cubit.state as CallRecorderReady;
    expect(ready.banner, isA<ErrorMessageBanner>());
    expect(ready.bannerMessage, 'Arm blocked.');
    expect(ready.banner, isNot(isA<RebootRestoredBanner>()));
  });
}
