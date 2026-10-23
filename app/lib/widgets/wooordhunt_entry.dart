import 'package:flutter/material.dart';

import '../cambridge_text.dart' show cleanText;
import '../ru_dict_text.dart';
import '../strings.dart';
import 'ru_dict_parts.dart';
import 'whole_words.dart';

/// Everything the WooordHunt data has for one word: its transcriptions and
/// how common it is, what it is a form of, the Russian translation and
/// meanings by part of speech with examples, then phrases, examples, idioms,
/// phrasal verbs, related words, word forms and song lines, and last the
/// English meanings WooordHunt takes from WordNet and Wiktionary.
///
/// Labels are in the app's language with nothing abbreviated
/// (ru_dict_text.dart); the translations and examples stay as WooordHunt
/// wrote them. The long lists fold, and are only built when opened.
///
/// Nothing in the data is left out: test/wooordhunt_entry_test.dart draws
/// entries with everything open and checks that every value is on screen.
class WooordHuntEntry extends StatelessWidget {
  final String word;
  final List<Map<String, dynamic>> entries;
  final String lang;
  final void Function(String text) onSpeak;
  final void Function(String word)? onOpenWord;
  final bool Function(String word) canOpen;
  final Color? Function(String pos) posColor;
  final bool expandAll;

  const WooordHuntEntry({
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
      children: [for (final e in entries) _entry(p, e)],
    );
  }

