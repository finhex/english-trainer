import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'widgets/page_width.dart';
import 'widgets/copyable.dart';
import 'widgets/loading.dart';
import 'package:markdown/markdown.dart' as md;
import 'widgets/whole_words.dart';

/// Builders for `Markdown`/`MarkdownBody`. Fenced/indented CODE BLOCKS get our
/// own horizontal scroll + always-visible bottom scrollbar (keeps ASCII-tree
/// alignment); inline `code` falls through to the default styling.
Map<String, MarkdownElementBuilder> markdownBuilders(BuildContext context,
    {GlobalKey? Function()? claimActiveKey}) {
  final scheme = Theme.of(context).colorScheme;
  return {
    'code': _CodeBlockBuilder(scheme, claimActiveKey: claimActiveKey),
    for (final e in kMarks.entries)
      e.value.tag:
          _MarkBuilder(markColor(context, e.value.tag), claimActiveKey: claimActiveKey),
    'mark_hex': _HexMarkBuilder(Theme.of(context).brightness,
        claimActiveKey: claimActiveKey),
    'verdict': _VerdictBuilder(Theme.of(context).brightness == Brightness.dark),
    'whole': _WholeWordBuilder(claimActiveKey: claimActiveKey),
    'find_hit': _FindMarkBuilder(false),
    'find_cur': _FindMarkBuilder(true, claimKey: claimActiveKey),
  };
}

/// A colour of a guide's own - the role of a word in a sentence, a tense's
/// aspect - written with both themes' shades: {{#2F6DB8/#6FB0F2:Subject}}.
final hexMark = RegExp(r'\{\{(#[0-9A-Fa-f]{6})/(#[0-9A-Fa-f]{6}):(.+?)\}\}');

Color hexColor(String hex) =>
    Color(int.parse('FF${hex.substring(1)}', radix: 16));

class _HexMarkSyntax extends md.InlineSyntax {
  _HexMarkSyntax() : super(hexMark.pattern);
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('mark_hex', match[3]!)
      ..attributes['light'] = match[1]!
      ..attributes['dark'] = match[2]!);
    return true;
  }
}

class _HexMarkBuilder extends MarkdownElementBuilder {
  final Brightness brightness;
  final GlobalKey? Function()? claimActiveKey;
  _HexMarkBuilder(this.brightness, {this.claimActiveKey});
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final styled = (preferredStyle ?? const TextStyle()).copyWith(
        color: hexColor(element.attributes[
            brightness == Brightness.dark ? 'dark' : 'light']!),
        fontWeight: FontWeight.w600);
    return Text.rich(TextSpan(
        children: _splitFindMarks(element.textContent, styled,
            claimActiveKey: claimActiveKey)));
  }
}

/// The imported course colors its text — blue glosses, gray notes, red
/// warnings, green. Markdown has no color, so the importer keeps each as its
/// own marker and they are painted here.
class MarkSpec {
  final String open; // the markdown marker, e.g. '=='
  final String tag; // the element tag, e.g. 'mark_blue'
  const MarkSpec(this.open, this.tag);
}

const Map<String, MarkSpec> kMarks = {
  'blue': MarkSpec('==', 'mark_blue'),
  'gray': MarkSpec('%%', 'mark_gray'),
  'red': MarkSpec('!!', 'mark_red'),
  'green': MarkSpec('++', 'mark_green'),
};

/// Theme-aware color for a mark tag (readable in light and dark).
Color markColor(BuildContext context, String tag) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  switch (tag) {
    case 'mark_gray':
      return Theme.of(context).hintColor;
    case 'mark_red':
      return dark ? const Color(0xFFFF6B6B) : const Color(0xFFD32F2F);
    case 'mark_green':
      return dark ? const Color(0xFF62D07A) : const Color(0xFF2E7D32);
    default:
      return Theme.of(context).colorScheme.primary;
  }
}

class _MarkSyntax extends md.InlineSyntax {
  final String tag;
  _MarkSyntax(String marker, this.tag)
      : super('${RegExp.escape(marker)}(.+?)${RegExp.escape(marker)}');
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(tag, match[1]!));
    return true;
  }
}

class _MarkBuilder extends MarkdownElementBuilder {
  final Color color;
  final GlobalKey? Function()? claimActiveKey;
  _MarkBuilder(this.color, {this.claimActiveKey});
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final styled = (preferredStyle ?? const TextStyle())
        .copyWith(color: color, fontWeight: FontWeight.w500);
    return Text.rich(TextSpan(
        children: _splitFindMarks(element.textContent, styled,
            claimActiveKey: claimActiveKey)));
  }
}

/// A title written in markdown - "The Verb *To Be*", "Reason — *because ·
/// since*" - in its parts: the words in italics or bold as such, with no
/// asterisks left in the contents, a heading or a top bar.
List<(String, FontStyle?, FontWeight?)> titleParts(String md) {
  final out = <(String, FontStyle?, FontWeight?)>[];
  final re = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|(?<!\w)_(.+?)_(?!\w)|`(.+?)`'
      r'|==(.+?)==|%%(.+?)%%|!!(.+?)!!|\+\+(.+?)\+\+'
      r'|\{\{#[0-9A-Fa-f]{6}/#[0-9A-Fa-f]{6}:(.+?)\}\}');
  var last = 0;
  for (final m in re.allMatches(md)) {
    if (m.start > last) out.add((md.substring(last, m.start), null, null));
    if (m[1] != null) {
      out.add((m[1]!, null, FontWeight.bold));
    } else if (m[2] != null || m[3] != null) {
      out.add((m[2] ?? m[3]!, FontStyle.italic, null));
    } else {
      out.add((
        [for (var g = 4; g <= 9; g++) m[g]].firstWhere((x) => x != null)!,
        null,
        null
      ));
    }
    last = m.end;
  }
  if (last < md.length) out.add((md.substring(last), null, null));
  return out;
}

/// A markdown title as it reads, its marks gone.
String plainTitle(String md) => titleParts(md).map((p) => p.$1).join();

/// A markdown title as a span: its emphasised words in italics or bold.
TextSpan titleSpan(String md) => TextSpan(children: [
      for (final (text, style, weight) in titleParts(md))
        TextSpan(
            text: text,
            style: style == null && weight == null
                ? null
                : TextStyle(fontStyle: style, fontWeight: weight)),
    ]);

/// ✗ and ✓ beside a wrong and a right sentence, as small red and green
/// badges: clearer than the bare marks, and the same in the book, the
/// lessons and the guides.
Color verdictColor(bool right, bool dark) => right
    ? (dark ? const Color(0xFF62D07A) : const Color(0xFF2E7D32))
    : (dark ? const Color(0xFFFF6B6B) : const Color(0xFFD32F2F));

Widget verdictBadge(bool right, double size, bool dark) {
  final c = verdictColor(right, dark);
  return Container(
    width: size * 1.15,
    height: size * 1.15,
    margin: EdgeInsets.only(right: size * 0.15),
    decoration:
        BoxDecoration(color: c.withValues(alpha: 0.16), shape: BoxShape.circle),
    alignment: Alignment.center,
    child: Icon(right ? Icons.check_rounded : Icons.close_rounded,
        size: size * 0.85, color: c),
  );
}

/// A text with its ✗ and ✓ as badges.
List<InlineSpan> verdictSpans(String text, TextStyle? style, bool dark) {
  final out = <InlineSpan>[];
  var last = 0;
  for (final m in RegExp(r'[✗✓]\s?').allMatches(text)) {
    if (m.start > last) {
      out.add(TextSpan(text: text.substring(last, m.start), style: style));
    }
    out.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child:
            verdictBadge(m[0]!.startsWith('✓'), style?.fontSize ?? 15, dark)));
    last = m.end;
  }
  if (last < text.length) {
    out.add(TextSpan(text: text.substring(last), style: style));
  }
  return out;
}

/// " → " before a ✓: "✗ wrong → ✓ right" puts the right one on a line of
/// its own, under the wrong one, its badge in place of the arrow - as the
/// guides show it.
const _correctionArrow = r' *→ *(?=[*_]*✓)';
final correctionArrow = RegExp(_correctionArrow);

class _CorrectionSyntax extends md.InlineSyntax {
  _CorrectionSyntax() : super(_correctionArrow);
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    // an arrow that begins its text is only dropped
    if (parser.source.substring(0, match.start).trim().isNotEmpty) {
      parser.addNode(md.Element.empty('br'));
    }
    return true;
  }
}

class _VerdictSyntax extends md.InlineSyntax {
  _VerdictSyntax() : super(r'[✗✓] ?');
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('verdict', match[0]!.trim()));
    return true;
  }
}

class _VerdictBuilder extends MarkdownElementBuilder {
  final bool dark;
  _VerdictBuilder(this.dark);
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) =>
      Text.rich(TextSpan(children: [
        WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: verdictBadge(element.textContent == '✓',
                preferredStyle?.fontSize ?? 15, dark)),
      ]));
}

/// GitHub-flavored markdown plus our colored-mark inline syntaxes.
md.ExtensionSet get appExtensionSet => md.ExtensionSet(
      md.ExtensionSet.gitHubFlavored.blockSyntaxes,
      [
        ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
        for (final m in kMarks.values) _MarkSyntax(m.open, m.tag),
        _HexMarkSyntax(),
        _CorrectionSyntax(),
        _VerdictSyntax(),
        _FindMarkSyntax('⟦fc⟧', '⟦/fc⟧', 'find_cur'),
        _FindMarkSyntax('⟦f⟧', '⟦/f⟧', 'find_hit'),
        _WholeWordSyntax(),
      ],
    );

