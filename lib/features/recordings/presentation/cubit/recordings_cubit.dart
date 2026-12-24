import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/api_result.dart';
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

  Future<void> loadRecordings() async {
    final prevFilter = state is RecordingsLoaded
        ? (state as RecordingsLoaded).activeFilter
        : RecordingsFilter.all;
    emit(const RecordingsLoading());
    final result = await _recordingsRepo.getAllRecordings();
    if (isClosed) return;
    result.fold(
      (failure) => emit(RecordingsError(failure.message)),
      (items) => emit(RecordingsLoaded(
        recordings: items,
        activeFilter: prevFilter,
      )),
    );
  }

  void setFilter(RecordingsFilter filter) {
    final current = state;
    if (current is! RecordingsLoaded) return;
    if (current.activeFilter == filter) return;
    emit(current.copyWith(activeFilter: filter));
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
          emit(latest.copyWith(statusMessage: failure.message));
        } else {
          emit(RecordingsError(failure.message));
        }
      case Success():
        await loadRecordings();
    }
  }

  Future<void> syncOemNow() async {
    final current = state;
    final prevFilter = current is RecordingsLoaded
        ? current.activeFilter
        : RecordingsFilter.all;
    if (current is RecordingsLoaded) {
      emit(current.copyWith(isSyncing: true, clearStatusMessage: true));
    }

    final syncResult = await _callRecorderRepo.syncOemRecordingsNow();
    if (isClosed) return;
    final imported = syncResult.fold(
      (failure) {
        final latest = state;
        if (latest is RecordingsLoaded) {
          emit(latest.copyWith(
            isSyncing: false,
            statusMessage: failure.message,
          ));
        }
        return null;
      },
      (items) => items,
    );
    if (imported == null) return;

    for (final rec in imported) {
      await _recordingsRepo.saveRecording(rec);
    }

    final listResult = await _recordingsRepo.getAllRecordings();
    if (isClosed) return;
    listResult.fold(
      (failure) => emit(RecordingsError(failure.message)),
      (items) => emit(RecordingsLoaded(
        recordings: items,
        activeFilter: prevFilter,
        isSyncing: false,
        statusMessage: imported.isEmpty
            ? 'No new OEM recordings found.'
            : 'Imported ${imported.length} OEM recording${imported.length == 1 ? '' : 's'}.',
      )),
    );
  }

  void clearStatusMessage() {
    final current = state;
    if (current is RecordingsLoaded && current.statusMessage != null) {
      emit(current.copyWith(clearStatusMessage: true));
    }
  }
}
