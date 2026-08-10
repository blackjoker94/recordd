import 'package:hive_flutter/hive_flutter.dart';
import '../models/recording_metadata.dart';

class RecordingRepository {
  static const String _boxName = 'recordings_box';

  /// Initializes Hive, registers adapters, and opens the box.
  static Future<void> init() async {
    await Hive.initFlutter();
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(RecordingMetadataAdapter());
    }
    await Hive.openBox<RecordingMetadata>(_boxName);
  }

  Box<RecordingMetadata> get _box => Hive.box<RecordingMetadata>(_boxName);

  /// Saves a new recording metadata entry.
  Future<void> saveRecording(RecordingMetadata metadata) async {
    await _box.put(metadata.id, metadata);
  }

  /// Retrieves all saved recordings, sorted newest first.
  List<RecordingMetadata> getAllRecordings() {
    final list = _box.values.toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  /// Deletes a recording entry by its ID.
  Future<void> deleteRecording(String id) async {
    await _box.delete(id);
  }
}
