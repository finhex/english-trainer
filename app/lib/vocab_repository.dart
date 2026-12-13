import 'dart:typed_data';
import 'package:flutter/foundation.dart';

import 'asset_json.dart';
import 'json_index.dart';
import 'vocab_models.dart';

class VocabRepository extends ChangeNotifier {
  final List<Word> _baseWords;
  final List<Word> initialCustomWords;
  final List<VocabGroup> initialCustomGroups;
  final Map<String, Map<String, dynamic>> initialCustomDictionaries;
  final Map<int, String> _baseLevelNames;

  List<Word> words;
  Map<int, String> levelNames;
  List<VocabGroup> customGroups;
  Map<String, Map<String, dynamic>> customDictionaries;

  final Map<String, List<String>> irregular;
  final List<String> top3000;
  final JsonIndex _exampleRu;
  final JsonIndex _definitionRu;
  final JsonIndex _ipa;
  final JsonIndex _full;
  final JsonIndex _pairings;
  final JsonIndex _freedictRu;
  final JsonIndex _related;
  final List<String> _common;

  Map<String, Word> _byWord = {};
  Map<String, Word> _byLower = {};

  VocabRepository._(
    this._baseWords,
    this.initialCustomWords,
    this._baseLevelNames,
    this.irregular,
    this.top3000,
    this.initialCustomGroups,
    this.initialCustomDictionaries,
    this._exampleRu,
    this._definitionRu,
    this._ipa,
    this._full,
    this._pairings,
    this._freedictRu,
    this._related,
    this._common,
  )   : words = _mergeWordLists(_baseWords, initialCustomWords),
        levelNames = Map<int, String>.from(_baseLevelNames),
        customGroups = List<VocabGroup>.from(initialCustomGroups),
        customDictionaries = {
          for (final e in initialCustomDictionaries.entries)
            e.key: Map<String, dynamic>.from(e.value),
        } {
    _rebuildIndex();
  }

  void _rebuildIndex() {
    _byWord = {for (final w in words) w.word: w};
    _byLower = {for (final w in words.reversed) w.word.toLowerCase(): w};
  }

  static List<Word> _mergeWordLists(
    List<Word> base,
    List<Word> custom, {
    Set<String> deleted = const {},
    Map<int, String> levelOverrides = const {},
  }) {
    final merged = <Word>[];
    final byLower = <String, int>{};
    for (final w in base) {
      final low = w.word.toLowerCase();
      if (deleted.contains(low)) continue;
      final lvName = levelOverrides[w.level] ?? w.levelName;
      final item = lvName == w.levelName
          ? w
          : Word(
              word: w.word,
              level: w.level,
              levelName: lvName,
              pos: w.pos,
              senses: w.senses,
              simple: w.simple,
              myExamples: w.myExamples,
              ru: w.ru,
              pl: w.pl,
              extraTranslations: w.extraTranslations,
            );
      byLower[low] = merged.length;
      merged.add(item);
    }
    for (final cw in custom) {
      final low = cw.word.toLowerCase();
      if (deleted.contains(low)) continue;
      final lvName = levelOverrides[cw.level] ?? cw.levelName;
      final item = lvName == cw.levelName
          ? cw
          : Word(
              word: cw.word,
              level: cw.level,
              levelName: lvName,
              pos: cw.pos,
              senses: cw.senses,
              simple: cw.simple,
              myExamples: cw.myExamples,
              ru: cw.ru,
              pl: cw.pl,
              extraTranslations: cw.extraTranslations,
            );
      final idx = byLower[low];
      if (idx != null) {
        merged[idx] = item;
      } else {
        byLower[low] = merged.length;
        merged.add(item);
      }
    }
    return merged;
  }

  void applyRuntimeCustomVocab({
    required List<VocabGroup> groups,
    required List<Word> customWords,
    Set<String> deletedWords = const {},
    Map<int, String> levelNameOverrides = const {},
    Map<String, Map<String, dynamic>>? dictionaries,
    bool notify = true,
  }) {
    final mergedLevels = Map<int, String>.from(_baseLevelNames)
      ..addAll(levelNameOverrides);
    levelNames = mergedLevels;
    customGroups = List<VocabGroup>.from(groups);
    if (dictionaries != null) {
      customDictionaries = {
        for (final e in dictionaries.entries)
          e.key: Map<String, dynamic>.from(e.value),
      };
    }
    words = _mergeWordLists(
      _baseWords,
      customWords,
      deleted: deletedWords,
      levelOverrides: mergedLevels,
    );
    _rebuildIndex();
    if (notify) notifyListeners();
  }

