import 'dart:typed_data';

import 'asset_json.dart';
import 'json_index.dart';

/// The Polish layer, loaded from `assets/pl/` at startup.
///
/// It is deliberately kept apart from the rest of the app: every Polish string
/// lives in that one folder, nothing else reads from it, and if the folder is
/// removed the app carries on in English and Russian - [available] simply stays
/// false and Polish is not offered as a language.
///
/// The book is not part of this layer. A Polish learner reads the book in
/// English, which is what `Lesson.grammarFor` already does for any language
/// that has no translation of its own.
class PolishPack {
  /// Whether the Polish data loaded. Nothing offers Polish when this is false.
  static bool available = false;

  static Map<String, String> _ui = const {};
  static Map<String, dynamic> _lessons = const {};
  static Map<String, String> _practice = const {};
  static Map<String, dynamic> _words = const {};

  /// How much of each layer is present, for the settings screen and for tests.
  static int get uiCount => _ui.length;
  static int get lessonCount => _lessons.length;
  static int get practiceCount => _practice.length;
  static int get wordCount => _words.length;

  /// The interface's words alone: 8 KB, read before the app's first frame so
  /// that its loading screen speaks Polish too.
  static Future<void> loadUi() async {
    _ui =
        _strings(_object([await AssetJson.readBytes('assets/pl/ui_pl.json')]));
    // the interface is what makes Polish usable at all; the content layers
    // fill in as they are translated
    available = _ui.isNotEmpty;
  }

  static Future<void> load() async {
    // the lessons', practices' and words' layers, each made on a thread of
    // its own (AssetJson) - in line first: they are small, and go ahead of
    // the vocabulary's large files
    final layers = Future.wait<Object>([
      AssetJson.run(const ['assets/pl/lessons_pl.json'], _object),
      AssetJson.run(const ['assets/pl/practice_pl.json'], _practiceLayer),
      AssetJson.run(const ['assets/pl/words_pl.json'], _object),
    ]);
    await loadUi();
    final got = await layers;
    _lessons = got[0] as Map<String, dynamic>;
    _practice = got[1] as Map<String, String>;
    _words = got[2] as Map<String, dynamic>;
  }

  /// The object a file holds; empty when the file is missing or holds
  /// something else.
  static Map<String, dynamic> _object(List<Uint8List?> files) {
    try {
      final json = jsonFromBytes.convert(files[0]!);
      return json is Map<String, dynamic> ? json : const {};
    } catch (_) {
      return const {};
    }
  }

  static Map<String, String> _practiceLayer(List<Uint8List?> files) =>
      _strings(_object(files));

  static Map<String, String> _strings(Map<String, dynamic> raw) => {
        for (final e in raw.entries)
          if (e.value is String) e.key: e.value as String,
      };

  /// A translated interface string, or null to fall back to English.
  static String? ui(String key) => _ui[key];

  /// The Polish pages of a course lesson, or null if it is not translated yet.
  static List<String>? lessonHtml(int courseNo, bool dark) {
    final l = _lessons['$courseNo'];
    if (l is! Map) return null;
    final parts = l[dark ? 'dark' : 'light'] ?? l['light'];
    if (parts is! List || parts.isEmpty) return null;
    return [for (final p in parts) '$p'];
  }

  /// The Polish title of a course lesson, or null.
  static String? lessonTitle(int courseNo) {
    final l = _lessons['$courseNo'];
    return l is Map && l['title'] is String ? l['title'] as String : null;
  }

  /// The Polish subtitle of a course lesson, or null.
  static String? lessonSubtitle(int courseNo) {
    final l = _lessons['$courseNo'];
    return l is Map && l['subtitle'] is String ? l['subtitle'] as String : null;
  }

  /// The Polish wording of a practice prompt, keyed by the Russian original.
  static String? prompt(String ru) => _practice[ru];

  /// Polish translations of a headword.
  static List<String> word(String w) {
    final v = _words[w.toLowerCase()];
    if (v is List) return [for (final t in v) '$t'];
    if (v is String && v.isNotEmpty) return [v];
    return const [];
  }
}
