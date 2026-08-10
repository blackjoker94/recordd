// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'recording_metadata.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class RecordingMetadataAdapter extends TypeAdapter<RecordingMetadata> {
  @override
  final int typeId = 0;

  @override
  RecordingMetadata read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RecordingMetadata(
      id: fields[0] as String,
      filePath: fields[1] as String,
      timestamp: fields[2] as DateTime,
      durationMs: fields[3] as int,
      callerNumber: fields[4] as String?,
      callerName: fields[5] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, RecordingMetadata obj) {
    writer
      ..writeByte(6)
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
      ..write(obj.callerName);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecordingMetadataAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
