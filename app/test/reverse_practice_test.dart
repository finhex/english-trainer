import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:english_trainer/models.dart';
import 'package:english_trainer/reverse_practice.dart';
import 'package:flutter_test/flutter_test.dart';

/// The reverse practice has no data of its own - every question is a course
/// item turned round at run time - so it is checked here against the real
/// content, all 11,504 items, rather than against a few hand-made ones.
void main() {
  final content =
      jsonDecode(File('assets/content.json').readAsStringSync()) as Map;
  final lessons = <List<PracticeItem>>[
    for (final l in (content['lessons'] as List))
      if (l['section'] == 'course')
        [
          for (final it in ((l['practices']?['sentence']?['items'] as List?) ??
              const []))
            PracticeItem.fromJson('sentence', it as Map<String, dynamic>),
        ],
  ];
  final items = [for (final l in lessons) ...l];
  final rng = Random(7);

  test('the course has items to turn round', () {
    expect(items.length, greaterThan(10000));
  });

  test('a known item becomes the same exercise, turned round', () {
    final lesson = lessons.firstWhere((l) =>
        l.any((i) => i.prompt == 'Он не будет посылать сообщение в 7 завтра.'));
    final it = lesson
        .firstWhere((i) => i.prompt == 'Он не будет посылать сообщение в 7 завтра.');
    final r = ReverseBuilder(lesson, 'ru').build(it, rng);
    expect(r.type, 'sentence');
    expect(r.prompt, "He won't be sending a message at 7 tomorrow.");
    expect(r.answer, it.prompt);
    expect(r.slots, [
      ['он'], ['не'], ['будет'], ['посылать'], ['сообщение'], ['в'], ['7'], ['завтра'],
    ]);
  });

  test('a word the lesson uses for this English is never offered as wrong', () {
    // lesson 22 says "working hard" as «упорно работали» and "working very
    // hard" as «работала очень напряжённо»; offering «упорно» beside
    // «напряжённо», and marking it wrong, is what was reported
    final lesson = lessons.firstWhere(
        (l) => l.any((i) => i.prompt.contains('работала очень напряжённо')));
    final it =
        lesson.firstWhere((i) => i.prompt.contains('работала очень напряжённо'));
    final b = ReverseBuilder(lesson, 'ru');
    for (var n = 0; n < 200; n++) {
      final r = b.build(it, Random(n));
      final i = r.slots.indexWhere((s) => s.contains('напряжённо'));
      expect(r.rows[i], isNot(contains('упорно')), reason: '${r.rows[i]}');
      // and other forms of the right word are still the decoys
      expect(r.rows[i].length, 4);
    }
  });

  test('in a Russian question -то and -нибудь are both right', () {
    final lesson = lessons
        .firstWhere((l) => l.any((i) => i.prompt == 'Он послал это кому-нибудь?'));
    final it = lesson.firstWhere((i) => i.prompt == 'Он послал это кому-нибудь?');
    final r = ReverseBuilder(lesson, 'ru').build(it, rng);
    final i = r.slots.indexWhere((s) => s.contains('кому-нибудь'));
    expect(r.slots[i], containsAll(['кому-нибудь', 'кому-то']));
    // a statement keeps its own: «Он послал это кому-то.»
    final told = lesson.firstWhere((i) => i.prompt == 'Он послал это кому-то.');
    final s = ReverseBuilder(lesson, 'ru').build(told, rng);
    expect(s.slots.firstWhere((x) => x.contains('кому-то')), ['кому-то']);
  });

  test('every row offers four words, the right one among them, none twice', () {
    for (final lesson in lessons) {
      final b = ReverseBuilder(lesson, 'ru');
      for (final it in lesson) {
        final r = b.build(it, rng);
        expect(r.rows.length, r.slots.length, reason: it.prompt);
        for (var i = 0; i < r.rows.length; i++) {
          final row = r.rows[i];
          expect(row.length, 4, reason: '${it.prompt} row $i: $row');
          expect(row, contains(r.slots[i].first), reason: it.prompt);
          expect(row.map((w) => w.toLowerCase()).toSet().length, row.length,
              reason: '${it.prompt} row $i repeats a word: $row');
        }
      }
    }
  });

  test('a decoy never repeats a word the sentence itself uses', () {
    for (final lesson in lessons) {
      final b = ReverseBuilder(lesson, 'ru');
      for (final it in lesson) {
        final r = b.build(it, rng);
        final own = {for (final w in r.tokens) w.toLowerCase()};
        for (var i = 0; i < r.rows.length; i++) {
          final right = r.slots[i].first.toLowerCase();
          for (final w in r.rows[i]) {
            if (w.toLowerCase() == right) continue;
            expect(own.contains(w.toLowerCase()), isFalse,
                reason: '${it.prompt}: "$w" is in the sentence');
          }
        }
      }
    }
  });

  test('every question is clean English and every tile is a bare word', () {
    for (final it in items) {
      expect(it.english.contains('/'), isFalse, reason: it.english);
      expect(it.english.contains('('), isFalse, reason: it.english);
      expect(RegExp(r'[А-Яа-яЁё]').hasMatch(it.english), isFalse,
          reason: it.english);
      for (final w in it.wordsFor('ru')) {
        expect(RegExp(r'^[,.;:!?"„”«»()–—-]|[,.;:!?"„”«»()–—-]$').hasMatch(w),
            isFalse,
            reason: '"$w" in ${it.prompt}');
      }
    }
  });

  test('lesson 1 rows give real alternatives, not random words', () {
    // "pronoun + verb" everywhere, so the first row should be pronouns
    final lesson = lessons.first;
    final b = ReverseBuilder(lesson, 'ru');
    final pronouns = {'я', 'ты', 'он', 'она', 'оно', 'мы', 'вы', 'они'};
    var hits = 0, total = 0;
    for (final it in lesson.where((i) => i.wordsFor('ru').length == 2)) {
      final row = b.build(it, rng).rows.first;
      if (!pronouns.contains(row.firstWhere((w) => pronouns.contains(w),
          orElse: () => ''))) {
        continue;
      }
      total++;
      if (row.every(pronouns.contains)) hits++;
    }
    expect(total, greaterThan(100));
    expect(hits / total, greaterThan(0.9),
        reason: 'only $hits of $total first rows were all pronouns');
  });
}
