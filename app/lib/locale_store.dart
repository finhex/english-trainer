import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app UI language. English is the default; Russian is the alternative.
class LocaleStore extends ChangeNotifier {
  static const _key = 'ui_lang';
  static const _kDownloads = 'downloads_enabled';
  static const _kKnownInBottomBar = 'known_in_bottom_bar';
  static const _kDisableKnownConfirm = 'disable_known_confirm';
  static const _kTopSearchLessonsBooks = 'top_search_lessons_books';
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

  bool get downloadsEnabled => _prefs.getBool(_kDownloads) ?? false;

  Future<void> setDownloadsEnabled(bool enabled) async {
    await _prefs.setBool(_kDownloads, enabled);
    notifyListeners();
  }

  bool get knownInBottomBar => _prefs.getBool(_kKnownInBottomBar) ?? false;

  Future<void> setKnownInBottomBar(bool enabled) async {
    await _prefs.setBool(_kKnownInBottomBar, enabled);
    notifyListeners();
  }

  bool get disableKnownConfirm =>
      _prefs.getBool(_kDisableKnownConfirm) ?? false;

  Future<void> setDisableKnownConfirm(bool disabled) async {
    await _prefs.setBool(_kDisableKnownConfirm, disabled);
    notifyListeners();
  }

  bool get askKnownConfirm => !disableKnownConfirm;

  bool get topSearchInLessonsAndBooks =>
      _prefs.getBool(_kTopSearchLessonsBooks) ?? false;

  Future<void> setTopSearchInLessonsAndBooks(bool enabled) async {
    await _prefs.setBool(_kTopSearchLessonsBooks, enabled);
    notifyListeners();
  }
}
