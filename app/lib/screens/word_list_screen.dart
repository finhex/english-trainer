import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../list_header.dart';
import '../locale_store.dart';
import '../strings.dart';
import '../vocab_models.dart';
import '../vocab_repository.dart';
import '../words_store.dart';
import 'word_detail_screen.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/whole_words.dart';
import '../markdown_export.dart';
import '../widgets/page_width.dart';
import '../widgets/ctrl_f_listener.dart';
import '../widgets/loading.dart';
import '../widgets/chosen_size.dart';

/// All words in one CEFR level, with search, a "hide known" toggle, sorting
/// (A–Z, Z–A, common first, easy first), filters by part of speech and
/// level, and a random-word button (which skips words you already know).
///
/// A word's related words - one row of its page, "Same meaning" - are shown
/// here too ([ranked]): best match first, every word of them, no random one.
class WordListScreen extends StatefulWidget {
  final int? level; // null => all words across every level
  final List<Word>? subset; // non-null => restrict to this set (e.g. top 3000)
  final String? title; // custom app-bar title (used with [subset])
  final String? subtitle; // a second title line: the word they are related to
  final bool ranked; // [subset] is in its own order, best first
  final bool isHistory; // live recent history with Clear button inside AppBar
  const WordListScreen(
      {super.key,
      this.level,
      this.subset,
      this.title,
      this.subtitle,
      this.ranked = false,
      this.isHistory = false});
  @override
  State<WordListScreen> createState() => _WordListScreenState();
}

class _WordListScreenState extends State<WordListScreen> {
  final _list = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  late bool _ready = widget.isHistory ||
      (widget.subset != null && widget.subset!.length <= 300);

  @override
  void initState() {
    super.initState();
    if (!_ready) {
      Future<void>.delayed(const Duration(milliseconds: 110), () {
        if (mounted) setState(() => _ready = true);
      });
    }
  }
  String _query = '';

