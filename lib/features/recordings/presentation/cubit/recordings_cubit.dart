import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/api_result.dart';
import '../../../call_recorder/domain/entity/call_state.dart';
import '../../../call_recorder/domain/entity/recording_entity.dart';
import '../../../call_recorder/domain/repo/call_recorder_repo.dart';
import '../../../call_recorder/domain/repo/recordings_repo.dart';
import 'recordings_state.dart';

class RecordingsCubit extends Cubit<RecordingsState> {
  RecordingsCubit({
    required RecordingsRepo recordingsRepo,
    required CallRecorderRepo callRecorderRepo,
  })  : _recordingsRepo = recordingsRepo,
        _callRecorderRepo = callRecorderRepo,
        super(const RecordingsInitial());

  final RecordingsRepo _recordingsRepo;
  final CallRecorderRepo _callRecorderRepo;

  Future<void> loadRecordings({RecordingsNotice? notice}) async {
    final current = state;
    final prevFilter = current is RecordingsLoaded
        ? current.activeFilter
        : RecordingsFilter.all;
    final prevSearch =
        current is RecordingsLoaded ? current.searchQuery : '';
    var resolvedNotice = notice;
    if (current is! RecordingsLoaded) {
      emit(const RecordingsLoading());
    }

    final drained = await _callRecorderRepo.drainCompletedRecordings();
    if (isClosed) return;
    if (drained is Success<List<CompletedRecordingEvent>>) {
      for (final event in drained.data) {
        if (event.filePath.isEmpty) continue;
        if (event.replacedOnDeviceId != null) {
          await _recordingsRepo.deleteRecording(event.replacedOnDeviceId!);
        }
        final saveResult = await _recordingsRepo.saveRecording(
          RecordingEntity(
            id: event.id,
            filePath: event.filePath,
            timestamp: event.timestamp,
            durationMs: event.durationMs,
            callerNumber: event.callerNumber,
            callerName: event.callerName,
            source: event.source == 'oem_native'
                ? RecordingSource.oemNative
                : RecordingSource.onDevice,
            audioSourceUsed: event.audioSourceUsed,
            wasSilenced: event.wasSilenced,
          ),
        );
        if (saveResult is Error<void>) {
          resolvedNotice ??= RecordingsErrorNotice(saveResult.failure.message);
        }
        if (isClosed) return;
      }
    }

    final result = await _recordingsRepo.getAllRecordings();
    if (isClosed) return;
    result.fold(
      (failure) => emit(RecordingsError(failure.message)),
      (items) => emit(RecordingsLoaded(
        recordings: items,
        activeFilter: prevFilter,
        searchQuery: prevSearch,
        notice: resolvedNotice,
      )),
    );
  }

  void setFilter(RecordingsFilter filter) {
    final current = state;
    if (current is! RecordingsLoaded) return;
    if (current.activeFilter == filter) return;
    emit(current.copyWith(activeFilter: filter));
  }

  void setSearchQuery(String query) {
    final current = state;
    if (current is! RecordingsLoaded) return;
    if (current.searchQuery == query) return;
    emit(current.copyWith(searchQuery: query));
  }

  Future<void> renameRecording(
    RecordingEntity recording,
    String? newCallerName,
  ) async {
    final trimmed = newCallerName?.trim();
    final updated = (trimmed == null || trimmed.isEmpty)
        ? recording.copyWith(clearCallerName: true)
        : recording.copyWith(callerName: trimmed);
    final result = await _recordingsRepo.saveRecording(updated);
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        final latest = state;
        if (latest is RecordingsLoaded) {
          emit(latest.copyWith(notice: RecordingsErrorNotice(failure.message)));
        } else {
          emit(RecordingsError(failure.message));
        }
      case Success():
        await loadRecordings(notice: const RecordingRenamedNotice());
    }
  }

  Future<void> deleteRecording(RecordingEntity recording) async {
    final result = await _recordingsRepo.deleteRecording(
      recording.id,
      filePath: recording.filePath,
    );
    if (isClosed) return;
    switch (result) {
      case Error(:final failure):
        final latest = state;
        if (latest is RecordingsLoaded) {
          emit(latest.copyWith(notice: RecordingsErrorNotice(failure.message)));
        } else {
          emit(RecordingsError(failure.message));
        }
      case Success():
        await loadRecordings(notice: const RecordingDeletedNotice());
    }
  }

  Future<void> syncOemNow() async {
    final current = state;
    final prevFilter = current is RecordingsLoaded
        ? current.activeFilter
        : RecordingsFilter.all;
    final prevSearch =
        current is RecordingsLoaded ? current.searchQuery : '';
    if (current is RecordingsLoaded) {
      emit(current.copyWith(isSyncing: true, clearNotice: true));
    }

    final syncResult = await _callRecorderRepo.syncOemRecordingsNow();
    if (isClosed) return;
    final imported = syncResult.fold(
      (failure) {
        final latest = state;
        if (latest is RecordingsLoaded) {
          emit(latest.copyWith(
            isSyncing: false,
            notice: RecordingsErrorNotice(failure.message),
          ));
        }
        return null;
      },
      (items) => items,
    );
    if (imported == null) return;

    var savedCount = 0;
    String? saveErrorMessage;
    for (final rec in imported) {
      final saveResult = await _recordingsRepo.saveRecording(rec);
      if (saveResult is Error<void>) {
        saveErrorMessage ??= saveResult.failure.message;
      } else {
        savedCount++;
      }
      if (isClosed) return;
    }

    if (savedCount == 0 && saveErrorMessage != null) {
      final latest = state;
      if (latest is RecordingsLoaded) {
        emit(latest.copyWith(
          isSyncing: false,
          notice: RecordingsErrorNotice(saveErrorMessage),
        ));
      } else {
        emit(RecordingsError(saveErrorMessage));
      }
      return;
    }

    final listResult = await _recordingsRepo.getAllRecordings();
    if (isClosed) return;
    listResult.fold(
      (failure) => emit(RecordingsError(failure.message)),
      (items) => emit(RecordingsLoaded(
        recordings: items,
        activeFilter: prevFilter,
        searchQuery: prevSearch,
        isSyncing: false,
        notice: OemSyncNotice(savedCount),
      )),
    );
  }

  void clearStatusMessage() {
    final current = state;
    if (current is RecordingsLoaded && current.notice != null) {
      emit(current.copyWith(clearNotice: true));
    }
  }
}
