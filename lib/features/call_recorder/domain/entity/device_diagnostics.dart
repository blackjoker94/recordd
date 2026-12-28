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

  bool get isSetupOptimal =>
      hasCorePermissions &&
      hasNotificationPermission &&
      hasCaptureHelper &&
      isBatteryOptimizationIgnored;

  int get pendingRecommendedSteps {
    var count = 0;
    if (!hasCorePermissions) count++;
    if (!hasNotificationPermission) count++;
    if (!hasCaptureHelper) count++;
    if (!isBatteryOptimizationIgnored) count++;
    return count;
  }
}
