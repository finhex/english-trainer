import 'dart:convert';

import 'package:flutter/material.dart';

import '../cambridge_text.dart';
import '../strings.dart';
import 'copyable.dart';
import 'chosen_size.dart';
import 'whole_words.dart';

/// The dictionaries in the Cambridge data, by its codes. The tab they sit
/// under already says Cambridge, so the names do not repeat it.
const cambridgeSources = {
  'cald4': "Advanced Learner's Dictionary",
  'cald4-us': "Advanced Learner's Dictionary, American English",
  'cacd': 'Academic Content Dictionary',
  'cbed': 'Business English Dictionary',
};

/// A dictionary's name. A "collocation" entry is not a dictionary but the
/// word this one is used with ("bituminous" -> coal), and says so.
String cambridgeName(String lang, String source) => source == 'collocation'
    ? tr(lang, 'cam_collocation')
    : cambridgeSources[source] ?? source;

/// Everything the Cambridge data has for one word, laid out the way the
/// dictionaries lay it out: its entries by part of speech, each with its
/// pronunciations, grammar and labels, its senses under their guidewords,
/// phrases, derived forms, examples, usage notes and cross-references.
///
/// Most words are in two or three of the dictionaries, and stacking them all
/// made one long page that said the word over and over under three long
/// titles. So one dictionary shows at a time, picked from a row of their
/// names, and the pick is kept from word to word. Nothing is abbreviated:
/// grammar codes, labels and forms are spelled out by cambridge_text.dart.
///
/// Nothing in the data is left out. test/cambridge_entry_test.dart draws
/// every dictionary of an entry and checks that every piece of text in it is
/// on the screen, so a field this widget forgets to show fails there rather
/// than quietly going missing.
class CambridgeEntry extends StatefulWidget {
  final String word;
  final List<Map<String, dynamic>> dictionaries;
  final String lang;
  final void Function(String text) onSpeak;

  /// Opens another word's page; words the app does not have are not links.
  final void Function(String word)? onOpenWord;
  final bool Function(String word) canOpen;

  /// Russian for an English definition or example, '' when there is none.
  final String Function(String english) ruDefinition;
  final String Function(String english) ruExample;

  /// The part-of-speech name and colour, as the rest of the word page has them.
  final String Function(String pos) posLabel;
  final Color? Function(String pos) posColor;

  /// Which dictionary to open with, instead of the one picked last.
  final int? initialDictionary;

  /// Show the "more examples" lists open instead of folded.
  final bool expandMore;

  const CambridgeEntry({
    super.key,
    required this.word,
    required this.dictionaries,
    required this.lang,
    required this.onSpeak,
    this.onOpenWord,
    this.canOpen = _never,
    this.ruDefinition = _none,
    this.ruExample = _none,
    this.posLabel = _same,
    this.posColor = _noColor,
    this.initialDictionary,
    this.expandMore = false,
  });

  static bool _never(String _) => false;
  static String _none(String _) => '';
  static String _same(String pos) => pos;
  static Color? _noColor(String _) => null;

  @override
  State<CambridgeEntry> createState() => _CambridgeEntryState();
}

class _CambridgeEntryState extends State<CambridgeEntry> {
  // the dictionary picked last, so the next word opens in the same one
  static String? _lastSource;
  late int _index = _start();

  int _start() {
    if (widget.initialDictionary != null) return widget.initialDictionary!;
    final i = widget.dictionaries.indexWhere((d) => d['source'] == _lastSource);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(CambridgeEntry old) {
    super.didUpdateWidget(old);
    if (old.word != widget.word ||
        old.initialDictionary != widget.initialDictionary) {
      _index = _start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dicts = widget.dictionaries;
    if (dicts.isEmpty) return const SizedBox.shrink();
    final i = _index.clamp(0, dicts.length - 1);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var k = 0; k < dicts.length; k++)
            ChoiceChip(
              label: Text(cambridgeName(
                  widget.lang, (dicts[k]['source'] as String?) ?? '')),
              selected: k == i,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              labelStyle: TextStyle(
                  fontSize: 13,
                  color: k == i ? scheme.onSecondaryContainer : null),
              onSelected: (_) => setState(() {
                _index = k;
                _lastSource = dicts[k]['source'] as String?;
              }),
            ),
        ]),
        const SizedBox(height: 10),
        _Dictionary(
            key: ValueKey('${widget.word}/$i'), entry: widget, data: dicts[i]),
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

/// [_maps] with the repeats left out: the source sometimes gives the same
/// definition twice in a row.
List<Map<String, dynamic>> _unique(dynamic v) {
  final seen = <String>{};
  return [
    for (final m in _maps(v))
      if (seen.add(jsonEncode(m))) m
  ];
}

/// The examples a sense's definitions already show, so its "more examples"
/// does not repeat them.
Set<String> _examplesOf(Iterable<Map<String, dynamic>> definitions) => {
      for (final d in definitions) ..._strs(d['examples']),
    };

class _Dictionary extends StatelessWidget {
  final CambridgeEntry entry;
  final Map<String, dynamic> data;
  const _Dictionary({super.key, required this.entry, required this.data});

