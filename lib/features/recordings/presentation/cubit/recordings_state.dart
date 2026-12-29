import '../../../../core/utils/digit_normalizer.dart';
import '../../../call_recorder/domain/entity/recording_entity.dart';

enum RecordingsFilter { all, oemNative, onDevice }

sealed class RecordingsNotice {
  const RecordingsNotice();

  String get defaultMessage;
}

final class OemSyncNotice extends RecordingsNotice {
  const OemSyncNotice(this.count);

  final int count;

  @override
  String get defaultMessage => count == 0
      ? 'No new OEM recordings found.'
      : 'Imported $count OEM recording${count == 1 ? '' : 's'}.';
}

final class RecordingRenamedNotice extends RecordingsNotice {
  const RecordingRenamedNotice();

  @override
  String get defaultMessage => 'Caller label updated.';
}

final class RecordingDeletedNotice extends RecordingsNotice {
  const RecordingDeletedNotice();

  @override
  String get defaultMessage => 'Recording deleted.';
}

final class RecordingsErrorNotice extends RecordingsNotice {
  const RecordingsErrorNotice(this.message);

  final String message;

  @override
  String get defaultMessage => message;
}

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
    this.searchQuery = '',
    this.isSyncing = false,
    this.notice,
  });

  final List<RecordingEntity> recordings;
  final RecordingsFilter activeFilter;
  final String searchQuery;
  final bool isSyncing;
  final RecordingsNotice? notice;

  String? get statusMessage => notice?.defaultMessage;

  List<RecordingEntity> get filteredRecordings {
    final bySource = switch (activeFilter) {
      RecordingsFilter.all => recordings,
      RecordingsFilter.oemNative =>
        recordings.where((r) => r.source == RecordingSource.oemNative).toList(),
      RecordingsFilter.onDevice =>
        recordings.where((r) => r.source == RecordingSource.onDevice).toList(),
    };
    final query = normalizeAsciiDigits(searchQuery).trim().toLowerCase();
    if (query.isEmpty) return bySource;
    final normalizedQuery = query.replaceAll(RegExp(r'[\s()-]'), '');
    return bySource.where((r) {
      final name = (r.callerName ?? '').toLowerCase();
      final number = normalizeAsciiDigits(r.callerNumber ?? '').toLowerCase();
      final normalizedNumber = number.replaceAll(RegExp(r'[\s()-]'), '');
      final matchesNormalizedNumber = normalizedQuery.isNotEmpty &&
          normalizedNumber.contains(normalizedQuery);
      final source = (r.audioSourceUsed ?? '').toLowerCase();
      final isDigital = source.startsWith('digital');
      final matchesPlainLabel = (isDigital &&
              (query.contains('hd') ||
                  query.contains('صوتين') ||
                  query.contains('الطرفين'))) ||
          (r.source == RecordingSource.oemNative &&
              (query.contains('phone') ||
                  query.contains('oem') ||
                  query.contains('تليفون'))) ||
          (r.source == RecordingSource.onDevice &&
              (query.contains('app') || query.contains('تطبيق')));
      return name.contains(query) ||
          number.contains(query) ||
          matchesNormalizedNumber ||
          source.contains(query) ||
          matchesPlainLabel;
    }).toList();
  }

  RecordingsLoaded copyWith({
    List<RecordingEntity>? recordings,
    RecordingsFilter? activeFilter,
    String? searchQuery,
    bool? isSyncing,
    RecordingsNotice? notice,
    bool clearNotice = false,
    bool clearStatusMessage = false,
  }) {
    final shouldClear = clearNotice || clearStatusMessage;
    return RecordingsLoaded(
      recordings: recordings ?? this.recordings,
      activeFilter: activeFilter ?? this.activeFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      isSyncing: isSyncing ?? this.isSyncing,
      notice: shouldClear ? null : (notice ?? this.notice),
    );
  }
}

final class RecordingsError extends RecordingsState {
  const RecordingsError(this.message);
  final String message;
}
