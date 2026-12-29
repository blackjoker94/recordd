import 'package:get_it/get_it.dart';

import '../../features/call_recorder/data/datasource/hive_recordings_datasource.dart';
import '../../features/call_recorder/data/datasource/native_call_recorder_datasource.dart';
import '../../features/call_recorder/data/repo/call_recorder_repo_impl.dart';
import '../../features/call_recorder/data/repo/recordings_repo_impl.dart';
import '../../features/call_recorder/domain/repo/call_recorder_repo.dart';
import '../../features/call_recorder/domain/repo/recordings_repo.dart';
import '../../features/call_recorder/presentation/cubit/call_recorder_cubit.dart';
import '../../features/recordings/presentation/cubit/recordings_cubit.dart';
import '../l10n/app_locale_cubit.dart';
import '../preferences/app_preferences_repo.dart';
import '../preferences/hive_app_preferences_repo_impl.dart';

final GetIt getIt = GetIt.instance;

Future<void> initDependencies() async {
  await HiveRecordingsDataSource.init();
  await HiveAppPreferencesRepoImpl.init();

  getIt.registerLazySingleton<AppPreferencesRepo>(
    HiveAppPreferencesRepoImpl.new,
  );
  getIt.registerLazySingleton<HiveRecordingsDataSource>(
    HiveRecordingsDataSource.new,
  );
  getIt.registerLazySingleton<NativeCallRecorderDataSource>(
    MethodChannelCallRecorderDataSource.new,
  );

  getIt.registerLazySingleton<RecordingsRepo>(
    () => RecordingsRepoImpl(getIt<HiveRecordingsDataSource>()),
  );
  getIt.registerLazySingleton<CallRecorderRepo>(
    () => CallRecorderRepoImpl(getIt<NativeCallRecorderDataSource>()),
  );

  getIt.registerFactory<AppLocaleCubit>(
    () => AppLocaleCubit(getIt<AppPreferencesRepo>()),
  );
  getIt.registerFactory<CallRecorderCubit>(
    () => CallRecorderCubit(
      callRecorderRepo: getIt<CallRecorderRepo>(),
      recordingsRepo: getIt<RecordingsRepo>(),
      preferencesRepo: getIt<AppPreferencesRepo>(),
    ),
  );
  getIt.registerFactory<RecordingsCubit>(
    () => RecordingsCubit(
      recordingsRepo: getIt<RecordingsRepo>(),
      callRecorderRepo: getIt<CallRecorderRepo>(),
    ),
  );
}
