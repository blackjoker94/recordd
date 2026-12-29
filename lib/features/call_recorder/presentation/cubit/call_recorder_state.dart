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

final class WirelessPairingStartedBanner extends RecorderBanner {
  const WirelessPairingStartedBanner();

  @override
  String get defaultMessage =>
      'Pairing active — tap "Pair device with pairing code" and enter the 6-digit code in the notification.';
}

final class WirelessEngineStartedBanner extends RecorderBanner {
  const WirelessEngineStartedBanner();

  @override
  String get defaultMessage =>
      'Digital 2-Way Engine active — both voices captured digitally.';
}

final class WirelessPairedNotStartedBanner extends RecorderBanner {
  const WirelessPairedNotStartedBanner();

  @override
  String get defaultMessage =>
      'Paired. Turn on Wireless Debugging and tap Start Engine.';
}

final class WirelessEngineStoppedBanner extends RecorderBanner {
  const WirelessEngineStoppedBanner();

  @override
  String get defaultMessage => 'Digital 2-Way Engine stopped.';
}

final class WirelessInvalidInputBanner extends RecorderBanner {
  const WirelessInvalidInputBanner();

  @override
  String get defaultMessage =>
      'Enter a valid pairing port (1–65535) and 6-digit pairing code.';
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
      ? 'No new phone recordings found.'
      : 'Saved $count phone recording${count == 1 ? '' : 's'}.';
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

final class WifiRequiredBanner extends RecorderBanner {
  const WifiRequiredBanner();

  @override
  String get defaultMessage =>
      'Connect to Wi-Fi first (only needed during setup).';
}

final class DeveloperOptionsRequiredBanner extends RecorderBanner {
  const DeveloperOptionsRequiredBanner();

  @override
  String get defaultMessage =>
      'Unlock Developer Options first by following the steps.';
}

final class WirelessDebuggingNeededBanner extends RecorderBanner {
  const WirelessDebuggingNeededBanner();

  @override
  String get defaultMessage =>
      'Turn on Wireless Debugging in Developer Options and come back.';
}

final class NotificationPermissionRequiredBanner extends RecorderBanner {
  const NotificationPermissionRequiredBanner();

  @override
  String get defaultMessage =>
      'Allow notifications so you can type the 6-digit code easily.';
}

final class RebootRestoredBanner extends RecorderBanner {
  const RebootRestoredBanner();

  @override
  String get defaultMessage => 'All set! HD 2-Way recording is back on.';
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
    this.isStartingWirelessEngine = false,
    this.isPairingWireless = false,
    this.showOnboarding = false,
    this.pendingResumeAfterReboot = false,
    this.pendingQuickArm = false,
  });

  final DeviceDiagnostics diagnostics;
  final RecorderSettings settings;
  final CallRecorderSnapshot snapshot;
  final RecordingEntity? latestRecording;
  final RecorderBanner? banner;
  final bool isSyncingOem;
  final bool isStartingWirelessEngine;
  final bool isPairingWireless;
  final bool showOnboarding;
  final bool pendingResumeAfterReboot;
  final bool pendingQuickArm;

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
    bool? isStartingWirelessEngine,
    bool? isPairingWireless,
    bool? showOnboarding,
    bool? pendingResumeAfterReboot,
    bool? pendingQuickArm,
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
      isStartingWirelessEngine:
          isStartingWirelessEngine ?? this.isStartingWirelessEngine,
      isPairingWireless: isPairingWireless ?? this.isPairingWireless,
      showOnboarding: showOnboarding ?? this.showOnboarding,
      pendingResumeAfterReboot:
          pendingResumeAfterReboot ?? this.pendingResumeAfterReboot,
      pendingQuickArm: pendingQuickArm ?? this.pendingQuickArm,
    );
  }
}

final class CallRecorderError extends CallRecorderState {
  const CallRecorderError(this.message);
  final String message;
}
