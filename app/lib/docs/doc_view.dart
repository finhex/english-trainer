import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';

import '../markdown_style.dart'
    show HScroll, ReadingView, themedSvg, verdictSpans;
import '../widgets/whole_words.dart';

/// The guides of the Docs tab as their pages look.
///
/// content_pipeline/build_docs.py applies each guide's own stylesheet to its
/// page, as a browser would, and keeps every element with its style: one for
/// each width at which the stylesheet changes something, and with the
/// guide's colours by name ($ink, $c-simple), which get their light or dark
/// shade here. This draws that: boxes with their borders, corners, shadows
/// and backgrounds, grids and flex rows, tables, text in the guide's own
/// fonts, the diagrams - on a phone the page's phone layout, on a wide
/// screen its wide one.
class DocPages {
  final Map<String, dynamic> _data;
  DocPages._(this._data);

  static Future<DocPages>? _loading;

  /// Loaded once, off the screen's thread: it is two megabytes, and not
  /// kept as text besides (the asset cache would hold it for good).
  static Future<DocPages> load() => _loading ??= () async {
        final raw =
            await rootBundle.loadString('assets/docs_pages.json', cache: false);
        return DocPages._(await compute(_decode, raw));
      }();

  /// Loaded afresh next time: a test's clock does not run the last test's
  /// loading on.
  @visibleForTesting
  static void forget() => _loading = null;

  static Map<String, dynamic> _decode(String raw) =>
      json.decode(raw) as Map<String, dynamic>;

  bool has(int id) => (_data['pages'] as Map).containsKey('$id');

  /// A Part's page in a language: its guide's styles and colours, and the
  /// elements at its top - the guide's opening, then the Part.
  DocPage page(int id, String lang) {
    final entry = (_data['pages'] as Map)['$id'] as Map<String, dynamic>;
    final doc = entry['doc'] as String;
    final l = lang == 'ru' ? 'ru' : 'en';
    final pal = (_data['palettes'] as Map)[doc] as Map<String, dynamic>;
    return DocPage(
      styles: [
        for (final s in ((_data['styles'] as Map)['$doc/$l'] as List))
          (s as Map).cast<String, String>()
      ],
      light: (pal['light'] as Map).cast<String, String>(),
      dark: (pal['dark'] as Map).cast<String, String>(),
      top: [
        for (final n in entry[l] as List)
          DocNode.fromJson(n as Map<String, dynamic>)
      ],
    );
  }
}

class DocPage {
  final List<Map<String, String>> styles;
  final Map<String, String> light, dark;
  final List<DocNode> top;
  DocPage(
      {required this.styles,
      required this.light,
      required this.dark,
      required this.top});
}

/// An element: its tag, its style from each width on, its ::before, what it
/// holds (text or elements), the subsection it starts and, for a diagram,
/// its SVG.
class DocNode {
  final String tag;
  final List<(double, int)> widths;
  final List<Object> kids; // String | DocNode
  final String? anchor;
  final String? svg;
  final String? before;
  final List<(double, int)> beforeWidths;

  DocNode(this.tag, this.widths, this.kids, this.anchor, this.svg, this.before,
      this.beforeWidths);

  static List<(double, int)> _widths(Object? j) => [
        for (final w in (j as List? ?? const []))
          (((w as List)[0] as num).toDouble(), w[1] as int)
      ];

  factory DocNode.fromJson(Map<String, dynamic> j) {
    final b = j['b'] as Map<String, dynamic>?;
    return DocNode(
      j['t'] as String,
      _widths(j['w']),
      [
        for (final k in (j['k'] as List? ?? const []))
          k is String ? k : DocNode.fromJson(k as Map<String, dynamic>)
      ],
      j['id'] as String?,
      j['x'] as String?,
      b?['c'] as String?,
      _widths(b?['w']),
    );
  }

  /// Every anchor within, this one's included.
  Iterable<String> get anchors sync* {
    if (anchor != null) yield anchor!;
    for (final k in kids) {
      if (k is DocNode) yield* k.anchors;
    }
  }

  String get text =>
      kids.map((k) => k is String ? k : (k as DocNode).text).join();
}

const _bundled = {'Golos Text', 'Bitter', 'JetBrains Mono'};
const _inherited = {
  'color',
  'font-family',
  'font-size',
  'font-weight',
  'font-style',
  'line-height',
  'letter-spacing',
  'text-transform',
  'text-align',
  'white-space',
  'list-style',
  'font-variant-numeric',
  'visibility',
  // not inherited in CSS, but a line-through or an underline is drawn
  // through all the text inside the element (the struck-out "not used"
  // forms in a table, a link)
  'text-decoration',
  'text-decoration-color',
  'text-decoration-thickness',
};

/// An element's style: CSS properties and their computed values.
typedef DocStyle = Map<String, String>;

/// Draws a page at a screen width, in a theme.
class DocRenderer {
  final DocPage page;
  final double screen; // the width the stylesheet's @media rules test
  final bool dark;
  final String? anchor; // the subsection to put [anchorKey] on
  final GlobalKey? anchorKey;

  /// The page larger or smaller, as a browser zooms it: every length and
  /// font times this, and the stylesheet's @media rules see the screen that
  /// much narrower - so a page zoomed in on a wide screen takes its narrower
  /// layout, as it would in a browser.
  final double zoom;
  final String findQuery;
  final int activeMatch;
  final GlobalKey? activeFindKey;
  bool _usedActiveKey = false;
  int matchCount = 0;
  int activeMatchBlockIndex = -1;
  int _currentBlockIdx = 0;
  int _matchCounter = 0;
  int _targetMatch = -1;
  RegExp? _findRe;
  DocRenderer(this.page, this.screen, this.dark,
      {this.anchor,
      this.anchorKey,
      this.zoom = 1,
      this.findQuery = '',
      this.activeMatch = 0,
      this.activeFindKey}) {
    final q = findQuery.trim();
    if (q.isNotEmpty) {
      _findRe = RegExp(RegExp.escape(q), caseSensitive: false);
    }
  }

  static const _clear = Color(0x00000000);

  Map<String, String> get _palette => dark ? page.dark : page.light;

  /// The page's own background, behind everything.
  Color get background => color(r'$bg') ?? Colors.white;

  DocStyle _styleOf(List<(double, int)> widths) {
    var idx = -1;
    final seen = screen / zoom;
    for (final (w, i) in widths) {
      if (idx < 0 || seen >= w) idx = i;
    }
    return idx < 0 ? const {} : page.styles[idx];
  }

  DocStyle _inherit(DocStyle parent, DocStyle own) => {
        ...parent,
        for (final e in own.entries)
          if (_inherited.contains(e.key)) e.key: e.value
      };

  // ---- values ------------------------------------------------------------
  Color? color(String? v, [Color? current]) {
    if (v == null) return null;
    v = v.trim();
    if (v.isEmpty) return null;
    if (v == 'transparent' || v == 'none') return _clear;
    if (v == 'currentColor' || v == 'currentcolor') return current;
    if (v.startsWith(r'$')) return color(_palette[v.substring(1)], current);
    if (v.startsWith('mix(')) {
      final m = RegExp(r'^mix\((\S+) ([\d.]+) (\S+)\)$').firstMatch(v);
      if (m == null) return null;
      final a = color(m[1], current), b = color(m[3], current);
      if (a == null || b == null) return a ?? b;
      return Color.lerp(b, a, double.parse(m[2]!) / 100);
    }
    if (v.startsWith('#')) {
      var h = v.substring(1);
      if (h.length == 3 || h.length == 4) {
        h = h.split('').map((c) => '$c$c').join();
      }
      if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
      if (h.length == 8) {
        return Color(int.parse(h.substring(6) + h.substring(0, 6), radix: 16));
      }
      return null;
    }
    final m = RegExp(r'rgba?\(([^)]*)\)').firstMatch(v);
    if (m != null) {
      final n = [
        for (final x in m[1]!.split(RegExp(r'[\s,/]+')))
          if (x.isNotEmpty)
            x.endsWith('%')
                ? double.parse(x.substring(0, x.length - 1)) / 100
                : double.parse(x)
      ];
      return Color.fromRGBO(
          n[0].round(), n[1].round(), n[2].round(), n.length > 3 ? n[3] : 1);
    }
    return switch (v) {
      'white' => const Color(0xFFFFFFFF),
      'black' => const Color(0xFF000000),
      _ => null,
    };
  }

