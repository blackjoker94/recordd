enum AppLanguage {
  english('en'),
  arabic('ar');

  const AppLanguage(this.code);
  final String code;

  static AppLanguage fromCode(String? code) {
    return code == 'ar' ? AppLanguage.arabic : AppLanguage.english;
  }
}

abstract interface class AppPreferencesRepo {
  Future<AppLanguage> getLanguage();
  Future<void> setLanguage(AppLanguage language);
}
