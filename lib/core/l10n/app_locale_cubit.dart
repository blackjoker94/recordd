import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../preferences/app_preferences_repo.dart';
import 'app_locale_state.dart';

class AppLocaleCubit extends Cubit<AppLocaleState> {
  AppLocaleCubit(
    this._repo, {
    String Function()? systemLanguageCodeProvider,
  })  : _systemLanguageCodeProvider = systemLanguageCodeProvider ??
            (() => PlatformDispatcher.instance.locale.languageCode),
        super(const AppLocaleEnglish());

  final AppPreferencesRepo _repo;
  final String Function() _systemLanguageCodeProvider;

  Future<void> load() async {
    final saved = await _repo.getSavedLanguage();
    if (isClosed) return;
    if (saved != null) {
      emit(_stateFor(saved));
      return;
    }
    String systemLang;
    try {
      systemLang = _systemLanguageCodeProvider().toLowerCase();
    } catch (_) {
      systemLang = 'en';
    }
    final detected =
        systemLang.startsWith('ar') ? AppLanguage.arabic : AppLanguage.english;
    emit(_stateFor(detected));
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
