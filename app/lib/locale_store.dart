import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app UI language. English is the default; Russian is the alternative.
class LocaleStore extends ChangeNotifier {
  static const _key = 'ui_lang';
  final SharedPreferences _prefs;
  LocaleStore(this._prefs);

  static Future<LocaleStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return LocaleStore(prefs);
  }

  /// The languages the app can offer. A setting saved by another build can
  /// name one this build does not have, and handing that to the Settings
  /// picker would leave it with a selection none of its buttons has, so
  /// anything unrecognised reads as English until the user chooses again.
  /// Polish is only really available while the assets/pl pack is installed;
  /// [PolishPack.available] gates whether it is offered.
  static const supported = {'en', 'ru', 'pl'};

  String get lang {
    final saved = _prefs.getString(_key);
    return supported.contains(saved) ? saved! : 'en';
  }

  bool get isRu => lang == 'ru';

  Future<void> setLang(String lang) async {
    await _prefs.setString(_key, lang);
    notifyListeners();
  }
}
