import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../locale_store.dart';
import '../strings.dart';
import '../vocab_models.dart';
import '../vocab_repository.dart';
import '../words_store.dart';
import 'word_detail_screen.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/whole_words.dart';
import '../widgets/page_width.dart';
import '../widgets/chosen_size.dart';

/// All words in one CEFR level, with search, a "hide known" toggle, and a
/// random-word button (which skips words you already know).
class WordListScreen extends StatefulWidget {
  final int? level; // null => all words across every level
  final List<Word>? subset; // non-null => restrict to this set (e.g. top 3000)
  final String? title; // custom app-bar title (used with [subset])
  const WordListScreen({super.key, this.level, this.subset, this.title});
  @override
  State<WordListScreen> createState() => _WordListScreenState();
}

class _WordListScreenState extends State<WordListScreen> {
  final _list = ScrollController();
  String _query = '';

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  int _filter = 1; // 0 = all (known last), 1 = to-learn only, 2 = known only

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
    list.sort((a, b) => a.word.compareTo(b.word));
    return _allCache = list;
  }

  @override
  Widget build(BuildContext context) {
    final vocab = context.read<VocabRepository>();
    final store = context.watch<WordsStore>();
    final lang = context.watch<LocaleStore>().lang;
    final all = _allSorted(vocab);

    bool known(Word w) => store.isKnown(w.word);
    // filter set: to-learn (unknown) / known / all
    List<Word> words = switch (_filter) {
      2 => all.where(known).toList(), // Known only
      1 => all.where((w) => !known(w)).toList(), // To learn only
      _ => List<Word>.from(all), // All
    };
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      // The headword keeps the case the dictionary writes it in - "London",
      // "APB", "Celsius" - so it is lowered here too. Comparing it as written
      // hid all 78 capitalised words from every search, whichever case was
      // typed, and made an upper-case query find nothing at all.
      String head(Word w) => w.word.toLowerCase();
      words = words
          .where((w) =>
              head(w).contains(q) ||
              w.ru.any((t) => t.toLowerCase().contains(q)))
          .toList();
      // rank matches so the best hit surfaces first, for English *and* Russian
      // queries: exact English > English starts-with > exact Russian > Russian
      // starts-with > English contains > Russian contains. Without the Russian
      // tiers, searching "время" buried "time" under an alphabetical list.
      int rank(Word w) {
        if (head(w) == q) return 0;
        if (head(w).startsWith(q)) return 1;
        final ru = w.ru.map((t) => t.toLowerCase()).toList();
        if (ru.any((t) => t == q)) return 2;
        if (ru.any((t) => t.startsWith(q))) return 3;
        if (head(w).contains(q)) return 4;
        return 5; // matched somewhere inside a Russian translation
      }

      words.sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        if (r != 0) return r;
        if (known(a) != known(b)) return known(a) ? 1 : -1;
        return a.word.compareTo(b.word);
      });
    } else if (_filter == 2) {
      // "Known": most recently marked first, so an accidental one is right on
      // top to un-mark.
      words.sort((a, b) =>
          store.knownOrder(b.word).compareTo(store.knownOrder(a.word)));
    }
    // "All" (_filter == 0) stays plain alphabetical — every word shown, known
    // ones in place with their green check (not buried at the bottom).

    // random pool matches the active filter (fall back to all if empty)
    List<Word> pool = _filter == 2
        ? all.where(known).toList()
        : _filter == 1
            ? all.where((w) => !known(w)).toList()
            : all;
    if (pool.isEmpty) pool = all;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ??
            (widget.level == null
                ? tr(lang, 'all_words')
                : levelLabel(lang, vocab.levelNames[widget.level] ?? ''))),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.casino_outlined),
        label: Text(tr(lang, 'random_word')),
        onPressed: pool.isEmpty
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WordDetailScreen(
                      word: pool[Random().nextInt(pool.length)],
                      randomPool: all, // full scope; screen filters via toggle
                      randomIncludeKnown: _filter != 1,
                    ),
                  ),
                ),
      ),
      body: Column(
        children: [
          // the search, the filter and the counts the list's width on a wide
          // screen, over it
          PageWidth(
            max: pageWidth(context),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: InputDecoration(
                      // a dense field's icons are 18 pixels whatever the
                      // text size
                      prefixIcon: const TextSizedIcon(Icons.search, size: 18),
                      hintText: tr(lang, 'search_words'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        textStyle: WidgetStatePropertyAll(
                            Theme.of(context).textTheme.labelMedium),
                      ),
                      segments: [
                        ButtonSegment(
                            value: 1, label: OneLine(tr(lang, 'filter_learn'))),
                        ButtonSegment(
                            value: 2, label: OneLine(tr(lang, 'filter_known'))),
                        ButtonSegment(
                            value: 0, label: OneLine(tr(lang, 'filter_all'))),
                      ],
                      selected: {_filter},
                      onSelectionChanged: (s) =>
                          setState(() => _filter = s.first),
                    ),
                  ),
                ),
                // count of the current view + total learned
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  // at either end, or the second under the first when the text is
                  // too large for both on a line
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
          ),
          Expanded(
            child: words.isEmpty
                ? Center(child: Text(tr(lang, 'no_words')))
                // thousands of words: a scrollbar to drag, on a phone too
                : SideScrollbar(
                    controller: _list,
                    child: LayoutBuilder(
                        builder: (context, box) => ListView.builder(
                              controller: _list,
                              // the page's width, centred, on a wide screen
                              padding: const EdgeInsets.only(bottom: 88) +
                                  pageSides(box.maxWidth, pageWidth(context)),
                              itemCount: words.length,
                              // fixed row height → Flutter never re-measures items while
                              // scrolling, so jumping deep into 16k words stays smooth;
                              // tall enough for the word and its line at any text size
                              itemExtent: max(
                                  62.0,
                                  42 *
                                      MediaQuery.textScalerOf(context)
                                          .scale(1)),
                              itemBuilder: (context, i) {
                                final w = words[i];
                                final isKnown = store.isKnown(w.word);
                                final hint = Theme.of(context).hintColor;
                                final line = w.lineFor(lang);
                                final showRu = line.isNotEmpty;
                                return InkWell(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => WordDetailScreen(word: w),
                                    ),
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                            color:
                                                Theme.of(context).dividerColor,
                                            width: .5),
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 42,
                                          child: Text('${i + 1}',
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.visible,
                                              textAlign: TextAlign.right,
                                              style: TextStyle(
                                                  color: hint, fontSize: 12)),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(w.word,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 15.5)),
                                              Text(
                                                  showRu
                                                      ? line
                                                      : w.pos
                                                          .map((p) =>
                                                              posName(lang, p))
                                                          .join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      color: showRu
                                                          ? Theme.of(context)
                                                              .colorScheme
                                                              .primary
                                                          : hint)),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        isKnown
                                            ? const TextSizedIcon(
                                                Icons.check_circle,
                                                color: Color(0xFF3CA84B),
                                                size: 20)
                                            : Icon(Icons.chevron_right,
                                                color: hint),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            )),
                  ),
          ),
        ],
      ),
    );
  }
}