/// A word with a stress mark inside it - a transcription, "/ˈvedʒtəbəl/" -
/// drawn whole on one line (unbrokenSpans): Flutter broke it before the mark.
class _WholeWordSyntax extends md.InlineSyntax {
  _WholeWordSyntax()
      : super(r'[^\s*_`\[\]()]*[^\s*_`\[\]()][\u02C8\u02CC][^\s*_`\[\]()]*');
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('whole', match[0]!));
    return true;
  }
}

class _WholeWordBuilder extends MarkdownElementBuilder {
  final GlobalKey? Function()? claimActiveKey;
  _WholeWordBuilder({this.claimActiveKey});
  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element,
          TextStyle? preferredStyle, TextStyle? parentStyle) =>
      Text.rich(TextSpan(
          children: _splitFindMarks(element.textContent, parentStyle,
              claimActiveKey: claimActiveKey, unbroken: true)));
}

final _findMarkRe = RegExp(r'⟦fc⟧(.+?)⟦/fc⟧|⟦f⟧(.+?)⟦/f⟧', dotAll: true);

List<InlineSpan> _splitFindMarks(
  String text,
  TextStyle? base, {
  GlobalKey? Function()? claimActiveKey,
  bool unbroken = false,
}) {
  if (!text.contains('⟦f⟧') && !text.contains('⟦fc⟧')) {
    return unbroken ? unbrokenSpans(text, base) : [TextSpan(text: text, style: base)];
  }
  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in _findMarkRe.allMatches(text)) {
    if (m.start > last) {
      final seg = text.substring(last, m.start);
      if (unbroken) {
        spans.addAll(unbrokenSpans(seg, base));
      } else {
        spans.add(TextSpan(text: seg, style: base));
      }
    }
    if (m.group(1) != null) {
      final activeStyle = (base ?? const TextStyle()).copyWith(
        backgroundColor: const Color(0xFFFF9800),
        color: Colors.black,
        fontWeight: FontWeight.bold,
      );
      final k = claimActiveKey?.call();
      if (k != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: KeyedSubtree(key: k, child: Text(m.group(1)!, style: activeStyle)),
        ));
      } else {
        spans.add(TextSpan(text: m.group(1), style: activeStyle));
      }
    } else if (m.group(2) != null) {
      spans.add(TextSpan(
        text: m.group(2),
        style: (base ?? const TextStyle()).copyWith(
          backgroundColor: const Color(0xFFFFEB3B),
          color: Colors.black,
        ),
      ));
    }
    last = m.end;
  }
  if (last < text.length) {
    final seg = text.substring(last);
    if (unbroken) {
      spans.addAll(unbrokenSpans(seg, base));
    } else {
      spans.add(TextSpan(text: seg, style: base));
    }
  }
  return spans;
}

class _FindMarkSyntax extends md.InlineSyntax {
  final String tag;
  _FindMarkSyntax(String open, String close, this.tag)
      : super('${RegExp.escape(open)}(.+?)${RegExp.escape(close)}');
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(tag, match[1]!));
    return true;
  }
}

class _FindMarkBuilder extends MarkdownElementBuilder {
  final bool active;
  final GlobalKey? Function()? claimKey;
  _FindMarkBuilder(this.active, {this.claimKey});
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final style = (preferredStyle ?? const TextStyle()).copyWith(
      backgroundColor:
          active ? const Color(0xFFFF9800) : const Color(0xFFFFEB3B),
      color: Colors.black,
      fontWeight: active ? FontWeight.bold : null,
    );
    final key = active ? claimKey?.call() : null;
    if (key != null) {
      return Text.rich(TextSpan(children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: KeyedSubtree(
            key: key,
            child: Text(element.textContent, style: style),
          ),
        ),
      ]));
    }
    return Text.rich(TextSpan(text: element.textContent, style: style));
  }
}

/// Injects rare Unicode markers around case-insensitive matches of [query]
/// in plain-text lines (skipping fenced code blocks, images, link URLs, and
/// hex color prefixes) so markdown formatting stays intact and matches
/// highlight cleanly in yellow / active orange.
({String markdown, int count}) _injectFindMarks(
    String source, String query, int activeMatch) {
  final q = query.trim();
  if (q.isEmpty) return (markdown: source, count: 0);
  final re = RegExp(RegExp.escape(q), caseSensitive: false);
  final lines = source.split('\n');
  var inFence = false;
  var total = 0;

  final sepRe = RegExp(r'^\s*\|?[\s:-]+\|[\s|:-]*$');
  final imgRe = RegExp(r'!\[[^\]]*\]\([^)]*\)');
  final protectedRe = RegExp(
    r'\{\{#[0-9A-Fa-f]{6}/#[0-9A-Fa-f]{6}:|\]\([^)]*\)',
  );
  bool skipLine(String line) {
    final t = line.trim();
    return t.isEmpty || sepRe.hasMatch(t) || imgRe.hasMatch(t);
  }

  List<(int, int)> protectedRanges(String line) => [
        for (final m in protectedRe.allMatches(line)) (m.start, m.end),
      ];

  bool insideProtected(int start, int end, List<(int, int)> ranges) {
    for (final (rs, re_) in ranges) {
      if (start < re_ && end > rs) return true;
    }
    return false;
  }

  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (inFence || skipLine(line)) continue;
    final ranges = protectedRanges(line);
    for (final m in re.allMatches(line)) {
      if (!insideProtected(m.start, m.end, ranges)) total++;
    }
  }
  if (total == 0) return (markdown: source, count: 0);

  final target = ((activeMatch % total) + total) % total;
  inFence = false;
  var seen = 0;
  final out = <String>[];
  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      out.add(line);
      continue;
    }
    if (inFence || skipLine(line) || !re.hasMatch(line)) {
      out.add(line);
      continue;
    }
    final ranges = protectedRanges(line);
    final replaced = line.replaceAllMapped(re, (m) {
      if (insideProtected(m.start, m.end, ranges)) return m.group(0)!;
      final isCur = seen == target;
      seen++;
      final hit = m.group(0)!;
      return isCur ? '⟦fc⟧$hit⟦/fc⟧' : '⟦f⟧$hit⟦/f⟧';
    });
    out.add(replaced);
  }
  return (markdown: out.join('\n'), count: total);
}


/// Render a lesson body as a list of widgets, pulling every GitHub-style pipe
/// TABLE out into our own adaptive table widget (which flutter_markdown can't
/// do — its table either squishes wide tables or leaves narrow ones short) and
/// rendering the prose in between with normal (justified) Markdown.
List<Widget> buildMarkdownBlocks(BuildContext context, String src,
    {String? anchor,
    Key? anchorKey,
    GlobalKey? activeFindKey,
    ValueChanged<int>? onActiveBlock}) {
  final scheme = Theme.of(context).colorScheme;
  final style = appMarkdownStyle(context);
  var activeKeyClaimed = false;
  GlobalKey? claimActiveKey() {
    if (activeFindKey == null || activeKeyClaimed) return null;
    activeKeyClaimed = true;
    return activeFindKey;
  }
  final builders = markdownBuilders(context, claimActiveKey: claimActiveKey);
  final out = <Widget>[];
  final buf = <String>[];
  // matches the target subsection heading, e.g. "### 15.1 ..." for anchor "15.1"
  final anchorRe = anchor == null
      ? null
      : RegExp('^#{2,6}\\s+${RegExp.escape(anchor)}(\\D|\$)');
  var anchored = false;
  // Whether the last thing added was text: two pieces of text in a row get
  // the space MarkdownBody would have put between them as one block.
  var lastWasText = false;

  void flush() {
    if (buf.isNotEmpty) {
      if (lastWasText) out.add(SizedBox(height: style.blockSpacing ?? 8));
      final data = buf.join('\n');
      final indent = listIndentFor(
          data, style.listBullet, MediaQuery.textScalerOf(context));
      if (data.contains('⟦fc⟧')) {
        onActiveBlock?.call(out.length);
      }
      out.add(MarkdownBody(
          data: data,
          styleSheet: indent == style.listIndent
              ? style
              : style.copyWith(listIndent: indent),
          builders: builders,
          bulletBuilder: (p) => listMarker(p, style.listBullet),
          extensionSet: appExtensionSet,
          selectable: false));
      buf.clear();
      lastWasText = true;
    }
  }

  // Text is cut into one piece per subsection, and a long run of paragraphs
  // into pieces of about [_run] lines. The reader lays out only the pieces on
  // screen, and that is worth nothing if a chapter is one piece: plain text
  // used to collect until a table or a code block, so an appendix of word
  // entries - Appendix M is 138 KB - was a single widget laid out and painted
  // whole, which made it slow to open and stutter on every scroll.
  const run = 40;
  bool startsParagraph(String line) =>
      line.isNotEmpty &&
      !line.startsWith(RegExp(r'\s')) &&
      !RegExp(r'^([-*+]\s|\d+[.)]\s|>|\|)').hasMatch(line);

  final lines = src.split('\n');
  var i = 0;
  while (i < lines.length) {
    final trimmed = lines[i].trimLeft();
    if (RegExp(r'^#{1,6}\s').hasMatch(trimmed) ||
        (buf.length >= run &&
            buf.last.trim().isEmpty &&
            startsParagraph(lines[i]))) {
      flush();
    }
    // target subsection heading → flush and drop a keyed marker to scroll to
    if (!anchored && anchorRe != null && anchorRe.hasMatch(trimmed)) {
      flush();
      out.add(SizedBox(key: anchorKey, height: 0));
      anchored = true;
    }
    // fenced code block (``` or ~~~) → our own full-width grey block
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      flush();
      final marker = trimmed.substring(0, 3);
      final info = trimmed.substring(3).trim();
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith(marker)) {
        code.add(lines[i]);
        i++;
      }
      if (i < lines.length) i++; // skip the closing fence
      // the course's conjugation box travels as structured data, not a table
      // a guide's diagram, in the guide's colours (see SvgDiagram)
      if (info == 'svg') {
        out.add(SvgDiagram(source: code.join('\n')));
        lastWasText = false;
        continue;
      }
      if (info == 'conj') {
        try {
          final data = json.decode(code.join('\n')) as Map<String, dynamic>;
          out.add(ConjBox(data: data));
          lastWasText = false;
          continue;
        } catch (_) {
          // fall through and show it as a code block
        }
      }
      out.add(_CodeBlock(text: code.join('\n'), scheme: scheme));
      lastWasText = false;
      continue;
    }
    final next = i + 1 < lines.length ? lines[i + 1] : '';
    // a table = a header row with '|' immediately followed by a |---|---| rule
    if (lines[i].contains('|') && _isTableSeparator(next)) {
      flush();
      final block = <String>[lines[i], next];
      i += 2;
      while (i < lines.length &&
          lines[i].contains('|') &&
          lines[i].trim().isNotEmpty) {
        block.add(lines[i]);
        i++;
      }
      if (block.any((l) => l.contains('⟦fc⟧'))) {
        onActiveBlock?.call(out.length);
      }
      out.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: _MdTable(
          rows: _parseTable(block),
          scheme: scheme,
          claimActiveKey: claimActiveKey,
        ),
      ));
      lastWasText = false;
    } else {
      buf.add(lines[i]);
      i++;
    }
  }
  flush();
  return out;
}

