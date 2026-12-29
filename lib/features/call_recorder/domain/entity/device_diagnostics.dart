import 'recorder_settings.dart';

class DeviceDiagnostics {
  const DeviceDiagnostics({
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.sdkInt,
    required this.androidRelease,
    required this.isAccessibilityEnabled,
    required this.isBatteryOptimizationIgnored,
    this.isWirelessEngineSupported = false,
    this.isWirelessPaired = false,
    this.isWirelessPairingActive = false,
    this.isWirelessEngineRunning = false,
    this.isWifiConnected = true,
    this.isDeveloperOptionsEnabled = true,
    this.wasArmedBeforeReboot = false,
    required this.hasPhonePermission,
    required this.hasAudioPermission,
    required this.hasNotificationPermission,
    required this.hasCallLogPermission,
    required this.hasContactsPermission,
    required this.suggestedOemFolderPath,
    required this.suggestedOemBrandLabel,
    this.oemFolderUri,
    this.oemFolderLabel,
    this.isServiceArmed = false,
    this.isRecording = false,
    this.activeAudioSource,
    this.isAudioSilenced = false,
  });

  final String manufacturer;
  final String brand;
  final String model;
  final int sdkInt;
  final String androidRelease;
  final bool isAccessibilityEnabled;
  final bool isBatteryOptimizationIgnored;
  final bool isWirelessEngineSupported;
  final bool isWirelessPaired;
  final bool isWirelessPairingActive;
  final bool isWirelessEngineRunning;
  final bool isWifiConnected;
  final bool isDeveloperOptionsEnabled;
  final bool wasArmedBeforeReboot;
  final bool hasPhonePermission;
  final bool hasAudioPermission;
  final bool hasNotificationPermission;
  final bool hasCallLogPermission;
  final bool hasContactsPermission;
  final String suggestedOemFolderPath;
  final String suggestedOemBrandLabel;
  final String? oemFolderUri;
  final String? oemFolderLabel;
  final bool isServiceArmed;
  final bool isRecording;
  final String? activeAudioSource;
  final bool isAudioSilenced;

  bool get hasCorePermissions => hasPhonePermission && hasAudioPermission;

  bool get hasOemFolderLinked =>
      oemFolderUri != null && oemFolderUri!.isNotEmpty;

  bool get needsRestrictedSettingsGuide => sdkInt >= 33;

  bool get isWirelessEngineReady => isWirelessEngineRunning;

  bool get hasCaptureHelper => isWirelessEngineReady || isAccessibilityEnabled;

  bool get hasAnyRecordingMethod => hasCaptureHelper || hasOemFolderLinked;

  bool get needsWirelessReactivation =>
      isWirelessEngineSupported && isWirelessPaired && !isWirelessEngineRunning;

  bool isWirelessEffectivelyActive(RecorderSettings settings) =>
      isWirelessEngineReady &&
      settings.useWirelessEngine &&
      settings.recordingStrategy != RecordingStrategy.oemOnly;

  bool hasEffectiveRecordingMethod(RecorderSettings settings) {
    return switch (settings.recordingStrategy) {
      RecordingStrategy.oemOnly => hasOemFolderLinked,
      RecordingStrategy.onDeviceOnly =>
        isWirelessEffectivelyActive(settings) || isAccessibilityEnabled,
      RecordingStrategy.hybrid =>
        isWirelessEffectivelyActive(settings) ||
            isAccessibilityEnabled ||
            hasOemFolderLinked,
    };
  }

  int pendingEffectiveSteps(RecorderSettings settings) {
    var count = 0;
    if (!hasCorePermissions) count++;
    if (!hasNotificationPermission) count++;
    if (!hasEffectiveRecordingMethod(settings)) count++;
    if (!isBatteryOptimizationIgnored) count++;
    return count;
  }

  bool get isSetupOptimal =>
      hasCorePermissions &&
      hasNotificationPermission &&
      hasAnyRecordingMethod &&
      isBatteryOptimizationIgnored;

