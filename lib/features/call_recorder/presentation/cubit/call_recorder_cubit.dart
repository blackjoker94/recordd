import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/preferences/app_preferences_repo.dart';
import '../../../../core/result/api_result.dart';
import '../../../../core/utils/digit_normalizer.dart';
import '../../domain/entity/call_state.dart';
import '../../domain/entity/device_diagnostics.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';
import '../../domain/repo/call_recorder_repo.dart';
import '../../domain/repo/recordings_repo.dart';
import 'call_recorder_state.dart';

class CallRecorderCubit extends Cubit<CallRecorderState> {
  CallRecorderCubit({
    required CallRecorderRepo callRecorderRepo,
    required RecordingsRepo recordingsRepo,
    AppPreferencesRepo? preferencesRepo,
  })  : _callRecorderRepo = callRecorderRepo,
        _recordingsRepo = recordingsRepo,
        _preferencesRepo = preferencesRepo,
        super(const CallRecorderInitial());

  final CallRecorderRepo _callRecorderRepo;
  final RecordingsRepo _recordingsRepo;
  final AppPreferencesRepo? _preferencesRepo;

  StreamSubscription<RecorderStreamEvent>? _eventsSub;
  final Set<String> _handledCompletedIds = <String>{};
  bool _pendingWirelessAutoStart = false;

  void _emitReady(
    CallRecorderReady Function(CallRecorderReady current) update,
  ) {
    if (isClosed) return;
    final current = state;
    if (current is! CallRecorderReady) return;
    emit(update(current));
  }

  Future<void> initialize() async {
    emit(const CallRecorderLoading());
    final results = await Future.wait<Object>([
      _callRecorderRepo.getDiagnostics(),
      _callRecorderRepo.getSettings(),
    ]);
    if (isClosed) return;

    final diagResult = results[0] as ApiResult<DeviceDiagnostics>;
    final settingsResult = results[1] as ApiResult<RecorderSettings>;

    final diagnostics = diagResult.fold(
      (_) => null,
      (data) => data,
    );
    if (diagnostics == null) {
      final msg = diagResult.fold(
        (failure) => _mapFailure(failure),
        (_) => 'Unable to read device diagnostics.',
      );
      emit(CallRecorderError(msg));
      return;
    }

    final settings = settingsResult.fold(
      (_) => const RecorderSettings(),
      (data) => data,
    );

    final initialSnapshot = CallRecorderSnapshot(
      callState: CallState.idle,
      engineStatus: diagnostics.isRecording
          ? RecorderEngineStatus.recording
          : (diagnostics.isServiceArmed
              ? RecorderEngineStatus.armed
              : RecorderEngineStatus.idle),
      activeAudioSource: diagnostics.activeAudioSource,
      isSilenced: diagnostics.isAudioSilenced,
    );

    final latest = await _fetchLatestRecording();
    if (isClosed) return;

    var showOnboarding = false;
    final prefsRepo = _preferencesRepo;
    if (prefsRepo != null) {
      final completed = await prefsRepo.isOnboardingCompleted();
      if (!completed) {
        if (diagnostics.isSetupOptimal ||
            diagnostics.hasOemFolderLinked ||
            diagnostics.isServiceArmed ||
            diagnostics.isRecording) {
          await prefsRepo.setOnboardingCompleted(true);
        } else {
          showOnboarding = true;
        }
      }
    }
    if (isClosed) return;

    emit(CallRecorderReady(
      diagnostics: diagnostics,
      settings: settings,
      snapshot: initialSnapshot,
      latestRecording: latest,
      showOnboarding: showOnboarding,
    ));

    _subscribeToEvents();
    await drainAndPersistCompleted();

    final pendingActionResult =
        await _callRecorderRepo.consumePendingLaunchAction();
    if (isClosed) return;
    if (pendingActionResult is Success<String?>) {
      final action = pendingActionResult.data;
      if (action != null && action.isNotEmpty) {
        await _handleLaunchAction(action);
      }
    }
  }