bool _isTableSeparator(String s) {
  final t = s.trim();
  return t.contains('|') &&
      t.contains('-') &&
      RegExp(r'^[\s:|-]+$').hasMatch(t);
}

List<List<String>> _parseTable(List<String> block) {
  final rows = <List<String>>[];
  for (final raw in block) {
    final line = raw.trim();
    if (line.isEmpty || !line.contains('|')) continue;
    if (_isTableSeparator(line)) continue; // the |---|---| rule
    var s = line;
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    rows.add(s.split('|').map((c) => c.trim()).toList());
  }
  return rows;
}

class _CodeBlockBuilder extends MarkdownElementBuilder {
  final ColorScheme scheme;
  final GlobalKey? Function()? claimActiveKey;
  _CodeBlockBuilder(this.scheme, {this.claimActiveKey});

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element,
      TextStyle? preferredStyle, TextStyle? parentStyle) {
    var text = element.textContent;
    if (!text.contains('\n')) {
      final merged = parentStyle?.merge(preferredStyle) ?? preferredStyle;
      if (text.contains('⟦f⟧') || text.contains('⟦fc⟧')) {
        return Text.rich(TextSpan(
            children: _splitFindMarks(text, merged,
                claimActiveKey: claimActiveKey)));
      }
      if (!stressedWord.hasMatch(text)) return null;
      return Text.rich(TextSpan(children: unbrokenSpans(text, merged)));
    }
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    return _CodeBlock(text: text, scheme: scheme);
  }
}

/// A code block that FILLS the width with a grey background, keeps its
/// monospace/ASCII alignment (no wrapping), and scrolls sideways with an
/// always-visible bottom scrollbar when the content is wider than the screen.
class _CodeBlock extends StatelessWidget {
  final String text;
  final ColorScheme scheme;
  const _CodeBlock({required this.text, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: HScroll(
        // grey wraps only the code (the scroll bar sits below, outside it)
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Text(
          text,
          softWrap: false,
          style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              height: 1.35,
              color: scheme.onSurface),
        ),
      ),
    );
  }
}

/// A diagram's SVG in a theme: build_docs.py writes the colours it uses
/// above it, a name with a light and a dark shade each
/// (`--c-now #C23E2B #FF7C64`), and `@bg` for what lies behind it.
String themedSvg(String source, bool dark, Color background) {
  final lines = source.split('\n');
  final start = math.max(lines.indexWhere((l) => l.startsWith('<svg')), 0);
  var svg = lines.sublist(start).join('\n');
  final bg = (background.toARGB32() & 0xFFFFFF).toRadixString(16);
  for (final line in lines.take(start)) {
    final p = line.split(' ');
    if (p.length < 3) continue;
    final shade = dark ? p[2] : p[1];
    svg = svg.replaceAll(
        'var(${p[0]})', shade == '@bg' ? '#${bg.padLeft(6, '0')}' : shade);
  }
  return svg;
}

/// A guide's diagram: a timeline, a scene, the mark a legend explains.
///
/// The guides draw them in SVG, in colours of their own by name, each with a
/// light and a dark shade; build_docs.py writes the names and both shades
/// above the picture (`--c-now #C23E2B #FF7C64`), and the theme's shade goes
/// in here. `@bg` is the reader's own background: the halo round a label
/// that hides the lines behind it.
class SvgDiagram extends StatelessWidget {
  final String source;
  const SvgDiagram({super.key, required this.source});

  static const _pad = 8.0;

  /// The picture's width and height as drawn, 300 x 150 without a viewBox.
  (double, double) get _box {
    final m = RegExp(r'viewBox="([^"]+)"').firstMatch(source);
    final v = m?[1]!.trim().split(RegExp(r'[\s,]+')).map(double.parse);
    return v == null || v.length < 4
        ? (300.0, 150.0)
        : (v.elementAt(2), v.elementAt(3));
  }

  /// How wide it is drawn in [room]: a timeline (800 across) as it is, but
  /// never under 560 so its labels stay readable - scrolled sideways on a
  /// phone; a small scene or mark half as large again.
  double widthIn(double room) {
    final (w, _) = _box;
    final want = w >= 400 ? w : w * 1.5;
    return math.max(math.min(want, room), w >= 400 ? math.min(560, want) : 0);
  }

  /// Its height in [room], with the sideways scrollbar when it needs one.
  double heightIn(double room) {
    final (w, h) = _box;
    final width = widthIn(room);
    return width * h / w + _pad * 2 + (width > room ? 21 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final svg = themedSvg(
        source, theme.brightness == Brightness.dark, theme.colorScheme.surface);
    final (w, h) = _box;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: _pad),
      child: LayoutBuilder(builder: (context, room) {
        final width = widthIn(room.maxWidth);
        final picture =
            SvgPicture.string(svg, width: width, height: width * h / w);
        return width > room.maxWidth
            ? HScroll(forceVisible: true, child: picture)
            : Align(alignment: Alignment.centerLeft, child: picture);
      }),
    );
  }
}

/// An adaptive markdown table. Up to 3 columns stretch to fill the full width
/// (no empty gap, no overflow); 4+ columns keep a readable fixed width and
/// scroll sideways with an always-visible bottom scrollbar.
class _MdTable extends StatelessWidget {
  final List<List<String>> rows;
  final ColorScheme scheme;
  final GlobalKey? Function()? claimActiveKey;
  const _MdTable({required this.rows, required this.scheme, this.claimActiveKey});

