import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../content_repository.dart';
import '../locale_store.dart';
import '../markdown_style.dart';
import '../models.dart';
import '../app_config.dart';
import '../progress_store.dart';
import '../strings.dart';
import 'practice_screen.dart';
import '../docs/doc_reading.dart';
import '../docs/doc_view.dart';
import '../widgets/size_slider.dart';
import '../widgets/loading.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/whole_words.dart';
import '../widgets/page_width.dart';
import '../widgets/ctrl_f_listener.dart';
import '../markdown_export.dart';
import '../widgets/reader_find_bar.dart';
import '../widgets/chosen_size.dart';

// numbered subsection ("### 15.1 Title", "#### 15.1.1 Title")
final _subRe =
    RegExp(r'^#{2,4}\s+(\d+\.\d+(?:\.\d+)*)\s+(.*)$', multiLine: true);

// a guide's: its Parts are numbered 0, 1 ... and A1, A2 ... ("### A1.2 Title")
final _docSubRe =
    RegExp(r'^#{2,4}\s+((?:[A-Z]\d+|\d+)\.\d+)\s+(.*)$', multiLine: true);

/// A numbered subsection: its number, its title, and - for the search - its
/// text, lowercased only once somebody searches. Lowercasing every
/// subsection of the book up front was 5 MB of English or 9 MB of Russian
/// strings made on the frame the Book tab opened, whether or not anybody
/// meant to search.
class _Sub {
  final String num;
  final String title;
  final String _md;
  final int _start, _end;
  _Sub(this.num, this.title, this._md, this._start, this._end);

  String? _hay;
  String get hay => _hay ??= _md.substring(_start, _end).toLowerCase();
}

final _subsCache = <String, List<_Sub>>{};

/// Row heights, measured once for a list, a width and a text size, and kept
/// for the next visit: measuring every row of the contents is the bulk of
/// what the Book tab costs to open.
final _extentCache = <String, List<double>>{};

int _roman(String s) {
  const m = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100, 'D': 500, 'M': 1000};
  var total = 0, prev = 0;
  for (final ch in s.toUpperCase().split('').reversed) {
    final v = m[ch] ?? 0;
    if (v < prev) {
      total -= v;
    } else {
      total += v;
      prev = v;
    }
  }
  return total;
}

// a Part's Arabic number + suffix, e.g. "PART XI-B" -> (11, "b"), "PART II" -> (2, "")
final _partNumCache = <String, (int, String)>{};
(int, String) _partNum(String rawPart) =>
    _partNumCache.putIfAbsent(rawPart, () {
      final m =
          RegExp(r'PART\s+([IVXLCDM]+)(-?[A-Za-z]*)', caseSensitive: false)
              .firstMatch(rawPart);
      if (m == null) return (0, '');
      return (
        _roman(m.group(1)!),
        (m.group(2) ?? '').replaceAll('-', '').toLowerCase()
      );
    });

List<_Sub> _subsOf(Lesson ch, String lang) =>
    _subsCache.putIfAbsent('${ch.id}_$lang', () {
      final md = ch.grammarFor(lang);
      final ms = (ch.isDoc ? _docSubRe : _subRe).allMatches(md).toList();
      return [
        for (var k = 0; k < ms.length; k++)
          // its text runs from its heading to the next subsection heading
          _Sub(ms[k].group(1)!, ms[k].group(2)!.trim(), md, ms[k].start,
              k + 1 < ms.length ? ms[k + 1].start : md.length),
      ];
    });

/// One flat TOC row: a Part header, a chapter, or a subsection.
class _Row {
  final int kind; // 0 = part, 1 = chapter, 2 = subsection
  final String text;
  final Lesson? ch;
  final String? subNum; // subsection anchor (e.g. "15.1")
  const _Row(this.kind, this.text, [this.ch, this.subNum]);
}

