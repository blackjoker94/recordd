import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:recordd/features/call_recorder/data/model/recording_metadata_model.dart';

class _FakeBinaryWriter implements BinaryWriter {
  final List<dynamic> tokens = [];

  @override
  void writeByte(int byte) => tokens.add(byte);

  @override
  void write<T>(T value, {bool writeTypeId = true}) => tokens.add(value);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBinaryReader implements BinaryReader {
  _FakeBinaryReader(this._tokens);
  final List<dynamic> _tokens;
  int _index = 0;

  @override
  int readByte() => _tokens[_index++] as int;

  @override
  dynamic read([int? typeId]) => _tokens[_index++];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('RecordingMetadataModelAdapter', () {
    test('reads legacy 6-field binary payload with safe defaults', () {
      final ts = DateTime(2026, 1, 15, 10, 30);
      final reader = _FakeBinaryReader([
        6,
        0, 'legacy_1',
        1, '/storage/call_1.m4a',
        2, ts,
        3, 12345,
        4, '+15551234567',
        5, 'Alice',
      ]);

      final model = RecordingMetadataModelAdapter().read(reader);

      expect(model.id, 'legacy_1');
      expect(model.filePath, '/storage/call_1.m4a');
      expect(model.timestamp, ts);
      expect(model.durationMs, 12345);
      expect(model.callerNumber, '+15551234567');
      expect(model.callerName, 'Alice');
      expect(model.source, 'on_device');
      expect(model.audioSourceUsed, isNull);
      expect(model.wasSilenced, isFalse);
    });

    test('round-trips full 9-field payload', () {
      final adapter = RecordingMetadataModelAdapter();
      final ts = DateTime(2026, 6, 20, 14, 0);
      final original = RecordingMetadataModel(
        id: 'oem_99',
        filePath: '/storage/oem_99.m4a',
        timestamp: ts,
        durationMs: 65000,
        callerNumber: '+15559876543',
        callerName: 'Bob',
        source: 'oem_native',
        audioSourceUsed: 'OEM_NATIVE',
        wasSilenced: true,
      );

      final writer = _FakeBinaryWriter();
      adapter.write(writer, original);
      final decoded = adapter.read(_FakeBinaryReader(writer.tokens));

      expect(decoded.id, original.id);
      expect(decoded.durationMs, 65000);
      expect(decoded.source, 'oem_native');
      expect(decoded.audioSourceUsed, 'OEM_NATIVE');
      expect(decoded.wasSilenced, isTrue);
    });
  });
}
