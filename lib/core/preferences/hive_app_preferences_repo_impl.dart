import 'package:hive_flutter/hive_flutter.dart';

import 'app_preferences_repo.dart';

class HiveAppPreferencesRepoImpl implements AppPreferencesRepo {
  static const String _boxName = 'app_preferences_box';
  static const String _languageKey = 'language_code';

  static Future<void> init() async {
    await Hive.openBox<String>(_boxName);
  }

  Box<String> get _box => Hive.box<String>(_boxName);

  @override
  Future<AppLanguage> getLanguage() async {
    return AppLanguage.fromCode(_box.get(_languageKey));
  }

  @override
  Future<void> setLanguage(AppLanguage language) async {
    await _box.put(_languageKey, language.code);
  }
}