/// The contents' rows, with the list's length known: their heights added up.
///
/// Given each row's height, a list still does not add them up for its
/// length; it guesses it from the rows it has laid out so far, and changes
/// the guess as it meets new ones. Scrolled through, the contents grew and
/// shrank by up to a hundred screens, and the scrollbar's thumb jumped.
class _KnownLength extends SliverChildBuilderDelegate {
  final double Function() length;
  _KnownLength(super.builder,
      {required super.childCount, required this.length});

  @override
  double? estimateMaxScrollOffset(int firstIndex, int lastIndex,
          double leadingScrollOffset, double trailingScrollOffset) =>
      length();
}

/// The whole grammar/phonetics book, read-only, in original order:
/// Parts → chapters → subsections, all always visible, with a book search.
///
/// The Docs tab is the same screen over the illustrated guides: each guide
/// stands where a Part does, and its Parts are the chapters.
/// Books home: clean group selection just like Vocabulary (Main Book,
/// Docs & Guides, and any Custom Books). Tap any book to browse its chapters.
/// Shows an immediate loading frame on tab press so switching never freezes.
class BookScreen extends StatefulWidget {
  final bool docs;
  const BookScreen({super.key, this.docs = false});

  @override
  State<BookScreen> createState() => _BookScreenHubState();
}

