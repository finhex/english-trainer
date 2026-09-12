import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:english_trainer/cambridge_text.dart' show cleanText;
import 'package:english_trainer/dictionary_shards.dart';
import 'package:english_trainer/diki_text.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/strings.dart';
import 'package:english_trainer/widgets/diki_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything in the diki data has to reach the screen. These tests draw
/// entries - every section, every list unfolded - in Polish, the language
/// the dictionary is written in, and look for every value the data holds.
///
/// By default the words drawn are the first to use each field, plus a random
/// 300. `DIKI_ALL=1 flutter test test/diki_entry_test.dart` draws all 16,666.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final data = <String, List<Map<String, dynamic>>>{};
  for (final f in Directory('assets/diki').listSync()) {
    final shard = jsonDecode(File(f.path).readAsStringSync()) as Map;
    shard.forEach((k, v) => data[k as String] = [
          for (final d in v as List) (d as Map).cast<String, dynamic>()
        ]);
  }

  void leaves(dynamic v, String key, String path, Map parent,
      void Function(String key, String path, Object value, Map parent) visit) {
    if (v is Map) {
      v.forEach((k, x) => leaves(x, k as String, '$path.$k', v, visit));
    } else if (v is List) {
      for (final x in v) {
        leaves(x, key, '$path[]', parent, visit);
      }
    } else if (v != null) {
      visit(key, path, v, parent);
    }
  }

  setUpAll(() async => PolishPack.load());

  test('all 16,666 words are there, and a word loads as the data has it',
      () async {
    expect(data.length, 16666);
    for (final w in ['aback', 'abc', 'be']) {
      expect(await diki.entriesFor(w), data[w], reason: w);
    }
  });

  final pick = <String>{};
  final seenPaths = <String>{};
  for (final word in data.keys.toList()..sort()) {
    leaves(data[word], '', '', const {}, (key, path, value, parent) {
      if (seenPaths.add(path)) pick.add(word);
    });
  }
  final all = Platform.environment['DIKI_ALL'] == '1';
  final words = all
      ? (data.keys.toList()..sort())
      : [...pick, ...(data.keys.toList()..shuffle(Random(5))).take(300)];

  testWidgets(
      'every value in ${all ? 'every' : 'the chosen'} entry is on the screen '
      '(${words.toSet().length} words, ${seenPaths.length} fields)',
      (tester) async {
    const lang = 'pl';
    final missing = <String>[];
    for (final word in words.toSet()) {
      final shown = StringBuffer();
      for (var i = 0; i < data[word]!.length; i++) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DikiEntry(
                word: word,
                sections: data[word]!,
                lang: lang,
                onSpeak: (_) {},
                initialSection: i,
                expandAll: true,
              ),
            ),
          ),
        ));
        for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
          shown.writeln(t.text.toPlainText());
        }
      }
      final text = shown.toString();
      leaves(data[word], '', '', const {}, (key, path, value, parent) {
        final String? expected = switch (value) {
          true when key == 'notForChildren' => tr(lang, 'diki_not_for_children'),
          true when key == 'alternative' => tr(lang, 'diki_also'),
          bool() => null,
          int() when key == 'popularity' =>
            tr(lang, 'diki_popularity').replaceAll('{n}', '$value'),
          String s => switch (key) {
              // the grammar code is shown as its Polish label, checked there
              'code' => null,
              'label' when parent.containsKey('code') => s,
              'label' => dikiFormLabel(lang, s),
              'direction' => dikiDirection(lang, s),
              'pos' => dikiPos(lang, s),
              'register' => dikiRegister(lang, s),
              'variety' => dikiVariety(lang, s),
              'categories' => dikiCategory(lang, s),
              'type' when parent.containsKey('forms') => dikiFormsType(lang, s),
              'type' => dikiRefType(lang, s),
              'note' => dikiNote(lang, s),
              'moreMeanings' => dikiMoreMeanings(lang, s),
              'strength' => dikiStrength(lang, s),
              _ => s,
            },
          _ => '$value',
        };
        if (expected == null) return;
        final tidy = cleanText(expected);
        if (!text.contains(tidy)) missing.add('$word $path: "$tidy"');
      });
    }
    expect(missing, isEmpty,
        reason: '${missing.length} values not shown, e.g.\n'
            '${missing.take(20).join('\n')}');
  }, timeout: const Timeout(Duration(hours: 4)));

  testWidgets('the same entries draw in English and Russian', (tester) async {
    for (final lang in ['en', 'ru']) {
      for (final word in pick) {
        for (var i = 0; i < data[word]!.length; i++) {
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DikiEntry(
                  word: word,
                  sections: data[word]!,
                  lang: lang,
                  onSpeak: (_) {},
                  initialSection: i,
                  expandAll: true,
                ),
              ),
            ),
          ));
          expect(tester.takeException(), isNull, reason: '$lang $word');
        }
      }
    }
  });
}
