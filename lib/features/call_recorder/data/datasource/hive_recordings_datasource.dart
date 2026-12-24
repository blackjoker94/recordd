import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';

import '../model/recording_metadata_model.dart';

class HiveRecordingsDataSource {
  static const String _boxName = 'recordings_box';

  static Future<void> init() async {
    await Hive.initFlutter();
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(RecordingMetadataModelAdapter());
    }
    await Hive.openBox<RecordingMetadataModel>(_boxName);
  }

  Box<RecordingMetadataModel> get _box =>
      Hive.box<RecordingMetadataModel>(_boxName);

  Future<void> save(RecordingMetadataModel model) async {
    await _box.put(model.id, model);
  }

  List<RecordingMetadataModel> getAll() {
    final list = _box.values.toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  Future<void> delete(String id, {String? filePath}) async {
    final resolvedPath = (filePath != null && filePath.isNotEmpty)
        ? filePath
        : _box.get(id)?.filePath;
    if (resolvedPath != null && resolvedPath.isNotEmpty) {
      final file = File(resolvedPath);
      if (await file.exists()) {
        await file.delete();
      }
    }
    await _box.delete(id);
  }
}
