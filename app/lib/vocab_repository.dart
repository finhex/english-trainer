import 'dart:convert';
import 'dart:isolate';
import 'package:flutter/services.dart' show rootBundle;
import 'vocab_models.dart';

/// Loads the bundled 10k CEFR-leveled word list once at startup, plus the
/// separate Russian example-translations overlay (examples_ru.json).
class VocabRepository {
  final List<Word> words;
  final Map<int, String> levelNames; // level -> display name
  final Map<String, String> exampleRu; // english example -> russian
  final Map<String, String> definitionRu; // english definition -> russian
  final Map<String, Map<String, String>> ipa; // word -> {uk, us} IPA
  final Map<String, List<String>> irregular; // base verb -> [v1, v2, v3]
  final Map<String, dynamic>
      full; // word -> rich entry (ipa/forms/etymology/senses)
  final List<String> top3000; // the ~3000 most frequent words (freq order)
  final Map<String, List<String>> pairings; // word -> common collocations
  final Map<String, List<String>> freedictRu; // word -> ALL FreeDict Russian
  VocabRepository(
      this.words,
      this.levelNames,
      this.exampleRu,
      this.definitionRu,
      this.ipa,
      this.irregular,
      this.full,
      this.top3000,
      this.pairings,
      this.freedictRu);

  /// Frequency-ranked common collocations for a word (e.g. spot -> "parking
  /// spot", "sweet spot"), empty if none.
  List<String> pairingsFor(String word) => pairings[word] ?? const [];

  /// The complete set of FreeDict Russian translations for a word (as on
  /// freedict.com), empty if the word isn't in the FreeDict dictionary.
  List<String> freedictRuFor(String word) => freedictRu[word] ?? const [];

  /// The subset of [words] that are in the 3000-most-common list.
  List<Word> get top3000Words {
    final rank = {for (var i = 0; i < top3000.length; i++) top3000[i]: i};
    final list = words.where((w) => rank.containsKey(w.word)).toList();
    list.sort((a, b) => rank[a.word]!.compareTo(rank[b.word]!));
    return list;
  }

  /// Rich FreeDict/Wiktionary entry for a word (senses with examples, synonyms,
  /// forms, etymology), or null if not covered.
  Map<String, dynamic>? fullFor(String word) =>
      full[word] as Map<String, dynamic>?;

  /// The vocabulary and everything said about its words, from ten files.
  /// They are read side by side and decoded away from the screen's thread -
  /// at the start of the app, the screen keeps moving and taking taps while
  /// they are read. [onProgress] hears each file done, 0 to 1.
  static Future<VocabRepository> load(
      {void Function(double done)? onProgress}) async {
    const files = 9;
    var done = 0;
    // each file's thread hears nothing of this one: what it is sent is only
    // the file's text and a function of the class (a closure from here would
    // carry [onProgress], and with it the loading screen)
    Future<T> counted<T>(Future<T> read) =>
        read.whenComplete(() => onProgress?.call(++done / files));
    final got = await Future.wait<Object?>([
      counted(_readWords()),
      counted(_read('assets/examples_ru.json', _strings, <String, String>{})),
      counted(
          _read('assets/definitions_ru.json', _strings, <String, String>{})),
      counted(_read('assets/ipa.json', _ipa, <String, Map<String, String>>{})),
      counted(_read(
          'assets/irregular_verbs.json', _lists, <String, List<String>>{})),
      counted(_read('assets/word_full.json', _object, <String, dynamic>{})),
      counted(_read('assets/top3000.json', _stringList, <String>[])),
      counted(_read('assets/pairings.json', _lists, <String, List<String>>{})),
      counted(
          _read('assets/freedict_ru.json', _lists, <String, List<String>>{})),
    ]);
    final words = got[0] as List<Word>;
    final names = <int, String>{};
    for (final w in words) {
      names[w.level] = w.levelName;
    }
    return VocabRepository(
        words,
        names,
        got[1] as Map<String, String>,
        got[2] as Map<String, String>,
        got[3] as Map<String, Map<String, String>>,
        got[4] as Map<String, List<String>>,
        got[5] as Map<String, dynamic>,
        got[6] as List<String>,
        got[7] as Map<String, List<String>>,
        got[8] as Map<String, List<String>>);
  }

  /// [asset] decoded and made into [make]'s value on a thread of its own;
  /// [missing] when the file is not there. The files are read once and not
  /// kept by the bundle after: it held their 50 MB of text for as long as
  /// the app ran.
  static Future<T> _read<T>(
      String asset, T Function(Object? json) make, T missing) async {
    try {
      final raw = await rootBundle.loadString(asset, cache: false);
      return await Isolate.run(() => make(json.decode(raw)));
    } catch (_) {
      return missing;
    }
  }

  static Future<List<Word>> _readWords() async {
    final raw = await rootBundle.loadString('assets/words.json', cache: false);
    String? ru;
    try {
      ru = await rootBundle.loadString('assets/word_ru.json', cache: false);
    } catch (_) {}
    return Isolate.run(() => _words(raw, ru));
  }

  static Map<String, dynamic> _object(Object? j) => j as Map<String, dynamic>;

  static List<String> _stringList(Object? j) => List<String>.from(j as List);

  /// The words, with the Russian of the separate overlay (word_ru.json) in
  /// place of their own, so translations can be rebuilt without touching
  /// words.json.
  static List<Word> _words(String raw, String? ruRaw) {
    final list = (json.decode(raw) as Map<String, dynamic>)['words'] as List;
    if (ruRaw != null) {
      final ru = _lists(json.decode(ruRaw));
      for (final e in list) {
        final m = e as Map<String, dynamic>;
        final o = ru[m['word']];
        if (o != null) m['ru'] = o;
      }
    }
    return [for (final e in list) Word.fromJson(e as Map<String, dynamic>)];
  }

  static Map<String, String> _strings(Object? j) =>
      (j as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

  static Map<String, List<String>> _lists(Object? j) =>
      (j as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, List<String>.from(v as List)));

  static Map<String, Map<String, String>> _ipa(Object? j) =>
      (j as Map<String, dynamic>).map((k, v) => MapEntry(k,
          (v as Map<String, dynamic>).map((a, b) => MapEntry(a, b as String))));

  /// Russian translation of an English example sentence ('' if none).
  String ruExample(String english) => exampleRu[english] ?? '';

  /// Russian translation of an English definition ('' if none yet).
  String ruDefinition(String english) => definitionRu[english] ?? '';

  /// British (RP) IPA of a word ('' if unavailable).
  String ipaUk(String word) => ipa[word]?['uk'] ?? '';

  /// American IPA of a word ('' if unavailable).
  String ipaUs(String word) => ipa[word]?['us'] ?? '';

  /// [base, past, past-participle] if the word is an irregular verb, else null.
  List<String>? irregularForms(String word) => irregular[word];

  late final Map<String, Word> _byWord = {for (final w in words) w.word: w};
  // A dictionary writes a related word in whatever case its entry uses, and
  // the word list keeps the case the headword is written in ("London", "APB"),
  // so the two miss each other and the word is shown as a plain word with no
  // page behind it. Exact first, then case-blind.
  late final Map<String, Word> _byLower = {
    for (final w in words.reversed) w.word.toLowerCase(): w
  };

  /// The app's entry for [word], or null when the word list does not have it.
  Word? wordNamed(String word) => _byWord[word] ?? _byLower[word.toLowerCase()];

  List<int> get levels => levelNames.keys.toList()..sort();

  List<Word> wordsForLevel(int level) =>
      words.where((w) => w.level == level).toList();

  int countForLevel(int level) => wordsForLevel(level).length;
}
