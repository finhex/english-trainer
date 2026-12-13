import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../app_config.dart';
import '../content_repository.dart';
import '../locale_store.dart';
import '../markdown_export.dart';
import '../markdown_style.dart';
import '../models.dart';
import '../progress_store.dart';
import '../strings.dart';
import 'practice_screen.dart';
import '../widgets/chosen_size.dart';
import '../widgets/copyable.dart';
import '../widgets/ctrl_f_listener.dart';
import '../widgets/loading.dart';
import '../widgets/reader_find_bar.dart';
import '../widgets/side_scrollbar.dart';

/// Grammar explanation (always readable & copyable) + Ctrl+F highlighting +
/// native selectable Table rendering for Lesson 13 & all rowspan/colspan tables.
/// Always shows a smooth Loading frame while sliding in so tapping a lesson never freezes.
class LessonDetailScreen extends StatefulWidget {
  final int lessonId;
  final bool practiceUnlocked;
  final bool showPractices;

  const LessonDetailScreen({
    super.key,
    required this.lessonId,
    this.practiceUnlocked = true,
    this.showPractices = true,
  });

  @override
  State<LessonDetailScreen> createState() => _LessonDetailScreenState();
}

class _LessonDetailScreenState extends State<LessonDetailScreen> {
  bool _ready = false;
  bool _findOpen = false;
  final _findCtrl = TextEditingController();
  final _findFocus = FocusNode();
  int _matchCount = 0;
  int _activeMatch = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 160), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _findCtrl.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _stepMatch(int delta) {
    if (_matchCount <= 0) return;
    setState(() {
      _activeMatch = (_activeMatch + delta) % _matchCount;
      if (_activeMatch < 0) _activeMatch += _matchCount;
    });
  }

  void _openFind() {
    setState(() => _findOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _findFocus.requestFocus();
        _findCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _findCtrl.text.length,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<ContentRepository>();
    final lesson = repo.byId(widget.lessonId);
    final progress = context.watch<ProgressStore>();
    final lang = context.watch<LocaleStore>().lang;

    final practices = widget.showPractices
        ? repo.config.orderedPractices
            .where((p) => lesson.itemsOfType(p.type).isNotEmpty)
            .toList()
        : const <PracticeConfig>[];

    final hasHtml = lesson
        .htmlFor(Theme.of(context).brightness == Brightness.dark, lang: lang)
        .isNotEmpty;

    return CtrlFScope(
      onCtrlF: _openFind,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: twoLineBarHeight(context),
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(lesson.topicFor(lang),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${tr(lang, 'lesson')} ${lesson.displayNo}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.primary)),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: tr3(lang, 'Find (Ctrl+F)', 'Поиск (Ctrl+F)', 'Szukaj (Ctrl+F)'),
              onPressed: () {
                if (_findOpen) {
                  setState(() {
                    _findOpen = false;
                    _findCtrl.clear();
                    _matchCount = 0;
                    _activeMatch = 0;
                  });
                } else {
                  _openFind();
                }
              },
            ),
            if (context.watch<LocaleStore>().downloadsEnabled) ...[
              const SizedBox(width: 16),
              IconButton(
                icon: const Icon(Icons.download_outlined),
                tooltip: tr3(
                  lang,
                  'Export lesson as .md',
                  'Экспорт урока в .md',
                  'Eksportuj lekcję jako .md',
                ),
                onPressed: () => exportLessonAsMarkdown(
                  context,
                  lesson: lesson,
                  repo: repo,
                  lang: lang,
                ),
              ),
            ],
            const SizedBox(width: 6),
          ],
        ),
        body: !_ready
            ? Loading(tr(lang, 'loading_chapter'))
            : Column(
          children: [
            if (_findOpen)
              ReaderFindBar(
                controller: _findCtrl,
                focusNode: _findFocus,
                matchCount: _matchCount,
                activeMatch: _activeMatch,
                onChanged: () => setState(() => _activeMatch = 0),
                onPrev: () => _stepMatch(-1),
                onNext: () => _stepMatch(1),
                onClose: () => setState(() {
                  _findOpen = false;
                  _findCtrl.clear();
                  _matchCount = 0;
                  _activeMatch = 0;
                }),
              ),
            Expanded(
              child: hasHtml
                  ? _CourseHtml(
                      lesson: lesson,
                      practices: practices,
                      lang: lang,
                      findQuery: _findOpen ? _findCtrl.text : '',
                      activeMatch: _activeMatch,
                      onMatchCount: (n) {
                        if (mounted && n != _matchCount) {
                          setState(() {
                            _matchCount = n;
                            if (_activeMatch >= n) _activeMatch = 0;
                          });
                        }
                      },
                    )
                  : ReadingView(
                      title: lesson.topicFor(lang),
                      levelName: lesson.courseNo != null ? '' : lesson.levelName,
                      meta: lesson.courseNo != null
                          ? ''
                          : '${tr(lang, 'lesson')} ${lesson.ord}  ·  ${tr(lang, 'chapter')} ${lesson.number}',
                      markdown: lesson.grammarFor(lang),
                      loading: tr(lang, 'loading_chapter'),
                      findQuery: _findOpen ? _findCtrl.text : '',
                      activeMatch: _activeMatch,
                      onMatchCount: (n) {
                        if (mounted && n != _matchCount) {
                          setState(() {
                            _matchCount = n;
                            if (_activeMatch >= n) _activeMatch = 0;
                          });
                        }
                      },
                      trailing: [
                        if (practices.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(tr(lang, 'practice'),
                                style: Theme.of(context).textTheme.titleMedium),
                          ),
                          for (final p in practices)
                            _PracticeTile(
                              config: p,
                              lang: lang,
                              goal: lesson.goalFor(p.type),
                              done: progress.isPracticeCompleted(lesson.id, p.type),
                              inProgress:
                                  progress.practiceProgress(lesson.id, p.type),
                              locked: !widget.practiceUnlocked,
                              onTap: widget.practiceUnlocked
                                  ? () => Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => PracticeScreen(
                                              lessonId: lesson.id, type: p.type),
                                        ),
                                      )
                                  : () => ScaffoldMessenger.of(context)
                                      .showSnackBar(
                                        SnackBar(
                                            content: Text(
                                                tr(lang, 'finish_previous'))),
                                      ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PracticeTile extends StatelessWidget {
  final PracticeConfig config;
  final String lang;
  final int goal;
  final bool done;
  final int inProgress;
  final bool locked;
  final VoidCallback onTap;

  const _PracticeTile({
    required this.config,
    required this.lang,
    required this.goal,
    required this.done,
    required this.inProgress,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resuming = !done && inProgress > 0;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(
          iconFor(config.icon),
          color: locked ? Theme.of(context).disabledColor : scheme.primary,
        ),
        title: Text(practiceLabel(lang, config.type)),
        subtitle: Text(resuming
            ? '${tr(lang, 'in_progress')} · $inProgress / $goal'
            : practiceSub(lang, config.type)),
        trailing: locked
            ? const Icon(Icons.lock)
            : done
                ? const Icon(Icons.check_circle, color: Color(0xFF3CA84B))
                : Icon(resuming ? Icons.play_circle_fill : Icons.play_arrow,
                    color: scheme.primary),
        onTap: onTap,
      ),
    );
  }
}

/// Renders HTML course lessons inside ONE clean Copyable (SelectionArea), with
/// native selectable Flutter Table for rowspan/colspan tables (fixing Lesson 13
/// and all complex tables!) and live Ctrl+F highlighting + scroll-to-match.
class _CourseHtml extends StatefulWidget {
  final Lesson lesson;
  final List<PracticeConfig> practices;
  final String lang;
  final String findQuery;
  final int activeMatch;
  final ValueChanged<int>? onMatchCount;

  const _CourseHtml({
    required this.lesson,
    required this.practices,
    required this.lang,
    this.findQuery = '',
    this.activeMatch = 0,
    this.onMatchCount,
  });

  @override
  State<_CourseHtml> createState() => _CourseHtmlState();
}

class _CourseHtmlState extends State<_CourseHtml> {
  final _scroll = ScrollController();
  final _activeKey = GlobalKey();
  int _lastReported = -1;
  int _lastScrollHash = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Lesson get lesson => widget.lesson;
  List<PracticeConfig> get practices => widget.practices;
  String get lang => widget.lang;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rawParts =
        lesson.htmlFor(theme.brightness == Brightness.dark, lang: lang);
    final progress = context.watch<ProgressStore>();
    final q = widget.findQuery.trim();

    final segments = <_Seg>[];
    for (final part in rawParts) {
      segments.addAll(_splitTables(part));
    }

    var totalMatches = 0;
    final segCounts = <int>[];
    if (q.isNotEmpty) {
      for (final seg in segments) {
        final c = _countHtmlTextMatches(seg.html, q);
        segCounts.add(c);
        totalMatches += c;
      }
    }
    if (widget.onMatchCount != null && totalMatches != _lastReported) {
      _lastReported = totalMatches;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onMatchCount?.call(totalMatches);
      });
    }

    final targetMatch = totalMatches > 0
        ? ((widget.activeMatch % totalMatches) + totalMatches) % totalMatches
        : -1;

    var activeSegIndex = -1;
    var matchCursor = 0;
    if (targetMatch >= 0) {
      for (var i = 0; i < segCounts.length; i++) {
        if (targetMatch < matchCursor + segCounts[i]) {
          activeSegIndex = i;
          break;
        }
        matchCursor += segCounts[i];
      }
      final sHash = Object.hash(q, targetMatch, totalMatches);
      if (sHash != _lastScrollHash) {
        _lastScrollHash = sHash;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _activeKey.currentContext;
          if (ctx != null && ctx.mounted) {
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 220),
              alignment: 0.30,
            );
          }
        });
      }
    }

    final bottomInset = MediaQuery.of(context).padding.bottom;
    final narrow = MediaQuery.of(context).size.width < 640;
    final gutter = narrow ? 4.0 : 24.0;
    final inner = narrow ? 8.0 : 22.0;

    var runningOffset = 0;
    final renderedChildren = <Widget>[];
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final localActive = (i == activeSegIndex) ? (targetMatch - runningOffset) : -1;
      if (q.isNotEmpty) runningOffset += segCounts[i];

      Widget child;
      if (seg.isTable) {
        child = _TableScroll(
          html: seg.html,
          centered: seg.centered,
          textStyle: theme.textTheme.bodyMedium,
          findQuery: q,
          localActiveMatch: localActive,
        );
      } else {
        final htmlOut = q.isEmpty
            ? seg.html
            : _highlightHtmlTextNodes(seg.html, q, localActive);
        child = HtmlWidget(htmlOut, textStyle: theme.textTheme.bodyMedium);
      }
      if (i == activeSegIndex) {
        child = KeyedSubtree(key: _activeKey, child: child);
      }
      renderedChildren.add(child);
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 940),
        child: Padding(
          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, gutter + bottomInset),
          child: Card(
            margin: EdgeInsets.zero,
            child: Copyable(
              child: SideScrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                      inner, inner, inner, inner + bottomInset + 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...renderedChildren,
                      if (practices.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        NotCopyable(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(tr(lang, 'practice'),
                                style: theme.textTheme.titleMedium),
                          ),
                        ),
                        for (final p in practices)
                          NotCopyable(
                            child: Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                leading: Icon(iconFor(p.icon),
                                    color: theme.colorScheme.primary),
                                title: Text(practiceLabel(lang, p.type)),
                                subtitle: Text(
                                    '${progress.isPracticeCompleted(lesson.id, p.type) ? lesson.goalFor(p.type) : progress.practiceProgress(lesson.id, p.type)}'
                                    ' / ${lesson.goalFor(p.type)}'),
                                trailing: progress.isPracticeCompleted(
                                        lesson.id, p.type)
                                    ? const Icon(Icons.check_circle,
                                        color: Color(0xFF3CA84B))
                                    : const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PracticeScreen(
                                        lessonId: lesson.id, type: p.type),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Seg {
  final String html;
  final bool isTable;
  final bool centered;
  const _Seg(this.html, this.isTable, {this.centered = false});
}

List<_Seg> _splitTables(String html) {
  final open = RegExp(r'<table\b', caseSensitive: false);
  final close = RegExp(r'</table>', caseSensitive: false);
  final out = <_Seg>[];
  var cursor = 0;

  while (cursor < html.length) {
    final m = open.firstMatch(html.substring(cursor));
    if (m == null) {
      final tail = html.substring(cursor);
      if (tail.trim().isNotEmpty) out.add(_Seg(tail, false));
      break;
    }
    final start = cursor + m.start;
    var depth = 1, scan = cursor + m.end, end = html.length;
    while (depth > 0 && scan < html.length) {
      final nextOpen = open.firstMatch(html.substring(scan));
      final nextClose = close.firstMatch(html.substring(scan));
      if (nextClose == null) break;
      if (nextOpen != null && nextOpen.start < nextClose.start) {
        depth++;
        scan += nextOpen.end;
      } else {
        depth--;
        scan += nextClose.end;
        if (depth == 0) end = scan;
      }
    }
    var before = html.substring(cursor, start);
    var tableStart = start;
    var tableEnd = end;
    var centered = false;
    final openCenter =
        RegExp(r'<center\s*>\s*$', caseSensitive: false).firstMatch(before);
    final closeCenter = RegExp(r'^\s*</center\s*>', caseSensitive: false)
        .firstMatch(html.substring(end));
    if (openCenter != null && closeCenter != null) {
      before = before.substring(0, openCenter.start);
      tableEnd = end + closeCenter.end;
      centered = true;
    }
    if (before.trim().isNotEmpty) out.add(_Seg(before, false));
    out.add(_Seg(html.substring(tableStart, end), true, centered: centered));
    cursor = tableEnd;
  }
  return out;
}

String _decodeHtmlEntities(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&mdash;', '—')
    .replaceAll('&ndash;', '–');

int _countHtmlTextMatches(String html, String query) {
  final plain = _decodeHtmlEntities(html.replaceAll(RegExp(r'<[^>]*>'), ' '));
  return RegExp(RegExp.escape(query), caseSensitive: false)
      .allMatches(plain)
      .length;
}

String _highlightHtmlTextNodes(String html, String query, int localActive) {
  if (query.isEmpty) return html;
  final re = RegExp(RegExp.escape(query), caseSensitive: false);
  final buf = StringBuffer();
  var inTag = false;
  var textStart = 0;
  var seen = 0;

  void flushText(String chunk) {
    if (chunk.isEmpty) return;
    buf.write(chunk.replaceAllMapped(re, (m) {
      final isCur = seen == localActive;
      seen++;
      final bg = isCur ? '#ff9800' : '#ffeb3b';
      final fw = isCur ? ';font-weight:bold' : '';
      return '<span style="background-color:$bg;color:#000000$fw">${m.group(0)}</span>';
    }));
  }

  for (var i = 0; i < html.length; i++) {
    final ch = html[i];
    if (ch == '<' && !inTag) {
      flushText(html.substring(textStart, i));
      inTag = true;
      textStart = i;
    } else if (ch == '>' && inTag) {
      buf.write(html.substring(textStart, i + 1));
      inTag = false;
      textStart = i + 1;
    }
  }
  if (textStart < html.length) {
    if (inTag) {
      buf.write(html.substring(textStart));
    } else {
      flushText(html.substring(textStart));
    }
  }
  return buf.toString();
}

class _TableScroll extends StatelessWidget {
  final String html;
  final bool centered;
  final TextStyle? textStyle;
  final String findQuery;
  final int localActiveMatch;

  const _TableScroll({
    required this.html,
    required this.centered,
    required this.textStyle,
    this.findQuery = '',
    this.localActiveMatch = -1,
  });

  static List<List<String>>? _parseSimpleGrid(String html) {
    final tableOpens = RegExp(r'<table\b', caseSensitive: false).allMatches(html).length;
    if (tableOpens != 1) return null;

    final rowMatches = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false)
        .allMatches(html)
        .toList();
    if (rowMatches.isEmpty) return null;

    final cellRe = RegExp(
      r'<(t[hd])\b([^>]*)>([\s\S]*?)</\1>',
      caseSensitive: false,
    );
    final rowspanRe = RegExp(r'rowspan\s*=\s*"?(\d+)"?', caseSensitive: false);
    final colspanRe = RegExp(r'colspan\s*=\s*"?(\d+)"?', caseSensitive: false);

    final grid = <List<String?>>[];
    for (var r = 0; r < rowMatches.length; r++) {
      while (grid.length <= r) {
        grid.add([]);
      }
      var col = 0;
      for (final cm in cellRe.allMatches(rowMatches[r].group(1)!)) {
        while (col < grid[r].length && grid[r][col] != null) {
          col++;
        }
        final attrs = cm.group(2) ?? '';
        final rs = int.tryParse(rowspanRe.firstMatch(attrs)?.group(1) ?? '') ?? 1;
        final cs = int.tryParse(colspanRe.firstMatch(attrs)?.group(1) ?? '') ?? 1;
        final rawText = cm
            .group(3)!
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .replaceAll(RegExp(r'[ \t]+'), ' ')
            .trim();
        final text = _decodeHtmlEntities(rawText);

        for (var dr = 0; dr < rs; dr++) {
          while (grid.length <= r + dr) {
            grid.add([]);
          }
          for (var dc = 0; dc < cs; dc++) {
            while (grid[r + dr].length <= col + dc) {
              grid[r + dr].add(null);
            }
            grid[r + dr][col + dc] = (dr == 0 && dc == 0) ? text : '';
          }
        }
        col += cs;
      }
    }
    var maxCols = 0;
    for (final row in grid) {
      if (row.length > maxCols) maxCols = row.length;
    }
    if (maxCols == 0) return null;
    return [
      for (final row in grid)
        [for (var c = 0; c < maxCols; c++) (c < row.length ? (row[c] ?? '') : '')],
    ];
  }

  TextSpan _buildHighlightedCell(String text, TextStyle? base, List<int> seenBox) {
    if (findQuery.isEmpty) return TextSpan(text: text, style: base);
    final re = RegExp(RegExp.escape(findQuery), caseSensitive: false);
    if (!re.hasMatch(text)) return TextSpan(text: text, style: base);
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: base));
      }
      final isCur = seenBox[0] == localActiveMatch;
      seenBox[0]++;
      spans.add(TextSpan(
        text: m.group(0),
        style: (base ?? const TextStyle()).copyWith(
          backgroundColor: isCur ? const Color(0xFFFF9800) : const Color(0xFFFFEB3B),
          color: Colors.black,
          fontWeight: isCur ? FontWeight.bold : null,
        ),
      ));
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: base));
    }
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final grid = _parseSimpleGrid(html);
    if (grid != null) {
      final cols = grid.first.length;
      final seenBox = [0];
      final nativeTable = Table(
        border: TableBorder.all(color: scheme.outlineVariant),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          for (var r = 0; r < grid.length; r++)
            TableRow(
              decoration: BoxDecoration(
                color: r.isEven
                    ? scheme.surfaceContainerLowest
                    : scheme.surfaceContainerLow,
              ),
              children: [
                for (var c = 0; c < cols; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text.rich(
                      _buildHighlightedCell(grid[r][c], textStyle, seenBox),
                    ),
                  ),
              ],
            ),
        ],
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          final avail = constraints.maxWidth;
          final k = MediaQuery.textScalerOf(context).scale(14) / 14;
          final minNeeded = cols * 120.0 * k;
          if (avail >= minNeeded) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: centered ? Center(child: nativeTable) : nativeTable,
            );
          }
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: HScroll(
              forceVisible: true,
              thumbColor: scheme.outline,
              child: SizedBox(
                width: minNeeded,
                child: nativeTable,
              ),
            ),
          );
        },
      );
    }

    final htmlOut = findQuery.isEmpty
        ? html
        : _highlightHtmlTextNodes(html, findQuery, localActiveMatch);
    return LayoutBuilder(
      builder: (context, constraints) {
        final avail = constraints.maxWidth;
        final k = MediaQuery.textScalerOf(context).scale(14) / 14;
        final floor = 360.0 * k;
        if (avail >= floor) {
          final t = HtmlWidget(htmlOut, textStyle: textStyle);
          return centered ? Center(child: t) : t;
        }
        return HScroll(
          forceVisible: true,
          thumbColor: scheme.outline,
          child: SizedBox(
            width: floor,
            child: HtmlWidget(htmlOut, textStyle: textStyle),
          ),
        );
      },
    );
  }
}