  int get pendingRecommendedSteps {
    var count = 0;
    if (!hasCorePermissions) count++;
    if (!hasNotificationPermission) count++;
    if (!hasAnyRecordingMethod) count++;
    if (!isBatteryOptimizationIgnored) count++;
    return count;
  }

  DeviceDiagnostics copyWith({
    String? manufacturer,
    String? brand,
    String? model,
    int? sdkInt,
    String? androidRelease,
    bool? isAccessibilityEnabled,
    bool? isBatteryOptimizationIgnored,
    bool? isWirelessEngineSupported,
    bool? isWirelessPaired,
    bool? isWirelessPairingActive,
    bool? isWirelessEngineRunning,
    bool? isWifiConnected,
    bool? isDeveloperOptionsEnabled,
    bool? wasArmedBeforeReboot,
    bool? hasPhonePermission,
    bool? hasAudioPermission,
    bool? hasNotificationPermission,
    bool? hasCallLogPermission,
    bool? hasContactsPermission,
    String? suggestedOemFolderPath,
    String? suggestedOemBrandLabel,
    String? oemFolderUri,
    String? oemFolderLabel,
    bool clearOemFolder = false,
    bool? isServiceArmed,
    bool? isRecording,
    String? activeAudioSource,
    bool clearActiveAudioSource = false,
    bool? isAudioSilenced,
  }) {
    return DeviceDiagnostics(
      manufacturer: manufacturer ?? this.manufacturer,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      sdkInt: sdkInt ?? this.sdkInt,
      androidRelease: androidRelease ?? this.androidRelease,
      isAccessibilityEnabled:
          isAccessibilityEnabled ?? this.isAccessibilityEnabled,
      isBatteryOptimizationIgnored:
          isBatteryOptimizationIgnored ?? this.isBatteryOptimizationIgnored,
      isWirelessEngineSupported:
          isWirelessEngineSupported ?? this.isWirelessEngineSupported,
      isWirelessPaired: isWirelessPaired ?? this.isWirelessPaired,
      isWirelessPairingActive:
          isWirelessPairingActive ?? this.isWirelessPairingActive,
      isWirelessEngineRunning:
          isWirelessEngineRunning ?? this.isWirelessEngineRunning,
      isWifiConnected: isWifiConnected ?? this.isWifiConnected,
      isDeveloperOptionsEnabled:
          isDeveloperOptionsEnabled ?? this.isDeveloperOptionsEnabled,
      wasArmedBeforeReboot: wasArmedBeforeReboot ?? this.wasArmedBeforeReboot,
      hasPhonePermission: hasPhonePermission ?? this.hasPhonePermission,
      hasAudioPermission: hasAudioPermission ?? this.hasAudioPermission,
      hasNotificationPermission:
          hasNotificationPermission ?? this.hasNotificationPermission,
      hasCallLogPermission: hasCallLogPermission ?? this.hasCallLogPermission,
      hasContactsPermission:
          hasContactsPermission ?? this.hasContactsPermission,
      suggestedOemFolderPath:
          suggestedOemFolderPath ?? this.suggestedOemFolderPath,
      suggestedOemBrandLabel:
          suggestedOemBrandLabel ?? this.suggestedOemBrandLabel,
      oemFolderUri: clearOemFolder ? null : (oemFolderUri ?? this.oemFolderUri),
      oemFolderLabel:
          clearOemFolder ? null : (oemFolderLabel ?? this.oemFolderLabel),
      isServiceArmed: isServiceArmed ?? this.isServiceArmed,
      isRecording: isRecording ?? this.isRecording,
      activeAudioSource: clearActiveAudioSource
          ? null
          : (activeAudioSource ?? this.activeAudioSource),
      isAudioSilenced: isAudioSilenced ?? this.isAudioSilenced,
    );
  }
}
