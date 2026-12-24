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

  Future<void> initialize() async {
    emit(const CallRecorderLoading());
    final diagResult = await _callRecorderRepo.getDiagnostics();
    final settingsResult = await _callRecorderRepo.getSettings();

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
    if (state is! CallRecorderReady) return;
    await refreshDiagnostics();
    await drainAndPersistCompleted();
    await refreshLatestRecording();
  }

  Future<void> refreshLatestRecording() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final latest = await _fetchLatestRecording();
    final updated = state;
    if (updated is! CallRecorderReady) return;
    emit(
      latest == null
          ? updated.copyWith(clearLatestRecording: true)
          : updated.copyWith(latestRecording: latest),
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
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.getDiagnostics();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (diag) => emit(current.copyWith(diagnostics: diag)),
    );
  }

  Future<void> requestPermissions() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.requestCorePermissions();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) {},
    );
    await refreshDiagnostics();
  }

  Future<void> arm() async {
    final current = state;
    if (current is! CallRecorderReady) return;

    if (!current.diagnostics.hasCorePermissions) {
      await requestPermissions();
      final after = state;
      if (after is CallRecorderReady && !after.diagnostics.hasCorePermissions) {
        emit(after.copyWith(
          bannerMessage: 'Phone and microphone permissions are required.',
        ));
        return;
      }
    }

    final result = await _callRecorderRepo.armService();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) => emit(current.copyWith(
        snapshot: CallRecorderSnapshot(
          callState: current.snapshot.callState,
          engineStatus: RecorderEngineStatus.armed,
          callerNumber: current.snapshot.callerNumber,
          callerName: current.snapshot.callerName,
          isSpeakerphoneOn: current.snapshot.isSpeakerphoneOn,
        ),
        clearBannerMessage: true,
      )),
    );
    await refreshDiagnostics();
  }

  Future<void> disarm() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.disarmService();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) => emit(current.copyWith(
        snapshot: const CallRecorderSnapshot.initial(),
        clearBannerMessage: true,
      )),
    );
    await drainAndPersistCompleted();
    await refreshDiagnostics();
  }

  Future<void> startRecordingNow() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.startRecordingNow();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) => emit(current.copyWith(clearBannerMessage: true)),
    );
  }

  Future<void> stopRecordingNow() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.stopRecordingNow();
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) => emit(current.copyWith(clearBannerMessage: true)),
    );
    await drainAndPersistCompleted();
  }

  Future<void> toggleSpeakerphone() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final next = !current.snapshot.isSpeakerphoneOn;
    final result = await _callRecorderRepo.setSpeakerphoneOn(next);
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (_) => emit(current.copyWith(
        snapshot: CallRecorderSnapshot(
          callState: current.snapshot.callState,
          engineStatus: current.snapshot.engineStatus,
          callerNumber: current.snapshot.callerNumber,
          callerName: current.snapshot.callerName,
          activeAudioSource: current.snapshot.activeAudioSource,
          isSilenced: current.snapshot.isSilenced,
          isSpeakerphoneOn: next,
          recordingStartedAtMs: current.snapshot.recordingStartedAtMs,
          warningMessage: current.snapshot.warningMessage,
        ),
      )),
    );
  }

  Future<void> updateSettings(RecorderSettings next) async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final clamped = next.copyWith(gainLevel: next.gainLevel.clamp(1.0, 6.0));
    final result = await _callRecorderRepo.updateSettings(clamped);
    result.fold(
      (failure) => emit(current.copyWith(bannerMessage: _mapFailure(failure))),
      (saved) => emit(current.copyWith(
        settings: saved,
        clearBannerMessage: true,
      )),
    );
  }

  Future<void> openAppInfoSettings() async {
    final current = state;
    final result = await _callRecorderRepo.openAppInfoSettings();
    if (current is CallRecorderReady) {
      result.fold(
        (f) => emit(current.copyWith(bannerMessage: _mapFailure(f))),
        (_) {},
      );
    }
  }

  Future<void> openAccessibilitySettings() async {
    final current = state;
    final result = await _callRecorderRepo.openAccessibilitySettings();
    if (current is CallRecorderReady) {
      result.fold(
        (f) => emit(current.copyWith(bannerMessage: _mapFailure(f))),
        (_) {},
      );
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    final current = state;
    final result = await _callRecorderRepo.requestIgnoreBatteryOptimizations();
    if (current is CallRecorderReady) {
      result.fold(
        (f) => emit(current.copyWith(bannerMessage: _mapFailure(f))),
        (_) {},
      );
    }
  }

  Future<void> pickOemFolder() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.pickOemFolder();
    switch (result) {
      case Error(:final failure):
        emit(current.copyWith(bannerMessage: _mapFailure(failure)));
      case Success(:final data):
        if (data != null) {
          await refreshDiagnostics();
          final updated = state;
          if (updated is CallRecorderReady) {
            emit(updated.copyWith(
              bannerMessage: 'Linked OEM folder: ${data.label}',
            ));
          }
        }
    }
  }

  Future<void> clearOemFolder() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    final result = await _callRecorderRepo.clearOemFolder();
    result.fold(
      (f) => emit(current.copyWith(bannerMessage: _mapFailure(f))),
      (_) {},
    );
    await refreshDiagnostics();
  }

  Future<void> syncOemRecordingsNow() async {
    final current = state;
    if (current is! CallRecorderReady) return;
    emit(current.copyWith(isSyncingOem: true, clearBannerMessage: true));

    final result = await _callRecorderRepo.syncOemRecordingsNow();
    switch (result) {
      case Error(:final failure):
        emit(current.copyWith(
          isSyncingOem: false,
          bannerMessage: _mapFailure(failure),
        ));
      case Success(:final data):
        for (final rec in data) {
          await _recordingsRepo.saveRecording(rec);
        }
        final latest = await _fetchLatestRecording();
        final msg = data.isEmpty
            ? 'No new OEM call recordings found.'
            : 'Imported ${data.length} OEM native recording${data.length == 1 ? '' : 's'}.';
        emit(current.copyWith(
          isSyncingOem: false,
          bannerMessage: msg,
          latestRecording: latest,
          clearLatestRecording: latest == null,
        ));
    }
  }

  Future<void> drainAndPersistCompleted() async {
    final result = await _callRecorderRepo.drainCompletedRecordings();
    if (result is! Success<List<CompletedRecordingEvent>>) return;
    final events = result.data;
    if (events.isEmpty) return;

    for (final event in events) {
      await _persistCompletedEvent(event);
    }

    final latest = await _fetchLatestRecording();
    final current = state;
    if (current is CallRecorderReady) {
      final last = events.last;
      final label = last.source == 'oem_native'
          ? 'Imported OEM native recording.'
          : (last.wasSilenced
              ? 'Recording saved (warning: OS muted mic).'
              : 'Recording saved.');
      emit(current.copyWith(
        bannerMessage: label,
        latestRecording: latest,
        clearLatestRecording: latest == null,
      ));
    }
  }

  void clearBannerMessage() {
    final current = state;
    if (current is CallRecorderReady && current.bannerMessage != null) {
      emit(current.copyWith(clearBannerMessage: true));
    }
  }

  Future<void> _persistCompletedEvent(CompletedRecordingEvent event) async {
    if (event.filePath.isEmpty) return;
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
    await _recordingsRepo.saveRecording(entity);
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
    await _persistCompletedEvent(event);
    // Drain native queue so we don't double-process it on next resume.
    await _callRecorderRepo.drainCompletedRecordings();
    final latest = await _fetchLatestRecording();
    final current = state;
    if (current is CallRecorderReady) {
      final msg = event.source == 'oem_native'
          ? 'Auto-imported OEM native recording.'
          : (event.wasSilenced
              ? 'Recording saved (warning: mic muted by Android).'
              : 'Call recording saved.');
      emit(current.copyWith(
        bannerMessage: msg,
        latestRecording: latest,
        clearLatestRecording: latest == null,
      ));
    }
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
