import 'package:hive/hive.dart';

import '../../domain/entity/recording_entity.dart';

class RecordingMetadataModel extends HiveObject {
  RecordingMetadataModel({
    required this.id,
    required this.filePath,
    required this.timestamp,
    required this.durationMs,
    this.callerNumber,
    this.callerName,
    this.source = 'on_device',
    this.audioSourceUsed,
    this.wasSilenced = false,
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

  factory RecordingMetadataModel.fromEntity(RecordingEntity entity) {
    return RecordingMetadataModel(
      id: entity.id,
      filePath: entity.filePath,
      timestamp: entity.timestamp,
      durationMs: entity.durationMs,
      callerNumber: entity.callerNumber,
      callerName: entity.callerName,
      source: entity.source == RecordingSource.oemNative
          ? 'oem_native'
          : 'on_device',
      audioSourceUsed: entity.audioSourceUsed,
      wasSilenced: entity.wasSilenced,
    );
  }

  RecordingEntity toEntity() {
    return RecordingEntity(
      id: id,
      filePath: filePath,
      timestamp: timestamp,
      durationMs: durationMs,
      callerNumber: callerNumber,
      callerName: callerName,
      source: source == 'oem_native'
          ? RecordingSource.oemNative
          : RecordingSource.onDevice,
      audioSourceUsed: audioSourceUsed,
      wasSilenced: wasSilenced,
    );
  }
}

/// Hand-written Hive [TypeAdapter] (no build_runner / code generation).
/// Keeps `typeId = 0` and field indices `0..5` strictly compatible with
/// the original generated adapter while adding optional fields `6..8`.
class RecordingMetadataModelAdapter
    extends TypeAdapter<RecordingMetadataModel> {
  @override
  final int typeId = 0;

  @override
  RecordingMetadataModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RecordingMetadataModel(
      id: fields[0] as String,
      filePath: fields[1] as String,
      timestamp: fields[2] as DateTime,
      durationMs: fields[3] as int,
      callerNumber: fields[4] as String?,
      callerName: fields[5] as String?,
      source: (fields[6] as String?) ?? 'on_device',
      audioSourceUsed: fields[7] as String?,
      wasSilenced: (fields[8] as bool?) ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, RecordingMetadataModel obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.filePath)
      ..writeByte(2)
      ..write(obj.timestamp)
      ..writeByte(3)
      ..write(obj.durationMs)
      ..writeByte(4)
      ..write(obj.callerNumber)
      ..writeByte(5)
      ..write(obj.callerName)
      ..writeByte(6)
      ..write(obj.source)
      ..writeByte(7)
      ..write(obj.audioSourceUsed)
      ..writeByte(8)
      ..write(obj.wasSilenced);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecordingMetadataModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
