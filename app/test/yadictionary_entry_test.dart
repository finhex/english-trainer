import 'dart:io';
import 'dart:math';

import 'package:english_trainer/cambridge_text.dart' show cleanText;
import 'package:english_trainer/dictionary_shards.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/ru_dict_text.dart';
import 'package:english_trainer/widgets/yadictionary_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ru_dict_test_util.dart';

/// Everything in the Yandex Dictionary data has to reach the screen. These
/// tests draw entries - every list unfolded - and look for every value the
/// data holds, each label as the app writes it out.
///
/// By default the words drawn are the first to use each field, plus a random
/// 300. `YADICTIONARY_ALL=1 flutter test test/yadictionary_entry_test.dart`
/// draws all 18,180.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final data = loadShards('yadictionary');
  setUpAll(() async => PolishPack.load());

  test('all 18,180 words are there, and a word loads as the data has it',
      () async {
    expect(data.length, 18180);
    for (final w in ['make', 'Africa', 'be']) {
      expect(await yadictionary.entriesFor(w), data[w], reason: w);
    }
  });

  final all = Platform.environment['YADICTIONARY_ALL'] == '1';
  final words = chooseWords(data, all, Random(5));

  for (final lang in ['ru', 'en', 'pl']) {
    testWidgets(
        'every value is on the screen, $lang '
        '(${all ? 'every word' : '${words.length} words'})', (tester) async {
      final missing = <String>[];
      for (final word in words) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: YaDictionaryEntry(
                word: word,
                entries: data[word]!,
                lang: lang,
                onSpeak: (_) {},
                expandAll: true,
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull, reason: '$lang $word');
        final text = shownText(tester);
        leaves(data[word], '', '', const {}, (key, path, value, parent) {
          final String expected = switch (value) {
            String s => switch (key) {
                'pos' => ruDictPos(lang, s),
                'type' when path.contains('.related') => ruDictRelated(lang, s),
                'type' || 'tense' => ruDictTable(lang, s),
                'name' || 'label' => ruDictFormLabel(lang, s),
                'note' => ruDictUsedWith(lang, s),
                _ => s,
              },
            _ => '$value',
          };
          final tidy = cleanText(expected);
          if (!text.contains(tidy)) missing.add('$word $path: "$tidy"');
        });
      }
      expect(missing, isEmpty,
          reason: '${missing.length} values not shown, e.g.\n'
              '${missing.take(20).join('\n')}');
    }, timeout: const Timeout(Duration(hours: 4)));
  }
}
