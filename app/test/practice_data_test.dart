import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/models.dart';
import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:flutter_test/flutter_test.dart';

/// The course sentences are corrected by content_pipeline/course_practice.py,
/// which moves, adds and removes tiles. These check every item, all 11,504,
/// for what such an edit can break: a right word no row offers, a row with a
/// blank or a repeated tile, or an answer the exercise would not accept.
void main() {
  final content =
      jsonDecode(File('assets/content.json').readAsStringSync()) as Map;
  final items = [
    for (final l in (content['lessons'] as List))
      if (l['section'] == 'course')
        for (final it in ((l['practices']?['sentence']?['items'] as List?) ??
            const []))
          PracticeItem.fromJson('sentence', it as Map<String, dynamic>),
  ];

  test('every right word is offered in a row, in order', () {
    final bad = <String>[];
    for (final it in items) {
      var r = 0;
      for (final slot in it.slots) {
        final words = slot.where((w) => w.isNotEmpty);
        while (r < it.rows.length && !words.every(it.rows[r].contains)) {
          r++;
        }
        if (r == it.rows.length) {
          bad.add('${it.prompt} | $slot');
          break;
        }
        r++;
      }
    }
    expect(bad, isEmpty);
  });

  test('no row has a blank or a repeated tile', () {
    final bad = [
      for (final it in items)
        for (final row in it.rows)
          if (row.contains('') || row.toSet().length != row.length)
            '${it.prompt} | $row',
    ];
    expect(bad, isEmpty);
  });

  test('the tiles of the answer are its positions, and are marked right', () {
    final bad = <String>[];
    for (final it in items) {
      final first = [
        for (final s in it.slots)
          if (s.isNotEmpty && s.first.isNotEmpty) s.first
      ];
      if (first.join('|') != it.tokens.join('|') ||
          markTiles(it.slots, it.tokens).contains(false)) {
        bad.add('${it.prompt} | ${it.tokens}');
      }
    }
    expect(bad, isEmpty);
  });

  test('reported sentences stay corrected', () {
    PracticeItem find(String prompt) =>
        items.firstWhere((i) => i.prompt == prompt);
    // a finished action is perfective: "They made" is «Они сделали»
    expect(items.any((i) => i.prompt == 'Они делали?'), isFalse);
    expect(find('Они сделали это?').answer, 'did they make / do it?');
    // ё is written
    expect(find('Он возьмёт это?').answer, 'will he take it?');
    // "put" cannot end an English sentence: the drill says what is put
    expect(find('Ей не хочется класть это.').answer,
        "she doesn't want to put it.");
    expect(items.any((i) => i.prompt == 'Ей не хочется класть.'), isFalse);
    // a yes/no question takes "somebody" as well as "anybody": both are
    // English, and neither «кто-нибудь» nor "ktoś" says which is meant
    final understood = find('Кто-нибудь понял тебя?');
    expect(understood.slots[1], containsAll(['anybody', 'somebody']));
    expect(markTiles(understood.slots, ['did', 'somebody', 'understand', 'you']),
        everyElement(isTrue));
    // a negative does not: "I didn't see somebody" is another sentence
    expect(items.where((i) => i.answer.contains("n't") &&
        i.slots.any((s) => s.contains('anybody') && s.contains('somebody'))),
        isEmpty);
    // "one/ones" for a repeated noun is what lesson 6 teaches, and the
    // sentences drill it; «булочки» are buns, not cookies
    expect(find('Эти апельсины не свежее тех.').tokens,
        ['these', 'oranges', "aren't", 'fresher', 'than', 'those', 'ones']);
    expect(find('Эти булочки большие?').answer, 'are these buns big?');
  });
}
