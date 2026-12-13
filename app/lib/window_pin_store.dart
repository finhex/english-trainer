import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WindowPinStore extends ChangeNotifier {
  static const _kPin = 'window_always_on_top';
  static const _channel = MethodChannel('english_trainer/window');
  final SharedPreferences _prefs;
  bool _alwaysOnTop;

  WindowPinStore(this._prefs)
      : _alwaysOnTop = _prefs.getBool(_kPin) ?? false {
    _applyNative(_alwaysOnTop);
  }

  static Future<WindowPinStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return WindowPinStore(prefs);
  }

  bool get alwaysOnTop => _alwaysOnTop;

  Future<void> setAlwaysOnTop(bool value) async {
    _alwaysOnTop = value;
    await _prefs.setBool(_kPin, value);
    await _applyNative(value);
    notifyListeners();
  }

  Future<void> toggle() => setAlwaysOnTop(!_alwaysOnTop);

  Future<void> _applyNative(bool value) async {
    try {
      await _channel.invokeMethod<void>('setAlwaysOnTop', {'enabled': value});
    } catch (_) {}
  }
}