  @override
  void dispose() {
    _list.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // 0 = all (known last), 1 = to-learn only, 2 = known only; a word's
  // related words all, as many as its page said
  late int _filter = widget.ranked ? 0 : 1;
  _Sort? _sort; // null: the list's own - best match, A–Z, recently learned
  String? _pos; // a part of speech, or null for any
  int? _levelShown; // a level, or null for any

  /// [change] - a search, an order, a filter - and the list from its top,
  /// its first words: it stayed where it had been scrolled to, at the end
  /// of a search's few words or past them.
  void _change(VoidCallback change) {
    setState(change);
    if (_list.hasClients) _list.jumpTo(0);
  }

  _Sort get _sortNow =>
      _sort ??
      (widget.ranked
          ? _Sort.best
          : _filter == 2
              ? _Sort.recent
              : _Sort.az);

  // the level's full word list, sorted once and reused — sorting 16k words on
  // every rebuild was the source of the scroll/redraw freeze.
  List<Word>? _allCache;
  List<Word> _allSorted(VocabRepository vocab) {
    if (_allCache != null) return _allCache!;
    final list = widget.subset != null
        ? List<Word>.from(widget.subset!)
        : widget.level == null
            ? List<Word>.from(vocab.words)
            : vocab.wordsForLevel(widget.level!);
    if (!widget.ranked) list.sort((a, b) => a.word.compareTo(b.word));
    return _allCache = list;
  }

  @override
  Widget build(BuildContext context) {
    final vocab = context.watch<VocabRepository>();
    final store = context.watch<WordsStore>();
    final lang = context.watch<LocaleStore>().lang;
    if (!_ready) {
      final loadingTitle = widget.title ??
          (widget.level == null
              ? tr(lang, 'all_words')
              : levelLabel(lang, vocab.levelNames[widget.level] ?? ''));
      return Scaffold(
        appBar: AppBar(title: Text(loadingTitle)),
        body: Loading(tr3(
          lang,
          'Loading words…',
          'Загрузка слов…',
          'Ładowanie słów…',
        )),
      );
    }
    final all = widget.isHistory
        ? [
            for (final w in store.history)
              if (vocab.wordNamed(w) != null) vocab.wordNamed(w)!,
          ]
        : _allSorted(vocab);

    bool known(Word w) => store.isKnown(w.word);
    // the parts of speech and levels there are to choose from
    final posThere = {for (final w in all) ...w.pos}.toList()
      ..sort((a, b) => _posOrder(a).compareTo(_posOrder(b)));
    final levelsThere = {for (final w in all) w.level}.toList()..sort();
    // filter set: to-learn (unknown) / known / all
    List<Word> words = switch (_filter) {
      2 => all.where(known).toList(), // Known only
      1 => all.where((w) => !known(w)).toList(), // To learn only
      _ => List<Word>.from(all), // All
    };
    if (_pos != null) words = words.where((w) => w.pos.contains(_pos)).toList();
    if (_levelShown != null) {
      words = words.where((w) => w.level == _levelShown).toList();
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      // The headword keeps the case the dictionary writes it in - "London",
      // "APB", "Celsius" - so it is lowered here too. Comparing it as written
      // hid all 78 capitalised words from every search, whichever case was
      // typed, and made an upper-case query find nothing at all.
      String head(Word w) => w.word.toLowerCase();
      List<String> trList(Word w) => [
            ...w.ru,
            ...w.translationsFor('pl'),
          ].map((t) => t.toLowerCase()).toList();
      words = words
          .where((w) =>
              head(w).contains(q) ||
              trList(w).any((t) => t.contains(q)))
          .toList();
      int rank(Word w) {
        if (head(w) == q) return 0;
        if (head(w).startsWith(q)) return 1;
        final trs = trList(w);
        if (trs.any((t) => t == q)) return 2;
        if (trs.any((t) => t.startsWith(q))) return 3;
        if (head(w).contains(q)) return 4;
        return 5;
      }

      words.sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        if (r != 0) return r;
        if (known(a) != known(b)) return known(a) ? 1 : -1;
        return a.word.compareTo(b.word);
      });
    } else {
      final place = {for (var i = 0; i < all.length; i++) all[i]: i};
      int az(Word a, Word b) =>
          a.word.toLowerCase().compareTo(b.word.toLowerCase());
      switch (_sortNow) {
        case _Sort.best:
          words.sort((a, b) => place[a]!.compareTo(place[b]!));
        case _Sort.az:
          words.sort(az);
        case _Sort.za:
          words.sort((a, b) => az(b, a));
        case _Sort.common:
          words.sort(
              (a, b) => vocab.commonRank(a).compareTo(vocab.commonRank(b)));
        case _Sort.level:
          words.sort((a, b) => a.level != b.level
              ? a.level.compareTo(b.level)
              : vocab.commonRank(a).compareTo(vocab.commonRank(b)));
        case _Sort.recent:
          // "Known": most recently marked first, so an accidental one is
          // right on top to un-mark.
          words.sort((a, b) =>
              store.knownOrder(b.word).compareTo(store.knownOrder(a.word)));
      }
    }

    // random pool matches the active filter (fall back to all if empty)
    List<Word> pool = _filter == 2
        ? all.where(known).toList()
        : _filter == 1
            ? all.where((w) => !known(w)).toList()
            : all;
    if (pool.isEmpty) pool = all;

