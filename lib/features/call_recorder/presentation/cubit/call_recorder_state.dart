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
    this.isStartingWirelessEngine = false,
    this.isPairingWireless = false,
  });

  final DeviceDiagnostics diagnostics;
  final RecorderSettings settings;
  final CallRecorderSnapshot snapshot;
  final RecordingEntity? latestRecording;
  final RecorderBanner? banner;
  final bool isSyncingOem;
  final bool isStartingWirelessEngine;
  final bool isPairingWireless;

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
    );
  }
}

final class CallRecorderError extends CallRecorderState {
  const CallRecorderError(this.message);
  final String message;
}
