import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/diki_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every label in the diki data - part of speech, grammar, register,
/// variety, form, reference, subject, direction, "+N znaczeń", collocation
/// strength - must have full words in English, Russian and Polish.
void main() {
  // key -> values, keeping grammar labels (under a "code") apart from form
  // labels, and form groups (beside "forms") apart from reference types
  final values = <String, Set<String>>{};
  void walk(dynamic v, String key, Map parent) {
    if (v is Map) {
      v.forEach((k, x) => walk(x, k as String, v));
    } else if (v is List) {
      for (final x in v) {
        walk(x, key, parent);
      }
    } else if (v is String) {
      final kind = switch (key) {
        'label' when parent.containsKey('code') => 'grammarLabel',
        'type' when parent.containsKey('forms') => 'formsType',
        'type' => 'refType',
        _ => key,
      };
      (values[kind] ??= {}).add(v);
    }
  }

  for (final f in Directory('assets/diki').listSync()) {
    walk(jsonDecode(File(f.path).readAsStringSync()), '', const {});
  }

  test('every label in the data has words', () {
    final unknown = <String>[];
    for (final key in [
      'pos', 'register', 'variety', 'label', 'code', 'categories',
      'direction', 'moreMeanings', 'strength',
    ]) {
      for (final v in values[key]!) {
        if (!dikiKnown(key, v)) unknown.add('$key: $v');
      }
    }
    for (final v in [...values['formsType']!, ...values['refType']!]) {
      if (!dikiKnown('type', v)) unknown.add('type: $v');
    }
    expect(unknown, isEmpty, reason: unknown.join('\n'));
  });

  test('no shorthand is left in any language', () {
    final short = RegExp(r'\b(BrE|AmE|ScoE|AusE|NZE|AAVE|SAE|CanE|IrlE)\b|'
        r'^\+\d|%2F|\bHR\b|\bсм\.');
    final left = <String>[];
    for (final lang in ['en', 'ru', 'pl']) {
      for (final v in values['variety']!) {
        if (short.hasMatch(dikiVariety(lang, v))) left.add('$lang $v');
      }
      for (final v in values['label']!) {
        if (short.hasMatch(dikiFormLabel(lang, v))) left.add('$lang $v');
      }
      for (final v in values['moreMeanings']!) {
        if (short.hasMatch(dikiMoreMeanings(lang, v))) left.add('$lang $v');
      }
      for (final v in values['code']!) {
        if (short.hasMatch(dikiGrammar(lang, v, ''))) left.add('$lang $v');
      }
      for (final v in values['categories']!) {
        if (short.hasMatch(dikiCategory(lang, v))) left.add('$lang $v');
      }
      for (final v in values['refType']!) {
        if (short.hasMatch(dikiRefType(lang, v))) left.add('$lang $v');
      }
      for (final v in values['strength']!) {
        if (dikiStrength(lang, v).contains('|')) left.add('$lang $v');
      }
    }
    expect(left, isEmpty, reason: left.join('\n'));
  });

  test('the spelled-out forms read right', () {
    expect(dikiMoreMeanings('en', '+1 znaczenie'), '1 more meaning');
    expect(dikiMoreMeanings('ru', '+5 znaczeń'), 'ещё 5 значений');
    expect(dikiMoreMeanings('ru', '+2 znaczenia'), 'ещё 2 значения');
    expect(dikiMoreMeanings('pl', '+2 znaczenia'), 'jeszcze 2 znaczenia');
    expect(dikiFormLabel('en', 'past tense (AmE)'),
        'past tense (American English)');
    expect(dikiGrammar('en', 'TRANSITIVE%2FINTRANSITIVE', 'przechodni/nieprzechodni'),
        'with or without an object');
    expect(dikiGrammar('pl', 'COUNTABLE', 'policzalny'), 'policzalny');
    expect(
        dikiStrength('en',
            'Luźna kolokacja | Siła kolokacji: 13% | Wystąpień w różnych zdaniach: 119'),
        'Loose collocation · strength 13% · found in 119 different sentences');
  });
}