  /// A length in pixels: a percentage of [of]; min(a, b); null for auto.
  double? len(String? v, [double? of]) {
    if (v == null) return null;
    v = v.trim();
    if (v.startsWith('min(')) {
      final xs = v
          .substring(4, v.length - 1)
          .split(',')
          .map((p) => len(p, of))
          .whereType<double>();
      return xs.isEmpty ? null : xs.reduce(math.min);
    }
    if (v.endsWith('%')) {
      final p = double.tryParse(v.substring(0, v.length - 1));
      return p == null || of == null || !of.isFinite ? null : p * of / 100;
    }
    final px = double.tryParse(v.split(' ').first.replaceAll('px', ''));
    return px == null ? null : px * zoom;
  }

  List<BoxShadow> shadows(String? v) {
    if (v == null || v == 'none') return const [];
    if (v.startsWith(r'$')) return shadows(_palette[v.substring(1)]);
    final out = <BoxShadow>[];
    for (final part in _splitTop(v)) {
      if (part.contains('inset')) continue;
      final cm =
          RegExp(r'(rgba?\([^)]*\)|#[0-9a-fA-F]+|\$[\w-]+)').firstMatch(part);
      final nums = RegExp(r'-?[\d.]+')
          .allMatches(cm == null ? part : part.replaceAll(cm[0]!, ''))
          .map((m) => double.parse(m[0]!))
          .toList();
      if (nums.length < 2) continue;
      out.add(BoxShadow(
        offset: Offset(nums[0] * zoom, nums[1] * zoom),
        blurRadius: nums.length > 2 ? nums[2] * zoom : 0,
        spreadRadius: nums.length > 3 ? nums[3] * zoom : 0,
        color: color(cm?[0]) ?? const Color(0x33000000),
      ));
    }
    return out;
  }

