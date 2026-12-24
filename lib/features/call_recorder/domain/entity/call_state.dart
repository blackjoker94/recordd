enum CallState { idle, ringing, offhook, unknown }

enum RecorderEngineStatus { idle, armed, recording, error }

class CallRecorderSnapshot {
  const CallRecorderSnapshot({
    required this.callState,
    required this.engineStatus,
    this.callerNumber,
    this.callerName,
    this.activeAudioSource,
    this.isSilenced = false,
    this.isSpeakerphoneOn = false,
    this.recordingStartedAtMs,
    this.warningMessage,
  });

  const CallRecorderSnapshot.initial()
      : callState = CallState.idle,
        engineStatus = RecorderEngineStatus.idle,
        callerNumber = null,
        callerName = null,
        activeAudioSource = null,
        isSilenced = false,
        isSpeakerphoneOn = false,
        recordingStartedAtMs = null,
        warningMessage = null;

  final CallState callState;
  final RecorderEngineStatus engineStatus;
  final String? callerNumber;
  final String? callerName;
  final String? activeAudioSource;
  final bool isSilenced;
  final bool isSpeakerphoneOn;
  final int? recordingStartedAtMs;
  final String? warningMessage;
}

class CompletedRecordingEvent {
  const CompletedRecordingEvent({
    required this.id,
    required this.filePath,
    required this.timestamp,
    required this.durationMs,
    this.callerNumber,
    this.callerName,
    required this.source,
    this.audioSourceUsed,
    this.wasSilenced = false,
    this.replacedOnDeviceId,
  });

  final String id;
  final String filePath;
  final DateTime timestamp;
  final int durationMs;
  final String? callerNumber;
  final String? callerName;
  final String source;
  final String? audioSourceUsed;
  final bool wasSilenced;
  final String? replacedOnDeviceId;
}