  // a guide's own colours (hexMark), then the rest of the cell
  InlineSpan _inline(String text, TextStyle base) {
    // a correction on a line of its own, as in the text (_CorrectionSyntax)
    text = text
        .replaceFirst(RegExp('^$_correctionArrow'), '')
        .replaceAll(correctionArrow, '\n');
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in hexMark.allMatches(text)) {
      if (m.start > last) {
        spans.add(_marked(text.substring(last, m.start), base));
      }
      final dark = scheme.brightness == Brightness.dark;
      spans.add(_marked(
          m[3]!,
          base.copyWith(
              color: hexColor(dark ? m[2]! : m[1]!),
              fontWeight: FontWeight.w600)));
      last = m.end;
    }
    if (last < text.length) spans.add(_marked(text.substring(last), base));
    return TextSpan(children: [for (final s in spans) ..._whole(s)]);
  }

  // a transcription drawn whole (unbrokenSpans), as it is outside a table:
  // a cell's "/təˈmeɪtoʊ/" broke at its stress mark
  static Iterable<InlineSpan> _whole(InlineSpan span) =>
      span is TextSpan && span.text != null && span.children == null
          ? unbrokenSpans(span.text!, span.style)
          : [span];

  // minimal inline markdown → styled spans (bold / italic / code)
  InlineSpan _marked(String text, TextStyle base) {
    final spans = <InlineSpan>[];
    final re = RegExp(
        r'⟦fc⟧(.+?)⟦/fc⟧|⟦f⟧(.+?)⟦/f⟧'
        r'|==(.+?)==|%%(.+?)%%|!!(.+?)!!|\+\+(.+?)\+\+'
        r'|\*\*\*(.+?)\*\*\*|\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`|_(.+?)_',
        dotAll: true); // across a correction's line break
    var last = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > last) {
        spans.addAll(verdictSpans(text.substring(last, m.start), base,
            scheme.brightness == Brightness.dark));
      }
      // find highlights and course colored text, recursively inside formatted spans
      if (m.group(1) != null) {
        final activeStyle = base.copyWith(
            backgroundColor: const Color(0xFFFF9800),
            color: Colors.black,
            fontWeight: FontWeight.bold);
        final k = claimActiveKey?.call();
        if (k != null) {
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: KeyedSubtree(key: k, child: Text(m.group(1)!, style: activeStyle)),
          ));
        } else {
          spans.add(TextSpan(text: m.group(1), style: activeStyle));
        }
      } else if (m.group(2) != null) {
        spans.add(TextSpan(
            text: m.group(2),
            style: base.copyWith(
                backgroundColor: const Color(0xFFFFEB3B),
                color: Colors.black)));
      } else if (m.group(3) != null) {
        spans.add(_marked(
            m.group(3)!,
            base.copyWith(
                color: scheme.primary, fontWeight: FontWeight.w500)));
      } else if (m.group(4) != null) {
        spans.add(_marked(
            m.group(4)!,
            base.copyWith(color: scheme.onSurfaceVariant)));
      } else if (m.group(5) != null) {
        spans.add(_marked(
            m.group(5)!,
            base.copyWith(
                color: const Color(0xFFD32F2F), fontWeight: FontWeight.w500)));
      } else if (m.group(6) != null) {
        spans.add(_marked(
            m.group(6)!,
            base.copyWith(
                color: const Color(0xFF2E7D32), fontWeight: FontWeight.w500)));
      } else if (m.group(7) != null) {
        spans.add(_marked(
            m.group(7)!,
            base.copyWith(
                fontWeight: FontWeight.bold, fontStyle: FontStyle.italic)));
      } else if (m.group(8) != null) {
        spans.add(_marked(
            m.group(8)!, base.copyWith(fontWeight: FontWeight.bold)));
      } else if (m.group(9) != null) {
        spans.add(_marked(
            m.group(9)!, base.copyWith(fontStyle: FontStyle.italic)));
      } else if (m.group(10) != null) {
        spans.add(TextSpan(
            children: _splitFindMarks(
                m.group(10)!,
                base.copyWith(fontFamily: 'monospace'),
                claimActiveKey: claimActiveKey)));
      } else if (m.group(11) != null) {
        spans.add(_marked(
            m.group(11)!, base.copyWith(fontStyle: FontStyle.italic)));
      }
      last = m.end;
    }
    if (last < text.length) {
      spans.addAll(verdictSpans(
          text.substring(last), base, scheme.brightness == Brightness.dark));
    }
    return TextSpan(children: [for (final s in spans) ..._whole(s)]);
  }

  TableRow _row(List<String> cells, bool head, int cols,
      {bool stackItems = false}) {
    final base = TextStyle(
        fontSize: 13,
        height: 1.3,
        color: scheme.onSurface,
        fontWeight: head ? FontWeight.bold : FontWeight.normal);
    final padded = [...cells];
    while (padded.length < cols) {
      padded.add('');
    }
    return TableRow(
      children: [
        for (final c in padded)
          Padding(
            // the conjugation box hugs its content, so its columns need a
            // little more air between them
            padding: stackItems
                ? const EdgeInsets.fromLTRB(14, 6, 22, 6)
                : const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            // the course stacks interchangeable words (I / you / we / they)
            // down a cell; markdown can't hold a newline in one, so the
            // importer joins them with " · " and they are split back here
            child: stackItems && c.contains(' · ')
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final part in c.split(' · '))
                        Text.rich(_inline(
                            part.trim(),
                            base.copyWith(
                                fontSize: 12.5, fontStyle: FontStyle.italic))),
                    ],
                  )
                : Text.rich(_inline(c, base),
                    textAlign: head ? TextAlign.center : TextAlign.left),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    // A table whose first row is blank has no real header — drop it and style
    // every row as a data row. The importer additionally marks the course's
    // conjugation boxes (all cells border:none in the source) with a sentinel,
    // so those render as a borderless card while ruled tables keep their lines.
    final firstCell = rows.first.isEmpty ? '' : rows.first.first.trim();
    final isCard = firstCell == '~card~';
    final headless = isCard || rows.first.every((c) => c.trim().isEmpty);
    final body = headless ? rows.sublist(1) : rows;
    if (body.isEmpty) return const SizedBox.shrink();
    final cols = body.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    // A headless table is a course conjugation box: the original draws it as
    // ONE tinted, bordered card with no lines between the cells.
    final border = isCard
        ? const TableBorder()
        : TableBorder.all(color: scheme.outlineVariant, width: 0.7);
    final children = [
      for (var i = 0; i < body.length; i++)
        _row(body[i], !headless && i == 0, cols, stackItems: isCard)
    ];

    // Decide by AVAILABLE width, not column count: if every column can get at
    // least a readable minimum, stretch them to FILL the width (no empty gap);
    // otherwise keep a comfortable fixed width and scroll sideways (better than
    // squishing a many-column table to one word per line).
    const minCol = 150.0;
    // the course's conjugation box: one tinted, softly bordered card
    Widget card(Widget child) => isCard
        ? Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              border: Border.all(color: const Color(0xFF87C9FF)),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: child,
          )
        : child;
    return LayoutBuilder(
      builder: (context, constraints) {
        final avail = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        // The course's conjugation box is an HTML table with no width, so it
        // shrinks to fit its content — columns sized to their text, the whole
        // box only as wide as it needs, left-aligned in the flow.
        if (isCard) {
          return HScroll(
            forceVisible: false,
            child: Align(
              alignment: Alignment.centerLeft,
              child: IntrinsicWidth(
                child: card(Table(
                  defaultColumnWidth: const IntrinsicColumnWidth(),
                  border: border,
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: children,
                )),
              ),
            ),
          );
        }
        // a column is never narrower than its longest word at this text
        // size: 150 pixels split "Ditransitive" in two at 200%
        final longest = _longestWords(context, body, cols);
        if (cols * minCol <= avail &&
            longest.fold(0.0, (a, b) => a + b) <= avail) {
          // A table stretched across a 1900px desktop window gives absurdly
          // wide cells, so cap the TABLE (the prose around it stays full width).
          const maxTable = 900.0;
          final table = Table(
            columnWidths: {
              for (var i = 0; i < cols; i++)
                i: MaxColumnWidth(
                    FixedColumnWidth(longest[i]), const FlexColumnWidth()),
            },
            border: border,
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: children,
          );
          if (avail <= maxTable) return card(table);
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxTable),
              child: card(table),
            ),
          );
        }
        // its scrollbar right under it
        return HScroll(
          forceVisible: true, // this branch is only used when it overflows
          child: card(Table(
            columnWidths: {
              for (var i = 0; i < cols; i++)
                i: FixedColumnWidth(math.max(minCol, longest[i])),
            },
            border: border,
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: children,
          )),
        );
      },
    );
  }

  /// Each column's longest word, with its cell's padding, at the app's text
  /// size (bold, as some words are).
  static List<double> _longestWords(
      BuildContext context, List<List<String>> body, int cols) {
    final scaler = MediaQuery.textScalerOf(context);
    final longest = List<double>.filled(cols, 0);
    final measured = <String, double>{};
    for (final r in body) {
      for (final (i, cell) in r.indexed) {
        final plain = cell
            .replaceAllMapped(hexMark, (m) => m[3]!)
            .replaceAll(RegExp(r'⟦/?fc?⟧|==|%%|!!|\+\+|\*\*|[*_`]'), '');
        for (final word in plain.split(RegExp(r'\s+|(?<=-)'))) {
          if (word.isEmpty) continue;
          final w = measured.putIfAbsent(word, () {
            final painter = TextPainter(
                text: TextSpan(
                    text: word,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1)
              ..layout();
            final w = painter.width;
            painter.dispose();
            return w;
          });
          longest[i] = math.max(longest[i], w + 18 + 1);
        }
      }
    }
    return longest;
  }
}

/// Horizontal scroll with a real scroll indicator laid out BELOW the content
/// (only shown when the content overflows). A plain overlay Scrollbar paints
/// over the last row and mis-positions when the block is taller than the screen
/// — an under-bar sits cleanly below the table/code and tracks the position.
class HScroll extends StatefulWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool forceVisible; // caller knows the content overflows (wide table)
  final BoxDecoration? decoration; // wraps ONLY the scroll area (bar stays out)
  // or a whole frame round the scroll area - a guide's table card - the bar
  // under it
  final Widget Function(Widget area)? frame;
  final Color? thumbColor; // defaults to the accent colour
  const HScroll(
      {super.key,
      required this.child,
      this.thumbColor,
      this.padding = EdgeInsets.zero,
      this.forceVisible = false,
      this.decoration,
      this.frame});
  @override
  State<HScroll> createState() => HScrollState();
}

class HScrollState extends State<HScroll> {
  final ScrollController _c = ScrollController();
  bool _scrollable = false;
  bool _hoverBar = false;
  bool _draggingBar = false;
  double _frac = 0; // 0..1 scroll position
  double _viewFrac = 1; // viewport / total (thumb width fraction)
  void _stepBy(double delta) {
    if (!_c.hasClients) return;
    final max = _c.position.maxScrollExtent;
    if (max <= 0) return;
    final target = (_c.position.pixels + delta).clamp(0.0, max);
    _c.animateTo(target,
        duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_update);
    _scheduleUpdate();
  }

