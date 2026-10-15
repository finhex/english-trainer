import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide text size for readability/accessibility: any size from [min] to
/// [max] - typed in per cent in Settings, or moved there in steps of [step].
/// Applied via a MediaQuery textScaler wrapped around the whole app in
/// main.dart.
///
/// It was three sizes once - normal, large, extra large - kept as a name; a
/// size chosen then is read as its scale (1.0, 1.25, 1.5).
class TextScaleStore extends ChangeNotifier {
  static const _key = 'text_scale_value';
  static const _oldKey = 'text_scale';
  static const min = 0.8, max = 2.0, step = 0.05;
  final SharedPreferences _prefs;
  TextScaleStore(this._prefs);

  static Future<TextScaleStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return TextScaleStore(prefs);
  }

  double get scale =>
      _prefs.getDouble(_key) ??
      switch (_prefs.getString(_oldKey)) {
        'large' => 1.25,
        'xlarge' => 1.5,
        _ => 1.0,
      };

  /// [value] to the nearest per cent, within [min] and [max].
  Future<void> setScale(double value) async {
    final v = value.clamp(min, max).toDouble();
    await _prefs.setDouble(_key, double.parse(v.toStringAsFixed(2)));
    notifyListeners();
  }

  /// One of the three sizes there were: 'normal' | 'large' | 'xlarge'.
  Future<void> setMode(String mode) => setScale(switch (mode) {
        'large' => 1.25,
        'xlarge' => 1.5,
        _ => 1.0,
      });
}