  @override
  Widget build(BuildContext context) {
    final entries = _maps(data['entries']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var k = 0; k < entries.length; k++) ...[
          if (k > 0) const Divider(height: 24),
          _Entry(entry: entry, data: entries[k]),
        ],
      ],
    );
  }
}

/// A part of speech as the page names it; one entry gives a grammar code
/// ("T") where its part of speech should be.
String _pos(CambridgeEntry entry, String pos) =>
    RegExp(r'^[CITUSL]$').hasMatch(pos)
        ? grammarText(entry.lang, pos)
        : entry.posLabel(pos);

/// Numbers the definitions of one entry straight through its senses.
class _Counter {
  var n = 0;
  int next() => ++n;
}

class _Entry extends StatelessWidget {
  final CambridgeEntry entry;
  final Map<String, dynamic> data;
  const _Entry({required this.entry, required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = theme.hintColor;
    final headword = (data['headword'] as String?) ?? '';
    final count = _Counter();
    final targets = _targets(entry.word, data);
    final parts = _Parts(context, entry, targets, count);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // part of speech · grammar · inflections · variants; the headword
          // only when it is not the word on the page ("coal" for "bituminous",
          // a phrasal verb under its verb)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: [
              if (headword.toLowerCase() != entry.word.toLowerCase())
                Text(cleanText(headword),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              for (final p in _strs(data['pos']))
                Text(_pos(entry, p),
                    style: theme.textTheme.titleMedium?.copyWith(
                        color: entry.posColor(p) ?? scheme.primary,
                        fontWeight: FontWeight.bold,
                        fontStyle: FontStyle.italic)),
              InkWell(
                onTap: () => entry.onSpeak(headword),
                child: TextSizedIcon(Icons.volume_up, size: 18, color: hint),
              ),
            ],
          ),
          if (data['grammar'] is String)
            parts.line(grammarText(entry.lang, data['grammar'] as String)),
          if (data['inflections'] is String)
            parts.line('${tr(entry.lang, 'cam_forms')}: '
                '${inflectionText(data['inflections'] as String)}'),
          for (final v in _strs(data['variants'])) parts.line(variantText(v)),
          // Cambridge marks a word's weak forms - "be" said /bi/ in "I'll be
          // there" - with "weak" beside them; the data kept the pronunciations
          // but moved the mark to the labels, once for every place it stood.
          // Those forms are the ones left without a region, so they are
          // named again there, and the stray labels go.
          Builder(builder: (_) {
            final weak = _strs(data['labels']).contains('weak') &&
                _maps(data['pronunciations']).any((p) => p['region'] == null);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                parts.tags(
                    labels: weak
                        ? _strs(data['labels'])
                            .where((l) => l != 'weak')
                            .toList()
                        : data['labels'],
                    domains: data['domains']),
                parts.pronunciations(data['pronunciations'], weak: weak),
              ],
            );
          }),
          const SizedBox(height: 6),
          // a few entries carry their definitions directly, with no sense
          for (final d in _maps(data['definitions'])) parts.definition(d),
          for (final s in _maps(data['senses'])) parts.sense(s),
          if (_maps(data['derivedForms']).isNotEmpty) ...[
            const SizedBox(height: 4),
            parts.label('cam_derived'),
            for (final f in _maps(data['derivedForms'])) parts.derived(f),
          ],
          parts.crossReferences(data['crossReferences']),
        ],
      ),
    );
  }

  /// The word and its forms, for bolding in examples.
  static Set<String> _targets(String word, Map<String, dynamic> data) {
    final base = <String>{
      word.toLowerCase(),
      ((data['headword'] as String?) ?? '').toLowerCase(),
      for (final f in _maps(data['derivedForms']))
        ((f['word'] as String?) ?? '').toLowerCase(),
    }..remove('');
    return {
      for (final w in base) ...[
        w,
        '${w}s',
        '${w}es',
        '${w}ed',
        '${w}d',
        '${w}ing',
        if (w.endsWith('e')) '${w.substring(0, w.length - 1)}ing',
        if (w.endsWith('y')) '${w.substring(0, w.length - 1)}ies',
        if (w.endsWith('y')) '${w.substring(0, w.length - 1)}ied',
      ]
    };
  }
}

