enum AudioSourceMode {
  auto('auto', 'Auto (Recommended)'),
  digitalDual('digital_dual', 'Dual Track (Downlink + Mic/Uplink)'),
  voiceRecognition('voice_recognition', 'Voice Recognition'),
  voiceCommunication('voice_communication', 'Voice Communication'),
  voiceCall('voice_call', 'Voice Call (Legacy/OEM)'),
  camcorder('camcorder', 'Camcorder'),
  mic('mic', 'Microphone');

  const AudioSourceMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static AudioSourceMode fromWire(String? value) {
    if (value == 'shizuku_dual') {
      return AudioSourceMode.digitalDual;
    }
    return AudioSourceMode.values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => AudioSourceMode.auto,
    );
  }
}

enum SpeakerFallbackMode {
  off('off', 'Off'),
  whenSilenced('when_silenced', 'Auto when OS mutes mic'),
  always('always', 'Always enable speaker');

  const SpeakerFallbackMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SpeakerFallbackMode fromWire(String? value) {
    return SpeakerFallbackMode.values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => SpeakerFallbackMode.whenSilenced,
    );
  }
}

enum RecordingStrategy {
  hybrid('hybrid', 'Hybrid (On-Device + OEM Import)'),
  onDeviceOnly('on_device_only', 'On-Device Only'),
  oemOnly('oem_only', 'OEM Native Import Only');

  const RecordingStrategy(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static RecordingStrategy fromWire(String? value) {
    return RecordingStrategy.values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => RecordingStrategy.hybrid,
    );
  }
}

class RecorderSettings {
  const RecorderSettings({
    this.autoRecordOnConnect = true,
    this.audioSourceMode = AudioSourceMode.auto,
    this.autoGainEnabled = true,
    this.gainLevel = 2.5,
    this.speakerFallbackMode = SpeakerFallbackMode.whenSilenced,
    this.recordingStrategy = RecordingStrategy.hybrid,
    this.askConsentBeforeArming = true,
    this.useWirelessEngine = true,
  });

  final bool autoRecordOnConnect;
  final AudioSourceMode audioSourceMode;
  final bool autoGainEnabled;
  final double gainLevel;
  final SpeakerFallbackMode speakerFallbackMode;
  final RecordingStrategy recordingStrategy;
  final bool askConsentBeforeArming;
  final bool useWirelessEngine;

  RecorderSettings copyWith({
    bool? autoRecordOnConnect,
    AudioSourceMode? audioSourceMode,
    bool? autoGainEnabled,
    double? gainLevel,
    SpeakerFallbackMode? speakerFallbackMode,
    RecordingStrategy? recordingStrategy,
    bool? askConsentBeforeArming,
    bool? useWirelessEngine,
  }) {
    return RecorderSettings(
      autoRecordOnConnect: autoRecordOnConnect ?? this.autoRecordOnConnect,
      audioSourceMode: audioSourceMode ?? this.audioSourceMode,
      autoGainEnabled: autoGainEnabled ?? this.autoGainEnabled,
      gainLevel: gainLevel ?? this.gainLevel,
      speakerFallbackMode: speakerFallbackMode ?? this.speakerFallbackMode,
      recordingStrategy: recordingStrategy ?? this.recordingStrategy,
      askConsentBeforeArming:
          askConsentBeforeArming ?? this.askConsentBeforeArming,
      useWirelessEngine: useWirelessEngine ?? this.useWirelessEngine,
    );
  }
}
