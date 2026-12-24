import '../../domain/entity/call_state.dart';
import '../../domain/entity/device_diagnostics.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';

sealed class RecorderBanner {
  const RecorderBanner();

  String get defaultMessage;
}

final class PermissionsRequiredBanner extends RecorderBanner {
  const PermissionsRequiredBanner();

  @override
  String get defaultMessage => 'Phone and microphone permissions are required.';
}

final class PermissionsDeniedBanner extends RecorderBanner {
  const PermissionsDeniedBanner();

  @override
  String get defaultMessage =>
      'Permissions denied. Grant Phone & Mic access in App Info if needed.';
}

final class ShizukuGrantedBanner extends RecorderBanner {
  const ShizukuGrantedBanner();

  @override
  String get defaultMessage =>
      'Shizuku granted — digital 2-way capture enabled.';
}

final class ShizukuDeniedBanner extends RecorderBanner {
  const ShizukuDeniedBanner();

  @override
  String get defaultMessage => 'Shizuku permission was denied.';
}

final class OemFolderLinkedBanner extends RecorderBanner {
  const OemFolderLinkedBanner(this.label);

  final String label;

  @override
  String get defaultMessage => 'Linked OEM folder: $label';
}

final class OemSyncResultBanner extends RecorderBanner {
  const OemSyncResultBanner(this.count);

  final int count;

  @override
  String get defaultMessage => count == 0
      ? 'No new OEM call recordings found.'
      : 'Imported $count OEM native recording${count == 1 ? '' : 's'}.';
}

final class RecordingSavedBanner extends RecorderBanner {
  const RecordingSavedBanner({
    required this.isOem,
    required this.wasSilenced,
    required this.isLive,
  });

  final bool isOem;
  final bool wasSilenced;
  final bool isLive;

  @override
  String get defaultMessage {
    if (isOem) {
      return isLive
          ? 'Auto-imported OEM native recording.'
          : 'Imported OEM native recording.';
    }
    if (wasSilenced) {
      return isLive
          ? 'Recording saved (warning: mic muted by Android).'
          : 'Recording saved (warning: OS muted mic).';
    }
    return isLive ? 'Call recording saved.' : 'Recording saved.';
  }
}

final class UnexpectedErrorBanner extends RecorderBanner {
  const UnexpectedErrorBanner();

  @override
  String get defaultMessage => 'Something went wrong. Please try again.';
}

final class ErrorMessageBanner extends RecorderBanner {
  const ErrorMessageBanner(this.message);

  final String message;

  @override
  String get defaultMessage => message;
}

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
    this.banner,
    this.isSyncingOem = false,
  });

  final DeviceDiagnostics diagnostics;
  final RecorderSettings settings;
  final CallRecorderSnapshot snapshot;
  final RecordingEntity? latestRecording;
  final RecorderBanner? banner;
  final bool isSyncingOem;

  String? get bannerMessage => banner?.defaultMessage;

  CallRecorderReady copyWith({
    DeviceDiagnostics? diagnostics,
    RecorderSettings? settings,
    CallRecorderSnapshot? snapshot,
    RecordingEntity? latestRecording,
    bool clearLatestRecording = false,
    RecorderBanner? banner,
    bool clearBanner = false,
    bool clearBannerMessage = false,
    bool? isSyncingOem,
  }) {
    final shouldClearBanner = clearBanner || clearBannerMessage;
    return CallRecorderReady(
      diagnostics: diagnostics ?? this.diagnostics,
      settings: settings ?? this.settings,
      snapshot: snapshot ?? this.snapshot,
      latestRecording: clearLatestRecording
          ? null
          : (latestRecording ?? this.latestRecording),
      banner: shouldClearBanner ? null : (banner ?? this.banner),
      isSyncingOem: isSyncingOem ?? this.isSyncingOem,
    );
  }
}

final class CallRecorderError extends CallRecorderState {
  const CallRecorderError(this.message);
  final String message;
}
