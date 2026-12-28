import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/result/api_result.dart';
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
  })  : _callRecorderRepo = callRecorderRepo,
        _recordingsRepo = recordingsRepo,
        super(const CallRecorderInitial());

  final CallRecorderRepo _callRecorderRepo;
  final RecordingsRepo _recordingsRepo;

  StreamSubscription<RecorderStreamEvent>? _eventsSub;
  final Set<String> _handledCompletedIds = <String>{};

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

    emit(CallRecorderReady(
      diagnostics: diagnostics,
      settings: settings,
      snapshot: initialSnapshot,
      latestRecording: latest,
    ));

    _subscribeToEvents();
    await drainAndPersistCompleted();
  }

  Future<void> onAppResumed() async {
    if (isClosed || state is! CallRecorderReady) return;
    await refreshDiagnostics();
    await drainAndPersistCompleted();
    await refreshLatestRecording();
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
    final cleanCode = pairingCode.trim();
    final isSixDigits =
        cleanCode.length == 6 && int.tryParse(cleanCode) != null;
    if (port < 1 || port > 65535 || !isSixDigits) {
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

  Future<void> startWirelessEngine({int? port}) async {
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
        _emitReady(
          (latest) => latest.copyWith(
            isStartingWirelessEngine: false,
            banner: _mapFailureBanner(failure),
          ),
        );
      case Success():
        await refreshDiagnostics();
        _emitReady(
          (latest) => latest.copyWith(
            isStartingWirelessEngine: false,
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
            final updatedDiag = DeviceDiagnostics(
              manufacturer: current.diagnostics.manufacturer,
              brand: current.diagnostics.brand,
              model: current.diagnostics.model,
              sdkInt: current.diagnostics.sdkInt,
              androidRelease: current.diagnostics.androidRelease,
              isAccessibilityEnabled:
                  current.diagnostics.isAccessibilityEnabled,
              isBatteryOptimizationIgnored:
                  current.diagnostics.isBatteryOptimizationIgnored,
              isWirelessEngineSupported:
                  current.diagnostics.isWirelessEngineSupported,
              isWirelessPaired: current.diagnostics.isWirelessPaired,
              isWirelessPairingActive:
                  current.diagnostics.isWirelessPairingActive,
              isWirelessEngineRunning:
                  current.diagnostics.isWirelessEngineRunning,
              hasPhonePermission: current.diagnostics.hasPhonePermission,
              hasAudioPermission: current.diagnostics.hasAudioPermission,
              hasNotificationPermission:
                  current.diagnostics.hasNotificationPermission,
              hasCallLogPermission: current.diagnostics.hasCallLogPermission,
              hasContactsPermission: current.diagnostics.hasContactsPermission,
              suggestedOemFolderPath:
                  current.diagnostics.suggestedOemFolderPath,
              suggestedOemBrandLabel:
                  current.diagnostics.suggestedOemBrandLabel,
              oemFolderUri: current.diagnostics.oemFolderUri,
              oemFolderLabel: current.diagnostics.oemFolderLabel,
              isServiceArmed:
                  snapshot.engineStatus == RecorderEngineStatus.armed ||
                      snapshot.engineStatus == RecorderEngineStatus.recording,
              isRecording:
                  snapshot.engineStatus == RecorderEngineStatus.recording,
              activeAudioSource: snapshot.activeAudioSource,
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
            final updatedDiag = DeviceDiagnostics(
              manufacturer: current.diagnostics.manufacturer,
              brand: current.diagnostics.brand,
              model: current.diagnostics.model,
              sdkInt: current.diagnostics.sdkInt,
              androidRelease: current.diagnostics.androidRelease,
              isAccessibilityEnabled:
                  current.diagnostics.isAccessibilityEnabled,
              isBatteryOptimizationIgnored:
                  current.diagnostics.isBatteryOptimizationIgnored,
              isWirelessEngineSupported: isSupported,
              isWirelessPaired: isPaired,
              isWirelessPairingActive: isPairingActive,
              isWirelessEngineRunning: isRunning,
              hasPhonePermission: current.diagnostics.hasPhonePermission,
              hasAudioPermission: current.diagnostics.hasAudioPermission,
              hasNotificationPermission:
                  current.diagnostics.hasNotificationPermission,
              hasCallLogPermission: current.diagnostics.hasCallLogPermission,
              hasContactsPermission: current.diagnostics.hasContactsPermission,
              suggestedOemFolderPath:
                  current.diagnostics.suggestedOemFolderPath,
              suggestedOemBrandLabel:
                  current.diagnostics.suggestedOemBrandLabel,
              oemFolderUri: current.diagnostics.oemFolderUri,
              oemFolderLabel: current.diagnostics.oemFolderLabel,
              isServiceArmed: current.diagnostics.isServiceArmed,
              isRecording: current.diagnostics.isRecording,
              activeAudioSource: current.diagnostics.activeAudioSource,
              isAudioSilenced: current.diagnostics.isAudioSilenced,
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
