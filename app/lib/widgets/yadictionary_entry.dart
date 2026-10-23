import 'package:flutter/material.dart';

import '../cambridge_text.dart' show cleanText;
import '../ru_dict_text.dart';
import '../strings.dart';
import 'chosen_size.dart';
import 'ru_dict_parts.dart';
import 'whole_words.dart';

/// Everything the Yandex Dictionary data has for one word: its entries -
/// headword, transcription, part of speech, and translations each with the
/// English words that mean the same - the machine translation, synonyms,
/// antonyms and related words, the conjugation or declension tables, and
/// example sentences with where they come from.
///
/// Labels are in the app's language with nothing abbreviated
/// (ru_dict_text.dart); the translations and examples stay as the
/// dictionary wrote them. The long lists fold, and are only built when
/// opened.
///
/// Nothing in the data is left out: test/yadictionary_entry_test.dart draws
/// entries with everything open and checks that every value is on screen.
class YaDictionaryEntry extends StatelessWidget {
  final String word;
  final List<Map<String, dynamic>> entries;
  final String lang;
  final void Function(String text) onSpeak;
  final void Function(String word)? onOpenWord;
  final bool Function(String word) canOpen;
  final Color? Function(String pos) posColor;
  final bool expandAll;

  const YaDictionaryEntry({
    super.key,
    required this.word,
    required this.entries,
    required this.lang,
    required this.onSpeak,
    this.onOpenWord,
    this.canOpen = _never,
    this.posColor = _noColor,
    this.expandAll = false,
  });

  static bool _never(String _) => false;
  static Color? _noColor(String _) => null;

  @override
  Widget build(BuildContext context) {
    final p = DictParts(context,
        lang: lang,
        expandAll: expandAll,
        onSpeak: onSpeak,
        onOpenWord: onOpenWord,
        canOpen: canOpen,
        posColor: posColor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final e in entries) _word(p, e)],
    );
  }

  Widget _word(DictParts p, Map<String, dynamic> e) {
    final entries = dictMaps(e['entries']);
    final examples = dictMaps(e['examples']);
    final tables = dictMaps(e['forms']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var k = 0; k < entries.length; k++) ...[
          if (k > 0) const Divider(height: 20),
          _entry(p, entries[k]),
        ],
        if (e['machineTranslation'] is String)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                '${tr(lang, 'ya_machine')}: '
                '${cleanText(e['machineTranslation'] as String)}',
                style: TextStyle(color: p.scheme.primary)),
          ),
        for (final r in dictMaps(e['related'])) ...[
          p.label(ruDictRelated(lang, (r['type'] as String?) ?? '')),
          p.chips(dictStrs(r['words'])),
        ],
        for (final t in tables) _table(p, t),
        if (examples.isNotEmpty)
          p.fold(tr(lang, 'wh_examples'), examples.length,
              () => [for (final x in examples) p.example(x)]),
      ],
    );
  }

  Widget _entry(DictParts p, Map<String, dynamic> x) {
    final head = cleanText((x['headword'] as String?) ?? '');
    final meanings = dictMaps(x['meanings']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Text(head,
                style: p.theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
            if (x['transcription'] is String)
              Text.rich(TextSpan(
                  children: unbrokenSpans(
                      '/${cleanText(x['transcription'] as String)}/',
                      TextStyle(color: p.hint, fontSize: 15)))),
            if (head.isNotEmpty)
              InkWell(
                onTap: () => onSpeak(head),
                child: TextSizedIcon(Icons.volume_up, size: 18, color: p.hint),
              ),
          ],
        ),
        if (x['pos'] is String) p.posTitle(x['pos'] as String),
        for (var k = 0; k < meanings.length; k++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${k + 1}. ',
                  style: TextStyle(color: p.hint, fontWeight: FontWeight.w600)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        cleanText(
                            dictStrs(meanings[k]['translations']).join(', ')),
                        style: TextStyle(
                            color: p.scheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15.5)),
                    if (dictStrs(meanings[k]['english']).isNotEmpty)
                      Text(_english(dictStrs(meanings[k]['english'])),
                          style: TextStyle(color: p.hint)),
                  ],
                ),
              ),
            ]),
          ),
      ],
    );
  }

  /// The English words of a meaning. The source split "produce, carry" at
  /// the space, so a word already ending in a comma is not given another.
  static String _english(List<String> words) {
    final b = StringBuffer();
    for (var k = 0; k < words.length; k++) {
      if (k > 0) b.write(words[k - 1].endsWith(',') ? ' ' : ', ');
      b.write(words[k]);
    }
    return cleanText(b.toString());
  }

  /// A conjugation or declension table: its title (and tense), then a row
  /// per tense or case - its name, when it is used, and its forms.
  Widget _table(DictParts p, Map<String, dynamic> t) {
    final title = ruDictTable(lang, (t['type'] as String?) ?? '');
    final tense = t['tense'] is String
        ? ' · ${ruDictTable(lang, t['tense'] as String)}'
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        p.label('$title$tense'),
        for (final f in dictMaps(t['forms']))
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 2),
            child: Text(cleanText((f['form'] as String?) ?? ''),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        for (final r in dictMaps(t['rows']))
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    if (r['name'] is String)
                      Text('${ruDictFormLabel(lang, r['name'] as String)}:',
                          style: TextStyle(
                              color: p.hint, fontWeight: FontWeight.w600)),
                    for (final x in dictMaps(r['forms']))
                      Text.rich(TextSpan(children: [
                        if (x['label'] is String)
                          TextSpan(
                              text:
                                  '${ruDictFormLabel(lang, x['label'] as String)} ',
                              style: TextStyle(color: p.hint, fontSize: 12.5)),
                        TextSpan(
                            text: cleanText((x['form'] as String?) ?? ''),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ])),
                  ],
                ),
                if (r['note'] is String)
                  Text(ruDictUsedWith(lang, r['note'] as String),
                      style: TextStyle(color: p.hint, fontSize: 12.5)),
              ],
            ),
          ),
      ],
    );
  }
}
