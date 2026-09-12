import 'package:flutter/material.dart';

import '../strings.dart';

/// The names of the dictionaries in the Cambridge data, by the code it uses.
const cambridgeSources = {
  'cald4': "Cambridge Advanced Learner's Dictionary",
  'cald4-us': "Cambridge Advanced Learner's Dictionary · American English",
  'cacd': 'Cambridge Academic Content Dictionary',
  'cbed': 'Cambridge Business English Dictionary',
};

/// Everything the Cambridge data has for one word, laid out the way the
/// dictionaries lay it out: for each dictionary its entries, each with its
/// pronunciations, grammar and labels, its senses under their guidewords,
/// phrases, derived forms, examples, usage notes and cross-references.
///
/// Nothing in the data is left out. test/cambridge_entry_test.dart renders
/// the entries and checks that every piece of text in them is on the screen,
/// so a field this widget forgets to show fails there rather than quietly
/// going missing.
class CambridgeEntry extends StatelessWidget {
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
    this.expandMore = false,
  });

  static bool _never(String _) => false;
  static String _none(String _) => '';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final d in dictionaries)
          _Dictionary(entry: this, data: d),
      ],
    );
  }
}

List<String> _strs(dynamic v) => v is List
    ? [for (final x in v) if (x is String) x]
    : v is String
        ? [v]
        : const [];

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [for (final x in v) if (x is Map) x.cast<String, dynamic>()]
    : const [];

class _Dictionary extends StatelessWidget {
  final CambridgeEntry entry;
  final Map<String, dynamic> data;
  const _Dictionary({required this.entry, required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final source = (data['source'] as String?) ?? '';
    // A "collocation" entry is not about this word: it is the word this one
    // is used with ("bituminous" -> coal), so it is titled as that.
    final title = source == 'collocation'
        ? tr(entry.lang, 'cam_collocation')
        : cambridgeSources[source] ?? source;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final e in _maps(data['entries'])) _Entry(entry: entry, data: e),
        ],
      ),
    );
  }
}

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
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // headword · part of speech · grammar · inflections · variants
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(headword,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold)),
              if (_strs(data['pos']).isNotEmpty)
                Text(_strs(data['pos']).join(', '),
                    style: TextStyle(
                        color: scheme.primary, fontStyle: FontStyle.italic)),
              if (data['grammar'] is String)
                Text(data['grammar'] as String, style: TextStyle(color: hint)),
              if (data['inflections'] is String)
                Text(data['inflections'] as String,
                    style: TextStyle(color: hint)),
              for (final v in _strs(data['variants']))
                Text(v, style: TextStyle(color: hint)),
              InkWell(
                onTap: () => entry.onSpeak(headword),
                child: Icon(Icons.volume_up, size: 18, color: hint),
              ),
            ],
          ),
          parts.tags(labels: data['labels'], domains: data['domains']),
          parts.pronunciations(data['pronunciations']),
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
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(guide,
                  style: TextStyle(
                      color: scheme.onTertiaryContainer,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: .5)),
            ),
          for (final d in _maps(s['definitions'])) definition(d),
          for (final p in _maps(s['phrases'])) phrase(p),
          more(s['moreExamples']),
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
            Text((p['phrase'] as String?) ?? '',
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
                  for (final d in _maps(p['definitions'])) definition(d),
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
                Text((f['word'] as String?) ?? '',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15.5)),
                if (_strs(f['pos']).isNotEmpty)
                  Text(_strs(f['pos']).join(', '),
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
    final examples = _strs(d['examples']);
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
                child: Text(text,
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
          more(d['moreExamples']),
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
              _highlight('“$e”'),
              if (ru.isNotEmpty)
                Text('“$ru”',
                    style: TextStyle(
                        fontStyle: FontStyle.italic, color: scheme.primary)),
            ],
          ),
        ),
        InkWell(
          onTap: () => entry.onSpeak(e),
          child: Icon(Icons.volume_up, size: 16, color: hint),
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
          Icon(Icons.info_outline,
              size: 16, color: scheme.onSecondaryContainer),
          const SizedBox(width: 6),
          Expanded(
            child: Text(n,
                style: TextStyle(
                    color: scheme.onSecondaryContainer, fontSize: 13.5)),
          ),
        ]),
      );

  Widget more(dynamic v) {
    final list = _strs(v);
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
    final refs = _maps(v);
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
                  for (final w in _strs(r['words'])) _refWord(w),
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
      child: Text(w,
          style: TextStyle(
              fontSize: 13,
              color: open ? scheme.onPrimaryContainer : scheme.onSurface)),
    );
    return open
        ? InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => entry.onOpenWord!(w),
            child: chip)
        : chip;
  }

  /// CEFR level, grammar code, register labels and subject domains.
  Widget tags(
      {dynamic cefr, dynamic grammar, dynamic labels, dynamic domains}) {
    final items = <Widget>[
      if (cefr is String)
        _tag(cefr, scheme.primary, scheme.onPrimary, bold: true),
      if (grammar is String)
        _tag(grammar, scheme.surfaceContainerHighest, scheme.onSurface),
      for (final l in _strs(labels))
        _tag(l, scheme.secondaryContainer, scheme.onSecondaryContainer,
            italic: true),
      for (final d in _strs(domains))
        _tag(d, scheme.tertiaryContainer, scheme.onTertiaryContainer),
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

  /// "UK /əˈbæk/  US /əˈbæk/", in the order the dictionary gives them; a
  /// pronunciation with no region is shown without a label.
  Widget pronunciations(dynamic v) {
    final list = _maps(v);
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(spacing: 12, runSpacing: 2, children: [
        for (final p in list)
          Text.rich(TextSpan(children: [
            if (p['region'] is String)
              TextSpan(
                  text: '${(p['region'] as String).toUpperCase()} ',
                  style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
            TextSpan(
                text: '/${(p['ipa'] as String?) ?? ''}/',
                style: TextStyle(color: hint, fontSize: 15)),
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
                Icon(_open ? Icons.expand_less : Icons.expand_more,
                    size: 18, color: scheme.primary),
                Text(widget.title,
                    style: TextStyle(
                        color: scheme.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          if (_open) ...widget.children,
        ],
      ),
    );
  }
}