  Widget _entry(DictParts p, Map<String, dynamic> e) {
    final ru = (e['russian'] as Map?)?.cast<String, dynamic>() ?? const {};
    final en = (e['english'] as Map?)?.cast<String, dynamic>() ?? const {};
    final transcriptions = dictMaps(e['transcriptions']);
    final phrases = dictMaps(ru['phrases']);
    final examples = dictMaps(ru['examples']);
    final untranslated = dictMaps(ru['untranslatedExamples']);
    final idioms = dictMaps(ru['idioms']);
    final phrasal = dictMaps(ru['phrasalVerbs']);
    final related = dictMaps(ru['relatedWords']);
    final byWord = dictMaps(ru['wordByWord']);
    final songs = dictMaps(ru['songs']);
    final forms = dictMaps(ru['wordForms']);
    final englishPos = dictMaps(en['partsOfSpeech']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (transcriptions.isNotEmpty || e['frequencyRank'] is int)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final t in transcriptions) _transcription(p, t),
              if (e['frequencyRank'] is int)
                p.tag(
                    tr(lang, 'wh_frequency')
                        .replaceAll('{n}', '${e['frequencyRank']}'),
                    bg: p.scheme.primaryContainer,
                    fg: p.scheme.onPrimaryContainer),
            ],
          ),
        for (final f in dictMaps(e['formOf']))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: '${ruDictFormOf(lang, (f['note'] as String?) ?? '')}: ',
                  style: TextStyle(color: p.hint)),
              TextSpan(
                  text: cleanText((f['word'] as String?) ?? ''),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ])),
          ),
        if (ru['summary'] is String)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(cleanText(ru['summary'] as String),
                style: p.theme.textTheme.titleMedium?.copyWith(
                    color: p.scheme.primary, fontWeight: FontWeight.w600)),
          ),
        if (ru['aiTranslation'] is String)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                '${tr(lang, 'wh_ai_translation')}: '
                '${cleanText(ru['aiTranslation'] as String)}',
                style: TextStyle(color: p.scheme.primary)),
          ),
        if (ru['formsNote'] is String) p.note(ru['formsNote'] as String),
        if (ru['pronunciationNote'] is String)
          p.note(ru['pronunciationNote'] as String),
        for (final pos in dictMaps(ru['partsOfSpeech'])) _partOfSpeech(p, pos),
        if (forms.isNotEmpty) ...[
          p.label(tr(lang, 'wh_word_forms')),
          for (final f in forms) _forms(p, f),
        ],
        if (dictStrs(ru['otherForms']).isNotEmpty) ...[
          p.label(tr(lang, 'wh_other_forms')),
          p.chips(dictStrs(ru['otherForms'])),
        ],
        if (phrasal.isNotEmpty)
          p.fold(
              tr(lang, 'wh_phrasal_verbs'),
              phrasal.length,
              () => [
                    for (final x in phrasal) p.pair(x['word'], x['translation'])
                  ]),
        if (idioms.isNotEmpty)
          p.fold(
              tr(lang, 'wh_idioms'),
              idioms.length,
              () => [
                    for (final x in idioms)
                      p.pair(x['phrase'], x['translation'])
                  ]),
        if (phrases.isNotEmpty)
          p.fold(
              tr(lang, 'wh_phrases'),
              phrases.length,
              () => [
                    for (final x in phrases)
                      p.pair(x['phrase'], x['translation'])
                  ]),
        if (examples.isNotEmpty)
          p.fold(tr(lang, 'wh_examples'), examples.length,
              () => [for (final x in examples) p.example(x)]),
        if (untranslated.isNotEmpty)
          p.fold(tr(lang, 'wh_untranslated'), untranslated.length,
              () => [for (final x in untranslated) p.example(x)]),
        if (related.isNotEmpty)
          p.fold(
              tr(lang, 'wh_related'),
              related.length,
              () => [
                    for (final x in related) p.pair(x['word'], x['translation'])
                  ]),
        if (byWord.isNotEmpty)
          p.fold(
              tr(lang, 'wh_word_by_word'),
              byWord.length,
              () => [
                    for (final x in byWord) p.pair(x['word'], x['translation'])
                  ]),
        if (songs.isNotEmpty)
          p.fold(tr(lang, 'wh_songs'), songs.length,
              () => [for (final x in songs) p.example(x)]),
        if (englishPos.isNotEmpty)
          p.fold(
              '${tr(lang, 'wh_english')}'
              '${en['source'] is String ? ' · ${en['source']}' : ''}',
              englishPos.length,
              () => [for (final pos in englishPos) _partOfSpeech(p, pos)]),
      ],
    );
  }

  Widget _transcription(DictParts p, Map<String, dynamic> t) {
    final region = (t['region'] as String?) ?? '';
    final variant = t['variant'] as String?;
    return Text.rich(TextSpan(children: [
      TextSpan(
          text: '${ruDictRegion(lang, region)}'
              '${variant != null ? ', ${ruDictRegion(lang, variant)}' : ''} ',
          style: TextStyle(
              color: p.scheme.primary,
              fontWeight: FontWeight.bold,
              fontSize: 12)),
      TextSpan(
          children: unbrokenSpans('/${cleanText((t['ipa'] as String?) ?? '')}/',
              TextStyle(color: p.hint, fontSize: 15))),
    ]));
  }

  /// A part of speech and its meanings. A meaning's own part of speech is
  /// shown only where it differs from the heading's.
  Widget _partOfSpeech(DictParts p, Map<String, dynamic> pos) {
    final title = (pos['pos'] as String?) ?? '';
    final meanings = dictMaps(pos['meanings']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty) p.posTitle(title),
        for (var k = 0; k < meanings.length; k++)
          _meaning(p, meanings[k], '${k + 1}.', ruDictPos(lang, title)),
      ],
    );
  }

  Widget _meaning(
      DictParts p, Map<String, dynamic> m, String number, String heading) {
    final code = m['posCode'] as String?;
    final inner = dictMaps(m['meanings']);
    final synonyms = dictStrs(m['synonyms']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$number ',
                style: TextStyle(color: p.hint, fontWeight: FontWeight.w600)),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  if (m['meaning'] is String)
                    Text(cleanText(m['meaning'] as String),
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15)),
                  if (code != null && ruDictPos(lang, code) != heading)
                    p.tag(ruDictPos(lang, code)),
                ],
              ),
            ),
          ]),
          if (synonyms.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 2),
              child: Text(
                  '${tr(lang, 'ya_synonyms')}: ${cleanText(synonyms.join(', '))}',
                  style: TextStyle(color: p.hint, fontSize: 13)),
            ),
          for (final x in dictMaps(m['examples'])) p.example(x),
          if (inner.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var k = 0; k < inner.length; k++)
                    _meaning(p, inner[k],
                        '${String.fromCharCode(97 + k % 26)})', heading),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _forms(DictParts p, Map<String, dynamic> f) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 2,
          children: [
            if (f['pos'] is String)
              Text('${ruDictPos(lang, f['pos'] as String)}:',
                  style: TextStyle(color: p.hint, fontWeight: FontWeight.w600)),
            for (final x in dictMaps(f['forms']))
              Text.rich(TextSpan(children: [
                if (x['label'] is String)
                  TextSpan(
                      text: '${ruDictFormLabel(lang, x['label'] as String)} ',
                      style: TextStyle(color: p.hint, fontSize: 12.5)),
                TextSpan(
                    text: cleanText((x['form'] as String?) ?? ''),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ])),
          ],
        ),
      );
}