    final title = widget.isHistory
        ? tr3(lang, 'Recent History (100)', 'История (100)', 'Ostatnia historia (100)')
        : (widget.title ??
            (widget.level == null
                ? tr(lang, 'all_words')
                : levelLabel(lang, vocab.levelNames[widget.level] ?? '')));
    final sorts = [
      if (widget.ranked) _Sort.best,
      _Sort.az,
      _Sort.za,
      _Sort.common,
      if (levelsThere.length > 1) _Sort.level,
      if (_filter == 2) _Sort.recent,
    ];
    // the order, and the words of one part of speech or level
    final filters = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _MenuChip<_Sort>(
          key: const ValueKey('sort-menu'),
          icon: Icons.sort,
          label: tr(lang, _sortNow.key),
          active: _sort != null,
          value: _sortNow,
          options: [
            for (final o in sorts) (o, tr(lang, o.key)),
          ],
          onSelected: (o) => _change(() => _sort = o),
        ),
        if (posThere.length > 1)
          _MenuChip<String?>(
            key: const ValueKey('pos-menu'),
            label: _pos == null ? tr(lang, 'all_pos') : posName(lang, _pos!),
            active: _pos != null,
            value: _pos,
            options: [
              (null, tr(lang, 'any')),
              for (final p in posThere) (p, posName(lang, p)),
            ],
            onSelected: (p) => _change(() => _pos = p),
          ),
        if (levelsThere.length > 1)
          _MenuChip<int?>(
            key: const ValueKey('level-menu'),
            label: _levelShown == null
                ? tr(lang, 'all_levels')
                : _levelCode(vocab, _levelShown!),
            active: _levelShown != null,
            value: _levelShown,
            options: [
              (null, tr3(lang, 'Any', 'Любой', 'Dowolny')),
              for (final l in levelsThere)
                (l, levelLabel(lang, vocab.levelNames[l] ?? '')),
            ],
            onSelected: (l) => _change(() => _levelShown = l),
          ),
      ],
    );
    // to learn, known, all
    final shown = SegmentedButton<int>(
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        textStyle:
            WidgetStatePropertyAll(Theme.of(context).textTheme.labelMedium),
      ),
      segments: [
        ButtonSegment(value: 1, label: OneLine(tr(lang, 'filter_learn'))),
        ButtonSegment(value: 2, label: OneLine(tr(lang, 'filter_known'))),
        ButtonSegment(value: 0, label: OneLine(tr(lang, 'filter_all'))),
      ],
      selected: {_filter},
      onSelectionChanged: (s) => _change(() {
        _filter = s.first;
        // "Recently learned" sorts the known words only
        if (_sort == _Sort.recent && _filter != 2) {
          _sort = null;
        }
      }),
    );
    // the search, the filters and the counts, over the list
    Widget header(BoxConstraints body) => PageWidth(
          max: pageWidth(context),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: searchIcon(context),
                    prefixIconConstraints: searchIconBox,
                    hintText: tr(lang, 'search_words'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _search.clear();
                              _change(() => _query = '');
                            },
                          )
                        : null,
                  ),
                  controller: _search,
                  focusNode: _searchFocus,
                  onChanged: (v) => _change(() => _query = v.trim()),
                ),
              ),
              // the order and the words of one part of speech or level, and
              // to learn, known, all after them - beside them where both fit
              // in a window short and wide, a phone on its side: on a line of
              // their own they made the search and filters more than its
              // upper half
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: body.maxHeight < 420 && body.maxWidth >= 600
                    ? SizedBox(
                        width: double.infinity,
                        child: OverflowBar(
                          spacing: 8,
                          overflowSpacing: 8,
                          children: [filters, shown],
                        ),
                      )
                    : Column(
                        children: [
                          SizedBox(width: double.infinity, child: filters),
                          const SizedBox(height: 8),
                          SizedBox(width: double.infinity, child: shown),
                        ],
                      ),
              ),
              // count of the current view + total learned
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                // at either end, or the second under the first when the text
                // is too large for both on a line
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text('${words.length} ${tr(lang, 'words_lc')}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Theme.of(context).hintColor)),
                    Text('${tr(lang, 'learned')}: ${all.where(known).length}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Theme.of(context).hintColor)),
                  ],
                ),
              ),
            ],
          ),
        );
    // a word's row: of a fixed height, so that Flutter never re-measures
    // one while scrolling and jumping deep into 16k words stays smooth;
    // tall enough for the word and its line at any text size
    final rowHeight = max(62.0, 42 * MediaQuery.textScalerOf(context).scale(1));
    // a row's number as wide as the list's last one, at the text size: a
    // box for three figures had "18390" at 150% run into its word
    const numberStyle = TextStyle(fontSize: 12);
    final numberWidth =
        max(42.0, textWidth(context, '${words.length}', numberStyle) + 2);
    Widget row(BuildContext context, int i) {
      final w = words[i];
      final isKnown = store.isKnown(w.word);
      final hint = Theme.of(context).hintColor;
      final line = w.lineFor(lang);
      final showRu = line.isNotEmpty;
      return InkWell(
        onTap: () => widget.ranked
            // a word from a word's related words
            // stands for the pages that led to it:
            // Back goes to the word it all started
            // from, and then to the vocabulary - each
            // word and list had been one more Back
            ? Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  settings: const RouteSettings(name: relatedWordRoute),
                  builder: (_) => WordDetailScreen(word: w),
                ),
                (r) =>
                    r.settings.name != relatedRoute &&
                    r.settings.name != relatedWordRoute)
            : Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WordDetailScreen(word: w),
                ),
              ),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom:
                  BorderSide(color: Theme.of(context).dividerColor, width: .5),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SizedBox(
                width: numberWidth,
                child: Text('${i + 1}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.right,
                    style: numberStyle.copyWith(color: hint)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.word,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15.5)),
                    Text(
                        showRu
                            ? line
                            : w.pos.map((p) => posName(lang, p)).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            color: showRu
                                ? Theme.of(context).colorScheme.primary
                                : hint)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              isKnown
                  ? const TextSizedIcon(Icons.check_circle,
                      color: Color(0xFF3CA84B), size: 20)
                  : Icon(Icons.chevron_right, color: hint),
            ],
          ),
        ),
      );
    }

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
        toolbarHeight:
            widget.subtitle == null ? null : twoLineBarHeight(context),
        title: widget.subtitle == null
            ? Text(title)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(widget.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary)),
                ],
              ),
        actions: [
          if (context.watch<LocaleStore>().downloadsEnabled && words.isNotEmpty)
            IconButton(
              tooltip: tr3(lang, 'Export words (.json)', 'Экспорт слов (.json)', 'Eksportuj słowa (.json)'),
              icon: const Icon(Icons.download_outlined),
              onPressed: () => exportAllWordsList(
                context,
                vocab: vocab,
                store: store,
                lang: lang,
                words: words,
                listTitle: title,
              ),
            ),
          if (context.watch<LocaleStore>().downloadsEnabled && words.isNotEmpty && widget.isHistory && store.history.isNotEmpty)
            const SizedBox(width: 16),
          if (widget.isHistory && store.history.isNotEmpty)
            IconButton(
              tooltip: tr3(lang, 'Clear history', 'Очистить историю', 'Wyczyść historię'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(tr3(
                      lang,
                      'Clear history?',
                      'Очистить историю?',
                      'Wyczyścić historię?',
                    )),
                    content: SingleChildScrollView(
                      child: Text(tr3(
                        lang,
                        'Remove all recently viewed words from history?',
                        'Удалить все просмотренные слова из истории?',
                        'Usunąć wszystkie ostatnio przeglądane słowa z historii?',
                      )),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(tr3(lang, 'No', 'Нет', 'Nie')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(tr3(lang, 'Yes', 'Да', 'Tak')),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await store.clearHistory();
                }
              },
            ),
        ],
      ),
      // Random word button available in EVERY vocabulary list & group!
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: pool.isEmpty
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.casino_outlined),
              label: Text(tr(lang, 'random_word')),
              onPressed: pool.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WordDetailScreen(
                            word: pool[Random().nextInt(pool.length)],
                            randomPool:
                                all, // full scope; screen filters via toggle
                            randomIncludeKnown: _filter != 1,
                          ),
                        ),
                      ),
            ),
      body: LayoutBuilder(
        builder: (context, body) => ValueListenableBuilder<bool>(
          valueListenable: ListHeader.instance.stays,
          builder: (context, stays, _) => stays
              // the search, the filters and the counts over the list, where
              // they stay: as much of its height as they need, if that
              // leaves it two words, or else its top half - on a phone on its
              // side at a large text size, where they then scroll in it
              ? Column(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: max(body.maxHeight / 2,
                              body.maxHeight - 2 * rowHeight)),
                      child: SingleChildScrollView(
                        key: const ValueKey('word-list-header'),
                        child: header(body),
                      ),
                    ),
                    Expanded(
                      child: words.isEmpty
                          ? Center(child: Text(tr(lang, 'no_words')))
                          // thousands of words: a scrollbar to drag, on a
                          // phone too
                          : SideScrollbar(
                              controller: _list,
                              child: LayoutBuilder(
                                builder: (context, box) => ListView.builder(
                                  key: const ValueKey('word-list'),
                                  controller: _list,
                                  // the page's width, centred, on a wide
                                  // screen
                                  padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom) +
                                      pageSides(
                                          box.maxWidth, pageWidth(context)),
                                  itemCount: words.length,
                                  itemExtent: rowHeight,
                                  itemBuilder: row,
                                ),
                              ),
                            ),
                    ),
                  ],
                )
              // turned off in the settings: at the top of the page, where
              // they stay - scrolled away with the list, and there again at
              // its top. Floating back over it as it was scrolled up, they
              // did not stay in one place
              : SideScrollbar(
                  controller: _list,
                  child: LayoutBuilder(
                    builder: (context, box) => CustomScrollView(
                      key: const ValueKey('word-list-moving'),
                      controller: _list,
                      slivers: [
                        SliverToBoxAdapter(child: header(body)),
                        if (words.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(child: Text(tr(lang, 'no_words'))),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom) +
                                pageSides(box.maxWidth, pageWidth(context)),
                            sliver: SliverFixedExtentList(
                              key: const ValueKey('word-list'),
                              itemExtent: rowHeight,
                              delegate: SliverChildBuilderDelegate(row,
                                  childCount: words.length),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    ),
    );
  }
}

/// The route of a word's related words' list, and of a word opened from it.
const relatedRoute = 'related', relatedWordRoute = 'related-word';

/// A list's orders.
enum _Sort {
  best('sort_best'),
  az('sort_az'),
  za('sort_za'),
  common('sort_common'),
  level('sort_level'),
  recent('sort_recent');

  final String key;
  const _Sort(this.key);
}

/// Parts of speech in the order a dictionary gives them.
int _posOrder(String p) {
  const order = [
    'noun',
    'verb',
    'adjective',
    'adverb',
    'preposition',
    'conjunction',
    'pronoun',
    'determiner',
    'article',
    'numeral',
    'exclamation',
    'particle',
    'modal verb',
    'auxiliary verb',
    'phrasal verb',
    'predeterminer',
    'contraction',
    'phrase',
    'prepositional phrase',
  ];
  final i = order.indexOf(p);
  return i < 0 ? order.length : i;
}

/// "A1" of "A1 · Beginner".
String _levelCode(VocabRepository vocab, int level) =>
    (vocab.levelNames[level] ?? '').split(' ').first;

/// A filter's chip: what is chosen, and a menu of the others under it.
class _MenuChip<T> extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool active; // something other than the list's own is chosen
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;
  const _MenuChip(
      {super.key,
      required this.label,
      this.icon,
      required this.active,
      required this.value,
      required this.options,
      required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = active ? scheme.onSecondaryContainer : scheme.onSurface;
    return PopupMenuButton<int>(
      // the chip says what it is; a tooltip over it said it again
      tooltip: '',
      position: PopupMenuPosition.under,
      initialValue: options.indexWhere((o) => o.$1 == value),
      onSelected: (i) => onSelected(options[i].$1),
      itemBuilder: (_) => [
        for (final (i, o) in options.indexed)
          // a menu is only so wide - 280 pixels, its check mark and edges
          // in it - so a long word is made a little smaller rather than
          // broken in two ("существитель / ное" at 200%)
          CheckedPopupMenuItem<int>(
              value: i,
              checked: o.$1 == value,
              child: Builder(
                  builder: (context) => Text(o.$2,
                      textScaler: wordsFit(context, o.$2, null,
                          280 - 32 - 16 - atIconSize(context, 24))))),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? scheme.secondaryContainer : null,
          border: Border.all(
              color: active ? scheme.secondaryContainer : scheme.outline),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              TextSizedIcon(icon!, size: 18, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: OneLine(label,
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: fg)),
            ),
            const SizedBox(width: 2),
            TextSizedIcon(Icons.arrow_drop_down, size: 20, color: fg),
          ],
        ),
      ),
    );
  }
}