  // retry until the scroll view has attached its controller, then measure
  void _scheduleUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_c.hasClients) {
        _scheduleUpdate();
        return;
      }
      _update();
    });
  }

  @override
  void dispose() {
    _c.removeListener(_update);
    _c.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_c.hasClients) return;
    final p = _c.position;
    final max = p.maxScrollExtent;
    final vp = p.viewportDimension;
    final total = max + vp;
    final scrollable = max > 1.0;
    final viewFrac = total > 0 ? (vp / total).clamp(0.10, 1.0) : 1.0;
    final frac = max > 0 ? (p.pixels / max).clamp(0.0, 1.0) : 0.0;
    if (scrollable != _scrollable ||
        (viewFrac - _viewFrac).abs() > 0.002 ||
        (frac - _frac).abs() > 0.002) {
      setState(() {
        _scrollable = scrollable;
        _viewFrac = viewFrac;
        _frac = frac;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // re-measure after each layout (content size / text-scale changes)
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
    final showBar = _scrollable || widget.forceVisible;
    // let a MOUSE drag the content sideways too (desktop has no touch and the
    // wheel scrolls the page vertically)
    final behavior = ScrollConfiguration.of(context).copyWith(dragDevices: {
      PointerDeviceKind.touch,
      PointerDeviceKind.mouse,
      PointerDeviceKind.trackpad,
      PointerDeviceKind.stylus,
    });
    final Widget area = Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && _c.hasClients) {
          final max = _c.position.maxScrollExtent;
          if (max <= 0) return;
          final shift = HardwareKeyboard.instance.isShiftPressed;
          final dx = event.scrollDelta.dx != 0
              ? event.scrollDelta.dx
              : (shift ? event.scrollDelta.dy : 0.0);
          if (dx != 0) {
            _c.jumpTo((_c.position.pixels + dx).clamp(0.0, max));
          }
        }
      },
      onPointerMove: (event) {
        if (event.buttons == kMiddleMouseButton && _c.hasClients) {
          final max = _c.position.maxScrollExtent;
          if (max > 0) {
            _c.jumpTo((_c.position.pixels - event.delta.dx).clamp(0.0, max));
          }
        }
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _update());
          return false;
        },
        child: ScrollConfiguration(
          behavior: behavior,
          child: SingleChildScrollView(
            controller: _c,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: widget.padding,
            child: widget.child,
          ),
        ),
      ),
    );
    final isLight = Theme.of(context).brightness == Brightness.light;
    final thumbBase = widget.thumbColor ??
        (isLight ? const Color(0xFFB3C9E8) : scheme.primary);
    final thumbActive = (_hoverBar || _draggingBar)
        ? (isLight && widget.thumbColor == null
            ? const Color(0xFF93B3DE)
            : thumbBase.withValues(alpha: 0.85))
        : (isLight && widget.thumbColor == null
            ? const Color(0xFFB3C9E8)
            : thumbBase.withValues(alpha: 0.62));
    final trackColor = isLight
        ? const Color(0xFFEEF3FA)
        : scheme.outlineVariant.withValues(alpha: 0.45);
    final arrowActiveColor =
        isLight ? const Color(0xFF8AA8D0) : scheme.onSurfaceVariant;
    final arrowDisabledColor =
        isLight ? const Color(0xFFD5E1F0) : scheme.outlineVariant;
    Widget buildBar({Key? barKey, EdgeInsets? pad}) => NotCopyable(
          child: Padding(
            key: barKey,
            padding: pad ?? const EdgeInsets.fromLTRB(2, 4, 2, 2),
            child: Row(
              children: [
                if (_scrollable)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _frac > 0.001
                        ? () => _stepBy(
                            -(_c.position.viewportDimension * 0.6))
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 4),
                      child: Icon(
                        Icons.chevron_left,
                        size: 18,
                        color: _frac > 0.001
                            ? arrowActiveColor
                            : arrowDisabledColor,
                      ),
                    ),
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, cns) {
                      final trackW = cns.maxWidth;
                      final thumbW =
                          (trackW * _viewFrac).clamp(32.0, trackW);
                      final left = (trackW - thumbW) * _frac;
                      final denom = trackW - thumbW;
                      void jumpToThumbLeft(double thumbLeft) {
                        if (!_c.hasClients) return;
                        final max = _c.position.maxScrollExtent;
                        final f = denom > 0
                            ? (thumbLeft / denom).clamp(0.0, 1.0)
                            : 0.0;
                        _c.jumpTo(f * max);
                      }

                      return MouseRegion(
                        onEnter: (_) => setState(() => _hoverBar = true),
                        onExit: (_) => setState(() => _hoverBar = false),
                        cursor: _draggingBar
                            ? SystemMouseCursors.grabbing
                            : SystemMouseCursors.grab,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => jumpToThumbLeft(
                              d.localPosition.dx - thumbW / 2),
                          onHorizontalDragStart: (_) =>
                              setState(() => _draggingBar = true),
                          onHorizontalDragEnd: (_) =>
                              setState(() => _draggingBar = false),
                          onHorizontalDragCancel: () =>
                              setState(() => _draggingBar = false),
                          onHorizontalDragUpdate: (d) {
                            if (!_c.hasClients) return;
                            final max = _c.position.maxScrollExtent;
                            final delta =
                                denom > 0 ? d.delta.dx / denom * max : 0.0;
                            _c.jumpTo(
                                (_c.position.pixels + delta).clamp(0.0, max));
                          },
                          child: SizedBox(
                            width: trackW,
                            height: 28,
                            child: Stack(
                              children: [
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: 11,
                                  child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: trackColor,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: left,
                                  top: 9,
                                  child: Container(
                                    width: thumbW,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: thumbActive,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_scrollable)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _frac < 0.999
                        ? () => _stepBy(
                            _c.position.viewportDimension * 0.6)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 4),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: _frac < 0.999
                            ? arrowActiveColor
                            : arrowDisabledColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.frame?.call(area) ??
            Container(decoration: widget.decoration, child: area),
        if (showBar)
          buildBar(barKey: const ValueKey('hscroll-bar')),
      ],
    );
  }
}

/// The shared reading view for a lesson OR a guide: a "where am I" header
/// (full title + level + chapter), the markdown body (adaptive tables +
/// full-width code blocks + justified prose) and optional trailing widgets
/// (e.g. the practice cards), all in one smooth vertical scroll.
class ReadingView extends StatefulWidget {
  final String title;
  final String levelName; // '' → no level chip (guides)
  final String meta; // already-localized "Lesson 5 · Chapter 33"
  final String markdown;
  final List<Widget> trailing;
  final String? anchor; // subsection number to scroll to (e.g. "15.1")
  final String loading; // the line under the spinner of a long text

  /// A text already drawn - a guide's page (lib/docs/doc_view.dart) - in
  /// place of [markdown]: none till it is loaded, the spinner meanwhile.
  final List<Widget>? blocks;
  final int start; // the block to open at
  final GlobalKey? anchorKey; // the subsection within it, put at the top
  final String findQuery;
  final int activeMatch;
  final ValueChanged<int>? onMatchCount;
  final int? scrollToBlockIndex;
  final Object? scrollNonce;
  final GlobalKey? activeFindKey;
  const ReadingView({
    super.key,
    required this.title,
    required this.levelName,
    required this.meta,
    required this.markdown,
    this.trailing = const [],
    this.anchor,
    this.loading = '',
    this.findQuery = '',
    this.activeMatch = 0,
    this.onMatchCount,
  })  : blocks = null,
        start = 0,
        anchorKey = null,
        scrollToBlockIndex = null,
        scrollNonce = null,
        activeFindKey = null;

  const ReadingView.blocks({
    super.key,
    required List<Widget> this.blocks,
    this.start = 0,
    this.anchorKey,
    this.loading = '',
    this.findQuery = '',
    this.activeMatch = 0,
    this.onMatchCount,
    this.scrollToBlockIndex,
    this.scrollNonce,
    this.activeFindKey,
  })  : title = '',
        levelName = '',
        meta = '',
        markdown = '',
        trailing = const [],
        anchor = null;

  @override
  State<ReadingView> createState() => _ReadingViewState();
}

/// A chapter, a guide or a lesson's text, with a scrollbar that keeps pace
/// with it.
///
/// The text is cut into one piece per subsection (buildMarkdownBlocks).
/// Nearly every text - all below [_heavy] characters - is laid out whole as
/// it opens (a longer one once its page has slid in, so the slide does not
/// stutter), so the list knows its length to the pixel and the scrollbar is
/// an ordinary one, exact. The longest few would make a phone wait for
/// seconds (Appendix M is 138 KB), and laid out bit by bit while being read
/// they lagged: they lay out only what is near the screen, so they open at
/// once, and their scrollbar goes by each piece's height worked out from its
/// characters (_Gauge) instead.
///
/// The scrollbar once counted pieces, every piece the same: the title, a
/// divider or the 8-pixel gap between two paragraphs counted as much as a
/// screenful of text, so the thumb leapt where they passed - at the top of
/// every text, and all through those cut into few pieces (Appendix L).
class _ReadingViewState extends State<ReadingView> {
  // characters: up to [_blink] a text is laid out on the frame its page opens;
  // up to [_heavy] whole, once the page has slid in; above, piece by piece
  static const _blink = 0;
  static const _heavy = 30000;
  static const _anchor = ValueKey('reading-anchor');
  final _jump = ItemScrollController();
  final _positions = ItemPositionsListener.create();
  bool _ready = false; // a long text waits for a new route to slide in

  // the text's pieces, made once per text, theme and text size
  List<Widget>? _blocks;
  Object? _blocksFor;
  final _activeFindKey = GlobalKey();
  int _lastReportedMatches = -1;
  int _activeBlockIndex = -1;
  int _lastScrolledMatchKey = -1;
  Object? _lastExternalScrollNonce;

  void _scrollToFindMatch(int targetIdx, int itemCount, GlobalKey? key) {
    if (itemCount <= 0) return;
    final clamped = targetIdx.clamp(0, itemCount - 1);
    void ensureExact() {
      if (!mounted || key == null) return;
      final ctx = key.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 180),
          alignment: 0.30,
          curve: Curves.easeOut,
        );
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final alreadyVisible = key?.currentContext != null;
      if (alreadyVisible) {
        ensureExact();
        return;
      }
      if (_jump.isAttached) {
        _jump
            .scrollTo(
              index: clamped,
              duration: const Duration(milliseconds: 170),
              alignment: 0.22,
            )
            .then((_) {
          if (!mounted) return;
          WidgetsBinding.instance.addPostFrameCallback((_) => ensureExact());
        });
      }
    });
  }

  /// Where the reader is: 0 at the top, 1 at the end; null while the whole
  /// text fits on the screen.
  final _place = ValueNotifier<double?>(null);

  /// The list's own scroll position, for a text laid out whole.
  ScrollPosition? _scroll;

  /// A long text's pieces' heights, guessed, and the sums of those before
  /// each piece; and the screen's height.
  List<double> _guess = const [];
  List<double> _before = const [0];
  Object? _guessFor;
  double _screen = 0;

  // a page already drawn is laid out whole too
  bool get _whole => widget.blocks != null || widget.markdown.length <= _heavy;

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_placeAmongGuesses);
  }

  @override
  void dispose() {
    _positions.itemPositions.removeListener(_placeAmongGuesses);
    _place.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    // a short text is laid out at once; a longer one, and a guide's page,
    // once the page has slid in
    if (widget.blocks == null && widget.markdown.length <= _blink) {
      _ready = true;
      return;
    }
    // building on the frame the page slides in would stutter the slide
    final opening = ModalRoute.of(context)?.animation;
    if (opening == null || opening.isCompleted) {
      _showSoon();
      return;
    }
    void whenOpen(AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        opening.removeStatusListener(whenOpen);
        _showSoon();
      }
    }

    opening.addStatusListener(whenOpen);
  }

  bool _settled = false;

  /// A subsection inside one of a page's blocks (a card in a gallery): once
  /// laid out, put at the top of the screen too.
  void _settle() {
    final key = widget.anchorKey;
    if (_settled || key == null) return;
    _settled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = key.currentContext;
      if (at != null && at.mounted) {
        Scrollable.ensureVisible(at, alignment: 0.02);
      }
    });
  }

  void _showSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _ready = true);
      });

  List<Widget> _textBlocks(BuildContext context) {
    final q = widget.findQuery.trim();
    final key = (
      widget.markdown,
      widget.anchor,
      q,
      q.isEmpty ? 0 : widget.activeMatch,
      Theme.of(context).brightness,
      MediaQuery.textScalerOf(context),
    );
    if (_blocks == null || _blocksFor != key) {
      _blocksFor = key;
      var mdText = widget.markdown;
      var matchCount = 0;
      _activeBlockIndex = -1;
      if (q.isNotEmpty) {
        final res = _injectFindMarks(widget.markdown, q, widget.activeMatch);
        mdText = res.markdown;
        matchCount = res.count;
      }
      if (widget.onMatchCount != null && matchCount != _lastReportedMatches) {
        _lastReportedMatches = matchCount;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onMatchCount?.call(matchCount);
        });
      }
      final built = buildMarkdownBlocks(
        context,
        mdText,
        anchor: widget.anchor,
        anchorKey: _anchor,
        activeFindKey: q.isNotEmpty && matchCount > 0 ? _activeFindKey : null,
        onActiveBlock: (idx) {
          if (_activeBlockIndex < 0) _activeBlockIndex = idx;
        },
      );
      _blocks = built;
      if (q.isNotEmpty && matchCount > 0 && _activeBlockIndex >= 0) {
        final scrollKey = Object.hash(q, widget.activeMatch, matchCount);
        if (scrollKey != _lastScrolledMatchKey) {
          _lastScrolledMatchKey = scrollKey;
          // Header in ReadingView.build has 6 items before ..._textBlocks
          _scrollToFindMatch(
            _activeBlockIndex + 6,
            built.length + 6 + widget.trailing.length,
            _activeFindKey,
          );
        }
      }
    }
    return _blocks!;
  }

  /// A text laid out whole: its place is the list's own, to the pixel.
  bool _scrolled(ScrollMetrics m, BuildContext? from, int depth) {
    // the list itself, not a table scrolled sideways inside it
    if (!_whole || depth != 0 || m.axis != Axis.vertical) return false;
    _scroll =
        from?.findAncestorStateOfType<ScrollableState>()?.position ?? _scroll;
    final span = m.maxScrollExtent - m.minScrollExtent;
    _place.value =
        span < 1 ? null : ((m.pixels - m.minScrollExtent) / span).clamp(0, 1);
    return false;
  }

  /// A long text's place: the guessed heights above the screen against those
  /// below it, counting the cut-off parts of the pieces at its edges. That
  /// only grows while the reader scrolls down, and never moves by itself.
  void _placeAmongGuesses() {
    if (_whole || _guess.isEmpty) return;
    final on = _positions.itemPositions.value
        .where((p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1);
    if (on.isEmpty) return;
    final first = on.reduce((a, b) => a.index < b.index ? a : b);
    final last = on.reduce((a, b) => a.index > b.index ? a : b);
    if (last.index >= _guess.length) return;
    double cut(ItemPosition p, double edge) {
      final h = p.itemTrailingEdge - p.itemLeadingEdge;
      return h <= 0 ? 0 : ((edge - p.itemLeadingEdge) / h).clamp(0.0, 1.0);
    }

    final above = _before[first.index] + cut(first, 0) * _guess[first.index];
    final below = _before.last -
        _before[last.index + 1] +
        (1 - cut(last, 1)) * _guess[last.index];
    _place.value = above + below < 1 ? null : above / (above + below);
  }

  void _guessHeights(BuildContext context, List<Widget> items, double width) {
    final key =
        (_blocks, items.length, width, MediaQuery.textScalerOf(context));
    if (key == _guessFor) return;
    _guessFor = key;
    final gauge = _Gauge(context, width, widget.markdown);
    _guess = [for (final w in items) gauge.height(w)];
    final before = [0.0];
    for (final h in _guess) {
      before.add(before.last + h);
    }
    _before = before;
  }

  /// The thumb held at [t] of its track: the text goes to that place.
  void _dragTo(double t) {
    if (_whole) {
      final s = _scroll;
      if (s == null || !s.hasContentDimensions) return;
      s.jumpTo(s.minScrollExtent + t * (s.maxScrollExtent - s.minScrollExtent));
      return;
    }
    if (_guess.isEmpty || _screen <= 0) return;
    // the piece with that much of the text above it, and how far into it
    final want = t * math.max(0.0, _before.last - _screen);
    var lo = 0, hi = _guess.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (_before[mid] <= want) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    _jump.jumpTo(index: lo, alignment: -(want - _before[lo]) / _screen);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || (widget.blocks?.isEmpty ?? false)) {
      return Loading(widget.loading);
    }
    if (widget.blocks != null &&
        widget.scrollToBlockIndex != null &&
        widget.scrollNonce != null &&
        widget.scrollNonce != _lastExternalScrollNonce) {
      _lastExternalScrollNonce = widget.scrollNonce;
      _scrollToFindMatch(
        widget.scrollToBlockIndex!,
        widget.blocks!.length,
        widget.activeFindKey,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    // keep the last lines clear of the Android system nav bar (3 buttons)
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final items = widget.blocks ??
        <Widget>[
          Text.rich(titleSpan(widget.title),
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.levelName.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(widget.levelName,
                      style: TextStyle(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                          fontSize: 12)),
                ),
              if (widget.meta.isNotEmpty)
                Text(widget.meta,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: scheme.primary)),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),
          ..._textBlocks(context),
          // what follows the text - a lesson's practice buttons - is pressed,
          // not read
          for (final w in widget.trailing) NotCopyable(child: w),
        ];
    final start = widget.blocks != null
        ? widget.start
        : items.indexWhere((w) => w.key == _anchor);
    _settle();
    // the text can be selected and copied (Copyable): this is the screen it
    // is read on; the scrollbar is not text
    return Copyable(
      child: LayoutBuilder(builder: (context, box) {
        _screen = box.maxHeight;
        // on a wide screen the text keeps a reading width, centred: a line
        // across a 2560-pixel monitor is not read (a guide's page keeps the
        // width its own page gives it)
        final sides = widget.blocks != null
            ? EdgeInsets.zero
            : pageSides(box.maxWidth - 32, pageWidth(context, reading: true));
        if (!_whole) {
          _guessHeights(context, items, box.maxWidth - 32 - sides.horizontal);
        }
        return Stack(children: [
          // On a desktop Flutter puts its own scrollbar on every list; only
          // the one below is wanted, the same on every platform.
          ScrollConfiguration(
            behavior:
                ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) => _scrolled(n.metrics, n.context, n.depth),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) => _scrolled(n.metrics, n.context, n.depth),
                child: ScrollablePositionedList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) => items[i],
                  itemScrollController: _jump,
                  itemPositionsListener: _positions,
                  initialScrollIndex: start < 0 ? 0 : start,
                  initialAlignment: start < 0 ? 0 : 0.02,
                  // laid out whole, the list knows its length to the pixel
                  minCacheExtent: _whole ? 1e7 : null,
                  padding: EdgeInsets.fromLTRB(
                      16 + sides.left, 16, 16 + sides.right, 24 + bottomInset),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: bottomInset,
            right: 0,
            child: NotCopyable(
              child: _ReadingScrollbar(place: _place, onDrag: _dragTo),
            ),
          ),
        ]);
      }),
    );
  }
}

