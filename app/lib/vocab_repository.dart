import 'dart:typed_data';

import 'asset_json.dart';
import 'json_index.dart';
import 'vocab_models.dart';

/// Loads the bundled 10k CEFR-leveled word list once at startup, plus the
/// separate Russian example-translations overlay (examples_ru.json).
class VocabRepository {
  final List<Word> words;
  final Map<int, String> levelNames; // level -> display name
  final Map<String, List<String>> irregular; // base verb -> [v1, v2, v3]
  final List<String> top3000; // the ~3000 most frequent words (freq order)
  // What only a word's own page shows: found at the start, and each entry
  // decoded when its page asks for it (JsonIndex).
  final JsonIndex _exampleRu; // english example -> russian
  final JsonIndex _definitionRu; // english definition -> russian
  final JsonIndex _ipa; // word -> {uk, us} IPA
  final JsonIndex _full; // word -> rich entry (ipa/forms/etymology/senses)
  final JsonIndex _pairings; // word -> common collocations
  final JsonIndex _freedictRu; // word -> ALL FreeDict Russian
  final JsonIndex _related; // word -> its five rows of related words
  final List<String> _common; // the vocabulary, most common first
  VocabRepository._(
      this.words,
      this.levelNames,
      this.irregular,
      this.top3000,
      this._exampleRu,
      this._definitionRu,
      this._ipa,
      this._full,
      this._pairings,
      this._freedictRu,
      this._related,
      this._common);

  /// The rows of related words a word's page shows, in this order: Same
  /// meaning, Opposite, Word family, Same topic, Goes with
  /// (vocab_pipeline/build_related.py).
  static const relatedRows = ['syn', 'opp', 'fam', 'topic', 'with'];

  /// A word's related words by row, best first; a row it has none in is
  /// left out. Every word in them has a page of its own.
  Map<String, List<Word>> relatedFor(String word) {
    final o = _related.object(word);
    if (o == null) return const {};
    return {
      for (final row in relatedRows)
        if (o[row] is List)
          row: [
            for (final w in o[row] as List)
              if (wordNamed(w as String) case final found?) found
          ]
    }..removeWhere((_, v) => v.isEmpty);
  }

  /// How common a word is: 0 for the commonest (frequency.json).
  late final Map<String, int> _commonRank = {
    for (var i = 0; i < _common.length; i++) _common[i]: i
  };
  int commonRank(Word w) => _commonRank[w.word] ?? _common.length;

  /// Frequency-ranked common collocations for a word (e.g. spot -> "parking
  /// spot", "sweet spot"), empty if none.
  List<String> pairingsFor(String word) => _pairings.strings(word) ?? const [];

  /// The complete set of FreeDict Russian translations for a word (as on
  /// freedict.com), empty if the word isn't in the FreeDict dictionary.
  List<String> freedictRuFor(String word) =>
      _freedictRu.strings(word) ?? const [];

  /// The subset of [words] that are in the 3000-most-common list.
  List<Word> get top3000Words {
    final rank = {for (var i = 0; i < top3000.length; i++) top3000[i]: i};
    final list = words.where((w) => rank.containsKey(w.word)).toList();
    list.sort((a, b) => rank[a.word]!.compareTo(rank[b.word]!));
    return list;
  }

  /// Rich FreeDict/Wiktionary entry for a word (senses with examples, synonyms,
  /// forms, etymology), or null if not covered.
  Map<String, dynamic>? fullFor(String word) => _full.object(word);

