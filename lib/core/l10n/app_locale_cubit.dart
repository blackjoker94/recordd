import 'package:flutter_bloc/flutter_bloc.dart';

import '../preferences/app_preferences_repo.dart';
import 'app_locale_state.dart';

class AppLocaleCubit extends Cubit<AppLocaleState> {
  AppLocaleCubit(this._repo) : super(const AppLocaleEnglish());

  final AppPreferencesRepo _repo;

  Future<void> load() async {
    final language = await _repo.getLanguage();
    if (isClosed) return;
    emit(_stateFor(language));
  }

  Future<void> setLanguage(AppLanguage language) async {
    await _repo.setLanguage(language);
    if (isClosed) return;
    emit(_stateFor(language));
  }

  AppLocaleState _stateFor(AppLanguage language) {
    return switch (language) {
      AppLanguage.english => const AppLocaleEnglish(),
      AppLanguage.arabic => const AppLocaleArabic(),
    };
  }
}
