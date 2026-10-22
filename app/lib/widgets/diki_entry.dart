import 'dart:convert';

import 'package:flutter/material.dart';

import '../cambridge_text.dart' show cleanText;
import '../diki_text.dart';
import '../strings.dart';
import 'copyable.dart';
import 'chosen_size.dart';

/// Everything the diki.pl data has for one word, laid out as diki lays it
/// out: English → Polish (and, for some words, Polish → English), each with
/// its entries - headwords, parts of speech, forms, conjugation, meanings
/// with translations, examples, notes and references - then collocations,
/// related phrases, similar words and "see also".
///
/// Labels are in the app's language with nothing abbreviated
/// (diki_text.dart); the translations, examples and notes stay as diki wrote
/// them. The long lists fold, and are only built when opened.
///
/// Nothing in the data is left out: test/diki_entry_test.dart draws every
/// section of an entry with everything open and checks that every value in
/// it is on the screen.
class DikiEntry extends StatefulWidget {
  final String word;
  final List<Map<String, dynamic>> sections;
  final String lang;
  final void Function(String text) onSpeak;
  final void Function(String word)? onOpenWord;
  final bool Function(String word) canOpen;
  final Color? Function(String pos) posColor;
  final int? initialSection;
  final bool expandAll;

  const DikiEntry({
    super.key,
    required this.word,
    required this.sections,
    required this.lang,
    required this.onSpeak,
    this.onOpenWord,
    this.canOpen = _never,
    this.posColor = _noColor,
    this.initialSection,
    this.expandAll = false,
  });

  static bool _never(String _) => false;
  static Color? _noColor(String _) => null;

  @override
  State<DikiEntry> createState() => _DikiEntryState();
}

class _DikiEntryState extends State<DikiEntry> {
  late int _index = widget.initialSection ?? 0;

  @override
  void didUpdateWidget(DikiEntry old) {
    super.didUpdateWidget(old);
    if (old.word != widget.word ||
        old.initialSection != widget.initialSection) {
      _index = widget.initialSection ?? 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget.sections;
    if (sections.isEmpty) return const SizedBox.shrink();
    final i = _index.clamp(0, sections.length - 1);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var k = 0; k < sections.length; k++)
            ChoiceChip(
              label: Text(dikiDirection(
                  widget.lang, (sections[k]['direction'] as String?) ?? '')),
              selected: k == i,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              labelStyle: TextStyle(
                  fontSize: 13,
                  color: k == i ? scheme.onSecondaryContainer : null),
              onSelected: (_) => setState(() => _index = k),
            ),
        ]),
        const SizedBox(height: 10),
        _Section(
            key: ValueKey('${widget.word}/$i'),
            entry: widget,
            data: sections[i]),
      ],
    );
  }
}

List<String> _strs(dynamic v) => v is List
    ? [
        for (final x in v)
          if (x is String) x
      ]
    : v is String
        ? [v]
        : const [];

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [
        for (final x in v)
          if (x is Map) x.cast<String, dynamic>()
      ]
    : const [];

/// [_maps] without the repeats the source sometimes has.
List<Map<String, dynamic>> _unique(dynamic v) {
  final seen = <String>{};
  return [
    for (final m in _maps(v))
      if (seen.add(jsonEncode(m))) m
  ];
}

class _Section extends StatelessWidget {
  final DikiEntry entry;
  final Map<String, dynamic> data;
  const _Section({super.key, required this.entry, required this.data});

  @override
  Widget build(BuildContext context) {
    final p = _Parts(context, entry);
    final entries = _maps(data['entries']);
    final collocationEntries = _maps(data['collocationEntries']);
    final collocations = _maps(data['collocations']);
    final related = _unique(data['relatedPhrases']);
    final similar = _unique(data['similar']);
    final seeAlso = _unique(data['seeAlso']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var k = 0; k < entries.length; k++) ...[
          if (k > 0) const Divider(height: 24),
          p.headwordEntry(entries[k]),
        ],
        for (final c in collocationEntries) p.collocationEntry(c),
        if (collocations.isNotEmpty) ...[
          p.label('diki_collocations'),
          for (final g in collocations) p.collocationGroup(g),
        ],
        if (related.isNotEmpty)
          p.fold('diki_related', related.length,
              () => [for (final r in related) p.phrase(r)]),
        if (similar.isNotEmpty)
          p.fold('diki_similar', similar.length,
              () => [for (final r in similar) p.phrase(r)]),
        if (seeAlso.isNotEmpty)
          p.fold(
              'diki_see_also',
              seeAlso.length,
              () => [
                    for (final r in seeAlso)
                      p.pair(r['phrase'], r['translation'])
                  ]),
      ],
    );
  }
}

