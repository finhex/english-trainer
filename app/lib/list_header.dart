import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether a word list's search and filters stay over it as it is
/// scrolled - they do, unless turned off in the settings - or are the top
/// of its page, scrolled away with it.
class ListHeader {
  ListHeader._();
  static final instance = ListHeader._();

  final stays = ValueNotifier<bool>(true);
  static const _key = 'list_header_stays';

  /// The choice made before, read as the app starts.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    stays.value = prefs.getBool(_key) ?? true;
  }

  Future<void> setStays(bool on) async {
    stays.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, on);
  }
}