  static List<String> _splitTop(String v, [String sep = ',']) {
    final out = <String>[];
    var depth = 0;
    var cur = StringBuffer();
    for (final ch in v.split('')) {
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == sep && depth == 0) {
        if (cur.toString().trim().isNotEmpty) out.add(cur.toString().trim());
        cur = StringBuffer();
      } else {
        cur.write(ch);
      }
    }
    if (cur.toString().trim().isNotEmpty) out.add(cur.toString().trim());
    return out;
  }

  // ---- text --------------------------------------------------------------
  TextStyle textStyle(DocStyle s) {
    final weight = int.tryParse(s['font-weight'] ?? '') ?? 400;
    final dec = s['text-decoration'];
    return TextStyle(
      fontFamily: _family(s['font-family'] ?? ''),
      // ✓ ✗ ⊘ ↔ ≠ and the like, the same on every platform
      fontFamilyFallback: const ['Doc Symbols', 'Doc Math', 'JetBrains Mono'],
      fontSize: (double.tryParse(s['font-size'] ?? '') ?? 16) * zoom,
      fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      // the bundled fonts are variable: their weight is an axis
      fontVariations: [FontVariation('wght', weight.toDouble())],
      fontStyle:
          s['font-style'] == 'italic' ? FontStyle.italic : FontStyle.normal,
      color: color(s['color']),
      letterSpacing: (double.tryParse(s['letter-spacing'] ?? '') ?? 0) * zoom,
      height: double.tryParse(s['line-height'] ?? ''),
      leadingDistribution: TextLeadingDistribution.even,
      decoration: dec == 'underline'
          ? TextDecoration.underline
          : dec == 'line-through'
              ? TextDecoration.lineThrough
              : null,
      decorationColor: color(s['text-decoration-color'], color(s['color'])),
      fontFeatures: (s['font-variant-numeric'] ?? '').contains('tabular')
          ? const [FontFeature.tabularFigures()]
          : null,
    );
  }

  static String _family(String css) {
    for (final f in css.split(',')) {
      final name = f.trim().replaceAll('"', '').replaceAll("'", '');
      if (_bundled.contains(name)) return name;
      if (name.contains('mono')) return 'JetBrains Mono';
      if (name == 'serif' || name == 'Georgia') return 'Bitter';
    }
    return 'Golos Text';
  }

  static String _transform(String text, DocStyle s) =>
      s['text-transform'] == 'uppercase' ? text.toUpperCase() : text;

  // ---- the page ----------------------------------------------------------
  /// The page as blocks one under another, for the reader to scroll among
  /// and open at: the guide's opening, then each of the Part's children.
  int _countVisibleMatches(Object x, DocStyle inh) {
    final re = _findRe;
    if (re == null) return 0;
    if (x is String) {
      var c = 0;
      for (final s in verdictSpans(_transform(x, inh), textStyle(inh), dark)) {
        if (s is TextSpan && s.text != null && s.children == null) {
          c += re.allMatches(s.text!).length;
        }
      }
      return c;
    }
    if (x is List<Object>) {
      var c = 0;
      for (final k in x) {
        c += _countVisibleMatches(k, inh);
      }
      return c;
    }
    final n = x as DocNode;
    final s = _styleOf(n.widths);
    if ((s['display'] ?? '') == 'none') return 0;
    if (n.svg != null) return 0;
    final st = _inherit(inh, s);
    var c = 0;
    for (final k in n.kids) {
      c += _countVisibleMatches(k, st);
    }
    return c;
  }

  void _prepareFindTarget() {
    _matchCounter = 0;
    _usedActiveKey = false;
    activeMatchBlockIndex = -1;
    _targetMatch = -1;
    if (_findRe == null) return;
    var total = 0;
    for (final top in page.top) {
      final s = _styleOf(top.widths);
      final inh = _inherit(const {}, s);
      if (top.tag != 'section') {
        total += _countVisibleMatches(top, inh);
      } else {
        for (final k in sectionItems(top)) {
          total += _countVisibleMatches(k, inh);
        }
      }
    }
    if (total > 0) {
      _targetMatch = ((activeMatch % total) + total) % total;
    }
  }

  List<InlineSpan> _highlightTextSpans(String text, TextStyle? style) {
    final re = _findRe;
    if (re == null || text.isEmpty) return unbrokenSpans(text, style);
    final matches = re.allMatches(text).toList();
    if (matches.isEmpty) return unbrokenSpans(text, style);
    final res = <InlineSpan>[];
    var last = 0;
    for (final m in matches) {
      if (m.start > last) {
        res.addAll(unbrokenSpans(text.substring(last, m.start), style));
      }
      final isActive = _matchCounter == _targetMatch;
      if (isActive && activeMatchBlockIndex < 0) {
        activeMatchBlockIndex = _currentBlockIdx;
      }
      _matchCounter++;
      final hitStyle = (style ?? const TextStyle()).copyWith(
        backgroundColor:
            isActive ? const Color(0xFFFF9800) : const Color(0xFFFFEB3B),
        color: Colors.black,
        fontWeight: isActive ? FontWeight.bold : null,
      );
      if (isActive && activeFindKey != null && !_usedActiveKey) {
        _usedActiveKey = true;
        res.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: KeyedSubtree(
            key: activeFindKey,
            child: Text(m.group(0)!, style: hitStyle),
          ),
        ));
      } else {
        res.add(TextSpan(text: m.group(0)!, style: hitStyle));
      }
      last = m.end;
    }
    if (last < text.length) {
      res.addAll(unbrokenSpans(text.substring(last), style));
    }
    return res;
  }

  List<Widget> blocks() {
    final out = <Widget>[];
    _prepareFindTarget();
    for (final top in page.top) {
      final s = _styleOf(top.widths);
      final inh = _inherit(const {}, s);
      if (top.tag != 'section') {
        _currentBlockIdx = out.length;
        out.add(_box(top, inh, background));
        continue;
      }
      // the Part's own top padding spaces it from what is above it on the
      // page: the guide's opening, if this is the first Part; else it opens
      // a screen of its own
      final first = out.isEmpty ? 8.0 * zoom : len(s['padding-top']) ?? 8.0;
      var gap = 0.0;
      for (final (i, k) in sectionItems(top).indexed) {
        final m = k is DocNode ? _styleOf(k.widths) : const <String, String>{};
        final above = i == 0 ? first : math.max(gap, len(m['margin-top']) ?? 0);
        gap = len(m['margin-bottom']) ?? 0;
        _currentBlockIdx = out.length;
        out.add(Padding(
          padding: EdgeInsets.only(top: above),
          child: k is DocNode
              ? _box(k, inh, background)
              : _paragraph(k as List<Object>, inh, null, true),
        ));
      }
    }
    matchCount = _matchCounter;
    return out;
  }

  /// A Part's children, as blocks and runs of text.
  List<Object> sectionItems(DocNode section) => _flowKids(section);

  /// A node's children: block-level boxes, and the runs of inline content
  /// between them.
  List<Object> _flowKids(DocNode n) {
    final out = <Object>[];
    var run = <Object>[];
    void flush() {
      if (run.any((x) => x is! String || x.trim().isNotEmpty)) out.add(run);
      run = [];
    }

    for (final k in n.kids) {
      if (k is DocNode && _isBlock(k)) {
        flush();
        out.add(k);
      } else {
        run.add(k);
      }
    }
    flush();
    return out;
  }

  bool _isBlock(DocNode n) {
    final d = _styleOf(n.widths)['display'] ?? 'inline';
    return !(d == 'inline' || d == 'inline-block' || d == 'inline-flex') ||
        (n.svg != null && d != 'inline');
  }

  /// A block-level element: its box, then what it lays out inside. An item
  /// of a flex row ([shrink]) is as wide as what it holds, as in CSS, not as
  /// wide as the row.
  Widget _box(DocNode n, DocStyle parent, Color behind,
      {bool shrink = false, bool cell = false}) {
    final s = _styleOf(n.widths);
    final display = s['display'] ?? 'block';
    if (display == 'none') return const SizedBox.shrink();
    final inh = _inherit(parent, s);
    final bg = color(s['background-color']);
    final here = bg != null && bg.a > 0 ? bg : behind;
    final Widget body;
    if (n.svg != null) {
      body = _svg(n, s, here);
    } else {
      body = switch (display) {
        'flex' || 'inline-flex' => _flex(n, s, inh, here, shrink),
        'grid' => _grid(n, s, inh, here, shrink),
        'table' => _table(n, s, inh, here),
        _ => _flow(n, inh, here, shrink),
      };
    }
    // a card that scrolls sideways with a table wider than the room: the
    // table moves inside the card, and its scrollbar is under the card, as
    // under the book's tables
    final wide = _scrolledTable(n, s, inh);
    if (wide > 0) {
      final frame = (len(s['padding-left']) ?? 0) +
          (len(s['padding-right']) ?? 0) +
          (len(s['border-left-width']) ?? 0) +
          (len(s['border-right-width']) ?? 0);
      return LayoutBuilder(
          builder: (context, c) => wide + frame <= c.maxWidth
              ? _decorate(n, s, inh, body, cell: cell)
              : HScroll(
                  forceVisible: true,
                  frame: (area) => _decorate(n, s, inh, area, cell: cell),
                  child: SizedBox(width: wide, child: body)));
    }
    return _decorate(n, s, inh, body, cell: cell);
  }

  /// How wide the table is that a sideways-scrolling box (overflow-x: auto)
  /// holds and nothing else - its min-width; 0 for any other box.
  ///
  /// As wide as the table needs, not only its min-width: a table whose
  /// columns' longest words came to more was wider than the card's scrolling
  /// area, and had a scrollbar of its own inside the card - two scrollbars,
  /// one a bar the width of the card that hardly moved.
  double _scrolledTable(DocNode n, DocStyle s, DocStyle inh) {
    if (s['overflow-x'] != 'auto' && s['overflow-x'] != 'scroll') return 0;
    var w = 0.0;
    for (final k in n.kids) {
      if (k is! DocNode) {
        if ('$k'.trim().isNotEmpty) return 0;
        continue;
      }
      final ks = _styleOf(k.widths);
      if (ks['display'] != 'table') return 0;
      final edges = [
        'margin-left',
        'margin-right',
        'padding-left',
        'padding-right',
        'border-left-width',
        'border-right-width'
      ].fold(0.0, (a, e) => a + (len(ks[e]) ?? 0));
      w = math.max(w, _tableLeast(k, ks, _inherit(inh, ks)) + edges);
    }
    return w;
  }

  /// Padding, border, background, shadow, corners, opacity, sizes. A table
  /// cell's bottom border is its row's (see _table).
  Widget _decorate(DocNode n, DocStyle s, DocStyle inh, Widget body,
      {bool cell = false}) {
    final current = color(inh['color']);
    double side(String k) => len(s[k]) ?? 0;
    BorderSide edge(String sd) {
      final w = side('border-$sd-width');
      final st = s['border-$sd-style'] ?? 'none';
      if (w <= 0 || st == 'none' || st == 'hidden') return BorderSide.none;
      return BorderSide(
          color:
              color(s['border-$sd-color'], current) ?? const Color(0xFF000000),
          width: w);
    }

    final top = edge('top'), right = edge('right');
    final bottom = cell ? BorderSide.none : edge('bottom'), left = edge('left');
    final radius = math.min(len(s['border-radius']) ?? 0, 999.0);
    final r = BorderRadius.circular(radius);
    final bg = color(s['background-color']);
    final shadow = shadows(s['box-shadow']);
    Widget out = Padding(
      padding: EdgeInsets.fromLTRB(
          side('padding-left') + left.width,
          side('padding-top') + top.width,
          side('padding-right') + right.width,
          side('padding-bottom') + bottom.width),
      child: body,
    );
    // what a box with rounded corners hides or scrolls stays inside them
    if ((const {'hidden', 'auto', 'scroll'}.contains(s['overflow-x']) ||
            s['overflow-y'] == 'hidden') &&
        radius > 0) {
      out = ClipRRect(borderRadius: r, child: out);
    }
    final bordered = top.width + right.width + bottom.width + left.width > 0;
    if ((bg != null && bg.a > 0) || shadow.isNotEmpty || bordered) {
      out = DecoratedBox(
        decoration: BoxDecoration(
            color: bg, borderRadius: radius > 0 ? r : null, boxShadow: shadow),
        child: bordered
            ? CustomPaint(
                foregroundPainter: _Borders(top, right, bottom, left, radius),
                child: out)
            : out,
      );
    }
    // a ::before of its own place - a list's bullet
    final b = n.before == null ? null : _styleOf(n.beforeWidths);
    if (b != null && b['position'] == 'absolute') {
      out = Stack(clipBehavior: Clip.none, children: [
        out,
        Positioned(
          left: (len(b['left']) ?? 0) + left.width,
          top: (len(b['top']) ?? 0) + top.width,
          child: _beforeBox(n, b, inh),
        ),
      ]);
    }
    final opacity = double.tryParse(s['opacity'] ?? '1') ?? 1;
    if (opacity < 1) out = Opacity(opacity: opacity, child: out);
    final width = len(s['width']), height = len(s['height']);
    if (width != null || height != null) {
      out = SizedBox(width: width, height: height, child: out);
    }
    final maxW = len(s['max-width']);
    if (maxW != null) {
      out = Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW), child: out));
    }
    final minW = len(s['min-width']);
    if (minW != null && minW > 0) {
      out = _MinWidth(min: minW, child: out);
    }
    if (n.anchor != null && n.anchor == anchor && anchorKey != null) {
      out = KeyedSubtree(key: anchorKey, child: out);
    }
    return out;
  }

  Widget _beforeBox(DocNode n, DocStyle b, DocStyle inh) {
    final st = {...inh, ...b};
    final bg = color(b['background-color'], color(st['color']));
    final r = len(b['border-radius']) ?? 0;
    final op = double.tryParse(b['opacity'] ?? '1') ?? 1;
    Widget box = Container(
      width: len(b['width']),
      height: len(b['height']),
      decoration: BoxDecoration(
          color: bg, borderRadius: r > 0 ? BorderRadius.circular(r) : null),
      child: (n.before ?? '').isEmpty
          ? null
          // a ✗ or ✓ put before a line (the prepositions' mistakes) as a badge
          : Text.rich(TextSpan(
              style: textStyle(st),
              children: verdictSpans(
                  _transform(n.before!, st), textStyle(st), dark))),
    );
    if (op < 1) box = Opacity(opacity: op, child: box);
    return box;
  }

  /// Block flow: children one under another, the margins between two the
  /// larger of the two as in CSS, the runs of inline content paragraphs.
  Widget _flow(DocNode n, DocStyle inh, Color behind, [bool shrink = false]) {
    final kids = _flowKids(n);
    final isItem = (_styleOf(n.widths)['display'] ?? '') == 'list-item';
    if (kids.isEmpty) {
      return n.before != null &&
              _styleOf(n.beforeWidths)['position'] != 'absolute'
          ? _paragraph(const [], inh, n)
          : const SizedBox.shrink();
    }
    var item = 0;
    final out = <Widget>[];
    var gap = 0.0;
    for (final (i, k) in kids.indexed) {
      if (k is DocNode) {
        final m = _styleOf(k.widths);
        final above = len(m['margin-top']) ?? 0;
        final space = i == 0 ? above : math.max(gap, above);
        if (space > 0) out.add(SizedBox(height: space));
        if ((m['display'] ?? '') == 'list-item') _numbers[k] = ++item;
        out.add(_box(k, inh, behind, shrink: shrink));
        gap = len(m['margin-bottom']) ?? 0;
      } else {
        if (i > 0 && gap > 0) out.add(SizedBox(height: gap));
        out.add(_paragraph(k as List<Object>, inh, i == 0 ? n : null, true));
        gap = 0;
      }
    }
    final last = kids.last;
    if (last is DocNode) {
      final below = len(_styleOf(last.widths)['margin-bottom']) ?? 0;
      if (below > 0) out.add(SizedBox(height: below));
    }
    final Widget col = Column(
        crossAxisAlignment:
            shrink ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: out);
    return isItem ? _marker(n, inh, col) : col;
  }

  final _numbers = <DocNode, int>{};

  /// A list item's marker (•, 1.) in the list's padding, as a browser has it:
  /// ending 4 pixels from the text, and as wide as it is, on one line - in
  /// the 18 pixels it had, a "10." broke over two.
  Widget _marker(DocNode n, DocStyle inh, Widget child) {
    final ls = inh['list-style'] ?? 'disc';
    if (ls.contains('none')) return child;
    final mark = ls.contains('decimal') ? '${_numbers[n] ?? 1}.' : '•';
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
          left: -48 * zoom,
          top: 0,
          child: SizedBox(
              width: 44 * zoom,
              child: Text(mark,
                  textAlign: TextAlign.right,
                  style: textStyle(inh),
                  softWrap: false,
                  overflow: TextOverflow.visible))),
    ]);
  }

  /// Inline content - text, <b>, <span class="en">, a chip - as one
  /// paragraph of styled spans; in the page's flow or a flex row's ([fit]),
  /// as much smaller as its longest word needs to fit its line (_wordsFit).
  /// Not inside an inline box: a short label, measured where a layout
  /// builder cannot be.
  Widget _paragraph(List<Object> run, DocStyle inh,
      [DocNode? owner, bool fit = false]) {
    final spans = <InlineSpan>[];
    if (owner?.before != null) {
      final b = _styleOf(owner!.beforeWidths);
      if (b['position'] != 'absolute') {
        final st = {...inh, ...b};
        spans.addAll(
            verdictSpans(_transform(owner.before!, st), textStyle(st), dark));
      }
    }
    for (final x in run) {
      _inline(x, inh, spans);
    }
    _trimEdges(spans);
    if (spans.isEmpty) return const SizedBox.shrink();
    // white-space: nowrap - a formula kept on one line
    final wraps =
        !(inh['white-space'] == 'nowrap' || inh['white-space'] == 'pre');
    final base = textStyle(inh);
    Widget text([TextScaler? scaler]) => Text.rich(
          TextSpan(style: base, children: spans),
          softWrap: wraps,
          textScaler: scaler,
          textAlign: switch (inh['text-align']) {
            'center' => TextAlign.center,
            'right' || 'end' => TextAlign.right,
            'justify' => TextAlign.justify,
            _ => TextAlign.left,
          },
        );
    if (!fit || !wraps) return text();
    return LayoutBuilder(builder: (context, c) {
      final f = c.maxWidth.isFinite ? _wordsFit(spans, base, c.maxWidth) : 1.0;
      return text(f < 1 ? TextScaler.linear(f) : null);
    });
  }

  /// How much smaller [spans] are drawn for their longest word to fit
  /// [width]: 1, as they are, or less. A word wider than its line broke
  /// inside it - "существительн / ого" in a list in a card, at 200% on a
  /// phone - where a browser would only let it stick out.
  static double _wordsFit(
      List<InlineSpan> spans, TextStyle base, double width) {
    var widest = 0.0;
    void visit(InlineSpan s, TextStyle style) {
      if (s is! TextSpan) return;
      final st = s.style == null ? style : style.merge(s.style);
      final size = st.fontSize ?? 14;
      for (final word in (s.text ?? '').split(RegExp(r'\s+'))) {
        // one that fits however wide its letters: not measured
        if (word.length * size * 0.75 <= width) continue;
        final tp = TextPainter(
            text: TextSpan(text: word, style: st),
            textDirection: TextDirection.ltr,
            maxLines: 1)
          ..layout();
        widest = math.max(widest, tp.width);
        tp.dispose();
      }
      for (final c in s.children ?? const <InlineSpan>[]) {
        visit(c, st);
      }
    }

    for (final s in spans) {
      visit(s, base);
    }
    return widest <= width ? 1 : width / widest * 0.98;
  }

  void _inline(Object x, DocStyle inh, List<InlineSpan> out) {
    if (x is String) {
      // its ✗ and ✓ as red and green badges, as in the book; a word with a
      // stress mark inside it whole (unbrokenSpans)
      for (final s in verdictSpans(_transform(x, inh), textStyle(inh), dark)) {
        out.addAll(s is TextSpan && s.text != null && s.children == null
            ? _highlightTextSpans(s.text!, s.style)
            : [s]);
      }
      return;
    }
    final n = x as DocNode;
    final s = _styleOf(n.widths);
    if ((s['display'] ?? '') == 'none') return;
    if (n.tag == 'br') {
      out.add(const TextSpan(text: '\n'));
      return;
    }
    final st = _inherit(inh, s);
    final boxy = s['display'] == 'inline-block' ||
        s['display'] == 'inline-flex' ||
        n.svg != null ||
        (len(s['padding-left']) ?? 0) > 2 &&
            (s['background-color'] != null ||
                (len(s['border-left-width']) ?? 0) > 0);
    if (boxy) {
      out.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _decorate(
              n,
              s,
              st,
              n.svg != null
                  ? _svg(n, s, background)
                  : _paragraph(n.kids, st))));
      return;
    }
    var style = textStyle(st);
    // an underline drawn as a bottom border, as the examples' key words have
    if ((len(s['border-bottom-width']) ?? 0) > 0 &&
        s['border-bottom-style'] != 'none') {
      style = style.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: color(s['border-bottom-color'], style.color),
          decorationThickness: 2);
    }
    final bg = color(s['background-color']);
    if (bg != null && bg.a > 0) style = style.copyWith(backgroundColor: bg);
    final kids = <InlineSpan>[];
    if (n.before != null) {
      final b = {...st, ..._styleOf(n.beforeWidths)};
      kids.addAll(verdictSpans(_transform(n.before!, b), textStyle(b), dark));
    }
    for (final k in n.kids) {
      _inline(k, st, kids);
    }
    out.add(TextSpan(style: style, children: kids));
  }

  /// The spaces a paragraph starts and ends with, which HTML does not show.
  static void _trimEdges(List<InlineSpan> spans) {
    bool trim(List<InlineSpan> list, bool start) {
      if (list.isEmpty) return false;
      final i = start ? 0 : list.length - 1;
      final s = list[i];
      if (s is! TextSpan) return true;
      if (s.text != null) {
        final t = start ? s.text!.trimLeft() : s.text!.trimRight();
        if (t.isEmpty && (s.children ?? const []).isEmpty) {
          list.removeAt(i);
          return trim(list, start);
        }
        if (t != s.text) {
          list[i] = TextSpan(text: t, style: s.style, children: s.children);
        }
        if (t.isNotEmpty) return true;
      }
      final kids = [...?s.children];
      final done = trim(kids, start);
      list[i] = TextSpan(text: s.text, style: s.style, children: kids);
      return done;
    }

    trim(spans, true);
    trim(spans, false);
  }

  /// A flex or grid container's items, each its own box - text in one is
  /// a paragraph - with its flex value.
  List<(String, Widget)> _items(DocNode n, DocStyle inh, Color behind,
          {bool shrink = false}) =>
      [
        for (final i in _itemsWithMargins(n, inh, behind, shrink: shrink))
          (i.$1, i.$2)
      ];

  /// The items, each with its top and bottom margin: in a flex column those
  /// add to the gap, as in CSS.
  List<(String, Widget, double, double)> _itemsWithMargins(
      DocNode n, DocStyle inh, Color behind,
      {bool shrink = false}) {
    final out = <(String, Widget, double, double)>[];
    // a ::before in a grid or a flex row is an item of it, the first - a
    // list's bullet in its own column, beside the text
    final b = n.before == null ? null : _styleOf(n.beforeWidths);
    if (b != null && b['position'] != 'absolute') {
      out.add((
        b['flex'] ?? 'none',
        Padding(
          padding: EdgeInsets.only(
              left: len(b['margin-left']) ?? 0, top: len(b['margin-top']) ?? 0),
          child: Align(
              alignment: Alignment.topLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: _beforeBox(n, b, inh)),
        ),
        0,
        0
      ));
    }
    for (final k in n.kids) {
      if (k is String) {
        if (k.trim().isNotEmpty) {
          out.add(('', _paragraph([k], inh, null, true), 0, 0));
        }
        continue;
      }
      final node = k as DocNode;
      final s = _styleOf(node.widths);
      if (s['display'] == 'none') continue;
      final top = len(s['margin-top']) ?? 0;
      final bottom = len(s['margin-bottom']) ?? 0;
      if (_isBlock(node) || node.svg != null) {
        out.add((
          s['flex'] ?? '',
          _box(node, inh, behind, shrink: shrink),
          top,
          bottom
        ));
      } else {
        // an inline element as a flex item is a box of its own
        final st = _inherit(inh, s);
        out.add((
          s['flex'] ?? '',
          _decorate(node, s, st, _paragraph(node.kids, st, node, true)),
          top,
          bottom
        ));
      }
    }
    return out;
  }

  /// display:flex - a row, wrapping or not, or a column; with its gaps.
  Widget _flex(DocNode n, DocStyle s, DocStyle inh, Color behind,
      [bool shrink = false]) {
    final column = (s['flex-direction'] ?? 'row').startsWith('column');
    // a row's items are as wide as their content; a column's as wide as it -
    // which, in a row, is its content (CSS's max-content, all the way down)
    final items = _itemsWithMargins(n, inh, behind, shrink: !column || shrink);
    final kids = [for (final i in items) (i.$1, i.$2)];
    final rowGap = len(s['row-gap']) ?? 0, colGap = len(s['column-gap']) ?? 0;
    final align = s['align-items'] ?? 'normal';
    if (column) {
      return Column(
        crossAxisAlignment: switch (align) {
          'center' => CrossAxisAlignment.center,
          'flex-start' || 'start' => CrossAxisAlignment.start,
          _ when shrink => CrossAxisAlignment.start,
          _ => CrossAxisAlignment.stretch,
        },
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, k) in items.indexed) ...[
            // the gap and the margins round it, which do not meet here as
            // they do in block flow
            if (i > 0 && rowGap + items[i - 1].$4 + k.$3 > 0)
              SizedBox(height: rowGap + items[i - 1].$4 + k.$3),
            k.$2,
          ]
        ],
      );
    }
    final justify = s['justify-content'] ?? 'normal';
    if ((s['flex-wrap'] ?? 'nowrap') == 'wrap') {
      return Wrap(
        spacing: colGap,
        runSpacing: rowGap,
        alignment: switch (justify) {
          'space-between' => WrapAlignment.spaceBetween,
          'center' => WrapAlignment.center,
          'flex-end' || 'end' => WrapAlignment.end,
          _ => WrapAlignment.start,
        },
        crossAxisAlignment: align == 'center' || align == 'baseline'
            ? WrapCrossAlignment.center
            : WrapCrossAlignment.start,
        children: [for (final k in kids) k.$2],
      );
    }
    return Row(
      crossAxisAlignment: switch (align) {
        'center' => CrossAxisAlignment.center,
        'flex-end' || 'end' => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.start,
      },
      mainAxisAlignment: switch (justify) {
        'space-between' => MainAxisAlignment.spaceBetween,
        'center' => MainAxisAlignment.center,
        'flex-end' || 'end' => MainAxisAlignment.end,
        _ => MainAxisAlignment.start,
      },
      children: [
        for (final (i, k) in kids.indexed) ...[
          if (i > 0 && colGap > 0) SizedBox(width: colGap),
          if (k.$1 == 'none')
            k.$2
          else if (k.$1.startsWith('1'))
            Expanded(child: k.$2)
          else
            Flexible(child: k.$2),
        ]
      ],
    );
  }

  /// display:grid - its columns from grid-template-columns at this width,
  /// the items placed row by row, each row as tall as its tallest item
  /// (a grid's stretch).
  Widget _grid(DocNode n, DocStyle s, DocStyle inh, Color behind,
      [bool shrink = false]) {
    final items = _items(n, inh, behind, shrink: shrink);
    final rowGap = len(s['row-gap']) ?? 0, colGap = len(s['column-gap']) ?? 0;
    final align = s['align-items'] ?? 'normal';
    final template = s['grid-template-columns'];
    if (shrink && template != null && template.contains('fr')) {
      // as wide as its content: its fixed columns, then what the rest holds
      final specs = _splitTop(
          template.replaceAllMapped(
              RegExp(r'repeat\((\d+),\s*((?:[^()]|\([^()]*\))*)\)'),
              (m) => List.filled(int.parse(m[1]!), m[2]!.trim()).join(' ')),
          ' ');
      final rows = <Widget>[];
      for (var i = 0; i < items.length; i += specs.length) {
        if (rows.isNotEmpty && rowGap > 0) rows.add(SizedBox(height: rowGap));
        rows.add(Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < specs.length && i + j < items.length; j++) ...[
              if (j > 0 && colGap > 0) SizedBox(width: colGap),
              if (len(specs[j]) != null)
                SizedBox(width: len(specs[j]), child: items[i + j].$2)
              else
                Flexible(child: items[i + j].$2),
            ]
          ],
        ));
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: rows);
    }
    return LayoutBuilder(builder: (context, c) {
      final cols = _columns(s['grid-template-columns'], c.maxWidth, colGap);
      if (cols.length <= 1) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, k) in items.indexed) ...[
              if (i > 0 && rowGap > 0) SizedBox(height: rowGap),
              k.$2,
            ]
          ],
        );
      }
      final rows = <Widget>[];
      for (var i = 0; i < items.length; i += cols.length) {
        if (rows.isNotEmpty && rowGap > 0) rows.add(SizedBox(height: rowGap));
        rows.add(_GridRow(
          widths: cols,
          gap: colGap,
          stretch: align == 'normal' || align == 'stretch',
          center: align == 'center',
          children: [
            for (var j = 0; j < cols.length; j++)
              i + j < items.length ? items[i + j].$2 : const SizedBox.shrink()
          ],
        ));
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: rows);
    });
  }

  /// Column widths from grid-template-columns: px, %, fr, minmax(), repeat().
  List<double> _columns(String? template, double room, double gap) {
    if (template == null || template == 'none' || !room.isFinite) {
      return [room];
    }
    final t = template.replaceAllMapped(
        RegExp(r'repeat\((\d+),\s*((?:[^()]|\([^()]*\))*)\)'),
        (m) => List.filled(int.parse(m[1]!), m[2]!.trim()).join(' '));
    final specs = _splitTop(t, ' ');
    final free = room - gap * (specs.length - 1);
    final fixed = List<double?>.filled(specs.length, null);
    final fr = List<double>.filled(specs.length, 0);
    final mins = List<double>.filled(specs.length, 0);
    for (final (i, sp) in specs.indexed) {
      var v = sp;
      if (v.startsWith('minmax(')) {
        final p = _splitTop(v.substring(7, v.length - 1));
        mins[i] = len(p[0], free) ?? 0;
        v = p.length > 1 ? p[1] : '1fr';
      }
      if (v.endsWith('fr')) {
        fr[i] = double.tryParse(v.substring(0, v.length - 2)) ?? 1;
      } else {
        fixed[i] = math.max(len(v, free) ?? 0, mins[i]);
      }
    }
    final used = fixed.whereType<double>().fold(0.0, (a, b) => a + b);
    final share = fr.fold(0.0, (a, b) => a + b);
    final left = math.max(0.0, free - used);
    return [
      for (var i = 0; i < specs.length; i++)
        fixed[i] ?? math.max(mins[i], share == 0 ? 0 : left * fr[i] / share)
    ];
  }

  /// display:table - rows of cells; the columns shared by their content (as
  /// a browser roughly does) or by their stated width. Wider than the room,
  /// it keeps its width and scrolls sideways - the page's overflow-x:auto.
  /// A table's rows and its columns' widths as a browser measures them:
  /// each column's narrowest (its longest word) and widest (its cells
  /// unwrapped), and the widths its cells are given.
  _TableSizes _tableSizes(DocNode n, DocStyle inh) {
    final rows = <DocNode>[];
    void collect(DocNode x) {
      for (final k in x.kids) {
        if (k is! DocNode) continue;
        final d = _styleOf(k.widths)['display'] ?? '';
        if (d == 'table-row') {
          rows.add(k);
        } else if (d.startsWith('table')) {
          collect(k);
        }
      }
    }

    collect(n);
    final cells = [
      for (final r in rows)
        [
          for (final c in r.kids)
            if (c is DocNode) c
        ]
    ];
    final ncol = cells.fold(0, (m, r) => math.max(m, r.length));
    // the width a page gives a column's cell: pixels, or a share of the
    // table's
    final stated = <int, double>{}, share = <int, double>{};
    // a column's narrowest - its longest word, which a browser does not
    // break: "Непереходный", not "Непереходн / ый" - and its widest: every
    // line of its cells unwrapped (CSS min- and max-content)
    final mins = List<double>.filled(ncol, 0);
    final maxes = List<double>.filled(ncol, 0);
    final measured = <String, double>{};
    double width(String text, DocStyle st) => measured.putIfAbsent(
            '$text|${st['font-size']}|${st['font-weight']}|'
            '${st['font-family']}|${st['letter-spacing']}', () {
          final tp = TextPainter(
              text: TextSpan(text: text, style: textStyle(st)),
              textDirection: TextDirection.ltr)
            ..layout();
          final w = tp.width;
          tp.dispose();
          return w;
        });
    double edges(DocStyle x) => [
          'padding-left',
          'padding-right',
          'border-left-width',
          'border-right-width',
          'margin-left',
          'margin-right'
        ].fold(0.0, (a, k) => a + (len(x[k]) ?? 0));

    (double, double) content(DocNode n, DocStyle st) {
      var least = 0.0, widest = 0.0, line = 0.0, trail = 0.0;
      void end() {
        widest = math.max(widest, line - trail);
        line = trail = 0;
      }

      void text(String raw, DocStyle st) {
        var t = _transform(raw.replaceAll(RegExp(r'\s+'), ' '), st);
        if (line == 0) t = t.trimLeft();
        if (t.isEmpty) return;
        line += width(t, st);
        trail = t.endsWith(' ') ? width(' ', st) : 0;
        final nowrap =
            st['white-space'] == 'nowrap' || st['white-space'] == 'pre';
        for (final word in nowrap ? [t.trim()] : t.split(' ')) {
          if (word.isNotEmpty) least = math.max(least, width(word, st));
        }
      }

      void walk(Object x, DocStyle st) {
        if (x is String) return text(x, st);
        final k = x as DocNode;
        final ks = _styleOf(k.widths);
        if ((ks['display'] ?? '') == 'none') return;
        if (k.tag == 'br') return end();
        final kst = _inherit(st, ks);
        if (_isBlock(k)) {
          end();
          final (a, b) = content(k, kst);
          least = math.max(least, a + edges(ks));
          widest = math.max(widest, b + edges(ks));
          return;
        }
        line += edges(ks);
        if (k.before != null) {
          text(k.before!, {...kst, ..._styleOf(k.beforeWidths)});
        }
        for (final c in k.kids) {
          walk(c, kst);
        }
      }

      final b = n.before == null ? null : _styleOf(n.beforeWidths);
      if (b != null && b['position'] != 'absolute') {
        text(n.before!, {...st, ...b});
      }
      for (final k in n.kids) {
        walk(k, st);
      }
      end();
      return (least, math.max(least, widest));
    }

    for (final (ri, r) in cells.indexed) {
      for (final (i, c) in r.indexed) {
        final cs = _styleOf(c.widths);
        final w = cs['width'];
        if (w != null && w.endsWith('%')) {
          share[i] = double.parse(w.substring(0, w.length - 1)) / 100;
        } else if (w != null && len(w) != null) {
          stated[i] = len(w)!;
        }
        final st = _inherit(_inherit(inh, _styleOf(rows[ri].widths)), cs);
        final (a, b) = content(c, st);
        // a pixel over, as a browser rounds a text's width up
        mins[i] = math.max(mins[i], a + edges(cs) + 1);
        maxes[i] = math.max(maxes[i], b + edges(cs) + 1);
      }
    }

    return (
      rows: rows,
      cells: cells,
      ncol: ncol,
      stated: stated,
      share: share,
      mins: mins,
      maxes: maxes
    );
  }

  /// The least a table can be without breaking a word: its min-width, or
  /// its columns' narrowest, if more.
  double _tableLeast(DocNode n, DocStyle s, DocStyle inh) {
    final t = _tableSizes(n, inh);
    var least = 0.0;
    for (var i = 0; i < t.ncol; i++) {
      least += math.max(t.stated[i] ?? 0, t.mins[i]);
    }
    return math.max(len(s['min-width']) ?? 0, least);
  }

  Widget _table(DocNode n, DocStyle s, DocStyle inh, Color behind) {
    final t = _tableSizes(n, inh);
    final rows = t.rows, cells = t.cells, ncol = t.ncol;
    final stated = t.stated, share = t.share, mins = t.mins, maxes = t.maxes;
    if (ncol == 0) return const SizedBox.shrink();
    // the table's width shared out as a browser does (CSS automatic table
    // layout): a column the page gives a width keeps it, and the others get
    // their widest and what is left over in proportion to it - or, short of
    // room, their narrowest and the room there is in proportion to how much
    // wider each would be
    List<double> columns(double tableWidth) {
      final w = List<double>.filled(ncol, 0);
      var left = tableWidth;
      final auto = <int>[];
      for (var i = 0; i < ncol; i++) {
        final given =
            stated[i] ?? (share[i] == null ? null : share[i]! * tableWidth);
        if (given == null) {
          auto.add(i);
        } else {
          w[i] = math.max(given, mins[i]);
          left -= w[i];
        }
      }
      final least = auto.fold(0.0, (a, i) => a + mins[i]);
      final most = auto.fold(0.0, (a, i) => a + maxes[i]);
      for (final i in auto) {
        w[i] = left >= most
            ? (most > 0 ? left * maxes[i] / most : left / auto.length)
            : left > least && most > least
                ? mins[i] +
                    (left - least) * (maxes[i] - mins[i]) / (most - least)
                : mins[i];
      }
      return w;
    }

    final minW = len(s['min-width']) ?? 0;
    // a row's line under it, drawn the row's height down: its cells are as
    // tall as the row in a browser, not each as tall as its own text
    BorderSide under(List<DocNode> r) {
      for (final c in r) {
        final cs = _styleOf(c.widths);
        final w = len(cs['border-bottom-width']) ?? 0;
        if (w > 0 && cs['border-bottom-style'] != 'none') {
          return BorderSide(
              color: color(cs['border-bottom-color'], color(inh['color'])) ??
                  const Color(0xFF000000),
              width: w);
        }
      }
      return BorderSide.none;
    }

    return LayoutBuilder(builder: (context, c) {
      final room = c.maxWidth;
      // as wide as the room (the guides' tables are width:100%), and their
      // min-width at least
      final widths = columns(math.max(
          minW,
          room.isFinite
              ? room
              : [for (var i = 0; i < ncol; i++) stated[i] ?? maxes[i]]
                  .fold(0.0, (a, b) => a + b)));
      final total = widths.fold(0.0, (a, b) => a + b);
      final table = Table(
        columnWidths: {
          for (var i = 0; i < ncol; i++) i: FixedColumnWidth(widths[i])
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          for (final (ri, r) in cells.indexed)
            TableRow(
              decoration: () {
                final bg = color(_styleOf(rows[ri].widths)['background-color']);
                final line = under(r);
                if ((bg == null || bg.a == 0) && line == BorderSide.none) {
                  return null;
                }
                return BoxDecoration(
                    color: bg == null || bg.a == 0 ? null : bg,
                    border: Border(bottom: line));
              }(),
              children: [
                for (var i = 0; i < ncol; i++)
                  i < r.length
                      ? _box(r[i], _inherit(inh, _styleOf(rows[ri].widths)),
                          behind,
                          cell: true)
                      : const SizedBox.shrink()
              ],
            ),
        ],
      );
      if (total <= room + 0.5) return table;
      // sideways, with its scrollbar showing under it, as the book's tables
      return HScroll(
          forceVisible: true, child: SizedBox(width: total, child: table));
    });
  }

  /// A diagram in this theme's colours, its labels' halo in what lies behind
  /// it; as wide as the page says (a timeline: the width, but 600 at least,
  /// scrolled sideways on a phone - as the page does).
  Widget _svg(DocNode n, DocStyle s, Color behind) {
    final source = themedSvg(n.svg!, dark, behind);
    final box = RegExp(r'viewBox="([^"]+)"').firstMatch(source);
    final v =
        box?[1]!.trim().split(RegExp(r'[\s,]+')).map(double.parse).toList();
    final vw = v == null ? 300.0 : v[2], vh = v == null ? 150.0 : v[3];
    return LayoutBuilder(builder: (context, c) {
      final room = c.maxWidth.isFinite ? c.maxWidth : vw;
      final stated = len(s['width'], room);
      final width = math.max(stated ?? (s['display'] == 'block' ? room : vw),
          len(s['min-width']) ?? 0);
      final height = len(s['height']) ?? width * vh / vw;
      final pic = SvgPicture.string(source, width: width, height: height);
      if (width <= room + 0.5) {
        return Align(
            alignment: Alignment.centerLeft, widthFactor: 1, child: pic);
      }
      return HScroll(forceVisible: true, child: pic);
    });
  }
}