  String levelName(int level) => levelNames[level] ?? 'L$level';

  List<String> get customDictionaryCodes => customDictionaries.keys.toList();

  Map<String, dynamic>? customDictionaryEntryFor(String code, String word) {
    final low = word.trim().toLowerCase();
    if (low.isEmpty) return null;
    final dict = customDictionaries[code] ?? customDictionaries[code.toLowerCase()];
    if (dict == null) return null;
    final wm = dict['words'];
    if (wm is! Map) return null;
    final raw = wm[low] ?? wm[word.trim()];
    if (raw == null) return null;
    if (raw is List) {
      final trs = raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (trs.isEmpty) return null;
      return {
        'translations': trs,
        'pos': '',
        'definition': '',
        'examples': const <String>[],
        'notes': '',
      };
    }
    if (raw is Map) {
      final rawTrs = raw['translations'];
      final trs = rawTrs is List
          ? rawTrs.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
          : (rawTrs is String && rawTrs.trim().isNotEmpty
              ? rawTrs.split(RegExp(r'[,;]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : <String>[]);
      final rawEx = raw['examples'];
      final exs = rawEx is List
          ? rawEx.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
          : <String>[];
      final pos = (raw['pos'] ?? '').toString().trim();
      final defn = (raw['definition'] ?? '').toString().trim();
      final notes = (raw['notes'] ?? '').toString().trim();
      if (trs.isEmpty && defn.isEmpty && exs.isEmpty && notes.isEmpty) {
        return null;
      }
      return {
        'translations': trs,
        'pos': pos,
        'definition': defn,
        'examples': exs,
        'notes': notes,
      };
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final trs = raw.split(RegExp(r'[,;]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      if (trs.isEmpty) return null;
      return {
        'translations': trs,
        'pos': '',
        'definition': '',
        'examples': const <String>[],
        'notes': '',
      };
    }
    return null;
  }

  Map<String, List<String>> extraTranslationsFor(String word) {
    final low = word.trim().toLowerCase();
    final out = <String, List<String>>{};
    final found = wordNamed(word);
    if (found != null && found.extraTranslations.isNotEmpty) {
      out.addAll(found.extraTranslations);
    }
    for (final code in customDictionaries.keys) {
      final norm = customDictionaryEntryFor(code, low);
      if (norm != null) {
        final trs = (norm['translations'] as List<String>?) ?? const <String>[];
        if (trs.isNotEmpty) out[code] = trs;
      }
    }
    return out;
  }

  String dictionaryLanguageName(String code) {
    final entry = customDictionaries[code] ?? customDictionaries[code.toLowerCase()];
    final name = entry?['name'];
    if (name is String && name.trim().isNotEmpty) return name;
    return code.toUpperCase();
  }

  String dictionaryDescription(String code) {
    final entry = customDictionaries[code] ?? customDictionaries[code.toLowerCase()];
    final desc = entry?['description'];
    return (desc is String) ? desc.trim() : '';
  }

  List<Word> wordsForGroup(VocabGroup group) {
    final out = <Word>[];
    for (final raw in group.words) {
      final found = wordNamed(raw);
      if (found != null) out.add(found);
    }
    return out;
  }

  static const relatedRows = ['syn', 'opp', 'fam', 'topic', 'with'];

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

  late final Map<String, int> _commonRank = {
    for (var i = 0; i < _common.length; i++) _common[i]: i
  };
  int commonRank(Word w) => _commonRank[w.word] ?? _common.length;

  List<String> pairingsFor(String word) => _pairings.strings(word) ?? const [];

  List<String> freedictRuFor(String word) =>
      _freedictRu.strings(word) ?? const [];

  List<Word> get top3000Words {
    final rank = {for (var i = 0; i < top3000.length; i++) top3000[i]: i};
    final list = words.where((w) => rank.containsKey(w.word)).toList();
    list.sort((a, b) => rank[a.word]!.compareTo(rank[b.word]!));
    return list;
  }

  Map<String, dynamic>? fullFor(String word) => _full.object(word);

  static Future<VocabRepository> load(
      {void Function(double done)? onProgress}) async {
    const jobs = 14;
    var done = 0;
    Future<T> counted<T>(Future<T> job) =>
        job.whenComplete(() => onProgress?.call(++done / jobs));
    final got = await Future.wait<Object?>([
      counted(AssetJson.run(
          const ['assets/words.json', 'assets/word_ru.json', 'assets/custom_words.json'],
          _words)),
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
      counted(AssetJson.run(const ['assets/custom_vocab_groups.json'], _groups)),
      counted(AssetJson.run(const ['assets/custom_dictionaries.json'], _dictionaries)),
      counted(AssetJson.run(const ['assets/studio_prefs.json'], _levelNameOverrides)),
    ]);
    final pair = got[0] as (List<Word>, List<Word>);
    final baseWords = pair.$1;
    final customWords = pair.$2;
    final names = <int, String>{
      1: 'A1 · Beginner',
      2: 'A2 · Elementary',
      3: 'B1 · Intermediate',
      4: 'B2 · Upper-Intermediate',
      5: 'C1 · Advanced',
      6: 'C2 · Proficiency',
    };
    for (final w in baseWords) {
      if (w.levelName.trim().length > (names[w.level]?.length ?? 0)) {
        names[w.level] = w.levelName.trim();
      }
    }
    for (final w in customWords) {
      if (!names.containsKey(w.level) && w.levelName.trim().isNotEmpty) {
        names[w.level] = w.levelName.trim();
      }
    }
    final levelOverrides = got[13] as Map<int, String>;
    names.addAll(levelOverrides);
    return VocabRepository._(
      baseWords,
      customWords,
      names,
      got[8] as Map<String, List<String>>,
      got[7] as List<String>,
      got[11] as List<VocabGroup>,
      got[12] as Map<String, Map<String, dynamic>>,
      got[3] as JsonIndex,
      got[2] as JsonIndex,
      got[5] as JsonIndex,
      got[1] as JsonIndex,
      got[6] as JsonIndex,
      got[4] as JsonIndex,
      got[9] as JsonIndex,
      got[10] as List<String>,
    );
  }

  static Map<int, String> _levelNameOverrides(List<Uint8List?> files) {
    try {
      final raw = files[0];
      if (raw == null) return const {};
      final decoded = jsonFromBytes.convert(raw);
      if (decoded is! Map<String, dynamic>) return const {};
      final ln = decoded['levelNames'];
      if (ln is! Map) return const {};
      final out = <int, String>{};
      for (final e in ln.entries) {
        final k = int.tryParse(e.key.toString());
        final v = e.value?.toString().trim() ?? '';
        if (k != null && v.isNotEmpty) out[k] = v;
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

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

  static List<VocabGroup> _groups(List<Uint8List?> files) {
    try {
      final raw = files[0];
      if (raw == null) return const [];
      final decoded = jsonFromBytes.convert(raw) as Map<String, dynamic>;
      return ((decoded['groups'] as List?) ?? const [])
          .map((e) => VocabGroup.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Map<String, Map<String, dynamic>> _dictionaries(
      List<Uint8List?> files) {
    try {
      final raw = files[0];
      if (raw == null) return const {};
      final decoded = jsonFromBytes.convert(raw);
      if (decoded is! Map<String, dynamic>) return const {};
      final dicts = (decoded['dictionaries'] as Map?) ?? const {};
      return {
        for (final e in dicts.entries)
          if (e.value is Map)
            e.key.toString(): Map<String, dynamic>.from(e.value as Map),
      };
    } catch (_) {
      return const {};
    }
  }

  static (List<Word>, List<Word>) _words(List<Uint8List?> files) {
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
    final base = [for (final e in list) Word.fromJson(e as Map<String, dynamic>)];
    final custom = <Word>[];
    try {
      final cwRaw = files[2];
      if (cwRaw != null) {
        final decoded = jsonFromBytes.convert(cwRaw) as Map<String, dynamic>;
        for (final e in (decoded['words'] as List?) ?? const []) {
          custom.add(Word.fromJson(e as Map<String, dynamic>));
        }
      }
    } catch (_) {}
    return (base, custom);
  }

  static Map<String, List<String>> _lists(Object? j) =>
      (j as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, List<String>.from(v as List)));

  String ruExample(String english) => _exampleRu.string(english) ?? '';
  String ruDefinition(String english) => _definitionRu.string(english) ?? '';
  String ipaUk(String word) => _ipaOf(word, 'uk');
  String ipaUs(String word) => _ipaOf(word, 'us');

  String _ipaOf(String word, String accent) {
    final v = _ipa.object(word)?[accent];
    return v is String ? v : '';
  }

  List<String>? irregularForms(String word) => irregular[word];

  Word? wordNamed(String word) => _byWord[word] ?? _byLower[word.toLowerCase()];

  List<int> get levels => levelNames.keys.toList()..sort();

  List<Word> wordsForLevel(int level) =>
      words.where((w) => w.level == level).toList();

  int countForLevel(int level) => wordsForLevel(level).length;
}