/// The building blocks of an entry. Every definition, wherever it sits - on
/// the entry, in a sense, in a phrase or a derived form - goes through
/// [definition], so each shows the same fields the same way.
class _Parts {
  final BuildContext context;
  final CambridgeEntry entry;
  final Set<String> targets;
  final _Counter count;
  _Parts(this.context, this.entry, this.targets, this.count);

  ThemeData get theme => Theme.of(context);
  ColorScheme get scheme => theme.colorScheme;
  Color get hint => theme.hintColor;

  /// A line of plain information under an entry's heading.
  Widget line(String text) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(text,
            style: TextStyle(color: hint, fontStyle: FontStyle.italic)),
      );

  Widget label(String key) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Text(tr(entry.lang, key),
            style: theme.textTheme.labelMedium?.copyWith(color: hint)),
      );

  Widget sense(Map<String, dynamic> s) {
    final guide = s['guideword'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (guide != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(cleanText(guide),
                  style: TextStyle(
                      color: scheme.tertiary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: .8)),
            ),
          for (final d in _unique(s['definitions'])) definition(d),
          for (final p in _maps(s['phrases'])) phrase(p),
          more(s['moreExamples'], shown: _examplesOf(_maps(s['definitions']))),
          crossReferences(s['crossReferences']),
        ],
      ),
    );
  }

  Widget phrase(Map<String, dynamic> p) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cleanText((p['phrase'] as String?) ?? ''),
                style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 15.5)),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final d in _unique(p['definitions'])) definition(d),
                ],
              ),
            ),
          ],
        ),
      );

  Widget derived(Map<String, dynamic> f) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(cleanText((f['word'] as String?) ?? ''),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15.5)),
                if (_strs(f['pos']).isNotEmpty)
                  Text(_strs(f['pos']).map((p) => _pos(entry, p)).join(', '),
                      style: TextStyle(
                          color: scheme.primary, fontStyle: FontStyle.italic)),
                if (f['guideword'] is String)
                  Text(f['guideword'] as String,
                      style: TextStyle(
                          color: hint,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
              ],
            ),
            pronunciations(f['pronunciations']),
            for (final d in _maps(f['definitions'])) definition(d),
          ],
        ),
      );

  Widget definition(Map<String, dynamic> d) {
    final text = d['definition'] as String?;
    final ru = text == null ? '' : entry.ruDefinition(text);
    final examples = _strs(d['examples']).toSet();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tags(
              cefr: d['cefr'],
              grammar: d['grammar'],
              labels: d['labels'],
              domains: d['domains']),
          if (text != null)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${count.next()}. ',
                  style: TextStyle(color: hint, fontWeight: FontWeight.w600)),
              Expanded(
                child: Text(cleanText(text),
                    style: const TextStyle(fontSize: 15.5, height: 1.35)),
              ),
            ]),
          if (entry.lang == 'ru' && ru.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 1),
              child: Text(ru, style: TextStyle(color: scheme.primary)),
            ),
          pronunciations(d['pronunciations']),
          for (final e in examples) example(e),
          for (final n in _strs(d['usageNotes'])) usageNote(n),
          crossReferences(d['crossReferences']),
          more(d['moreExamples'], shown: examples),
        ],
      ),
    );
  }

  Widget example(String e) {
    final ru = entry.lang == 'ru' ? entry.ruExample(e) : '';
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _highlight('“${cleanText(e)}”'),
              if (ru.isNotEmpty)
                Text('“$ru”',
                    style: TextStyle(
                        fontStyle: FontStyle.italic, color: scheme.primary)),
            ],
          ),
        ),
        InkWell(
          onTap: () => entry.onSpeak(e),
          child: TextSizedIcon(Icons.volume_up, size: 16, color: hint),
        ),
      ]),
    );
  }

  Widget usageNote(String n) => Container(
        margin: const EdgeInsets.only(left: 18, top: 6),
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
            child: Text(cleanText(n),
                style: TextStyle(
                    color: scheme.onSecondaryContainer, fontSize: 13.5)),
          ),
        ]),
      );

  Widget more(dynamic v, {Set<String> shown = const {}}) {
    final list = _strs(v).toSet().difference(shown).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return _MoreExamples(
      title: '${tr(entry.lang, 'cam_more_examples')} (${list.length})',
      initiallyOpen: entry.expandMore,
      children: [for (final e in list) example(e)],
    );
  }

  /// "Idioms: be taken aback", "See also: unabated" - a word the app has is a
  /// link to its page.
  Widget crossReferences(dynamic v) {
    // a reference whose words the source lost ("Compare" and nothing) is
    // left out
    final refs = [
      for (final r in _maps(v))
        if (_strs(r['words']).isNotEmpty) r
    ];
    if (refs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in refs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text('${(r['type'] as String?) ?? ''}:',
                      style: TextStyle(
                          color: hint,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  for (final w in _strs(r['words']).toSet()) _refWord(w),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _refWord(String w) {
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

  /// CEFR level, grammar code, register labels and subject domains.
  Widget tags(
      {dynamic cefr, dynamic grammar, dynamic labels, dynamic domains}) {
    final items = <Widget>[
      if (cefr is String)
        _tag(cefrText(cefr), scheme.primary, scheme.onPrimary, bold: true),
      if (grammar is String)
        _tag(grammarText(entry.lang, grammar), scheme.surfaceContainerHighest,
            scheme.onSurface),
      for (final l in _strs(labels).where((l) => !danglingLabel(l)).toSet())
        _tag(labelText(entry.lang, l), scheme.secondaryContainer,
            scheme.onSecondaryContainer,
            italic: true),
      for (final d in _strs(domains).toSet())
        _tag(domainText(d), scheme.tertiaryContainer,
            scheme.onTertiaryContainer),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Wrap(spacing: 6, runSpacing: 4, children: items),
    );
  }

  Widget _tag(String text, Color bg, Color fg,
          {bool bold = false, bool italic = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(text,
            style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
      );

  /// "British /əbˈzɔːb/ /əbˈsɔːb/  American /əbˈsɔːrb/", in the order the
  /// dictionary gives them. A pronunciation with no region is another way of
  /// saying the word in the region before it - or, in an entry marked
  /// [weak], one of that region's weak forms.
  Widget pronunciations(dynamic v, {bool weak = false}) {
    final list = _maps(v);
    if (list.isEmpty) return const SizedBox.shrink();
    TextSpan name(String text) => TextSpan(
        text: '$text ',
        style: TextStyle(
            color: scheme.primary, fontWeight: FontWeight.bold, fontSize: 12));
    TextSpan ipa(Map<String, dynamic> p) => TextSpan(
        children: unbrokenSpans('/${(p['ipa'] as String?) ?? ''}/ ',
            TextStyle(color: hint, fontSize: 15)));
    // each region with the pronunciations that follow it
    final groups = <List<Map<String, dynamic>>>[];
    for (final p in list) {
      if (p['region'] is String || groups.isEmpty) {
        groups.add([p]);
      } else {
        groups.last.add(p);
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(spacing: 14, runSpacing: 2, children: [
        for (final g in groups)
          Text.rich(TextSpan(children: [
            if (g.first['region'] is String) ...[
              name(regionText(entry.lang, g.first['region'] as String)),
              ipa(g.first),
            ],
            if (weak) ...[
              if (g.any((p) => p['region'] == null))
                name(tr(
                    entry.lang,
                    g.where((p) => p['region'] == null).length == 1
                        ? 'cam_weak_form'
                        : 'cam_weak_forms')),
            ],
            for (final p in g)
              if (p['region'] == null) ipa(p),
          ])),
      ]),
    );
  }

  /// An example in italics, with the word itself picked out.
  Widget _highlight(String text) {
    final spans = <TextSpan>[];
    for (final m in RegExp(r"[A-Za-z'’]+|[^A-Za-z'’]+").allMatches(text)) {
      final tok = m.group(0)!;
      final hit = targets.contains(tok.toLowerCase());
      spans.add(TextSpan(
          text: tok,
          style: hit
              ? TextStyle(
                  fontStyle: FontStyle.normal,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary)
              : null));
    }
    return Text.rich(TextSpan(children: spans),
        style: TextStyle(
            fontStyle: FontStyle.italic,
            color: scheme.onSurface.withValues(alpha: .8),
            fontSize: 14));
  }
}

/// A folded list of extra examples, opened with a tap.
class _MoreExamples extends StatefulWidget {
  final String title;
  final bool initiallyOpen;
  final List<Widget> children;
  const _MoreExamples(
      {required this.title,
      required this.initiallyOpen,
      required this.children});

  @override
  State<_MoreExamples> createState() => _MoreExamplesState();
}

class _MoreExamplesState extends State<_MoreExamples> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.only(left: 14, top: 2, bottom: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                TextSizedIcon(_open ? Icons.expand_less : Icons.expand_more,
                    size: 18, color: scheme.primary),
                // wraps rather than running off a narrow phone at the
                // largest text
                Flexible(
                  child: Text(widget.title,
                      style: TextStyle(
                          color: scheme.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
          if (_open) ...widget.children,
        ],
      ),
    );
  }
}