  Future<void> onAppResumed() async {
    if (isClosed || state is! CallRecorderReady) return;
    await refreshDiagnostics();
    await drainAndPersistCompleted();
    await refreshLatestRecording();

    if (_pendingWirelessAutoStart && !isClosed) {
      final current = state;
      if (current is CallRecorderReady) {
        final diag = current.diagnostics;
        _pendingWirelessAutoStart = false;
        if (diag.isWirelessPaired &&
            !diag.isWirelessEngineRunning &&
            !diag.isWifiConnected) {
          _emitReady(
            (latest) => latest.copyWith(banner: const WifiRequiredBanner()),
          );
        } else if (diag.isWirelessPaired &&
            !diag.isWirelessEngineRunning &&
            diag.isWifiConnected) {
          await startWirelessEngine(
            fromAutoResume: true,
            restoreArmAfterReboot: diag.wasArmedBeforeReboot,
          );
        } else if (diag.isWirelessPaired &&
            diag.isWirelessEngineRunning &&
            diag.wasArmedBeforeReboot &&
            diag.hasCorePermissions) {
          await _callRecorderRepo.clearRebootReminder();
          await arm();
          final after = state;
          if (after is CallRecorderReady &&
              (after.snapshot.engineStatus == RecorderEngineStatus.armed ||
                  after.snapshot.engineStatus ==
                      RecorderEngineStatus.recording)) {
            _emitReady(
              (latest) => latest.copyWith(
                diagnostics:
                    latest.diagnostics.copyWith(wasArmedBeforeReboot: false),
                banner: const RebootRestoredBanner(),
              ),
            );
          }
        }
      }
    }
  }

  Future<void> completeOnboarding({
    bool armNow = false,
    bool? rememberConsent,
  }) async {
    final prefsRepo = _preferencesRepo;
    if (prefsRepo != null) {
      await prefsRepo.setOnboardingCompleted(true);
    }
    if (isClosed) return;
    if (rememberConsent != null) {
      final current = state;
      if (current is CallRecorderReady) {
        await updateSettings(
          current.settings.copyWith(askConsentBeforeArming: !rememberConsent),
        );
      }
    }
    _emitReady((current) => current.copyWith(showOnboarding: false));
    if (armNow && !isClosed) {
      final current = state;
      if (current is CallRecorderReady &&
          current.diagnostics.hasCorePermissions) {
        await arm();
      }
    }
  }

  void reopenOnboarding() {
    _emitReady((current) => current.copyWith(showOnboarding: true));
  }

  void clearPendingResumeAfterReboot() {
    _emitReady(
      (current) => current.copyWith(pendingResumeAfterReboot: false),
    );
  }

  void clearPendingQuickArm() {
    _emitReady(
      (current) => current.copyWith(pendingQuickArm: false),
    );
  }

  Future<void> dismissRebootReminder() async {
    await _callRecorderRepo.clearRebootReminder();
    if (isClosed) return;
    _emitReady(
      (current) => current.copyWith(
        diagnostics: current.diagnostics.copyWith(wasArmedBeforeReboot: false),
      ),
    );
  }

  Future<void> setNativeLanguage(String languageCode) async {
    await _callRecorderRepo.setAppLanguage(languageCode);
  }