class _BookScreenHubState extends State<BookScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<LocaleStore>();
    final lang = loc.lang;
    final showSearch = loc.topSearchInLessonsAndBooks;
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(title: Text(tr(lang, 'nav_book'))),
        body: Loading(tr3(
          lang,
          'Loading books…',
          'Загрузка книг…',
          'Ładowanie książek…',
        )),
      );
    }
    final repo = context.watch<ContentRepository>();
    final books = repo.books;
    final q = showSearch ? _query.trim().toLowerCase() : '';
    final scheme = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;

    final matchingBooks = q.isEmpty
        ? books
        : books.where((b) {
            final hay = [
              b.title,
              b.titleRu,
              b.titlePl,
              b.subtitle,
              b.subtitleRu,
              b.subtitlePl,
            ].join(' ').toLowerCase();
            return hay.contains(q);
          }).toList();

    final matchingChapters = <({BookInfo book, Lesson chapter})>[];
    if (q.isNotEmpty) {
      for (final b in books) {
        for (final ch in b.chapters) {
          final hay = [
            ch.number,
            ch.title,
            ch.titleRu,
            ch.titlePl,
            ch.topicFor(lang),
            ch.part,
            repo.partNameFor(ch, lang),
            '${ch.displayNo}',
          ].join(' ').toLowerCase();
          if (hay.contains(q)) {
            matchingChapters.add((book: b, chapter: ch));
          }
        }
      }
    }

    final hasMatches = matchingBooks.isNotEmpty || matchingChapters.isNotEmpty;

    return CtrlFScope(
      onCtrlF: () {
        if (!showSearch) return;
        _searchFocus.requestFocus();
        _search.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _search.text.length,
        );
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr(lang, 'nav_book'))),
        body: Column(
          children: [
            if (showSearch)
              PageWidth(
                max: pageWidth(context),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    decoration: InputDecoration(
                      prefixIcon: searchIcon(context),
                      prefixIconConstraints: searchIconBox,
                      hintText: tr3(
                        lang,
                        'Search books or chapters…',
                        'Поиск книг и глав…',
                        'Szukaj książek lub rozdziałów…',
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              iconSize: atTextSize(context, 18),
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              ),
            Expanded(
              child: !hasMatches
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          tr3(
                            lang,
                            'No books or chapters match "$_query".',
                            'По запросу «$_query» книги и главы не найдены.',
                            'Brak książek i rozdziałów pasujących do „$_query”.',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  : PageList(
                      builder: (c, sides) => ListView(
                        controller: c,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                                12,
                                showSearch ? 4 : 12,
                                12,
                                40 + MediaQuery.paddingOf(context).bottom) +
                            sides,
                        children: [
                          if (q.isNotEmpty && matchingBooks.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                              child: Text(
                                tr3(
                                  lang,
                                  'Books (${matchingBooks.length})',
                                  'Книги (${matchingBooks.length})',
                                  'Książki (${matchingBooks.length})',
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          for (final book in matchingBooks)
                            Builder(
                              builder: (context) {
                                final sub = book.subtitleFor(lang).trim();
                                final countLabel = book.isDocs
                                    ? tr3(
                                        lang,
                                        '${book.chapters.length} guides',
                                        '${book.chapters.length} руководств',
                                        '${book.chapters.length} poradników',
                                      )
                                    : tr3(
                                        lang,
                                        '${book.chapters.length} chapters',
                                        '${book.chapters.length} глав',
                                        '${book.chapters.length} rozdziałów',
                                      );
                                return Card(
                                  margin: const EdgeInsets.symmetric(vertical: 6),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => BookChaptersScreen(
                                          book: book,
                                          docs: book.isDocs,
                                        ),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Icon(
                                            book.isDocs
                                                ? Icons.description_outlined
                                                : book.isCustom
                                                    ? Icons.library_books_outlined
                                                    : Icons.auto_stories_outlined,
                                            color: scheme.primary,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                WholeWords(
                                                  book.titleFor(lang),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w600),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  sub.isNotEmpty
                                                      ? '$sub · $countLabel'
                                                      : countLabel,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(color: hint),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.chevron_right),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          if (q.isNotEmpty && matchingChapters.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                              child: Text(
                                tr3(
                                  lang,
                                  'Matching chapters (${matchingChapters.length})',
                                  'Найденные главы (${matchingChapters.length})',
                                  'Pasujące rozdziały (${matchingChapters.length})',
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            for (final hit in matchingChapters)
                              Builder(
                                builder: (context) {
                                  final numStr = hit.chapter.number.trim();
                                  final rawTopic =
                                      plainTitle(hit.chapter.topicFor(lang));
                                  final displayTitle = numStr.isNotEmpty
                                      ? '$numStr. $rawTopic'
                                      : rawTopic;
                                  final partLabel = hit.chapter.part.isNotEmpty
                                      ? repo
                                          .partNameFor(hit.chapter, lang)
                                          .trim()
                                      : '';
                                  final meta = partLabel.isNotEmpty
                                      ? '${hit.book.titleFor(lang)} · $partLabel'
                                      : hit.book.titleFor(lang);
                                  return ListTile(
                                    contentPadding:
                                        const EdgeInsets.fromLTRB(12, 6, 8, 6),
                                    leading: Icon(
                                      hit.book.isDocs
                                          ? Icons.description_outlined
                                          : Icons.menu_book_outlined,
                                      color: scheme.primary,
                                    ),
                                    title: WholeWords(
                                      displayTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      meta,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12, color: scheme.primary),
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () {
                                      final chs = hit.book.chapters;
                                      final idx = chs.indexOf(hit.chapter);
                                      if (idx < 0) return;
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ChapterReaderScreen(
                                            chapters: chs,
                                            index: idx,
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookChaptersScreen extends StatefulWidget {
  final BookInfo? book;
  final bool docs;
  const BookChaptersScreen({super.key, this.book, this.docs = false});
  @override
  State<BookChaptersScreen> createState() => _BookChaptersScreenState();
}

class _BookChaptersScreenState extends State<BookChaptersScreen> {
  String _query = '';
  // Whether the contents have been built yet. The first time the tab is
  // opened they take a moment - every chapter's subsections found, every row
  // measured - and on that frame the tab did not switch at all: the tap on
  // "Book" seemed to do nothing. It switches now, shows a spinner where the
  // book will be, and builds the contents on the frame after. They are kept
  // (see _extentCache), so a later visit is immediate.
  bool _warm = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _warm = true);
    });
  }

  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _list = ScrollController();

  // update the query and jump the results back to the top (a fresh search
  // shouldn't leave you scrolled halfway down the previous results)
  void _resetQuery(String v) {
    setState(() => _query = v.trim());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_list.hasClients) _list.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _list.dispose();
    super.dispose();
  }

  Widget _searchField(String lang) => PageWidth(
      max: pageWidth(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _search,
          focusNode: _searchFocus,
          decoration: InputDecoration(
            prefixIcon: searchIcon(context),
            prefixIconConstraints: searchIconBox,
            hintText: tr(lang, widget.docs ? 'search_docs' : 'search_book'),
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    iconSize: atTextSize(context, 18),
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _search.clear();
                      _resetQuery('');
                    }),
          ),
          onChanged: _resetQuery,
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<ContentRepository>();
    final lang = context.watch<LocaleStore>().lang;
    if (!_warm) {
      return Scaffold(
        appBar: AppBar(
            title: Text(widget.book?.titleFor(lang) ?? tr(lang, widget.docs ? 'nav_docs' : 'nav_book'), maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: Column(children: [
          _searchField(lang),
          Expanded(
              child: Loading(
                  tr(lang, widget.docs ? 'loading_docs' : 'loading_book'))),
        ]),
      );
    }
    final activeBook = widget.book;
    final isDocs = activeBook?.isDocs ?? widget.docs;
    final order = activeBook?.chapters ?? (widget.docs ? repo.docsOrder : repo.bookOrder);
    final scheme = Theme.of(context).colorScheme;
    final q = _query.toLowerCase();

    // "part 2", "part 11-b", "part 11 b", "part2", "часть 2" → exact Part-number
    // query; the guides have no such Parts, so there it is plain text
    final pq = isDocs
        ? null
        : RegExp(r'^(?:part|часть|część)\s*(\d+)\s*-?\s*([a-z]?)$').firstMatch(q);
    final pqNum = pq != null ? int.parse(pq.group(1)!) : -1;
    final pqSuf = pq?.group(2) ?? '';

    bool chMatches(Lesson ch) {
      if (pq != null) {
        final (n, s) = _partNum(ch.part);
        return n == pqNum && (pqSuf.isEmpty || s == pqSuf);
      }
      return ch.title.toLowerCase().contains(q) ||
          ch.titleRu.toLowerCase().contains(q) ||
          ch.titlePl.toLowerCase().contains(q) ||
          repo.partNameFor(ch, lang).toLowerCase().contains(q) ||
          ch.grammarFor(lang).toLowerCase().contains(q);
    }

    // build the flat row list (Part header, chapters, subsections), filtered
    final rows = <_Row>[];
    String? currentPart;
    for (final ch in order) {
      final subs = _subsOf(ch, lang);
      bool include;
      List<_Sub> subShow;
      if (q.isEmpty) {
        include = true;
        subShow = subs;
      } else if (pq != null) {
        // exact Part-number query: keep only chapters of that Part
        include = chMatches(ch);
        subShow = subs;
      } else {
        // free text: match against each subsection's own text, so we can point
        // to the exact subsection (not just "somewhere in this chapter")
        final subM = subs.where((s) => s.hay.contains(q)).toList();
        final struct = ch.title.toLowerCase().contains(q) ||
            ch.titleRu.toLowerCase().contains(q) ||
            ch.titlePl.toLowerCase().contains(q) ||
            repo.partNameFor(ch, lang).toLowerCase().contains(q);
        final body = ch.grammarFor(lang).toLowerCase().contains(q);
        include = struct || subM.isNotEmpty || body;
        // show the matching subsections when there are any; otherwise all
        subShow = subM.isNotEmpty ? subM : subs;
      }
      if (!include) continue;
      if (ch.part != currentPart) {
        currentPart = ch.part;
        rows.add(_Row(0, repo.partNameFor(ch, lang)));
      }
      rows.add(_Row(1, ch.topicFor(lang), ch));
      for (final s in subShow) {
        rows.add(_Row(2, '${s.num}  ${s.title}', ch, s.num));
      }
    }

    void open(Lesson ch, {String? anchor}) =>
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ChapterReaderScreen(
              chapters: order, index: order.indexOf(ch), anchor: anchor),
        ));

    // a row's title: its italic words in italics, not between asterisks
    // ("Reason — *because · since*"), and the free-text query highlighted
    Widget hl(String text, TextStyle base) {
      final spans = <TextSpan>[];
      for (final (part, style, weight) in titleParts(text)) {
        final own = TextStyle(fontStyle: style, fontWeight: weight);
        final lc = part.toLowerCase();
        var start = 0;
        if (q.isNotEmpty && pq == null) {
          for (var idx = lc.indexOf(q); idx >= 0; idx = lc.indexOf(q, start)) {
            if (idx > start) {
              spans.add(TextSpan(text: part.substring(start, idx), style: own));
            }
            spans.add(TextSpan(
                text: part.substring(idx, idx + q.length),
                style: own.copyWith(
                    backgroundColor: scheme.primary.withValues(alpha: 0.25),
                    fontWeight: FontWeight.bold)));
            start = idx + q.length;
          }
        }
        if (start < part.length) {
          spans.add(TextSpan(text: part.substring(start), style: own));
        }
      }
      return Text.rich(TextSpan(style: base, children: spans));
    }

    // Every row is laid out to a height known in advance, so the list can
    // jump anywhere without laying out the rows in between: flinging or
    // dragging the scrollbar from the top of the book to its end used to lay
    // out thousands of rows on the way and stuttered. The heights are the
    // rows' own text measured once for the width and text size in use; the
    // text still wraps as before.
    // above the Scaffold, so the theme's body style, not DefaultTextStyle
    final base = Theme.of(context).textTheme.bodyMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    final hint = Theme.of(context).hintColor;
    final partStyle = base.merge(Theme.of(context)
        .textTheme
        .titleSmall
        ?.copyWith(color: scheme.primary, fontWeight: FontWeight.bold));
    final chapterStyle =
        base.merge(const TextStyle(fontWeight: FontWeight.w600));
    final numberStyle = base.merge(TextStyle(color: hint, fontSize: 13));
    final subStyle = base.merge(TextStyle(fontSize: 13, color: hint));
    // a highlighted match is bold, and may wrap a little sooner
    final measureBold = q.isNotEmpty && pq == null;

    double textHeight(String text, TextStyle style, double width) {
      final tp = TextPainter(
        text: TextSpan(
            text: plainTitle(text),
            style: measureBold
                ? style.copyWith(fontWeight: FontWeight.bold)
                : style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width < 1 ? 1 : width);
      final h = tp.height;
      tp.dispose();
      return h;
    }

    // the chapters' numbers on one line, in a column as wide as the widest:
    // "A12" did not fit 40 pixels at a large text size, and measured wrapped
    // there it gave its row a second line, empty
    var numberWidth = 40.0;
    var numberHeight = 0.0;
    for (final r in rows) {
      if (r.kind != 1) continue;
      final tp = TextPainter(
          text: TextSpan(text: r.ch!.number, style: numberStyle),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1)
        ..layout();
      numberWidth = math.max(numberWidth, tp.width.ceilToDouble() + 2);
      numberHeight = math.max(numberHeight, tp.height);
      tp.dispose();
    }

    double? extentsWidth;
    List<double> extents = const [];
    var length = 0.0;
    double extentOf(int i, double width) {
      if (extentsWidth != width) {
        extentsWidth = width;
        // the same rows, width and text size measure the same: a second visit
        // to the tab, or a rebuild, reuses them
        final key = '${widget.book?.id ?? widget.docs}|$lang|$q|$width|${scaler.scale(100)}|'
            '${rows.length}';
        extents = _extentCache.putIfAbsent(
            key,
            () => [
                  for (final r in rows)
                    switch (r.kind) {
                      0 => textHeight(r.text, partStyle, width - 32) + 24,
                      1 => math.max(
                              textHeight(r.text, chapterStyle,
                                  width - 48 - numberWidth),
                              numberHeight) +
                          20,
                      _ => textHeight(r.text, subStyle, width - 78) + 12,
                    }
                ]);
        // added in the order the list adds them, to the same last digit
        length = extents.fold(0.0, (a, b) => a + b);
      }
      return extents[i];
    }

    Widget buildRow(_Row r) {
      switch (r.kind) {
        case 0: // Part header
          return Container(
            width: double.infinity,
            color: scheme.surfaceContainerHighest,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Text(r.text, style: partStyle),
          );
        case 1: // chapter
          return InkWell(
            onTap: () => open(r.ch!),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: numberWidth,
                    child: Text(r.ch!.number,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        textAlign: TextAlign.right,
                        style: numberStyle),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: hl(r.text, chapterStyle)),
                ],
              ),
            ),
          );
        default: // subsection
          return InkWell(
            onTap: () => open(r.ch!, anchor: r.subNum),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(62, 6, 16, 6),
              child: hl(r.text, subStyle),
            ),
          );
      }
    }

    // the contents are for finding a chapter, not for copying: only the
    // search field takes a selection here (the chapters themselves do)
    final exportBook = activeBook ??
        BookInfo(
          id: isDocs ? 'docs' : 'main',
          title: tr(lang, isDocs ? 'nav_docs' : 'nav_book'),
          chapters: order,
          isDocs: isDocs,
        );
    return CtrlFScope(
      onCtrlF: () {
        _searchFocus.requestFocus();
        _search.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _search.text.length,
        );
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.book?.titleFor(lang) ?? tr(lang, isDocs ? 'nav_docs' : 'nav_book'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (context.watch<LocaleStore>().downloadsEnabled)
            IconButton(
              icon: const Icon(Icons.download_outlined),
              tooltip: tr3(
                lang,
                'Export book as .md',
                'Экспорт книги в .md',
                'Eksportuj książkę jako .md',
              ),
              onPressed: () => exportBookAsMarkdown(
                context,
                book: exportBook,
                repo: repo,
                lang: lang,
              ),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          _searchField(lang),
          Expanded(
            child: rows.isEmpty
                ? Center(child: Text(tr(lang, 'no_words')))
                // hundreds of rows: a scrollbar to drag, on a phone too
                : SideScrollbar(
                    controller: _list,
                    child: LayoutBuilder(
                        builder: (context, box) => ListView.custom(
                              controller: _list,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom) +
                                  pageSides(box.maxWidth, pageWidth(context)),
                              itemExtentBuilder: (i, d) => i < rows.length
                                  ? extentOf(i, d.crossAxisExtent)
                                  : null,
                              childrenDelegate: _KnownLength(
                                  (_, i) => buildRow(rows[i]),
                                  childCount: rows.length,
                                  length: () => length),
                            )),
                  ),
          ),
        ],
      ),
    ),
    );
  }
}

/// Reads one chapter, with prev/next to move through the whole book in order.
class ChapterReaderScreen extends StatefulWidget {
  final List<Lesson> chapters;
  final int index;
  final String? anchor; // subsection to scroll to on open (e.g. "15.1")
  const ChapterReaderScreen(
      {super.key, required this.chapters, required this.index, this.anchor});
  @override
  State<ChapterReaderScreen> createState() => _ChapterReaderScreenState();
}

class _ChapterReaderScreenState extends State<ChapterReaderScreen> {
  late int _i = widget.index;
  // only for the chapter the reader was opened on; another chapter starts at
  // its top. ReadingView shows the spinner a long chapter needs and scrolls to
  // the subsection.
  late String? _anchor = widget.anchor;
  bool _findOpen = false;
  final _findCtrl = TextEditingController();
  final _findFocus = FocusNode();
  int _findMatches = 0;
  int _activeMatch = 0;

  @override
  void dispose() {
    _findCtrl.dispose();
    _findFocus.dispose();
    super.dispose();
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

  void _stepMatch(int delta) {
    if (_findMatches <= 0) return;
    setState(() {
      _activeMatch = (_activeMatch + delta) % _findMatches;
      if (_activeMatch < 0) _activeMatch += _findMatches;
    });
  }

  void _go(int delta) {
    final n = _i + delta;
    if (n >= 0 && n < widget.chapters.length) {
      setState(() {
        _i = n;
        _anchor = null;
        _findMatches = 0;
        _activeMatch = 0;
      });
    }
  }

  /// A guide's reading options: its size - typed, or on a slider - and its
  /// look, the page as designed or plain text.
  void _readingOptions(BuildContext context, String lang) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => ListenableBuilder(
          listenable: DocReading.instance,
          builder: (context, _) {
            final reading = DocReading.instance;
            final title = Theme.of(context).textTheme.titleMedium;
            return SafeArea(
              child: SideScrolled(
                  builder: (c) => SingleChildScrollView(
                      controller: c,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr(lang, 'reading_options'),
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 12),
                            Text(tr(lang, 'text_size'), style: title),
                            SizeSlider(
                              value: reading.zoom,
                              min: DocReading.min,
                              max: DocReading.max,
                              step: DocReading.step,
                              onChanged: reading.setZoom,
                            ),
                            const SizedBox(height: 8),
                            Text(tr(lang, 'doc_view'), style: title),
                            const SizedBox(height: 8),
                            SegmentedButton<bool>(
                              segments: [
                                ButtonSegment(
                                    value: false,
                                    icon: const Icon(Icons.dashboard_outlined),
                                    label: OneLine(tr(lang, 'doc_view_page'))),
                                ButtonSegment(
                                    value: true,
                                    icon: const Icon(Icons.notes),
                                    label: OneLine(tr(lang, 'doc_view_plain'))),
                              ],
                              selected: {reading.plain},
                              onSelectionChanged: (s) =>
                                  reading.setPlain(s.first),
                            ),
                          ],
                        ),
                      ))),
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LocaleStore>().lang;
    final repo = context.watch<ContentRepository>();
    final ch = widget.chapters[_i];
    final hasPrev = _i > 0;
    final hasNext = _i < widget.chapters.length - 1;
    // An appendix is named by its letter - "Appendix A." - so it is not
    // numbered or called a chapter as well; and a guide or appendix has its
    // Part for a level, which the chip would only repeat.
    // a guide's Part is headed by its title; the guide and the Part's
    // number go under it
    final heading = ch.isAppendix || ch.isDoc
        ? ch.topicFor(lang)
        : '${ch.number}. ${ch.topicFor(lang)}';
    final meta = ch.isDoc
        ? '${repo.partNameFor(ch, lang)}  ·  '
            '${tr(lang, RegExp(r'^[A-Z]').hasMatch(ch.number) ? 'doc_appendix' : 'doc_part')} '
            '${ch.number}'
        : ch.isAppendix
            ? ''
            : '${repo.partNameFor(ch, lang)}  ·  '
                '${tr(lang, 'chapter')} ${ch.number}';
    Widget plain() => ReadingView(
          key: ValueKey(ch.id),
          title: heading,
          levelName: ch.levelName == ch.part ? '' : ch.levelName,
          meta: meta,
          markdown: ch.grammarFor(lang),
          anchor: _anchor,
          loading: tr(lang, 'loading_chapter'),
          // the book chapters keep their own practices (fill the gap,
          // word types, build the sentence) - they are not listed under
          // Lessons
          trailing: _chapterPractices(context, ch, lang),
          findQuery: _findOpen ? _findCtrl.text : '',
          activeMatch: _activeMatch,
          onMatchCount: (n) {
            if (mounted && n != _findMatches) {
              setState(() {
                _findMatches = n;
                if (_activeMatch >= n) _activeMatch = 0;
              });
            }
          },
        );
    return CtrlFScope(
      onCtrlF: _openFind,
      child: Scaffold(
      appBar: AppBar(
        title: Text.rich(titleSpan(heading),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: tr3(lang, 'Find (Ctrl+F)', 'Поиск (Ctrl+F)', 'Szukaj (Ctrl+F)'),
            onPressed: () {
              if (_findOpen) {
                setState(() {
                  _findOpen = false;
                  _findCtrl.clear();
                  _findMatches = 0;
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
                'Export chapter as .md',
                'Экспорт главы в .md',
                'Eksportuj rozdział jako .md',
              ),
              onPressed: () => exportChapterAsMarkdown(
                context,
                chapter: ch,
                repo: repo,
                lang: lang,
              ),
            ),
          ],
          const SizedBox(width: 6),
          if (ch.isDoc)
            IconButton(
              key: const ValueKey('reading-options'),
              icon: const Icon(Icons.text_fields),
              tooltip: tr(lang, 'reading_options'),
              onPressed: () => _readingOptions(context, lang),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_findOpen)
            ReaderFindBar(
              controller: _findCtrl,
              focusNode: _findFocus,
              matchCount: _findMatches,
              activeMatch: _activeMatch,
              onChanged: () => setState(() => _activeMatch = 0),
              onPrev: () => _stepMatch(-1),
              onNext: () => _stepMatch(1),
              onClose: () => setState(() {
                _findOpen = false;
                _findCtrl.clear();
                _findMatches = 0;
                _activeMatch = 0;
              }),
            ),
          Expanded(
            child: !ch.isDoc
          ? plain()
          : ListenableBuilder(
              listenable: DocReading.instance,
              builder: (context, _) {
                final reading = DocReading.instance;
                // a guide's Part as its page looks - or its plain text, the
                // book's way, its size on top of the app's
                if (!reading.plain) {
                  return DocPartView(
                      key: ValueKey(ch.id),
                      id: ch.id,
                      lang: lang,
                      anchor: _anchor,
                      zoom: reading.zoom,
                      loading: tr(lang, 'loading_chapter'),
                      findQuery: _findOpen ? _findCtrl.text : '',
                      activeMatch: _activeMatch,
                      onMatchCount: (n) {
                        if (mounted && n != _findMatches) {
                          setState(() {
                            _findMatches = n;
                            if (_activeMatch >= n) _activeMatch = 0;
                          });
                        }
                      },
                      fallback: plain);
                }
                final mq = MediaQuery.of(context);
                return MediaQuery(
                  data: mq.copyWith(
                      textScaler: TextScaler.linear(
                          mq.textScaler.scale(1) * reading.zoom)),
                  child: plain(),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        bottom: true,
        minimum: const EdgeInsets.only(bottom: 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: PageWidth(
              max: pageWidth(context, reading: true),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.chevron_left),
                      label: OneLine(tr(lang, 'prev_chapter')),
                      onPressed: hasPrev ? () => _go(-1) : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.chevron_right),
                      label: OneLine(tr(lang, 'next_chapter')),
                      onPressed: hasNext ? () => _go(1) : null,
                    ),
                  ),
                ],
              )),
        ),
      ),
    ),
    );
  }
}

/// The practices a book chapter offers, rendered under its text so the
/// gap-fill / word-type drills stay reachable from the Book.
List<Widget> _chapterPractices(BuildContext context, Lesson ch, String lang) {
  final repo = context.watch<ContentRepository>();
  final progress = context.watch<ProgressStore>();
  final practices = repo.config.orderedPractices
      .where((p) => ch.itemsOfType(p.type).isNotEmpty)
      .toList();
  if (practices.isEmpty) return const [];
  final scheme = Theme.of(context).colorScheme;
  return [
    const SizedBox(height: 20),
    const Divider(height: 1),
    const SizedBox(height: 12),
    Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(tr(lang, 'practice'),
          style: Theme.of(context).textTheme.titleMedium),
    ),
    for (final p in practices)
      Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          leading: Icon(iconFor(p.icon), color: scheme.primary),
          title: Text(practiceLabel(lang, p.type)),
          subtitle: Text(
              '${progress.isPracticeCompleted(ch.id, p.type) ? ch.goalFor(p.type) : progress.practiceProgress(ch.id, p.type)}'
              ' / ${ch.goalFor(p.type)}'),
          trailing: progress.isPracticeCompleted(ch.id, p.type)
              ? const Icon(Icons.check_circle, color: Color(0xFF3CA84B))
              : const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => PracticeScreen(lessonId: ch.id, type: p.type),
          )),
        ),
      ),
  ];
}
