import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The word forms shown on the FreeDict tab came from Wiktionary, which
/// lists every part of speech a word has ever had. "aback" got the plural
/// "abacks" from an obsolete noun, "tall" got "talls", "church" got
/// "churched". vocab_pipeline/audit_forms.py now checks each form against
/// the learner dictionaries in the app; this keeps what it removed removed.
void main() {
  final full = jsonDecode(File('assets/word_full.json').readAsStringSync())
      as Map<String, dynamic>;
  Map<String, dynamic> forms(String w) =>
      ((full[w] as Map?)?['forms'] as Map?)?.cast<String, dynamic>() ?? {};

  // the parts of speech Cambridge and diki give each word as its own headword
  final pos = <String, Set<String>>{};
  Set<String> simple(String name) {
    final w = RegExp(r'[a-z]+').allMatches(name.toLowerCase()).map((m) => m[0]!).toSet();
    return {
      if (w.contains('noun') || w.contains('number')) 'noun',
      if (w.contains('verb')) 'verb',
      if (w.contains('adjective') || w.contains('determiner') || w.contains('predeterminer')) 'adj',
      if (w.contains('adverb')) 'adv',
    };
  }

  for (final f in Directory('assets/cambridge').listSync()) {
    (jsonDecode(File(f.path).readAsStringSync()) as Map).forEach((word, dicts) {
      for (final d in dicts as List) {
        if (d['source'] == 'collocation') continue;
        for (final e in d['entries'] as List) {
          final head = '${e['headword']}'.toLowerCase();
          final p = e['pos'];
          final names = p is List ? p.cast<String>() : [if (p is String) p];
          if (head.startsWith('$word ') && names.any((n) => n.contains('phrasal verb'))) {
            (pos[word] ??= {}).add('verb');
          } else if (head == word) {
            (pos[word] ??= {}).addAll(names.expand(simple));
          }
        }
      }
    });
  }
  const polish = {
    'rzeczownik': 'noun', 'nazwa własna': 'noun', 'liczebnik': 'noun',
    'czasownik': 'verb', 'phrasal verb': 'verb', 'przymiotnik': 'adj',
    'przysłówek': 'adv', 'określnik': 'adj',
  };
  for (final f in Directory('assets/diki').listSync()) {
    (jsonDecode(File(f.path).readAsStringSync()) as Map).forEach((word, sections) {
      for (final s in sections as List) {
        if (s['direction'] != 'en-pl') continue;
        for (final e in (s['entries'] as List?) ?? const []) {
          final heads = [for (final h in e['headwords'] as List) '${h['headword']}'.toLowerCase()];
          for (final part in e['partsOfSpeech'] as List) {
            if (heads.any((h) => h.startsWith('$word ')) && part['pos'] == 'phrasal verb') {
              (pos[word] ??= {}).add('verb');
            }
            if (heads.contains(word) && polish.containsKey(part['pos'])) {
              (pos[word] ??= {}).add(polish[part['pos']]!);
            }
          }
        }
      }
    });
  }

  test('the forms reported wrong stay gone, and the real ones stay', () {
    expect(forms('aback'), isEmpty);
    expect(forms('tall').containsKey('plural'), isFalse);
    expect(forms('simple').containsKey('plural'), isFalse);
    expect(forms('church').containsKey('past'), isFalse);
    expect(forms('union').containsKey('comparative'), isFalse);
    expect(forms('side').containsKey('comparative'), isFalse);
    expect(forms('include')['present_3s'], 'includes');
    expect(forms('include').containsKey('plural'), isFalse);
    expect(forms('two')['plural'], 'twos');
    expect(forms('hundred')['plural'], 'hundreds');
    expect(forms('italic')['plural'], 'italics');
    expect(forms('good')['comparative'], 'better');
    expect(forms('light')['past'], 'lit');
    expect(forms('ordinary')['comparative'], 'more ordinary');
  });

  test('no plural, past or comparison the learner dictionaries do not allow', () {
    const needs = {
      'plural': {'noun'},
      'past': {'verb'},
      'present_3s': {'verb'},
      'comparative': {'adj', 'adv'},
      'superlative': {'adj', 'adv'},
    };
    // read by hand and kept: real forms the dictionaries file elsewhere
    const kept = {
      'half-hour/plural', 'italic/plural', 'inlay/past', 'silhouette/past',
      'repute/past', 'pride/past', 'sculpture/past',
    };
    final wrong = <String>[];
    full.forEach((word, entry) {
      final known = pos[word];
      if (known == null) return; // neither dictionary has the word
      forms(word).forEach((kind, value) {
        final need = needs[kind];
        if (need == null || kept.contains('$word/$kind')) return;
        if (known.intersection(need).isEmpty) wrong.add('$word $kind $value');
      });
    });
    expect(wrong, isEmpty, reason: wrong.take(40).join('\n'));
  });
}