  Future<void> openWifiSettings() async {
    final result = await _callRecorderRepo.openWifiSettings();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> openAboutPhoneSettings() async {
    final result = await _callRecorderRepo.openAboutPhoneSettings();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> prepareWirelessReactivation() async {
    if (isClosed || state is! CallRecorderReady) return;
    _pendingWirelessAutoStart = true;
    await openDeveloperOptions();
  }

  Future<void> _handleLaunchAction(String action) async {
    if (isClosed || state is! CallRecorderReady) return;
    switch (action) {
      case 'resume_after_reboot':
        _emitReady(
          (current) => current.copyWith(pendingResumeAfterReboot: true),
        );
      case 'quick_arm':
        final current = state;
        if (current is CallRecorderReady &&
            !current.showOnboarding &&
            (current.snapshot.engineStatus == RecorderEngineStatus.idle ||
                current.snapshot.engineStatus == RecorderEngineStatus.error)) {
          _emitReady(
            (latest) => latest.copyWith(pendingQuickArm: true),
          );
        }
    }
  }

  Future<void> refreshLatestRecording() async {
    if (isClosed || state is! CallRecorderReady) return;
    final latest = await _fetchLatestRecording();
    _emitReady(
      (current) => latest == null
          ? current.copyWith(clearLatestRecording: true)
          : current.copyWith(latestRecording: latest),
    );
  }

  Future<RecordingEntity?> _fetchLatestRecording() async {
    final result = await _recordingsRepo.getAllRecordings();
    return result.fold(
      (_) => null,
      (items) => items.isEmpty ? null : items.first,
    );
  }

  Future<void> refreshDiagnostics() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.getDiagnostics();
    _emitReady(
      (current) => result.fold(
        (failure) => current.copyWith(banner: _mapFailureBanner(failure)),
        (diag) => current.copyWith(diagnostics: diag),
      ),
    );
  }

  Future<void> requestPermissions() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.requestCorePermissions();
    final hadError = result is Error<void>;
    _emitReady(
      (current) => result.fold(
        (failure) => current.copyWith(banner: _mapFailureBanner(failure)),
        (_) => current,
      ),
    );
    await refreshDiagnostics();
    if (!hadError && !isClosed) {
      final after = state;
      if (after is CallRecorderReady && !after.diagnostics.hasCorePermissions) {
        _emitReady(
          (latest) => latest.copyWith(
            banner: const PermissionsDeniedBanner(),
          ),
        );
      }
    }
  }

