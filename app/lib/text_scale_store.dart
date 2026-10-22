import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide text size for readability/accessibility: any size from [min] to
/// [most] - typed in per cent in Settings, or moved there in steps of [step]
/// - as far as the window's width allows ([maxFor]). Applied to the whole
/// app, its icons and bars too, by ChosenSize (widgets/chosen_size.dart).
///
/// It was three sizes once - normal, large, extra large - kept as a name; a
/// size chosen then is read as its scale (1.0, 1.25, 1.5).
class TextScaleStore extends ChangeNotifier {
  static const _key = 'text_scale_value';
  static const _oldKey = 'text_scale';
  static const min = 0.8, step = 0.05, most = 4.0;

  /// The largest size in a window [width] pixels wide, by Material's window
  /// sizes: 200% on a phone - at 300% a long Russian word is wider than its
  /// screen ("существительное") - 300% from a small tablet's 600 pixels, and
  /// 400% from 1200, a laptop's or a big screen's. At 200%, the most there
  /// was, a laptop's 1080p screen, further from the eyes than a phone, was
  /// still too small to read comfortably. The size chosen is kept: in a
  /// narrower window the text is as large as that one allows, and back to
  /// it when the window is wide again.
  static double maxFor(double width) =>
      width < 600 ? 2.0 : (width < 1200 ? 3.0 : most);
  final SharedPreferences _prefs;
  TextScaleStore(this._prefs);

  static Future<TextScaleStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return TextScaleStore(prefs);
  }

  double get scale => (_prefs.getDouble(_key) ??
          switch (_prefs.getString(_oldKey)) {
            'large' => 1.25,
            'xlarge' => 1.5,
            _ => 1.0,
          })
      .clamp(min, most)
      .toDouble();

  /// [value] to the nearest per cent, within [min] and [most].
  Future<void> setScale(double value) async {
    final v = value.clamp(min, most).toDouble();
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
