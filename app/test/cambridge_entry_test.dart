import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:english_trainer/cambridge.dart';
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

  /// Each text in [v] with the key it sits under, and the path to it.
  void leaves(dynamic v, String key, String path,
      void Function(String key, String path, String text) visit) {
    if (v is Map) {
      v.forEach((k, x) => leaves(x, k as String, '$path.$k', visit));
    } else if (v is List) {
      for (final x in v) {
        leaves(x, key, '$path[]', visit);
      }
    } else if (v is String) {
      visit(key, path, v);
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
    leaves(data[word], '', '', (key, path, text) {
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
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CambridgeEntry(
              word: word,
              dictionaries: data[word]!,
              lang: 'en',
              onSpeak: (_) {},
              expandMore: true,
            ),
          ),
        ),
      ));
      final shown = tester
          .widgetList<RichText>(find.byType(RichText))
          .map((t) => t.text.toPlainText())
          .join('\n');
      leaves(data[word], '', '', (key, path, text) {
        final expected = switch (key) {
          'source' => text == 'collocation'
              ? 'Used together with'
              : cambridgeSources[text] ?? text,
          'region' => text.toUpperCase(),
          _ => text,
        };
        if (!shown.contains(expected)) {
          missing.add('$word $path: "$expected"');
        }
      });
    }
    expect(missing, isEmpty,
        reason: '${missing.length} texts not shown, e.g.\n'
            '${missing.take(20).join('\n')}');
  }, timeout: const Timeout(Duration(hours: 2)));
}