/// About how tall a piece of a text will be, worked out from its characters.
///
/// A long text's scrollbar needs the height of every piece, and laying them
/// all out is what such a text cannot afford. The guess counts lines: the
/// characters of each paragraph, list item, heading and table cell, at the
/// average width the text's own characters have in its own font and size.
class _Gauge {
  final double width;
  final TextScaler scaler;
  final MarkdownStyleSheet sheet;
  final TextTheme theme;
  late final double em; // a character's average width, in font sizes

  _Gauge(BuildContext context, this.width, String text)
      : scaler = MediaQuery.textScalerOf(context),
        sheet = appMarkdownStyle(context),
        theme = Theme.of(context).textTheme {
    final p = sheet.p ?? const TextStyle(fontSize: 14);
    final sample = plain(text.length > 3000 ? text.substring(0, 3000) : text);
    final painter = TextPainter(
      text: TextSpan(text: sample, style: p),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    em = sample.isEmpty
        ? 0.5
        : painter.width / sample.length / scaler.scale(p.fontSize ?? 14);
    painter.dispose();
  }

  /// The text a reader sees: no markdown, one space between words.
  static String plain(String s) => s
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'==|%%|!!|\+\+|[*_`#>|]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  double _line(TextStyle? s) =>
      scaler.scale(s?.fontSize ?? 14) * (s?.height ?? 1.3);

  /// The lines [chars] characters take at [size] in [w] pixels; a little of
  /// every line is left over where a word did not fit ([fill] is what is
  /// used), more of it in a narrow table column.
  int _lines(int chars, double size, double w,
      {double bold = 1, double fill = 0.94}) {
    final long = chars * em * bold * scaler.scale(size);
    return math.max(1, (long / (math.max(w, 40) * fill)).ceil());
  }

  double height(Widget w) {
    if (w is SizedBox) return w.height ?? 0;
    if (w is Divider) return w.height ?? 16;
    if (w is NotCopyable) return height(w.child);
    if (w is Padding) {
      return w.padding.vertical + (w.child == null ? 0 : height(w.child!));
    }
    if (w is MarkdownBody) return _markdown(w.data);
    if (w is _MdTable) return _table(w.rows);
    if (w is _CodeBlock) return _code(w.text);
    if (w is ConjBox) return _conj(w.data);
    if (w is SvgDiagram) return w.heightIn(width);
    if (w is Text) {
      final s = w.style ?? theme.bodyMedium;
      return _lines(plain(w.data ?? w.textSpan?.toPlainText() ?? '').length,
              s?.fontSize ?? 14, width,
              bold: 1.08) *
          _line(s);
    }
    if (w is Wrap) return _wrap(w);
    return 76; // a practice card
  }

  /// The level chip and the chapter line under the title: side by side, or
  /// one under the other, each wrapping when it is wider than the screen.
  double _wrap(Wrap w) {
    var x = 0.0, run = 0.0, h = 0.0;
    for (final c in w.children) {
      final chip = c is Container;
      final t = c is Container ? c.child : c;
      if (t is! Text) continue;
      final s = t.style ?? theme.bodyMedium;
      final long = plain(t.data ?? '').length *
              em *
              (chip ? 1.05 : 1) *
              scaler.scale(s?.fontSize ?? 14) +
          (chip ? 20 : 0);
      final lines = math.max(1, (long / (width * 0.94)).ceil());
      final tall =
          lines * scaler.scale(s?.fontSize ?? 14) * 1.43 + (chip ? 8 : 0);
      if (x > 0 && x + w.spacing + long > width) {
        h += run + w.runSpacing;
        x = run = 0;
      }
      x += (x > 0 ? w.spacing : 0) + math.min(long, width);
      run = math.max(run, tall);
    }
    return h + run;
  }

  double _markdown(String data) {
    final heads = [sheet.h1, sheet.h2, sheet.h3, sheet.h4, sheet.h5, sheet.h6];
    var h = 0.0, blocks = 0, chars = 0, lines = 0, open = false, quote = false;
    var indent = 0.0;
    final pad = sheet.blockquotePadding;
    // the lines of the text since the last line break in it
    void flush() {
      if (chars == 0) return;
      lines += _lines(
          chars,
          (quote ? sheet.blockquote : sheet.p)?.fontSize ?? 14,
          width - (quote ? (pad?.horizontal ?? 16) + 4 : indent));
      chars = 0;
    }

    void end() {
      if (!open) return;
      flush();
      h += lines * _line(quote ? sheet.blockquote : sheet.p) +
          (quote ? pad?.vertical ?? 16 : 0);
      blocks++;
      open = false;
      lines = 0;
    }

    for (final raw in data.split('\n')) {
      final t = raw.trim();
      if (t.isEmpty) {
        end();
        continue;
      }
      // a rule: a 5-pixel line
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(t)) {
        end();
        h += 5;
        blocks++;
        continue;
      }
      final head = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(t);
      if (head != null) {
        end();
        final s = heads[head[1]!.length - 1];
        h += _lines(plain(head[2]!).length, s?.fontSize ?? 16, width,
                bold: 1.1) *
            _line(s);
        blocks++;
        continue;
      }
      final item = RegExp(r'^([-*+]|\d+[.)])\s').hasMatch(t);
      final isQuote = t.startsWith('>');
      if (item || (open && isQuote != quote)) end();
      if (!open) {
        open = true;
        quote = isQuote;
        final nested = raw.length - raw.trimLeft().length > 1;
        indent = item ? (sheet.listIndent ?? 24) * (nested ? 2 : 1) : 0;
      }
      // a correction starts a line of its own (_CorrectionSyntax), and so
      // does the text after a hard line break
      final parts = t.split(correctionArrow);
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) flush();
        final n = plain(parts[i]).length;
        if (n > 0) chars += n + 1;
      }
      if (raw.endsWith('  ') || raw.endsWith(r'\')) flush();
    }
    end();
    return h + math.max(0, blocks - 1) * (sheet.blockSpacing ?? 8);
  }

