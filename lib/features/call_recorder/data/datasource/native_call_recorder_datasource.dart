import 'package:flutter/services.dart';

import '../../domain/entity/call_state.dart';
import '../../domain/entity/device_diagnostics.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';
import '../../domain/repo/call_recorder_repo.dart';

abstract interface class NativeCallRecorderDataSource {
  Stream<RecorderStreamEvent> watchEvents();
  Future<DeviceDiagnostics> getDiagnostics();
  Future<RecorderSettings> getSettings();
  Future<RecorderSettings> updateSettings(RecorderSettings settings);
  Future<void> requestCorePermissions();
  Future<void> armService();
  Future<void> disarmService();
  Future<void> startRecordingNow();
  Future<void> stopRecordingNow();
  Future<void> setSpeakerphoneOn(bool enabled);
  Future<void> openAppInfoSettings();
  Future<void> openAccessibilitySettings();
  Future<void> requestIgnoreBatteryOptimizations();
  Future<void> startWirelessPairing();
  Future<void> stopWirelessPairing();
  Future<bool> pairWirelessManual({
    required int port,
    required String pairingCode,
  });
  Future<void> startWirelessEngine({int? port});
  Future<void> stopWirelessEngine();
  Future<void> openDeveloperOptions();
  Future<void> openWifiSettings();
  Future<void> openAboutPhoneSettings();
  Future<void> setAppLanguage(String languageCode);
  Future<String?> consumePendingLaunchAction();
  Future<void> clearRebootReminder();
  Future<LinkedOemFolder?> pickOemFolder();
  Future<void> clearOemFolder();
  Future<List<RecordingEntity>> syncOemRecordingsNow();
  Future<List<CompletedRecordingEvent>> drainCompletedRecordings();
  Future<bool> deleteRecordingFile(String path);
}

