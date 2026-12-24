import '../../domain/entity/call_state.dart';
import '../../domain/entity/device_diagnostics.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';

sealed class CallRecorderState {
  const CallRecorderState();
}

final class CallRecorderInitial extends CallRecorderState {
  const CallRecorderInitial();
}

final class CallRecorderLoading extends CallRecorderState {
  const CallRecorderLoading();
}

final class CallRecorderReady extends CallRecorderState {
  const CallRecorderReady({
    required this.diagnostics,
    required this.settings,
    required this.snapshot,
    this.latestRecording,
    this.bannerMessage,
    this.isSyncingOem = false,
  });

  final DeviceDiagnostics diagnostics;
  final RecorderSettings settings;
  final CallRecorderSnapshot snapshot;
  final RecordingEntity? latestRecording;
  final String? bannerMessage;
  final bool isSyncingOem;

  CallRecorderReady copyWith({
    DeviceDiagnostics? diagnostics,
    RecorderSettings? settings,
    CallRecorderSnapshot? snapshot,
    RecordingEntity? latestRecording,
    bool clearLatestRecording = false,
    String? bannerMessage,
    bool clearBannerMessage = false,
    bool? isSyncingOem,
  }) {
    return CallRecorderReady(
      diagnostics: diagnostics ?? this.diagnostics,
      settings: settings ?? this.settings,
      snapshot: snapshot ?? this.snapshot,
      latestRecording: clearLatestRecording
          ? null
          : (latestRecording ?? this.latestRecording),
      bannerMessage:
          clearBannerMessage ? null : (bannerMessage ?? this.bannerMessage),
      isSyncingOem: isSyncingOem ?? this.isSyncingOem,
    );
  }
}

final class CallRecorderError extends CallRecorderState {
  const CallRecorderError(this.message);
  final String message;
}