  double _table(List<List<String>> rows) {
    if (rows.isEmpty) return 0;
    final first = rows.first.isEmpty ? '' : rows.first.first.trim();
    final card = first == '~card~';
    final headless = card || rows.first.every((c) => c.trim().isEmpty);
    final body = headless ? rows.sublist(1) : rows;
    if (body.isEmpty) return 0;
    if (card) {
      // the conjugation box: its words stacked down its cells, not wrapped
      var h = 14.0;
      for (final r in body) {
        final stacked = r.fold<int>(
            1, (m, c) => math.max(m, ' · '.allMatches(c).length + 1));
        h += stacked * scaler.scale(12.5) * 1.3 + 12;
      }
      return h;
    }
    // as _MdTable lays it out: stretched across, or 150-pixel columns
    // scrolled sideways over a scrollbar of their own
    final cols = body.fold<int>(0, (m, r) => math.max(m, r.length));
    final fits = cols * 150 <= width;
    final column = fits ? math.min(width, 900) / cols : 150.0;
    var h = fits ? 0.7 : 0.7 + 21;
    for (final r in body) {
      var most = 1;
      for (final c in r) {
        // a correction on a line of its own (_MdTable._inline)
        var n = 0;
        for (final part in c.trim().split(correctionArrow)) {
          final k = plain(part).length;
          if (k > 0) n += _lines(k, 13, column - 18, fill: 0.85);
        }
        most = math.max(most, n);
      }
      h += most * scaler.scale(13) * 1.3 + 14.7;
    }
    return h;
  }

  double _code(String text) {
    final lines = text.split('\n');
    final widest = lines.fold<int>(0, (m, l) => math.max(m, l.length));
    // monospace, not wrapped: too wide, and a scrollbar goes under it
    final wide = widest * 0.6 * scaler.scale(11.5) > width - 24;
    return lines.length * scaler.scale(11.5) * 1.35 + 36 + (wide ? 21 : 0);
  }

  double _conj(Map<String, dynamic> data) {
    final panels = (data['panels'] as List?) ?? const [];
    var rows = 0;
    for (final p in panels) {
      rows = math.max(rows, ((p as Map)['rows'] as List?)?.length ?? 0);
    }
    return 16 + 20 + rows * (scaler.scale(14) * 1.35 + 10);
  }
}

/// The reader's scrollbar: a thumb at the reader's [place] in the text,
/// shown while the text moves and faded after. It has one size, so it cannot
/// change size. Held and dragged, it moves the text to that place.
class _ReadingScrollbar extends StatefulWidget {
  final ValueListenable<double?> place;
  final void Function(double t) onDrag;
  const _ReadingScrollbar({required this.place, required this.onDrag});

  @override
  State<_ReadingScrollbar> createState() => _ReadingScrollbarState();
}

class _ReadingScrollbarState extends State<_ReadingScrollbar> {
  static const _thumb = 52.0;
  static const _width = 22.0;
  double? _dragged; // where the finger holds the thumb, 0..1
  bool _seen = false; // shown while scrolling, then fades
  bool _pending = false; // moved mid-frame, shown after it
  Timer? _fade;

  @override
  void initState() {
    super.initState();
    widget.place.addListener(_moved);
  }

