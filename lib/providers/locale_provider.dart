import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'app_locale';

/// اللغات المدعومة في التطبيق.
enum AppLanguage {
  ar('ar', 'العربية', TextDirection.rtl),
  en('en', 'English', TextDirection.ltr),
  ku('ku', 'کوردی', TextDirection.rtl);

  const AppLanguage(this.code, this.label, this.direction);

  final String code;
  final String label;
  final TextDirection direction;

  static AppLanguage fromCode(String? code) =>
      AppLanguage.values.firstWhere((l) => l.code == code, orElse: () => AppLanguage.ar);
}

/// يدير لغة الواجهة ويحفظ الاختيار محليًا.
class LocaleNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() {
    _restore();
    return AppLanguage.ar;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null) state = AppLanguage.fromCode(saved);
  }

  Future<void> set(AppLanguage lang) async {
    state = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, lang.code);
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, AppLanguage>(LocaleNotifier.new);