  /// The vocabulary and everything said about its words, from ten files,
  /// made on threads of their own two at a time (AssetJson), the largest
  /// first. [onProgress] hears each job done, 0 to 1.
  static Future<VocabRepository> load(
      {void Function(double done)? onProgress}) async {
    const jobs = 11;
    var done = 0;
    Future<T> counted<T>(Future<T> job) =>
        job.whenComplete(() => onProgress?.call(++done / jobs));
    final got = await Future.wait<Object?>([
      counted(AssetJson.run(
          const ['assets/words.json', 'assets/word_ru.json'], _words)),
      counted(AssetJson.run(const ['assets/word_full.json'], _index)),
      counted(AssetJson.run(const ['assets/definitions_ru.json'], _index)),
      counted(AssetJson.run(const ['assets/examples_ru.json'], _index)),
      counted(AssetJson.run(const ['assets/freedict_ru.json'], _index)),
      counted(AssetJson.run(const ['assets/ipa.json'], _index)),
      counted(AssetJson.run(const ['assets/pairings.json'], _index)),
      counted(AssetJson.run(const ['assets/top3000.json'], _top3000)),
      counted(AssetJson.run(const ['assets/irregular_verbs.json'], _irregular)),
      counted(AssetJson.run(const ['assets/related.json'], _index)),
      counted(AssetJson.run(const ['assets/frequency.json'], _top3000)),
    ]);
    final words = got[0] as List<Word>;
    final names = <int, String>{};
    for (final w in words) {
      names[w.level] = w.levelName;
    }
    return VocabRepository._(
      words,
      names,
      got[8] as Map<String, List<String>>,
      got[7] as List<String>,
      got[3] as JsonIndex, // examples_ru
      got[2] as JsonIndex, // definitions_ru
      got[5] as JsonIndex, // ipa
      got[1] as JsonIndex, // word_full
      got[6] as JsonIndex, // pairings
      got[4] as JsonIndex, // freedict_ru
      got[9] as JsonIndex, // related
      got[10] as List<String>, // frequency
    );
  }

  // Each job is made on a thread of its own from its files' bytes. A file
  // that is missing or will not decode leaves its part empty, as before -
  // all but the words themselves.

  static JsonIndex _index(List<Uint8List?> files) {
    try {
      return JsonIndex.scan(files[0]!);
    } catch (_) {
      return JsonIndex.empty;
    }
  }

  static List<String> _top3000(List<Uint8List?> files) {
    try {
      return List<String>.from(jsonFromBytes.convert(files[0]!) as List);
    } catch (_) {
      return <String>[];
    }
  }

  static Map<String, List<String>> _irregular(List<Uint8List?> files) {
    try {
      return _lists(jsonFromBytes.convert(files[0]!));
    } catch (_) {
      return <String, List<String>>{};
    }
  }

  /// The words, with the Russian of the separate overlay (word_ru.json) in
  /// place of their own, so translations can be rebuilt without touching
  /// words.json.
  static List<Word> _words(List<Uint8List?> files) {
    final raw = files[0];
    if (raw == null) throw StateError('assets/words.json is not bundled');
    final list =
        (jsonFromBytes.convert(raw) as Map<String, dynamic>)['words'] as List;
    final ruRaw = files[1];
    if (ruRaw != null) {
      final ru = _lists(jsonFromBytes.convert(ruRaw));
      for (final e in list) {
        final m = e as Map<String, dynamic>;
        final o = ru[m['word']];
        if (o != null) m['ru'] = o;
      }
    }
    return [for (final e in list) Word.fromJson(e as Map<String, dynamic>)];
  }

  static Map<String, List<String>> _lists(Object? j) =>
      (j as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, List<String>.from(v as List)));

  /// Russian translation of an English example sentence ('' if none).
  String ruExample(String english) => _exampleRu.string(english) ?? '';

  /// Russian translation of an English definition ('' if none yet).
  String ruDefinition(String english) => _definitionRu.string(english) ?? '';

  /// British (RP) IPA of a word ('' if unavailable).
  String ipaUk(String word) => _ipaOf(word, 'uk');

  /// American IPA of a word ('' if unavailable).
  String ipaUs(String word) => _ipaOf(word, 'us');

  String _ipaOf(String word, String accent) {
    final v = _ipa.object(word)?[accent];
    return v is String ? v : '';
  }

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
