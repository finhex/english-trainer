import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// The reverse practice has no data of its own - every question is a course
/// item turned round at run time - so it is checked here against the real
/// content, all 11,504 items, rather than against a few hand-made ones.
void main() {
  final content =
      jsonDecode(File('assets/content.json').readAsStringSync()) as Map;
  final items = <PracticeItem>[
    for (final l in (content['lessons'] as List))
      if (l['section'] == 'course')
        for (final it in ((l['practices']?['sentence']?['items'] as List?) ??
            const []))
          PracticeItem.fromJson('sentence', it as Map<String, dynamic>),
  ];

  test('the course has items to turn round', () {
    expect(items.length, greaterThan(10000));
  });

  test('a known item reverses cleanly', () {
    final it = items.firstWhere((i) => i.prompt == 'Он не будет посылать сообщение в 7 завтра.');
    final r = it.reversed('ru', decoys: const ['кот', 'дом']);
    expect(r.prompt, "He won't be sending a message at 7 tomorrow.");
    expect(r.tokens, ['он', 'не', 'будет', 'посылать', 'сообщение', 'в', '7', 'завтра']);
    expect(r.distractors, ['кот', 'дом']);
    expect(r.answer, it.prompt);
  });

  test('every item gives an English question and a non-empty answer', () {
    for (final it in items) {
      final r = it.reversed('ru');
      expect(r.prompt.trim(), isNotEmpty, reason: it.prompt);
      expect(r.tokens, isNotEmpty, reason: it.prompt);
      expect(r.prompt.contains('/'), isFalse, reason: r.prompt);
      expect(RegExp(r'[(]').hasMatch(r.prompt), isFalse, reason: r.prompt);
    }
  });

  test('tiles carry no punctuation and no Cyrillic question left English', () {
    for (final it in items) {
      for (final w in it.wordsFor('ru')) {
        expect(RegExp(r'^[,.;:!?"„”«»()–—-]|[,.;:!?"„”«»()–—-]$').hasMatch(w),
            isFalse,
            reason: '"$w" in ${it.prompt}');
      }
      expect(RegExp(r'[А-Яа-яЁё]').hasMatch(it.english), isFalse,
          reason: it.english);
    }
  });

  test('the first tile is not capitalised unless the English starts with a name', () {
    final plain = items.firstWhere((i) => i.tokens.isNotEmpty && i.tokens.first == 'he');
    expect(plain.wordsFor('ru').first, plain.wordsFor('ru').first.toLowerCase());
    final named = items.where((i) =>
        i.tokens.isNotEmpty &&
        i.tokens.first.length > 1 &&
        i.tokens.first[0] == i.tokens.first[0].toUpperCase() &&
        i.tokens.first[0] != i.tokens.first[0].toLowerCase() &&
        !i.tokens.first.startsWith('I'));
    for (final it in named.take(50)) {
      final first = it.wordsFor('ru').first;
      expect(first[0], first[0].toUpperCase(), reason: it.prompt);
    }
  });

  test('a decoy that is already in the answer is not added twice', () {
    final it = items.firstWhere((i) => i.prompt == 'Он не будет посылать сообщение в 7 завтра.');
    final r = it.reversed('ru', decoys: const ['Он', 'кот']);
    expect(r.distractors, ['кот']);
  });
}
