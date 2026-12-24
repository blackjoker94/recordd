enum RecordingSource { onDevice, oemNative }

class RecordingEntity {
  const RecordingEntity({
    required this.id,
    required this.filePath,
    required this.timestamp,
    required this.durationMs,
    this.callerNumber,
    this.callerName,
    this.source = RecordingSource.onDevice,
    this.audioSourceUsed,
    this.wasSilenced = false,
  });

  final String id;
  final String filePath;
  final DateTime timestamp;
  final int durationMs;
  final String? callerNumber;
  final String? callerName;
  final RecordingSource source;
  final String? audioSourceUsed;
  final bool wasSilenced;

  Duration get duration => Duration(milliseconds: durationMs);

  RecordingEntity copyWith({
    String? callerName,
    bool clearCallerName = false,
    String? callerNumber,
    String? filePath,
    int? durationMs,
    RecordingSource? source,
    String? audioSourceUsed,
    bool? wasSilenced,
  }) {
    return RecordingEntity(
      id: id,
      filePath: filePath ?? this.filePath,
      timestamp: timestamp,
      durationMs: durationMs ?? this.durationMs,
      callerNumber: callerNumber ?? this.callerNumber,
      callerName: clearCallerName ? null : (callerName ?? this.callerName),
      source: source ?? this.source,
      audioSourceUsed: audioSourceUsed ?? this.audioSourceUsed,
      wasSilenced: wasSilenced ?? this.wasSilenced,
    );
  }
}
