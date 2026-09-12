import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:english_trainer/cambridge.dart';
import 'package:english_trainer/cambridge_text.dart';
import 'package:english_trainer/widgets/cambridge_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything in the Cambridge data has to reach the screen. These tests draw
/// word entries and look for every piece of text the data holds for them -
/// every definition, example, guideword, label, pronunciation and
/// cross-reference - in what was drawn.
///
/// By default the words drawn are the first to use each field the data has,
/// so every field is checked, plus a random 300. `CAMBRIDGE_ALL=1 flutter
/// test test/cambridge_entry_test.dart` draws all 16,520.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final data = <String, List<Map<String, dynamic>>>{};
  for (final f in Directory('assets/cambridge').listSync()) {
    final shard = jsonDecode(File(f.path).readAsStringSync()) as Map;
    shard.forEach((k, v) => data[k as String] = [
          for (final d in v as List) (d as Map).cast<String, dynamic>()
        ]);
  }

  /// Each text in [v] with the key it sits under, the path to it, and the
  /// object it belongs to.
  void leaves(dynamic v, String key, String path,
      void Function(String key, String path, String text, Map parent) visit,
      [Map parent = const {}]) {
    if (v is Map) {
      v.forEach((k, x) => leaves(x, k as String, '$path.$k', visit, v));
    } else if (v is List) {
      for (final x in v) {
        leaves(x, key, '$path[]', visit, parent);
      }
    } else if (v is String) {
      visit(key, path, v, parent);
    } else {
      fail('$path holds a ${v.runtimeType}, which the page does not show');
    }
  }

  test('all 16,520 words are there, and a word loads as the data has it',
      () async {
    expect(data.length, 16520);
    for (final w in ["ma'am", "o'clock", 'aback', 'set']) {
      expect(await Cambridge.dictionariesFor(w), data[w], reason: w);
    }
    expect(await Cambridge.dictionariesFor('no-such-word'), isEmpty);
  });

  // the words to draw: the first to use each field, then a random sample
  final pick = <String>{};
  final seenPaths = <String>{};
  for (final word in data.keys.toList()..sort()) {
    leaves(data[word], '', '', (key, path, text, parent) {
      if (seenPaths.add(path)) pick.add(word);
    });
  }
  final all = Platform.environment['CAMBRIDGE_ALL'] == '1';
  final words = all
      ? (data.keys.toList()..sort())
      : [...pick, ...(data.keys.toList()..shuffle(Random(3))).take(300)];

  testWidgets(
      'every text in ${all ? 'every' : 'the chosen'} entry is on the screen '
      '(${words.toSet().length} words, ${seenPaths.length} fields)',
      (tester) async {
    final missing = <String>[];
    for (final word in words.toSet()) {
      // one dictionary is on the screen at a time, so draw each in turn
      final shown = StringBuffer();
      for (var i = 0; i < data[word]!.length; i++) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CambridgeEntry(
                word: word,
                dictionaries: data[word]!,
                lang: 'en',
                onSpeak: (_) {},
                initialDictionary: i,
                expandMore: true,
              ),
            ),
          ),
        ));
        for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
          shown.writeln(t.text.toPlainText());
        }
      }
      final text = shown.toString();
      leaves(data[word], '', '', (key, path, value, parent) {
        // what is deliberately not shown: half-labels whose words the source
        // lost, and references that lost all their words (cambridge_text.dart)
        if (key == 'labels' && danglingLabel(value)) return;
        if (key == 'type' &&
            parent.containsKey('type') &&
            ((parent['words'] as List?) ?? const []).isEmpty) {
          return;
        }
        // shorthand is shown spelled out, so look for it the way it is shown
        final expected = switch (key) {
          'source' => cambridgeName('en', value),
          'region' => regionText('en', value),
          'grammar' => grammarText('en', value),
          'labels' => labelText('en', value),
          'domains' => domainText(value),
          'inflections' => inflectionText(value),
          'variants' => variantText(value),
          'cefr' => cefrText(value),
          'pos' when RegExp(r'^[CITUSL]$').hasMatch(value) =>
            grammarText('en', value),
          _ => value,
        }
            .replaceAll(RegExp(r'\s+'), ' ');
        final tidy = cleanText(expected);
        // the headword is the page's own title when it is the word itself
        if (key == 'headword' && value.toLowerCase() == word.toLowerCase()) {
          return;
        }
        if (!text.contains(tidy)) {
          missing.add('$word $path: "$tidy"');
        }
      });
    }
    expect(missing, isEmpty,
        reason: '${missing.length} texts not shown, e.g.\n'
            '${missing.take(20).join('\n')}');
  }, timeout: const Timeout(Duration(hours: 2)));
}