  @override
  void didUpdateWidget(_ReadingScrollbar old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) {
      old.place.removeListener(_moved);
      widget.place.addListener(_moved);
    }
  }

  @override
  void dispose() {
    widget.place.removeListener(_moved);
    _fade?.cancel();
    super.dispose();
  }

  void _moved() {
    if (!mounted) return;
    // a list can move while it is laid out (back into range when its length
    // changes); the thumb follows once that frame is done
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_pending) {
        _pending = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _pending = false;
          _moved();
        });
      }
      return;
    }
    setState(() => _seen = true);
    _fade?.cancel();
    _fade = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && _dragged == null) setState(() => _seen = false);
    });
  }

  void _dragTo(double y, double height) {
    final t = ((y - _thumb / 2) / (height - _thumb)).clamp(0.0, 1.0);
    setState(() => _dragged = t);
    widget.onDrag(t);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(builder: (context, box) {
      final fullHeight = box.maxHeight;
      final trackHeight = (fullHeight - bottomPad).clamp(0.0, fullHeight);
      final place = widget.place.value;
      if (place == null || trackHeight < _thumb * 2) {
        return const SizedBox(width: _width);
      }
      final at = (_dragged ?? place) * (trackHeight - _thumb);
      return GestureDetector(
        key: const ValueKey('reading-scrollbar'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) {
          _dragTo(d.localPosition.dy, trackHeight);
          setState(() => _dragged = null);
          _moved();
        },
        onVerticalDragStart: (d) => _dragTo(d.localPosition.dy, trackHeight),
        onVerticalDragUpdate: (d) => _dragTo(d.localPosition.dy, trackHeight),
        onVerticalDragEnd: (_) {
          setState(() => _dragged = null);
          _moved();
        },
        onVerticalDragCancel: () {
          setState(() => _dragged = null);
          _moved();
        },
        child: SizedBox(
          width: _width,
          height: fullHeight,
          child: AnimatedOpacity(
            opacity: _seen || _dragged != null ? 1 : 0.5,
            duration: const Duration(milliseconds: 250),
            child: Stack(children: [
              Positioned(
                key: const ValueKey('reading-thumb'),
                top: at,
                right: 3,
                child: Container(
                  width: _dragged != null ? 8 : 6,
                  height: _thumb,
                  decoration: BoxDecoration(
                    color: scheme.onSurface
                        .withValues(alpha: _dragged != null ? 0.55 : 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// A theme-aware markdown style with readable blockquotes and code blocks in
/// both light and dark mode (the default blockquote is light-on-light).
/// The column [data]'s list numbers need: as wide as its largest number at
/// the text size - "3." in most lists, "100." in the idioms' appendix - and
/// never narrower than Flutter's 24 pixels. In those 24 a "3." at 200% fell
/// apart into "3" and "." and a "10." into three lines; and one column for
/// "100." in every list took a phone's list text the room its longest words
/// needed.
double listIndentFor(String data, TextStyle? bullet, TextScaler scaler) {
  var most = 0;
  for (final m in _listNumber.allMatches(data)) {
    most = math.max(most, int.parse(m[1]!));
  }
  if (most == 0) return 24;
  final numbers = TextPainter(
      text: TextSpan(text: '${'0' * '$most'.length}.', style: bullet),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1)
    ..layout();
  final width = numbers.width;
  numbers.dispose();
  return math.max(24.0, width + 2);
}

final _listNumber = RegExp(r'^\s*(\d+)[.)]\s', multiLine: true);

/// A list's number ("3.") or bullet, whole on one line in the column kept
/// for it (listIndentFor): Flutter's own wrapped a number too wide for its
/// column, "3" above "." - at 200% every list.
Widget listMarker(MarkdownBulletParameters p, TextStyle? style) =>
    p.style == BulletStyle.orderedList
        ? Text('${p.index + 1}.',
            textAlign: TextAlign.right,
            style: style,
            softWrap: false,
            overflow: TextOverflow.visible)
        : Text('\u2022',
            textAlign: TextAlign.center,
            style: style,
            softWrap: false,
            overflow: TextOverflow.visible);

MarkdownStyleSheet appMarkdownStyle(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  // the characters a line of the text holds: the screen or the reading
  // column, whichever is narrower, at the text's size
  final size = MediaQuery.textScalerOf(context).scale(14);
  final perLine = (math.min(MediaQuery.sizeOf(context).width,
              pageWidth(context, reading: true) + 32) -
          32) /
      (size * 0.52);
  final base = MarkdownStyleSheet.fromTheme(theme);
  return base.copyWith(
    // the column of a list of up to nine; a longer one's is wider
    // (listIndentFor)
    listIndent:
        listIndentFor('1. ', base.listBullet, MediaQuery.textScalerOf(context)),
    // justify paragraph text (both edges aligned, book-style) - while a line
    // holds enough words to spread: a large text size on a phone left a few
    // words a line, with wide gaps between them, and reads better ragged.
    // spaceBetween is flutter_markdown's WrapAlignment for TextAlign.justify.
    textAlign: perLine >= 45 ? WrapAlignment.spaceBetween : WrapAlignment.start,
    blockquotePadding: const EdgeInsets.all(12),
    blockquoteDecoration: BoxDecoration(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(8),
      border: Border(left: BorderSide(color: scheme.primary, width: 4)),
    ),
    blockquote:
        TextStyle(color: scheme.onPrimaryContainer, fontSize: 15, height: 1.35),
    code: TextStyle(
      backgroundColor: scheme.surfaceContainerHighest,
      color: scheme.onSurface,
      fontFamily: 'monospace',
      fontSize: 14,
    ),
    codeblockPadding: const EdgeInsets.all(10),
    codeblockDecoration: BoxDecoration(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

/// The course's conjugation box: one bordered card holding side-by-side
/// PANELS, each a small grid of `aux | pronouns | verb`, with the panel being
/// taught highlighted. Markdown tables cannot express that nesting, so the
/// importer ships the box as structured data and it is drawn here.
class ConjBox extends StatelessWidget {
  final Map<String, dynamic> data;
  const ConjBox({super.key, required this.data});

  static const _blue = Color(0xFF87C9FF); // the original's border

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final panels = (data['panels'] as List?) ?? const [];
    if (panels.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      // wider than the screen, it scrolls sideways over a scrollbar of its
      // own, as the book's tables do
      child: HScroll(
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: _blue),
            borderRadius: BorderRadius.circular(6),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var p = 0; p < panels.length; p++)
                  _panel(context, (panels[p] as Map).cast<String, dynamic>(),
                      scheme, dark,
                      last: p == panels.length - 1),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, Map<String, dynamic> panel,
      ColorScheme scheme, bool dark,
      {required bool last}) {
    final hl = panel['hl'] == true;
    final rows = (panel['rows'] as List?) ?? const [];
    return Container(
      decoration: BoxDecoration(
        color: hl
            ? (dark
                ? scheme.primary.withValues(alpha: 0.22)
                : const Color(0xFFBCE1FF))
            : (dark
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.35)
                : const Color(0xFFEEEEEE)),
        border: last ? null : const Border(right: BorderSide(color: _blue)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final c in (r as List))
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _cell(
                          context, (c as Map).cast<String, dynamic>(), scheme),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(
      BuildContext context, Map<String, dynamic> cell, ColorScheme scheme) {
    final base = TextStyle(fontSize: 14, height: 1.35, color: scheme.onSurface);
    final items = (cell['items'] as List?)?.cast<String>();
    if (items != null) {
      // the interchangeable pronouns, stacked small and italic
      final style = base.copyWith(
          fontSize: 12.5,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).hintColor);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [for (final it in items) Text(it, style: style)],
      );
    }
    return Text.rich(
        markedSpans((cell['text'] as String?) ?? '', base, context));
  }
}

/// Inline markdown with our colored marks, as a span (shared by the tables and
/// the conjugation box).
InlineSpan markedSpans(String text, TextStyle base, BuildContext context) {
  final spans = <InlineSpan>[];
  final re = RegExp(r'==(.+?)==|%%(.+?)%%|!!(.+?)!!|\+\+(.+?)\+\+'
      r'|\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`|_(.+?)_');
  var last = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start), style: base));
    }
    if (m.group(1) != null) {
      spans.add(TextSpan(
          text: m.group(1),
          style: base.copyWith(color: markColor(context, 'mark_blue'))));
    } else if (m.group(2) != null) {
      spans.add(TextSpan(
          text: m.group(2),
          style: base.copyWith(color: markColor(context, 'mark_gray'))));
    } else if (m.group(3) != null) {
      spans.add(TextSpan(
          text: m.group(3),
          style: base.copyWith(color: markColor(context, 'mark_red'))));
    } else if (m.group(4) != null) {
      spans.add(TextSpan(
          text: m.group(4),
          style: base.copyWith(color: markColor(context, 'mark_green'))));
    } else if (m.group(5) != null) {
      spans.add(TextSpan(
          text: m.group(5), style: base.copyWith(fontWeight: FontWeight.bold)));
    } else if (m.group(6) != null) {
      spans.add(TextSpan(
          text: m.group(6), style: base.copyWith(fontStyle: FontStyle.italic)));
    } else if (m.group(7) != null) {
      spans.add(TextSpan(
          text: m.group(7), style: base.copyWith(fontFamily: 'monospace')));
    } else if (m.group(8) != null) {
      spans.add(TextSpan(
          text: m.group(8), style: base.copyWith(fontStyle: FontStyle.italic)));
    }
    last = m.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last), style: base));
  }
  return TextSpan(children: spans);
}