class MethodChannelCallRecorderDataSource
    implements NativeCallRecorderDataSource {
  static const MethodChannel _method =
      MethodChannel('com.example.recordd/call_state');
  static const EventChannel _events =
      EventChannel('com.example.recordd/call_state_events');

  Stream<RecorderStreamEvent>? _eventStream;

  @override
  Stream<RecorderStreamEvent> watchEvents() {
    _eventStream ??= _events.receiveBroadcastStream().map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      final type = map['type'] as String? ?? 'snapshot';
      if (type == 'recording_completed') {
        return CompletedRecordingStreamEvent(_parseCompletedEvent(map));
      }
      if (type == 'wireless_status') {
        return WirelessStatusStreamEvent(
          isSupported: (map['isSupported'] as bool?) ?? false,
          isPaired: (map['isPaired'] as bool?) ?? false,
          isPairingActive: (map['isPairingActive'] as bool?) ?? false,
          isRunning: (map['isRunning'] as bool?) ?? false,
          message: map['message'] as String?,
        );
      }
      if (type == 'launch_action') {
        return LaunchActionStreamEvent((map['action'] as String?) ?? '');
      }
      return SnapshotStreamEvent(_parseSnapshot(map));
    });
    return _eventStream!;
  }

  @override
  Future<DeviceDiagnostics> getDiagnostics() async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>('getDiagnostics');
    final map = raw != null ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return DeviceDiagnostics(
      manufacturer: (map['manufacturer'] as String?) ?? 'Unknown',
      brand: (map['brand'] as String?) ?? 'Unknown',
      model: (map['model'] as String?) ?? 'Unknown',
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      androidRelease: (map['androidRelease'] as String?) ?? 'Unknown',
      isAccessibilityEnabled: (map['isAccessibilityEnabled'] as bool?) ?? false,
      isBatteryOptimizationIgnored:
          (map['isBatteryOptimizationIgnored'] as bool?) ?? false,
      isWirelessEngineSupported:
          (map['isWirelessEngineSupported'] as bool?) ?? false,
      isWirelessPaired: (map['isWirelessPaired'] as bool?) ?? false,
      isWirelessPairingActive:
          (map['isWirelessPairingActive'] as bool?) ?? false,
      isWirelessEngineRunning:
          (map['isWirelessEngineRunning'] as bool?) ?? false,
      isWifiConnected: (map['isWifiConnected'] as bool?) ?? true,
      isDeveloperOptionsEnabled:
          (map['isDeveloperOptionsEnabled'] as bool?) ?? true,
      wasArmedBeforeReboot: (map['wasArmedBeforeReboot'] as bool?) ?? false,
      hasPhonePermission: (map['hasPhonePermission'] as bool?) ?? false,
      hasAudioPermission: (map['hasAudioPermission'] as bool?) ?? false,
      hasNotificationPermission:
          (map['hasNotificationPermission'] as bool?) ?? false,
      hasCallLogPermission: (map['hasCallLogPermission'] as bool?) ?? false,
      hasContactsPermission: (map['hasContactsPermission'] as bool?) ?? false,
      suggestedOemFolderPath:
          (map['suggestedOemFolderPath'] as String?) ?? 'Recordings',
      suggestedOemBrandLabel:
          (map['suggestedOemBrandLabel'] as String?) ?? 'Android',
      oemFolderUri: map['oemFolderUri'] as String?,
      oemFolderLabel: map['oemFolderLabel'] as String?,
      isServiceArmed: (map['isServiceArmed'] as bool?) ?? false,
      isRecording: (map['isRecording'] as bool?) ?? false,
      activeAudioSource: map['activeAudioSource'] as String?,
      isAudioSilenced: (map['isAudioSilenced'] as bool?) ?? false,
    );
  }

  @override
  Future<RecorderSettings> getSettings() async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>('getSettings');
    return _parseSettings(raw);
  }

  @override
  Future<RecorderSettings> updateSettings(RecorderSettings settings) async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'updateSettings',
      <String, dynamic>{
        'autoRecordOnConnect': settings.autoRecordOnConnect,
        'audioSourceMode': settings.audioSourceMode.wireValue,
        'autoGainEnabled': settings.autoGainEnabled,
        'gainLevel': settings.gainLevel,
        'speakerFallbackMode': settings.speakerFallbackMode.wireValue,
        'recordingStrategy': settings.recordingStrategy.wireValue,
        'askConsentBeforeArming': settings.askConsentBeforeArming,
        'useWirelessEngine': settings.useWirelessEngine,
      },
    );
    return _parseSettings(raw);
  }

  @override
  Future<void> requestCorePermissions() async {
    await _method.invokeMethod<Map<dynamic, dynamic>>('requestCorePermissions');
  }

  @override
  Future<void> armService() async {
    await _method.invokeMethod<bool>('armService');
  }

  @override
  Future<void> disarmService() async {
    await _method.invokeMethod<bool>('disarmService');
  }

  @override
  Future<void> startRecordingNow() async {
    await _method.invokeMethod<bool>('startRecordingNow');
  }

  @override
  Future<void> stopRecordingNow() async {
    await _method.invokeMethod<bool>('stopRecordingNow');
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    await _method.invokeMethod<bool>('setSpeakerphoneOn', {'enabled': enabled});
  }

  @override
  Future<void> openAppInfoSettings() async {
    await _method.invokeMethod<bool>('openAppInfoSettings');
  }

  @override
  Future<void> openAccessibilitySettings() async {
    await _method.invokeMethod<bool>('openAccessibilitySettings');
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    await _method.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
  }

  @override
  Future<void> startWirelessPairing() async {
    await _method.invokeMethod<bool>('startWirelessPairing');
  }

  @override
  Future<void> stopWirelessPairing() async {
    await _method.invokeMethod<bool>('stopWirelessPairing');
  }

  @override
  Future<bool> pairWirelessManual({
    required int port,
    required String pairingCode,
  }) async {
    final started = await _method.invokeMethod<bool>(
      'pairWirelessManual',
      <String, dynamic>{
        'port': port,
        'pairingCode': pairingCode,
      },
    );
    return started ?? false;
  }

  @override
  Future<void> startWirelessEngine({int? port}) async {
    await _method.invokeMethod<bool>(
      'startWirelessEngine',
      port == null ? null : <String, dynamic>{'port': port},
    );
  }

  @override
  Future<void> stopWirelessEngine() async {
    await _method.invokeMethod<bool>('stopWirelessEngine');
  }

  @override
  Future<void> openDeveloperOptions() async {
    await _method.invokeMethod<bool>('openDeveloperOptions');
  }

  @override
  Future<void> openWifiSettings() async {
    await _method.invokeMethod<bool>('openWifiSettings');
  }

  @override
  Future<void> openAboutPhoneSettings() async {
    await _method.invokeMethod<bool>('openAboutPhoneSettings');
  }

  @override
  Future<void> setAppLanguage(String languageCode) async {
    await _method.invokeMethod<bool>('setAppLanguage', {
      'language': languageCode,
    });
  }

  @override
  Future<String?> consumePendingLaunchAction() async {
    return _method.invokeMethod<String>('consumePendingLaunchAction');
  }

  @override
  Future<void> clearRebootReminder() async {
    await _method.invokeMethod<bool>('clearRebootReminder');
  }

  @override
  Future<LinkedOemFolder?> pickOemFolder() async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>('pickOemFolder');
    if (raw == null) return null;
    final map = Map<String, dynamic>.from(raw);
    final uri = map['uri'] as String?;
    final label = map['label'] as String?;
    if (uri == null || uri.isEmpty) return null;
    return LinkedOemFolder(uri: uri, label: label ?? uri);
  }

  @override
  Future<void> clearOemFolder() async {
    await _method.invokeMethod<bool>('clearOemFolder');
  }

  @override
  Future<List<RecordingEntity>> syncOemRecordingsNow() async {
    final raw = await _method.invokeMethod<List<dynamic>>('syncOemRecordingsNow');
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => _parseRecordingEntity(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<CompletedRecordingEvent>> drainCompletedRecordings() async {
    final raw =
        await _method.invokeMethod<List<dynamic>>('drainCompletedRecordings');
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => _parseCompletedEvent(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<bool> deleteRecordingFile(String path) async {
    final deleted =
        await _method.invokeMethod<bool>('deleteRecording', {'path': path});
    return deleted ?? false;
  }

  // ── Parsing helpers ──────────────────────────────────────────────────────

  RecorderSettings _parseSettings(Map<dynamic, dynamic>? raw) {
    final map = raw != null ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return RecorderSettings(
      autoRecordOnConnect: (map['autoRecordOnConnect'] as bool?) ?? true,
      audioSourceMode: AudioSourceMode.fromWire(map['audioSourceMode'] as String?),
      autoGainEnabled: (map['autoGainEnabled'] as bool?) ?? true,
      gainLevel: ((map['gainLevel'] as num?)?.toDouble() ?? 2.5).clamp(1.0, 6.0),
      speakerFallbackMode:
          SpeakerFallbackMode.fromWire(map['speakerFallbackMode'] as String?),
      recordingStrategy:
          RecordingStrategy.fromWire(map['recordingStrategy'] as String?),
      askConsentBeforeArming: (map['askConsentBeforeArming'] as bool?) ?? true,
      useWirelessEngine: (map['useWirelessEngine'] as bool?) ??
          (map['useShizukuEngine'] as bool?) ??
          true,
    );
  }

  CallRecorderSnapshot _parseSnapshot(Map<String, dynamic> map) {
    final callState = switch (map['callState'] as String?) {
      'RINGING' => CallState.ringing,
      'OFFHOOK' => CallState.offhook,
      'IDLE' => CallState.idle,
      _ => CallState.unknown,
    };
    final engineStatus = switch (map['engineStatus'] as String?) {
      'armed' => RecorderEngineStatus.armed,
      'recording' => RecorderEngineStatus.recording,
      'error' => RecorderEngineStatus.error,
      _ => RecorderEngineStatus.idle,
    };
    return CallRecorderSnapshot(
      callState: callState,
      engineStatus: engineStatus,
      callerNumber: map['callerNumber'] as String?,
      callerName: map['callerName'] as String?,
      activeAudioSource: map['activeAudioSource'] as String?,
      isSilenced: (map['isSilenced'] as bool?) ?? false,
      isSpeakerphoneOn: (map['isSpeakerphoneOn'] as bool?) ?? false,
      recordingStartedAtMs: (map['recordingStartedAtMs'] as num?)?.toInt(),
      warningMessage: map['warningMessage'] as String?,
    );
  }

  CompletedRecordingEvent _parseCompletedEvent(Map<String, dynamic> map) {
    final tsMs = (map['timestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return CompletedRecordingEvent(
      id: (map['id'] as String?) ?? 'rec_$tsMs',
      filePath: (map['filePath'] as String?) ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      callerNumber: map['callerNumber'] as String?,
      callerName: map['callerName'] as String?,
      source: (map['source'] as String?) ?? 'on_device',
      audioSourceUsed: map['audioSourceUsed'] as String?,
      wasSilenced: (map['wasSilenced'] as bool?) ?? false,
      replacedOnDeviceId: map['replacedOnDeviceId'] as String?,
    );
  }

  RecordingEntity _parseRecordingEntity(Map<String, dynamic> map) {
    final tsMs = (map['timestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return RecordingEntity(
      id: (map['id'] as String?) ?? 'oem_$tsMs',
      filePath: (map['filePath'] as String?) ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      callerNumber: map['callerNumber'] as String?,
      callerName: map['callerName'] as String?,
      source: map['source'] == 'oem_native'
          ? RecordingSource.oemNative
          : RecordingSource.onDevice,
      audioSourceUsed: map['audioSourceUsed'] as String?,
      wasSilenced: (map['wasSilenced'] as bool?) ?? false,
    );
  }
}
