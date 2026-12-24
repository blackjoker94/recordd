import '../preferences/app_preferences_repo.dart';

sealed class AppLocaleState {
  const AppLocaleState();

  AppLanguage get language;
  bool get isArabic => language == AppLanguage.arabic;
}

final class AppLocaleEnglish extends AppLocaleState {
  const AppLocaleEnglish();

  @override
  AppLanguage get language => AppLanguage.english;
}

final class AppLocaleArabic extends AppLocaleState {
  const AppLocaleArabic();

  @override
  AppLanguage get language => AppLanguage.arabic;
}