class _Parts {
  final BuildContext context;
  final DikiEntry entry;
  _Parts(this.context, this.entry);

  ThemeData get theme => Theme.of(context);
  ColorScheme get scheme => theme.colorScheme;
  Color get hint => theme.hintColor;
  String get lang => entry.lang;

  Widget label(String key, {String suffix = ''}) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text('${tr(lang, key)}$suffix',
            style: theme.textTheme.labelMedium?.copyWith(color: hint)),
      );

  /// A folded list, built only when it is opened.
  Widget fold(String key, int count, List<Widget> Function() build) => _Fold(
        title: '${tr(lang, key)} ($count)',
        initiallyOpen: entry.expandAll,
        build: build,
      );

  Widget _tag(String text, Color bg, Color fg, {bool italic = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(text,
            style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
      );

  /// Grammar, register, variety, subject, popularity and the "not for
  /// children" mark of whatever [m] is.
  List<Widget> tagsOf(Map<String, dynamic> m) => [
        for (final g in _unique(m['grammar']))
          _tag(
              dikiGrammar(lang, (g['code'] as String?) ?? '',
                  (g['label'] as String?) ?? ''),
              scheme.surfaceContainerHighest,
              scheme.onSurface),
        for (final r in _strs(m['register']).toSet())
          _tag(dikiRegister(lang, r), scheme.secondaryContainer,
              scheme.onSecondaryContainer,
              italic: true),
        for (final v in _strs(m['variety']).toSet())
          _tag(dikiVariety(lang, v), scheme.secondaryContainer,
              scheme.onSecondaryContainer),
        for (final c in _strs(m['categories']).toSet())
          _tag(dikiCategory(lang, c), scheme.tertiaryContainer,
              scheme.onTertiaryContainer),
        if (m['popularity'] is int)
          _tag(
              tr(lang, 'diki_popularity')
                  .replaceAll('{n}', '${m['popularity']}'),
              scheme.primaryContainer,
              scheme.onPrimaryContainer),
        if (m['notForChildren'] == true)
          _tag(tr(lang, 'diki_not_for_children'), scheme.errorContainer,
              scheme.onErrorContainer),
      ];

  Widget tags(Map<String, dynamic> m) {
    final t = tagsOf(m);
    if (t.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Wrap(spacing: 6, runSpacing: 4, children: t),
    );
  }

  Widget note(String text) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextSizedIcon(Icons.info_outline,
              size: 16, color: scheme.onSecondaryContainer),
          const SizedBox(width: 6),
          Expanded(
            child: Text(cleanText(text),
                style: TextStyle(
                    color: scheme.onSecondaryContainer, fontSize: 13.5)),
          ),
        ]),
      );

  Widget posTitle(String pos) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Text(dikiPos(lang, pos),
            style: theme.textTheme.titleMedium?.copyWith(
                color: entry.posColor(dikiPosKey(pos)) ?? scheme.primary,
                fontWeight: FontWeight.bold,
                fontStyle: FontStyle.italic)),
      );

  // ---- entries ----------------------------------------------------------

  Widget headwordEntry(Map<String, dynamic> e) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 14, runSpacing: 4, children: [
            for (final h in _unique(e['headwords'])) headword(h),
          ]),
          if (e['note'] is String) note(e['note'] as String),
          for (final p in _maps(e['partsOfSpeech'])) partOfSpeech(p),
        ],
      );

  Widget headword(Map<String, dynamic> h) {
    final word = cleanText((h['headword'] as String?) ?? '');
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        if (h['alternative'] == true)
          Text(tr(lang, 'diki_also'), style: TextStyle(color: hint)),
        Text(word,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold)),
        if (h['note'] is String)
          Text(dikiNote(lang, h['note'] as String),
              style: TextStyle(color: hint)),
        InkWell(
          onTap: () => entry.onSpeak(word),
          child: TextSizedIcon(Icons.volume_up, size: 18, color: hint),
        ),
        ...tagsOf(h),
      ],
    );
  }

  Widget partOfSpeech(Map<String, dynamic> p) {
    final meanings = _unique(p['meanings']);
    final extra = _unique(p['extraExamples']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p['pos'] is String) posTitle(p['pos'] as String),
        for (final f in _maps(p['forms'])) forms(f),
        if (_maps(p['conjugation']).isNotEmpty)
          conjugation(_maps(p['conjugation'])),
        for (var k = 0; k < meanings.length; k++)
          meaning(meanings[k], '${k + 1}.'),
        if (extra.isNotEmpty)
          fold('diki_more_examples', extra.length,
              () => [for (final x in extra) example(x)]),
      ],
    );
  }

  Widget forms(Map<String, dynamic> f) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text('${dikiFormsType(lang, (f['type'] as String?) ?? '')}:',
                style: TextStyle(color: hint, fontWeight: FontWeight.w600)),
            for (final x in _maps(f['forms']))
              Text.rich(TextSpan(children: [
                if (x['label'] is String)
                  TextSpan(
                      text: '${dikiFormLabel(lang, x['label'] as String)} ',
                      style: TextStyle(color: hint, fontSize: 12.5)),
                TextSpan(
                    text: cleanText((x['form'] as String?) ?? ''),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ])),
          ],
        ),
      );

  /// A verb's tenses, as tables of person and form. "you" comes twice in
  /// each - singular and plural - and both rows stay.
  Widget conjugation(List<Map<String, dynamic>> tenses) {
    String? group;
    final children = <Widget>[];
    for (final t in tenses) {
      if (t['group'] is String && t['group'] != group) {
        group = t['group'] as String;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(group,
              style: TextStyle(
                  color: scheme.primary, fontWeight: FontWeight.bold)),
        ));
      }
      children.add(Padding(
        padding: const EdgeInsets.only(top: 4, left: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (t['tense'] is String)
              Text(t['tense'] as String,
                  style: TextStyle(color: hint, fontStyle: FontStyle.italic)),
            for (final row in (t['forms'] as List?) ?? const [])
              Text(_strs(row).join(' '),
                  style: const TextStyle(fontSize: 14.5)),
          ],
        ),
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label('diki_conjugation'), ...children],
      ),
    );
  }

  /// One meaning, and the finer meanings inside it (Polish → English gives
  /// an English word, then what it means in Polish).
  Widget meaning(Map<String, dynamic> m, String number) {
    final translations = _strs(m['translations']);
    final noteText = m['note'] as String?;
    // "także:" joins a word's other spellings to the first
    final also = noteText == 'także:' && translations.length > 1;
    final line = also
        ? '${translations.first}, ${dikiNote(lang, noteText!)} '
            '${translations.skip(1).join(', ')}'
        : translations.join(', ');
    final inner = _unique(m['meanings']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tags(m),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$number ',
                style: TextStyle(color: hint, fontWeight: FontWeight.w600)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (m['english'] is String)
                    Text(cleanText(m['english'] as String),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5)),
                  if (line.isNotEmpty)
                    Text(cleanText(line),
                        style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15.5)),
                  if (noteText != null && !also)
                    Text(cleanText(dikiNote(lang, noteText)),
                        style: TextStyle(color: hint)),
                  if (m['definition'] is String)
                    Text(cleanText(m['definition'] as String),
                        style: const TextStyle(fontStyle: FontStyle.italic)),
                ],
              ),
            ),
          ]),
          if (m['extraNote'] is String) note(m['extraNote'] as String),
          for (final x in _unique(m['examples'])) example(x),
          for (final r in _maps(m['references'])) reference(r),
          for (final l in _maps(m['linkedPhrases']))
            pair(l['phrase'], _strs(l['translations']).join(', ')),
          if (m['source'] is String)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4),
              child: Text(
                  '${tr(lang, 'diki_source')}: ${cleanText(m['source'] as String)}',
                  style: TextStyle(color: hint, fontSize: 12)),
            ),
          if (inner.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var k = 0; k < inner.length; k++)
                    meaning(inner[k], '${String.fromCharCode(97 + k % 26)})'),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget example(Map<String, dynamic> x) {
    final en = cleanText((x['en'] as String?) ?? '');
    final pl = x['pl'] is String ? cleanText(x['pl'] as String) : '';
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (en.isNotEmpty)
                Text('“$en”',
                    style: TextStyle(
                        fontStyle: FontStyle.italic,
                        color: scheme.onSurface.withValues(alpha: .85))),
              if (pl.isNotEmpty)
                Text('“$pl”',
                    style: TextStyle(
                        fontStyle: FontStyle.italic, color: scheme.primary)),
            ],
          ),
        ),
        if (en.isNotEmpty)
          InkWell(
            onTap: () => entry.onSpeak(en),
            child: TextSizedIcon(Icons.volume_up, size: 16, color: hint),
          ),
      ]),
    );
  }

  Widget reference(Map<String, dynamic> r) => Padding(
        padding: const EdgeInsets.only(left: 18, top: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            Text('${dikiRefType(lang, (r['type'] as String?) ?? '')}:',
                style: TextStyle(
                    color: hint, fontSize: 13, fontWeight: FontWeight.w600)),
            for (final w in {
              for (final x in _maps(r['words'])) (x['word'] as String?) ?? ''
            })
              _wordChip(w),
          ],
        ),
      );

  Widget _wordChip(String w) {
    final open = entry.onOpenWord != null && entry.canOpen(w);
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: open ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(cleanText(w),
          style: TextStyle(
              fontSize: 13,
              color: open ? scheme.onPrimaryContainer : scheme.onSurface)),
    );
    // a word that opens its own page is pressed, not selected
    return open
        ? NotCopyable(
            child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => entry.onOpenWord!(w),
                child: chip))
        : chip;
  }

  /// "phrase — translation".
  Widget pair(dynamic phrase, dynamic translation) => Padding(
        padding: const EdgeInsets.only(left: 4, top: 3),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: cleanText('${phrase ?? ''}'),
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if ('${translation ?? ''}'.trim().isNotEmpty)
            TextSpan(
                text: ' — ${cleanText('$translation')}',
                style: TextStyle(color: scheme.primary)),
        ])),
      );

  // ---- phrases ----------------------------------------------------------

  /// A related phrase or similar word: the phrase, its part of speech and
  /// translations, its other forms, and the details of the translations
  /// that carry any.
  Widget phrase(Map<String, dynamic> r) {
    final details = [
      for (final d in _unique(r['translationDetails']))
        if (d.keys.any((k) => k != 'translation')) d
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 2,
            children: [
              if (r['phrase'] is String)
                Text(cleanText(r['phrase'] as String),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              if (r['pos'] is String)
                Text(dikiPos(lang, r['pos'] as String),
                    style: TextStyle(
                        color: entry.posColor(dikiPosKey(r['pos'] as String)) ??
                            hint,
                        fontStyle: FontStyle.italic,
                        fontSize: 13)),
              ...tagsOf(r),
            ],
          ),
          if (r['note'] is String)
            Text(cleanText(dikiNote(lang, r['note'] as String)),
                style: TextStyle(color: hint)),
          if (_strs(r['translations']).isNotEmpty)
            Text(cleanText(_strs(r['translations']).toSet().join(', ')),
                style: TextStyle(color: scheme.primary)),
          for (final d in details)
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  if (d['alternative'] == true)
                    Text(tr(lang, 'diki_also'), style: TextStyle(color: hint)),
                  Text(cleanText((d['translation'] as String?) ?? ''),
                      style: TextStyle(color: scheme.primary)),
                  if (d['note'] is String)
                    Text(dikiNote(lang, d['note'] as String),
                        style: TextStyle(color: hint)),
                  ...tagsOf(d),
                ],
              ),
            ),
          for (final a in _unique(r['alternatives']))
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  Text(tr(lang, 'diki_also'), style: TextStyle(color: hint)),
                  Text(cleanText((a['headword'] as String?) ?? ''),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (a['note'] is String)
                    Text(dikiNote(lang, a['note'] as String),
                        style: TextStyle(color: hint)),
                  ...tagsOf(a),
                ],
              ),
            ),
          if (r['moreMeanings'] is String)
            Text(dikiMoreMeanings(lang, r['moreMeanings'] as String),
                style: TextStyle(color: hint, fontSize: 12.5)),
        ],
      ),
    );
  }

  // ---- collocations -----------------------------------------------------

  Widget collocationGroup(Map<String, dynamic> g) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (g['pos'] is String) posTitle(g['pos'] as String),
          for (final i in _unique(g['items']))
            pair(i['phrase'], i['translation']),
        ],
      );

  Widget collocationEntry(Map<String, dynamic> c) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(cleanText((c['phrase'] as String?) ?? ''),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                if (c['pos'] is String)
                  Text(dikiPos(lang, c['pos'] as String),
                      style: TextStyle(
                          color: scheme.primary, fontStyle: FontStyle.italic)),
              ],
            ),
            // diki marks a collocation it put together itself, with a
            // machine translation rather than a dictionary one
            if (c['autoGenerated'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Wrap(children: [
                  _tag(tr(lang, 'diki_auto_generated'), scheme.errorContainer,
                      scheme.onErrorContainer),
                ]),
              ),
            if (c['automaticTranslation'] is String)
              Text(
                  '${tr(lang, 'diki_auto_translation')}: '
                  '${cleanText(c['automaticTranslation'] as String)}',
                  style: TextStyle(color: scheme.primary)),
            if (c['morePopularVariant'] is String)
              Text(
                  '${tr(lang, 'diki_more_popular')}: '
                  '${cleanText(c['morePopularVariant'] as String)}',
                  style: TextStyle(color: hint)),
            for (final m in _unique(c['meanings'])) collocationMeaning(m),
          ],
        ),
      );

  Widget collocationMeaning(Map<String, dynamic> m) {
    final sentences = _strs(m['sentences']).toSet().toList();
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m['collocation'] is String)
            Text(cleanText(m['collocation'] as String),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          if (_maps(m['parts']).isNotEmpty)
            Wrap(spacing: 10, children: [
              for (final p in _maps(m['parts']))
                Text(
                    '${cleanText((p['word'] as String?) ?? '')} '
                    '(${dikiPos(lang, (p['pos'] as String?) ?? '')})',
                    style: TextStyle(color: hint)),
            ]),
          if (_strs(m['translations']).isNotEmpty)
            Text(cleanText(_strs(m['translations']).join(', ')),
                style: TextStyle(
                    color: scheme.primary, fontWeight: FontWeight.w600)),
          if (m['note'] is String)
            Text(cleanText(m['note'] as String), style: TextStyle(color: hint)),
          if (m['strength'] is String)
            Text(dikiStrength(lang, m['strength'] as String),
                style: TextStyle(color: hint, fontSize: 12.5)),
          if (sentences.isNotEmpty)
            fold(
                'diki_sentences',
                sentences.length,
                () => [
                      for (final s in sentences) example({'en': s}),
                    ]),
          if (_maps(m['similar']).isNotEmpty) ...[
            label('diki_similar_collocations'),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final s in {
                for (final x in _maps(m['similar']))
                  (x['phrase'] as String?) ?? ''
              })
                _wordChip(s),
            ]),
          ],
        ],
      ),
    );
  }
}

/// A folded list, built only when opened.
class _Fold extends StatefulWidget {
  final String title;
  final bool initiallyOpen;
  final List<Widget> Function() build;
  const _Fold(
      {required this.title, required this.initiallyOpen, required this.build});

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                TextSizedIcon(_open ? Icons.expand_less : Icons.expand_more,
                    size: 20, color: scheme.primary),
                // "Ещё примеры предложений (123)" at the largest text is
                // wider than a phone: it wraps instead of running off
                Flexible(
                  child: Text(widget.title,
                      style: TextStyle(
                          color: scheme.primary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
          if (_open) ...widget.build(),
        ],
      ),
    );
  }
}
