import '../../../call_recorder/domain/entity/recording_entity.dart';

enum RecordingsFilter { all, oemNative, onDevice }

sealed class RecordingsState {
  const RecordingsState();
}

final class RecordingsInitial extends RecordingsState {
  const RecordingsInitial();
}

final class RecordingsLoading extends RecordingsState {
  const RecordingsLoading();
}

final class RecordingsLoaded extends RecordingsState {
  const RecordingsLoaded({
    required this.recordings,
    this.activeFilter = RecordingsFilter.all,
    this.isSyncing = false,
    this.statusMessage,
  });

  final List<RecordingEntity> recordings;
  final RecordingsFilter activeFilter;
  final bool isSyncing;
  final String? statusMessage;

  List<RecordingEntity> get filteredRecordings {
    return switch (activeFilter) {
      RecordingsFilter.all => recordings,
      RecordingsFilter.oemNative =>
        recordings.where((r) => r.source == RecordingSource.oemNative).toList(),
      RecordingsFilter.onDevice =>
        recordings.where((r) => r.source == RecordingSource.onDevice).toList(),
    };
  }

  RecordingsLoaded copyWith({
    List<RecordingEntity>? recordings,
    RecordingsFilter? activeFilter,
    bool? isSyncing,
    String? statusMessage,
    bool clearStatusMessage = false,
  }) {
    return RecordingsLoaded(
      recordings: recordings ?? this.recordings,
      activeFilter: activeFilter ?? this.activeFilter,
      isSyncing: isSyncing ?? this.isSyncing,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

final class RecordingsError extends RecordingsState {
  const RecordingsError(this.message);
  final String message;
}