/// A table's measure ([_DocViewState._tableSizes]).
typedef _TableSizes = ({
  List<DocNode> rows,
  List<List<DocNode>> cells,
  int ncol,
  Map<int, double> stated,
  Map<int, double> share,
  List<double> mins,
  List<double> maxes
});

/// At least [min] wide, but never wider than the room (CSS's min(100%, x)).
class _MinWidth extends StatelessWidget {
  final double min;
  final Widget child;
  const _MinWidth({required this.min, required this.child});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, c) => ConstrainedBox(
          constraints: BoxConstraints(
              minWidth: c.maxWidth.isFinite ? math.min(min, c.maxWidth) : min),
          child: child));
}

/// A grid's row: its items at their columns' widths, all as tall as the
/// tallest (the grid's stretch) or each its own height, top or centre.
/// Laid out twice, without asking anything for an intrinsic height.
class _GridRow extends MultiChildRenderObjectWidget {
  final List<double> widths;
  final double gap;
  final bool stretch, center;
  const _GridRow(
      {required this.widths,
      required this.gap,
      required this.stretch,
      required this.center,
      required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGridRow(widths, gap, stretch, center);

  @override
  void updateRenderObject(BuildContext context, _RenderGridRow r) => r
    ..widths = widths
    ..gap = gap
    ..stretch = stretch
    ..center = center;
}

class _GridData extends ContainerBoxParentData<RenderBox> {}

class _RenderGridRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GridData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GridData> {
  _RenderGridRow(this._widths, this._gap, this._stretch, this._center);

  List<double> _widths;
  double _gap;
  bool _stretch, _center;
  set widths(List<double> v) {
    _widths = v;
    markNeedsLayout();
  }

  set gap(double v) {
    _gap = v;
    markNeedsLayout();
  }

  set stretch(bool v) {
    _stretch = v;
    markNeedsLayout();
  }

  set center(bool v) {
    _center = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GridData) child.parentData = _GridData();
  }

  double _w(int i) => i < _widths.length ? _widths[i] : 0;

  @override
  void performLayout() {
    var tallest = 0.0;
    var i = 0;
    for (var c = firstChild; c != null; c = childAfter(c), i++) {
      c.layout(BoxConstraints(minWidth: _w(i), maxWidth: _w(i)),
          parentUsesSize: true);
      tallest = math.max(tallest, c.size.height);
    }
    var x = 0.0;
    i = 0;
    for (var c = firstChild; c != null; c = childAfter(c), i++) {
      if (_stretch && c.size.height < tallest) {
        c.layout(BoxConstraints.tightFor(width: _w(i), height: tallest),
            parentUsesSize: true);
      }
      final y = _center ? (tallest - c.size.height) / 2 : 0.0;
      (c.parentData as _GridData).offset = Offset(x, y);
      x += _w(i) + _gap;
    }
    size = constraints.constrain(Size(math.max(0, x - _gap), tallest));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A box's border side by side: CSS gives each side its own width and
/// colour (a card's 3-pixel coloured top over grey sides) round rounded
/// corners, which Flutter's own borders do not; the sides meet on the
/// diagonals of the corners, as in a browser.
class _Borders extends CustomPainter {
  final BorderSide top, right, bottom, left;
  final double radius;
  _Borders(this.top, this.right, this.bottom, this.left, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rad = math.min(radius, size.shortestSide / 2);
    final outer =
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(rad));
    Radius inner(double a, double b) =>
        Radius.elliptical(math.max(0, rad - a), math.max(0, rad - b));
    final hole = RRect.fromLTRBAndCorners(
      left.width,
      top.width,
      w - right.width,
      h - bottom.width,
      topLeft: inner(left.width, top.width),
      topRight: inner(right.width, top.width),
      bottomRight: inner(right.width, bottom.width),
      bottomLeft: inner(left.width, bottom.width),
    );
    // where each side's colour reaches: its edge, to the corners' diagonals
    final l = math.max(left.width, rad), r = math.max(right.width, rad);
    final t = math.max(top.width, rad), b = math.max(bottom.width, rad);
    final regions = <(BorderSide, Path)>[
      (
        left,
        Path()
          ..moveTo(0, 0)
          ..lineTo(l, t)
          ..lineTo(l, h - b)
          ..lineTo(0, h)
          ..close()
      ),
      (
        right,
        Path()
          ..moveTo(w, 0)
          ..lineTo(w - r, t)
          ..lineTo(w - r, h - b)
          ..lineTo(w, h)
          ..close()
      ),
      (
        top,
        Path()
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w - r, t)
          ..lineTo(l, t)
          ..close()
      ),
      (
        bottom,
        Path()
          ..moveTo(0, h)
          ..lineTo(w, h)
          ..lineTo(w - r, h - b)
          ..lineTo(l, h - b)
          ..close()
      ),
    ];
    for (final (side, region) in regions) {
      if (side.width <= 0 || side.style == BorderStyle.none) continue;
      canvas.save();
      canvas.clipPath(region);
      canvas.drawDRRect(outer, hole, Paint()..color = side.color);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Borders old) =>
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.left != left ||
      old.radius != radius;
}

/// A guide's Part, read: drawn as its page, in the book's reader, on the
/// page's own background.
class DocPartView extends StatefulWidget {
  final int id;
  final String lang;
  final String? anchor;
  final String loading;
  final double zoom;
  final String findQuery;
  final int activeMatch;
  final ValueChanged<int>? onMatchCount;
  final Widget Function()? fallback;
  const DocPartView(
      {super.key,
      required this.id,
      required this.lang,
      this.anchor,
      this.loading = '',
      this.zoom = 1,
      this.findQuery = '',
      this.activeMatch = 0,
      this.onMatchCount,
      this.fallback});

  @override
  State<DocPartView> createState() => _DocPartViewState();
}

class _DocPartViewState extends State<DocPartView> {
  DocPages? _pages;
  bool _ready = false;
  final _anchorKey = GlobalKey();
  final _activeFindKey = GlobalKey();
  int _lastReportedMatches = -1;

  @override
  void initState() {
    super.initState();
    DocPages.load().then((p) {
      if (mounted) setState(() => _pages = p);
    });
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    if (!_ready || pages == null) {
      return ReadingView.blocks(blocks: const [], loading: widget.loading);
    }
    if (!pages.has(widget.id)) {
      if (widget.fallback != null) return widget.fallback!();
      return ReadingView.blocks(blocks: const [], loading: widget.loading);
    }
    final page = pages.page(widget.id, widget.lang);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // the app's text size zooms the whole page, as a browser does: the boxes
    // grow with the text, and a label keeps fitting its column; the guide's
    // own size on top
    final zoom = widget.zoom * MediaQuery.textScalerOf(context).scale(1);
    return MediaQuery.withNoTextScaling(
        child: LayoutBuilder(builder: (context, c) {
      final q = widget.findQuery.trim();
      final r = DocRenderer(page, c.maxWidth, dark,
          anchor: widget.anchor,
          anchorKey: _anchorKey,
          zoom: zoom,
          findQuery: q,
          activeMatch: widget.activeMatch,
          activeFindKey: q.isNotEmpty ? _activeFindKey : null);
      final blocks = r.blocks();
      if (widget.onMatchCount != null && r.matchCount != _lastReportedMatches) {
        _lastReportedMatches = r.matchCount;
        final count = r.matchCount;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onMatchCount?.call(count);
        });
      }
      // the block the subsection is in
      var start = 0, at = 0;
      for (final top in page.top) {
        if (top.tag != 'section') {
          at++;
          continue;
        }
        for (final (i, k) in r.sectionItems(top).indexed) {
          if (widget.anchor != null &&
              k is DocNode &&
              k.anchors.contains(widget.anchor)) {
            start = at + i;
          }
        }
      }
      return ColoredBox(
        color: r.background,
        child: ReadingView.blocks(
          blocks: [
            for (final b in blocks)
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  // the page's column beside its contents rail
                  constraints: BoxConstraints(maxWidth: 924 * zoom),
                  child: SizedBox(width: double.infinity, child: b),
                ),
              ),
          ],
          start: start,
          anchorKey: widget.anchor == null ? null : _anchorKey,
          loading: widget.loading,
          scrollToBlockIndex:
              q.isNotEmpty && r.activeMatchBlockIndex >= 0
                  ? r.activeMatchBlockIndex
                  : null,
          scrollNonce: q.isEmpty
              ? null
              : Object.hash(widget.id, q, widget.activeMatch, r.matchCount),
          activeFindKey: q.isNotEmpty ? _activeFindKey : null,
        ),
      );
    }));
  }
}
