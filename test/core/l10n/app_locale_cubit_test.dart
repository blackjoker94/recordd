import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/l10n/app_locale_cubit.dart';
import 'package:recordd/core/l10n/app_locale_state.dart';
import 'package:recordd/core/preferences/app_preferences_repo.dart';

class FakeAppPreferencesRepo implements AppPreferencesRepo {
  FakeAppPreferencesRepo({this.stored = AppLanguage.english});

  AppLanguage stored;

  @override
  Future<AppLanguage> getLanguage() async => stored;

  @override
  Future<void> setLanguage(AppLanguage language) async {
    stored = language;
  }
}

void main() {
  test('defaults to English when no preference is stored', () async {
    final repo = FakeAppPreferencesRepo();
    final cubit = AppLocaleCubit(repo);
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<AppLocaleEnglish>());
    expect(cubit.state.isArabic, isFalse);
  });

  test('loads persisted Arabic preference', () async {
    final repo = FakeAppPreferencesRepo(stored: AppLanguage.arabic);
    final cubit = AppLocaleCubit(repo);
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
