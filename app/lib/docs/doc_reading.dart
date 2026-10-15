import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the guides are read, and remembered: their size - the whole page
/// larger or smaller, as a browser zooms, on top of the app's text size -
/// and their look: the page as it was designed, or its plain text in the
/// book's reader.
class DocReading extends ChangeNotifier {
  DocReading._();
  static final instance = DocReading._();

  static const min = 0.6, max = 2.5, step = 0.05;
  static const _zoomKey = 'doc_zoom', _plainKey = 'doc_plain';

  SharedPreferences? _prefs;
  double _zoom = 1;
  bool _plain = false;

  double get zoom => _zoom;
  bool get plain => _plain;

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
    _zoom = (_prefs!.getDouble(_zoomKey) ?? 1).clamp(min, max).toDouble();
    _plain = _prefs!.getBool(_plainKey) ?? false;
    notifyListeners();
  }

  /// [value] to the nearest per cent, within [min] and [max].
  Future<void> setZoom(double value) async {
    _zoom = double.parse(value.clamp(min, max).toStringAsFixed(2));
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setDouble(_zoomKey, _zoom);
  }

  Future<void> setPlain(bool value) async {
    _plain = value;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool(_plainKey, value);
  }
}
