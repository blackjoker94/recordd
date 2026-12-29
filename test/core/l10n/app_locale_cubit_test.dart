import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/l10n/app_locale_cubit.dart';
import 'package:recordd/core/l10n/app_locale_state.dart';
import 'package:recordd/core/preferences/app_preferences_repo.dart';

class FakeAppPreferencesRepo implements AppPreferencesRepo {
  FakeAppPreferencesRepo({
    this.stored,
    this.onboardingCompleted = false,
  });

  AppLanguage? stored;
  bool onboardingCompleted;

  @override
  Future<AppLanguage> getLanguage() async => stored ?? AppLanguage.english;

  @override
  Future<AppLanguage?> getSavedLanguage() async => stored;

  @override
  Future<void> setLanguage(AppLanguage language) async {
    stored = language;
  }

  @override
  Future<bool> isOnboardingCompleted() async => onboardingCompleted;

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    onboardingCompleted = completed;
  }
}

void main() {
  test('defaults to English when no preference is stored and system is English',
      () async {
    final repo = FakeAppPreferencesRepo();
    final cubit = AppLocaleCubit(
      repo,
      systemLanguageCodeProvider: () => 'en',
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<AppLocaleEnglish>());
    expect(cubit.state.isArabic, isFalse);
  });

  test('auto-detects Arabic from system locale on first launch', () async {
    final repo = FakeAppPreferencesRepo();
    final cubit = AppLocaleCubit(
      repo,
      systemLanguageCodeProvider: () => 'ar',
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<AppLocaleArabic>());
    expect(cubit.state.isArabic, isTrue);
  });

  test('saved English preference overrides Arabic system locale', () async {
    final repo = FakeAppPreferencesRepo(stored: AppLanguage.english);
    final cubit = AppLocaleCubit(
      repo,
      systemLanguageCodeProvider: () => 'ar',
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<AppLocaleEnglish>());
    expect(cubit.state.isArabic, isFalse);
  });

  test('loads persisted Arabic preference', () async {
    final repo = FakeAppPreferencesRepo(stored: AppLanguage.arabic);
    final cubit = AppLocaleCubit(
      repo,
      systemLanguageCodeProvider: () => 'en',
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<AppLocaleArabic>());
    expect(cubit.state.isArabic, isTrue);
  });

  test('setLanguage persists and emits matching sealed state', () async {
    final repo = FakeAppPreferencesRepo();
    final cubit = AppLocaleCubit(repo);
    addTearDown(cubit.close);

    await cubit.setLanguage(AppLanguage.arabic);
    expect(repo.stored, AppLanguage.arabic);
    expect(cubit.state, isA<AppLocaleArabic>());

    await cubit.setLanguage(AppLanguage.english);
    expect(repo.stored, AppLanguage.english);
    expect(cubit.state, isA<AppLocaleEnglish>());
  });
}
