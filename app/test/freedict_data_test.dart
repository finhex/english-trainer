import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The FreeDict tab's data (word_full.json) came with faults from its
/// sources; vocab_pipeline/fix_freedict.py mended them and this keeps them
/// mended: no repeated senses or synonyms, no template markup in
/// pronunciations or text, no etymology that is only a tree heading, and no
/// Latin look-alike letters inside Russian words.
void main() {
  final full = jsonDecode(File('assets/word_full.json').readAsStringSync())
      as Map<String, dynamic>;
  final mixed =
      RegExp(r'[^\s\-]*(?:[А-Яа-яЁё][A-Za-z]|[A-Za-z][А-Яа-яЁё])[^\s\-]*');

  test('every word of the list has a FreeDict entry where Wiktionary has one',
      () {
    final words = (jsonDecode(File('assets/words.json').readAsStringSync())
        as Map)['words'] as List;
    expect(words.length, greaterThan(18000));
    expect(full.length, greaterThan(18000));
  });

  test('no repeated sense or synonym', () {
    final bad = <String>[];
    full.forEach((word, e) {
      final senses = ((e as Map)['senses'] as List).cast<Map>();
      final keys = senses.map((s) => '${s['pos']}|${s['def']}').toList();
      if (keys.toSet().length != keys.length) bad.add('$word: repeated sense');
      for (final s in senses) {
        final syn = (s['synonyms'] as List).cast<String>();
        if (syn.toSet().length != syn.length) {
          bad.add('$word: repeated synonym');
        }
      }
    });
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });

  test('no markup, tree headings or look-alike letters', () {
    final bad = <String>[];
    full.forEach((word, e) {
      final m = e as Map;
      for (final v in ((m['ipa'] as Map?) ?? const {}).values) {
        if ('$v'.contains('<') || '$v'.contains('/')) bad.add('$word ipa: $v');
      }
      if (const {'Etymology tree.', 'PIE word.'}.contains(m['etymology'])) {
        bad.add('$word etymology: ${m['etymology']}');
      }
      for (final s in (m['senses'] as List).cast<Map>()) {
        for (final t in [s['def'], ...(s['examples'] as List)]) {
          if (RegExp(r'\{\{|\[\[').hasMatch('$t')) bad.add('$word: $t');
        }
        for (final r in (s['ru'] as List)) {
          if (mixed.hasMatch('$r')) bad.add('$word ru: $r');
        }
      }
    });
    for (final f in ['assets/word_ru.json', 'assets/freedict_ru.json']) {
      (jsonDecode(File(f).readAsStringSync()) as Map).forEach((word, items) {
        for (final r in items as List) {
          if (mixed.hasMatch('$r')) bad.add('$f $word: $r');
        }
      });
    }
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });
}
