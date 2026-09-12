import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/cambridge_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every grammar code, label, subject, form and variant in the Cambridge data
/// goes through cambridge_text.dart and must come out in full words, with
/// nothing of the original lost.
void main() {
  final values = <String, Set<String>>{};
  void walk(dynamic v, String key) {
    if (v is Map) {
      v.forEach((k, x) => walk(x, k as String));
    } else if (v is List) {
      for (final x in v) {
        walk(x, key);
      }
    } else if (v is String) {
      (values[key] ??= {}).add(v);
    }
  }

  for (final f in Directory('assets/cambridge').listSync()) {
    walk(jsonDecode(File(f.path).readAsStringSync()), '');
  }

  // what counts as shorthand once a text is shown
  final short = RegExp(r'\b(UK|US|Uk|Br|Cdn|Aus|infml|fml)\b|\besp\.|'
      r'\b(uk|us)\s*(/|$)|\||mainlyU|alsoU|informalU|specalized');

  /// The words of [s], lower-cased, leaving out the shorthand itself.
  Set<String> words(String s) => {
        for (final m in RegExp(r"[A-Za-z’']+").allMatches(s))
          m[0]!.toLowerCase()
      }..removeAll({
          'uk', 'us', 'br', 'cdn', 'aus', 'infml', 'fml', 'esp',
          'mainlyuk', 'mainlyus', 'alsouk', 'alsous', 'informaluk',
          'specalized',
        });

  test('there are grammar codes, labels, subjects and forms to check', () {
    expect(values['grammar']!.length, greaterThan(200));
    expect(values['labels']!.length, greaterThan(300));
    expect(values['domains']!.length, greaterThan(80));
    expect(values['inflections']!.length, greaterThan(1000));
    expect(values['variants']!.length, greaterThan(1000));
  });

  test('every grammar code is in words, in all three languages', () {
    final codes = {
      ...values['grammar']!,
      ...values['labels']!.where((l) => RegExp(r'^[CITUSL]( or [CITUSL])*$').hasMatch(l)),
      ...values['pos']!.where((p) => RegExp(r'^[CITUSL]$').hasMatch(p)),
    };
    final unknown = [for (final c in codes) if (!grammarKnown(c)) c];
    expect(unknown, isEmpty, reason: unknown.join('\n'));
    for (final c in codes) {
      for (final lang in ['en', 'ru', 'pl']) {
        final t = grammarText(lang, c);
        expect(t.contains('['), isFalse, reason: '$lang $c -> $t');
        expect(RegExp(r'\b[CITUSL]\b').hasMatch(t), isFalse,
            reason: '$lang $c -> $t');
      }
    }
    expect(grammarText('en', '[ C or U ]'), 'countable or uncountable');
    expect(grammarText('ru', '[ T usually passive ]'),
        'с дополнением обычно в пассиве');
  });

  test('no label, subject, form or variant keeps its shorthand', () {
    final left = [
      for (final l in values['labels']!)
        if (short.hasMatch(labelText('en', l))) 'label $l -> ${labelText('en', l)}',
      for (final d in values['domains']!)
        if (short.hasMatch(domainText(d)) ||
            RegExp(r'\b[A-Z]{2,}\b').hasMatch(domainText(d)))
          'domain $d -> ${domainText(d)}',
      for (final x in values['inflections']!)
        if (short.hasMatch(inflectionText(x)) || inflectionText(x).contains('['))
          'form $x -> ${inflectionText(x)}',
      for (final v in values['variants']!)
        if (short.hasMatch(variantText(v)) || variantText(v).contains('['))
          'variant $v -> ${variantText(v)}',
    ];
    expect(left, isEmpty, reason: left.take(30).join('\n'));
  });

  test('only half-labels are hidden', () {
    final hidden = values['labels']!.where(danglingLabel).toList()..sort();
    final kept = values['labels']!.where((l) => !danglingLabel(l)).toList();
    // every hidden label names something that is not there
    for (final l in hidden) {
      expect(
          RegExp(r'\balso\b|also[A-Z]|(^|\s)(or|for|of)$|plural|symbol|'
                  r'comparative|superlative|tense|participle|abbreviation|'
                  r'short form|female|male|^usually$|^often$|^before ')
              .hasMatch(l),
          isTrue,
          reason: l);
    }
    // and the register and region labels stay
    for (final l in ['formal', 'informal', 'UK', 'US', 'specialized',
        'disapproving', 'literary', 'old-fashioned', 'mainly UK', 'slang']) {
      expect(kept, contains(l));
    }
    printOnFailure(hidden.join(' | '));
  });

  test('spelling out loses no word', () {
    final lost = <String>[];
    void check(String kind, String raw, String shown) {
      // a grammar code inside is checked as a code, above
      final gone = words(raw.replaceAll(RegExp(r'\[[^\]]*\]'), ''))
          .difference(words(shown));
      if (gone.isNotEmpty) lost.add('$kind "$raw" -> "$shown" lost $gone');
    }

    for (final l in values['labels']!) {
      if (!RegExp(r'^[CITUSL]( or [CITUSL])*$').hasMatch(l) && !danglingLabel(l)) {
        check('label', l, labelText('en', l));
      }
    }
    for (final x in values['inflections']!) {
      check('form', x, inflectionText(x));
    }
    for (final v in values['variants']!) {
      check('variant', v, variantText(v));
    }
    for (final d in values['domains']!) {
      if (!{'HR', 'IT'}.contains(d)) check('domain', d, domainText(d));
    }
    expect(lost, isEmpty, reason: lost.take(30).join('\n'));
  });
}
