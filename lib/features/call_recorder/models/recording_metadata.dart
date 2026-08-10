import 'package:hive/hive.dart';

part 'recording_metadata.g.dart';

@HiveType(typeId: 0)
class RecordingMetadata extends HiveObject {
  RecordingMetadata({
    required this.id,
    required this.filePath,
    required this.timestamp,
    required this.durationMs,
    this.callerNumber,
    this.callerName,
  });

  @HiveField(0)
  final String id;

  @HiveField(1)
  final String filePath;

  @HiveField(2)
  final DateTime timestamp;

  @HiveField(3)
  final int durationMs;

  Duration get duration => Duration(milliseconds: durationMs);

  @HiveField(4)
  final String? callerNumber;

  @HiveField(5)
  final String? callerName;
}
