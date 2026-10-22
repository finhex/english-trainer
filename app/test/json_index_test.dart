import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:english_trainer/json_index.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// The word page's dictionaries are found at the start and an entry decoded
/// when its page asks for it (lib/json_index.dart). What that gives must be
/// what a whole decode of the file gives, entry for entry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

  test('every member as a whole decode has it', () {
    // quotes and backslashes escaped in names and values, brackets inside
    // strings, letters of several bytes, a name given twice, numbers,
    // literals, empty values, and spaces and line breaks anywhere
    const text = r'''
 { "a" : 1 ,"b\"q":"x\\\"y}{][",
   "c": {"d": [1, {"e": "]}]"}, [], {}]},
   "Ж слово": "ü — ’", "emoji 😀": ["😀", "😀"],
   "n": -1.5e3, "t": true, "f": false, "z": null,
   "dup": 1, "dup": [2],
   "empty": "", "list": [ ], "obj":{ }
 }
''';
    final whole = json.decode(text) as Map<String, dynamic>;
    final index = JsonIndex.scan(bytes(text));
    expect(index.length, whole.length);
    for (final e in whole.entries) {
      expect(index.containsKey(e.key), isTrue, reason: e.key);
      expect(index[e.key], e.value, reason: e.key);
    }
    expect(index['dup'], [2], reason: 'a name given twice is the later one');
    expect(index['missing'], isNull);
    expect(index.string('Ж слово'), 'ü — ’');
    expect(index.strings('emoji 😀'), ['😀', '😀']);
    expect(index.object('c'), whole['c']);
    expect(index.string('n'), isNull, reason: 'not a string');
    expect(index.object('list'), isNull, reason: 'not an object');
  });

  test('an empty object, and what is not one', () {
    expect(JsonIndex.scan(bytes(' {} ')).length, 0);
    expect(JsonIndex.empty['a'], isNull);
    for (final bad in [
      '',
      '[1, 2]',
      '{"a": "never closed',
      '{"a" 1}',
      '{"a": 1',
      '{"a": {"b": 1}',
      '{a: 1}',
    ]) {
      expect(() => JsonIndex.scan(bytes(bad)), throwsFormatException,
          reason: bad);
    }
  });

  test('the word page\'s dictionaries, every entry', () {
    for (final name in [
      'examples_ru',
      'definitions_ru',
      'ipa',
      'word_full',
      'pairings',
      'freedict_ru',
    ]) {
      final file = File('assets/$name.json').readAsBytesSync();
      final whole = json.decode(utf8.decode(file)) as Map<String, dynamic>;
      final index = JsonIndex.scan(file);
      expect(index.length, whole.length, reason: name);
      final differ = [
        for (final e in whole.entries)
          if (jsonEncode(index[e.key]) != jsonEncode(e.value)) e.key,
      ];
      expect(differ, isEmpty, reason: name);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('the vocabulary answers as its whole files do', () async {
    final vocab = await VocabRepository.load();
    Map<String, dynamic> file(String name) =>
        json.decode(File('assets/$name.json').readAsStringSync())
            as Map<String, dynamic>;
    final full = file('word_full'), ipa = file('ipa');
    final pairings = file('pairings'), freedict = file('freedict_ru');
    final examples = file('examples_ru'), definitions = file('definitions_ru');
    // every word of the list, and every name the files have
    final names = {
      for (final w in vocab.words) w.word,
      ...full.keys,
      ...ipa.keys,
      ...pairings.keys,
      ...freedict.keys,
    };
    for (final w in names) {
      expect(vocab.fullFor(w), full[w], reason: w);
      expect(vocab.ipaUk(w), (ipa[w] as Map?)?['uk'] ?? '', reason: w);
      expect(vocab.ipaUs(w), (ipa[w] as Map?)?['us'] ?? '', reason: w);
      expect(vocab.pairingsFor(w), pairings[w] ?? const [], reason: w);
      expect(vocab.freedictRuFor(w), freedict[w] ?? const [], reason: w);
    }
    for (final e in examples.entries) {
      expect(vocab.ruExample(e.key), e.value);
    }
    for (final e in definitions.entries) {
      expect(vocab.ruDefinition(e.key), e.value);
    }
    expect(vocab.ruExample('not an example'), '');
    expect(vocab.fullFor('not a word'), isNull);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
