import 'package:flutter/material.dart';

import '../cambridge_text.dart' show cleanText;
import '../ru_dict_text.dart';
import '../strings.dart';
import 'copyable.dart';
import 'chosen_size.dart';

/// The pieces the WooordHunt and Yandex Dictionary entries are drawn from,
/// in the look of the diki entry: labels, folded lists, examples, word
/// chips, "phrase — translation" pairs.

List<String> dictStrs(dynamic v) => v is List
    ? [
        for (final x in v)
          if (x is String) x
      ]
    : v is String
        ? [v]
        : const [];

List<Map<String, dynamic>> dictMaps(dynamic v) => v is List
    ? [
        for (final x in v)
          if (x is Map) x.cast<String, dynamic>()
      ]
    : const [];

class DictParts {
  final BuildContext context;
  final String lang;
  final bool expandAll;
  final void Function(String text) onSpeak;
  final void Function(String word)? onOpenWord;
  final bool Function(String word) canOpen;
  final Color? Function(String pos) posColor;
  DictParts(this.context,
      {required this.lang,
      required this.expandAll,
      required this.onSpeak,
      required this.onOpenWord,
      required this.canOpen,
      required this.posColor});

  ThemeData get theme => Theme.of(context);
  ColorScheme get scheme => theme.colorScheme;
  Color get hint => theme.hintColor;

  Widget label(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(text,
            style: theme.textTheme.labelMedium?.copyWith(color: hint)),
      );

  /// A folded list, built only when it is opened.
  Widget fold(String title, int count, List<Widget> Function() build) =>
      DictFold(
          title: '$title ($count)', initiallyOpen: expandAll, build: build);

  Widget tag(String text, {Color? bg, Color? fg}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
            color: bg ?? scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6)),
        child: Text(text,
            style: TextStyle(
                color: fg ?? scheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
      );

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

  /// A part of speech as a heading, in the app's language.
  Widget posTitle(String pos) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text(ruDictPos(lang, pos),
            style: theme.textTheme.titleMedium?.copyWith(
                color: posColor(ruDictPos('en', pos)) ?? scheme.primary,
                fontWeight: FontWeight.bold,
                fontStyle: FontStyle.italic)),
      );

  /// An example: the English, its Russian when there is one, and where it
  /// comes from.
  Widget example(Map<String, dynamic> x) {
    final en = cleanText((x['en'] as String?) ?? '');
    final ru = x['ru'] is String ? cleanText(x['ru'] as String) : '';
    final source =
        x['source'] is String ? cleanText(x['source'] as String) : '';
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 5),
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
              if (ru.isNotEmpty)
                Text('“$ru”',
                    style: TextStyle(
                        fontStyle: FontStyle.italic, color: scheme.primary)),
              if (source.isNotEmpty)
                Text('${tr(lang, 'diki_source')}: $source',
                    style: TextStyle(color: hint, fontSize: 12)),
            ],
          ),
        ),
        if (en.isNotEmpty)
          InkWell(
            onTap: () => onSpeak(en),
            child: TextSizedIcon(Icons.volume_up, size: 16, color: hint),
          ),
      ]),
    );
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

  /// A word, which opens its own page when the app has it.
  Widget wordChip(String w) {
    final open = onOpenWord != null && canOpen(w);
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
                onTap: () => onOpenWord!(w),
                child: chip))
        : chip;
  }

  Widget chips(Iterable<String> words) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [for (final w in words.toSet()) wordChip(w)]),
      );
}

/// A folded list, built only when opened.
class DictFold extends StatefulWidget {
  final String title;
  final bool initiallyOpen;
  final List<Widget> Function() build;
  const DictFold(
      {super.key,
      required this.title,
      required this.initiallyOpen,
      required this.build});

  @override
  State<DictFold> createState() => _DictFoldState();
}

class _DictFoldState extends State<DictFold> {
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