  Future<void> arm() async {
    final initial = state;
    if (isClosed || initial is! CallRecorderReady) return;

    if (!initial.diagnostics.hasCorePermissions) {
      await requestPermissions();
      if (isClosed) return;
      final after = state;
      if (after is CallRecorderReady && !after.diagnostics.hasCorePermissions) {
        _emitReady(
          (latest) => latest.copyWith(
            banner: const PermissionsRequiredBanner(),
          ),
        );
        return;
      }
    }

    final result = await _callRecorderRepo.armService();
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (_) {
          final isAlreadyRecording =
              latest.snapshot.engineStatus == RecorderEngineStatus.recording;
          return latest.copyWith(
            snapshot: CallRecorderSnapshot(
              callState: latest.snapshot.callState,
              engineStatus: isAlreadyRecording
                  ? RecorderEngineStatus.recording
                  : RecorderEngineStatus.armed,
              callerNumber: latest.snapshot.callerNumber,
              callerName: latest.snapshot.callerName,
              activeAudioSource: isAlreadyRecording
                  ? latest.snapshot.activeAudioSource
                  : null,
              isSilenced: isAlreadyRecording && latest.snapshot.isSilenced,
              isSpeakerphoneOn: latest.snapshot.isSpeakerphoneOn,
              recordingStartedAtMs: isAlreadyRecording
                  ? latest.snapshot.recordingStartedAtMs
                  : null,
              warningMessage: isAlreadyRecording
                  ? latest.snapshot.warningMessage
                  : null,
            ),
            clearBanner: true,
          );
        },
      ),
    );
    await refreshDiagnostics();
  }

  Future<void> disarm() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.disarmService();
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (_) => latest.copyWith(
          snapshot: const CallRecorderSnapshot.initial(),
          clearBanner: true,
        ),
      ),
    );
    await drainAndPersistCompleted();
    await refreshDiagnostics();
  }

  Future<void> startRecordingNow() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.startRecordingNow();
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (_) => latest.copyWith(clearBanner: true),
      ),
    );
  }

  Future<void> stopRecordingNow() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.stopRecordingNow();
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (_) => latest.copyWith(clearBanner: true),
      ),
    );
    await drainAndPersistCompleted();
  }

  Future<void> toggleSpeakerphone() async {
    final initial = state;
    if (isClosed || initial is! CallRecorderReady) return;
    final next = !initial.snapshot.isSpeakerphoneOn;
    final result = await _callRecorderRepo.setSpeakerphoneOn(next);
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (_) => latest.copyWith(
          snapshot: CallRecorderSnapshot(
            callState: latest.snapshot.callState,
            engineStatus: latest.snapshot.engineStatus,
            callerNumber: latest.snapshot.callerNumber,
            callerName: latest.snapshot.callerName,
            activeAudioSource: latest.snapshot.activeAudioSource,
            isSilenced: latest.snapshot.isSilenced,
            isSpeakerphoneOn: next,
            recordingStartedAtMs: latest.snapshot.recordingStartedAtMs,
            warningMessage: latest.snapshot.warningMessage,
          ),
        ),
      ),
    );
  }

  Future<void> updateSettings(RecorderSettings next) async {
    if (isClosed || state is! CallRecorderReady) return;
    final clamped = next.copyWith(gainLevel: next.gainLevel.clamp(1.0, 6.0));
    final result = await _callRecorderRepo.updateSettings(clamped);
    _emitReady(
      (latest) => result.fold(
        (failure) => latest.copyWith(banner: _mapFailureBanner(failure)),
        (saved) => latest.copyWith(
          settings: saved,
          clearBanner: true,
        ),
      ),
    );
  }

  Future<void> openAppInfoSettings() async {
    final result = await _callRecorderRepo.openAppInfoSettings();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> openAccessibilitySettings() async {
    final result = await _callRecorderRepo.openAccessibilitySettings();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    final result = await _callRecorderRepo.requestIgnoreBatteryOptimizations();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> startWirelessPairing() async {
    if (isClosed || state is! CallRecorderReady) return;

    // Refresh first so turning on Wi-Fi in Settings is never blocked by stale state.
    await refreshDiagnostics();
    if (isClosed) return;
    final current = state;
    if (current is! CallRecorderReady) return;

    if (!current.diagnostics.isWifiConnected) {
      _emitReady(
        (latest) => latest.copyWith(banner: const WifiRequiredBanner()),
      );
      return;
    }

    if (!current.diagnostics.hasNotificationPermission) {
      await requestPermissions();
      if (isClosed) return;
      final after = state;
      if (after is CallRecorderReady &&
          !after.diagnostics.hasNotificationPermission) {
        _emitReady(
          (latest) => latest.copyWith(
            banner: const NotificationPermissionRequiredBanner(),
          ),
        );
        return;
      }
    }

    _emitReady((latest) => latest.copyWith(clearBanner: true));
    final result = await _callRecorderRepo.startWirelessPairing();
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        _emitReady(
          (latest) => latest.copyWith(banner: _mapFailureBanner(failure)),
        );
      case Success():
        await refreshDiagnostics();
        _emitReady(
          (latest) => latest.copyWith(
            banner: const WirelessPairingStartedBanner(),
          ),
        );
    }
  }

  Future<void> stopWirelessPairing() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.stopWirelessPairing();
    if (isClosed) return;
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
    await refreshDiagnostics();
  }

  Future<bool> pairWirelessManual({
    required int port,
    required String pairingCode,
  }) async {
    if (isClosed || state is! CallRecorderReady) return false;
    final cleanCode = normalizeAsciiDigits(pairingCode)
        .replaceAll(RegExp(r'[\s-]+'), '');
    if (port < 1 || port > 65535 || !isSixAsciiDigits(cleanCode)) {
      _emitReady(
        (latest) => latest.copyWith(
          banner: const WirelessInvalidInputBanner(),
        ),
      );
      return false;
    }

    _emitReady(
      (latest) => latest.copyWith(
        isPairingWireless: true,
        clearBanner: true,
      ),
    );
    final result = await _callRecorderRepo.pairWirelessManual(
      port: port,
      pairingCode: cleanCode,
    );
    if (isClosed) return false;
    switch (result) {
      case Error(:final failure):
        _emitReady(
          (latest) => latest.copyWith(
            isPairingWireless: false,
            banner: _mapFailureBanner(failure),
          ),
        );
        return false;
      case Success(:final data):
        await refreshDiagnostics();
        final after = state;
        final shouldRestoreAfterReboot = data &&
            after is CallRecorderReady &&
            after.diagnostics.wasArmedBeforeReboot &&
            after.diagnostics.hasCorePermissions;
        if (shouldRestoreAfterReboot) {
          await _callRecorderRepo.clearRebootReminder();
          await arm();
          final armedState = state;
          if (armedState is CallRecorderReady &&
              (armedState.snapshot.engineStatus == RecorderEngineStatus.armed ||
                  armedState.snapshot.engineStatus ==
                      RecorderEngineStatus.recording)) {
            _emitReady(
              (latest) => latest.copyWith(
                isPairingWireless: false,
                diagnostics:
                    latest.diagnostics.copyWith(wasArmedBeforeReboot: false),
                banner: const RebootRestoredBanner(),
              ),
            );
            return true;
          }
        }
        _emitReady(
          (latest) => latest.copyWith(
            isPairingWireless: false,
            banner: data
                ? const WirelessEngineStartedBanner()
                : const WirelessPairedNotStartedBanner(),
          ),
        );
        return true;
    }
  }

  Future<void> startWirelessEngine({
    int? port,
    bool fromAutoResume = false,
    bool restoreArmAfterReboot = false,
  }) async {
    if (isClosed || state is! CallRecorderReady) return;
    _emitReady(
      (latest) => latest.copyWith(
        isStartingWirelessEngine: true,
        clearBanner: true,
      ),
    );
    final result = await _callRecorderRepo.startWirelessEngine(port: port);
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        await refreshDiagnostics();
        final banner = fromAutoResume && failure is PermissionFailure
            ? const WirelessDebuggingNeededBanner()
            : _mapFailureBanner(failure);
        _emitReady(
          (latest) => latest.copyWith(
            isStartingWirelessEngine: false,
            banner: banner,
          ),
        );
      case Success():
        await refreshDiagnostics();
        if (restoreArmAfterReboot) {
          await _callRecorderRepo.clearRebootReminder();
          final after = state;
          if (after is CallRecorderReady &&
              after.diagnostics.hasCorePermissions) {
            await arm();
            final armedState = state;
            if (armedState is CallRecorderReady &&
                (armedState.snapshot.engineStatus ==
                        RecorderEngineStatus.armed ||
                    armedState.snapshot.engineStatus ==
                        RecorderEngineStatus.recording)) {
              _emitReady(
                (latest) => latest.copyWith(
                  isStartingWirelessEngine: false,
                  diagnostics:
                      latest.diagnostics.copyWith(wasArmedBeforeReboot: false),
                  banner: const RebootRestoredBanner(),
                ),
              );
              return;
            }
            _emitReady(
              (latest) => latest.copyWith(
                isStartingWirelessEngine: false,
                diagnostics:
                    latest.diagnostics.copyWith(wasArmedBeforeReboot: false),
              ),
            );
            return;
          }
        }
        _emitReady(
          (latest) => latest.copyWith(
            isStartingWirelessEngine: false,
            diagnostics:
                latest.diagnostics.copyWith(wasArmedBeforeReboot: false),
            banner: const WirelessEngineStartedBanner(),
          ),
        );
    }
  }

  Future<void> stopWirelessEngine() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.stopWirelessEngine();
    if (isClosed) return;
    await refreshDiagnostics();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest.copyWith(banner: const WirelessEngineStoppedBanner()),
      ),
    );
  }

  Future<void> openDeveloperOptions() async {
    final result = await _callRecorderRepo.openDeveloperOptions();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
  }

  Future<void> pickOemFolder() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.pickOemFolder();
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        _emitReady(
          (latest) => latest.copyWith(banner: _mapFailureBanner(failure)),
        );
      case Success(:final data):
        if (data != null) {
          await refreshDiagnostics();
          _emitReady(
            (latest) => latest.copyWith(
              banner: OemFolderLinkedBanner(data.label),
            ),
          );
        }
    }
  }

  Future<void> clearOemFolder() async {
    if (isClosed || state is! CallRecorderReady) return;
    final result = await _callRecorderRepo.clearOemFolder();
    _emitReady(
      (latest) => result.fold(
        (f) => latest.copyWith(banner: _mapFailureBanner(f)),
        (_) => latest,
      ),
    );
    await refreshDiagnostics();
  }

  Future<void> syncOemRecordingsNow() async {
    if (isClosed || state is! CallRecorderReady) return;
    _emitReady(
      (latest) => latest.copyWith(
        isSyncingOem: true,
        clearBanner: true,
      ),
    );

    final result = await _callRecorderRepo.syncOemRecordingsNow();
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        _emitReady(
          (latest) => latest.copyWith(
            isSyncingOem: false,
            banner: _mapFailureBanner(failure),
          ),
        );
      case Success(:final data):
        var savedCount = 0;
        Failure? saveFailure;
        for (final rec in data) {
          final saveResult = await _recordingsRepo.saveRecording(rec);
          if (saveResult is Error<void>) {
            saveFailure ??= saveResult.failure;
          } else {
            savedCount++;
          }
          if (isClosed) return;
        }
        if (savedCount == 0 && saveFailure != null) {
          _emitReady(
            (latest) => latest.copyWith(
              isSyncingOem: false,
              banner: _mapFailureBanner(saveFailure!),
            ),
          );
          return;
        }
        final latestRec = await _fetchLatestRecording();
        _emitReady(
          (latest) => latest.copyWith(
            isSyncingOem: false,
            banner: OemSyncResultBanner(savedCount),
            latestRecording: latestRec,
            clearLatestRecording: latestRec == null,
          ),
        );
    }
  }

  Future<void> drainAndPersistCompleted() async {
    final result = await _callRecorderRepo.drainCompletedRecordings();
    if (isClosed || result is! Success<List<CompletedRecordingEvent>>) return;
    final events = result.data;
    if (events.isEmpty) return;

    final persisted = <CompletedRecordingEvent>[];
    for (final event in events) {
      if (await _persistCompletedEvent(event)) {
        persisted.add(event);
      }
    }
    if (persisted.isEmpty) return;

    final latestRec = await _fetchLatestRecording();
    final last = persisted.last;
    _emitReady(
      (latest) => latest.copyWith(
        banner: RecordingSavedBanner(
          isOem: last.source == 'oem_native',
          wasSilenced: last.wasSilenced,
          isLive: false,
        ),
        latestRecording: latestRec,
        clearLatestRecording: latestRec == null,
      ),
    );
  }

  void clearBannerMessage() {
    final current = state;
    if (current is CallRecorderReady && current.banner != null) {
      emit(current.copyWith(clearBanner: true));
    }
  }

  Future<bool> _persistCompletedEvent(CompletedRecordingEvent event) async {
    if (event.filePath.isEmpty) return false;
    if (!_handledCompletedIds.add(event.id)) return false;
    if (_handledCompletedIds.length > 200) {
      _handledCompletedIds.remove(_handledCompletedIds.first);
    }
    if (event.replacedOnDeviceId != null) {
      await _recordingsRepo.deleteRecording(event.replacedOnDeviceId!);
    }
    final entity = RecordingEntity(
      id: event.id,
      filePath: event.filePath,
      timestamp: event.timestamp,
      durationMs: event.durationMs,
      callerNumber: event.callerNumber,
      callerName: event.callerName,
      source: event.source == 'oem_native'
          ? RecordingSource.oemNative
          : RecordingSource.onDevice,
      audioSourceUsed: event.audioSourceUsed,
      wasSilenced: event.wasSilenced,
    );
    final saveResult = await _recordingsRepo.saveRecording(entity);
    if (saveResult is Error<void>) {
      _handledCompletedIds.remove(event.id);
      _emitReady(
        (latest) => latest.copyWith(
          banner: _mapFailureBanner(saveResult.failure),
        ),
      );
      return false;
    }
    return true;
  }

  void _subscribeToEvents() {
    _eventsSub?.cancel();
    _eventsSub = _callRecorderRepo.watchEvents().listen(
      (event) {
        final current = state;
        if (current is! CallRecorderReady) return;
        switch (event) {
          case SnapshotStreamEvent(:final snapshot):
            final updatedDiag = current.diagnostics.copyWith(
              isServiceArmed:
                  snapshot.engineStatus == RecorderEngineStatus.armed ||
                      snapshot.engineStatus == RecorderEngineStatus.recording,
              isRecording:
                  snapshot.engineStatus == RecorderEngineStatus.recording,
              activeAudioSource: snapshot.activeAudioSource,
              clearActiveAudioSource: snapshot.activeAudioSource == null,
              isAudioSilenced: snapshot.isSilenced,
            );
            emit(current.copyWith(
              diagnostics: updatedDiag,
              snapshot: snapshot,
            ));
          case CompletedRecordingStreamEvent(:final recording):
            _handleLiveCompletedRecording(recording);
          case WirelessStatusStreamEvent(
              :final isSupported,
              :final isPaired,
              :final isPairingActive,
              :final isRunning,
              :final message,
            ):
            final wasRunning = current.diagnostics.isWirelessEngineRunning;
            final wasPaired = current.diagnostics.isWirelessPaired;
            final updatedDiag = current.diagnostics.copyWith(
              isWirelessEngineSupported: isSupported,
              isWirelessPaired: isPaired,
              isWirelessPairingActive: isPairingActive,
              isWirelessEngineRunning: isRunning,
              wasArmedBeforeReboot:
                  isRunning ? false : current.diagnostics.wasArmedBeforeReboot,
            );
            RecorderBanner? banner = current.banner;
            if (isRunning && !wasRunning) {
              banner = const WirelessEngineStartedBanner();
            } else if (isPaired && !wasPaired && !isRunning) {
              banner = const WirelessPairedNotStartedBanner();
            } else if (message != null && message.isNotEmpty) {
              banner = ErrorMessageBanner(message);
            }
            emit(current.copyWith(
              diagnostics: updatedDiag,
              banner: banner,
            ));
          case LaunchActionStreamEvent(:final action):
            _handleLaunchAction(action);
        }
      },
      onError: (_) {
        // Non-fatal: UI still works via pull-based refresh / resume.
      },
    );
  }

  Future<void> _handleLiveCompletedRecording(
    CompletedRecordingEvent event,
  ) async {
    final savedPrimary = await _persistCompletedEvent(event);
    // Drain native queue and persist any other queued entries so concurrent
    // recordings (e.g. Hybrid OEM upgrade) are never silently discarded.
    final drained = await _callRecorderRepo.drainCompletedRecordings();
    if (drained is Success<List<CompletedRecordingEvent>>) {
      for (final queued in drained.data) {
        if (queued.id != event.id) {
          await _persistCompletedEvent(queued);
        }
      }
    }
    if (!savedPrimary || isClosed) return;
    final latestRec = await _fetchLatestRecording();
    _emitReady(
      (latest) => latest.copyWith(
        banner: RecordingSavedBanner(
          isOem: event.source == 'oem_native',
          wasSilenced: event.wasSilenced,
          isLive: true,
        ),
        latestRecording: latestRec,
        clearLatestRecording: latestRec == null,
      ),
    );
  }

  RecorderBanner _mapFailureBanner(Failure failure) {
    if (failure is UnexpectedFailure) {
      return const UnexpectedErrorBanner();
    }
    return ErrorMessageBanner(_mapFailure(failure));
  }

  String _mapFailure(Failure failure) {
    return switch (failure) {
      PermissionFailure(:final message) => message,
      RecordingFailure(:final message) => message,
      OemImportFailure(:final message) => message,
      StorageFailure(:final message) => message,
      PlatformFailure(:final message) => message,
      UnexpectedFailure() => 'Something went wrong. Please try again.',
    };
  }

  @override
  Future<void> close() async {
    await _eventsSub?.cancel();
    return super.close();
  }
}
