import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../locale_store.dart';
import '../markdown_export.dart';
import '../strings.dart';
import '../vocab_repository.dart';
import '../words_store.dart';
import '../widgets/chosen_size.dart';
import '../widgets/loading.dart';
import '../widgets/page_width.dart';
import '../widgets/whole_words.dart';
import 'word_list_screen.dart';

/// Vocabulary home: shows an immediate loading state on tap so switching tabs
/// never freezes, computes per-level & per-group known progress in O(N), and
/// places thematic Vocabulary Groups after "All words". Random Word appears
/// once a specific vocabulary list/category is opened.
class WordsScreen extends StatefulWidget {
  const WordsScreen({super.key});

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> {
  bool _ready = false;
  final TextEditingController _groupQueryCtrl = TextEditingController();
  String _groupQuery = '';

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 80), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _groupQueryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LocaleStore>().lang;
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(title: Text(tr(lang, 'nav_vocab'))),
        body: Loading(tr3(
          lang,
          'Loading vocabulary…',
          'Загрузка словаря…',
          'Ładowanie słownictwa…',
        )),
      );
    }

    final vocab = context.watch<VocabRepository>();
    final store = context.watch<WordsStore>();

    // Single O(N) pass for all level totals & known counts — no repeated scans
    final levelTotal = <int, int>{};
    final levelKnown = <int, int>{};
    var totalKnown = 0;
    for (final w in vocab.words) {
      levelTotal[w.level] = (levelTotal[w.level] ?? 0) + 1;
      if (store.isKnown(w.word)) {
        levelKnown[w.level] = (levelKnown[w.level] ?? 0) + 1;
        totalKnown++;
      }
    }
    final top3000List = vocab.top3000Words;
    var top3000Known = 0;
    for (final w in top3000List) {
      if (store.isKnown(w.word)) top3000Known++;
    }

    final learnedLabel = tr(lang, 'learned');
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(lang, 'nav_vocab')),
        actions: [
          if (context.watch<LocaleStore>().downloadsEnabled)
            IconButton(
              icon: const Icon(Icons.download_outlined),
              tooltip: tr3(
                lang,
                'Export all words (.json)',
                'Экспорт всех слов (.json)',
                'Eksportuj wszystkie słowa (.json)',
              ),
              onPressed: () => exportAllWordsList(
                context,
                vocab: vocab,
                store: store,
                lang: lang,
              ),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: PageList(
        builder: (c, sides) => ListView(
          controller: c,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(12, 12, 12, 40 + bottomInset) + sides,
          children: [
            if (store.history.isNotEmpty)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    final subset = [
                      for (final w in store.history)
                        if (vocab.wordNamed(w) != null) vocab.wordNamed(w)!,
                    ];
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => WordListScreen(
                        subset: subset,
                        ranked: true,
                        isHistory: true,
                      ),
                    ));
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        TextSizedIcon(Icons.history, color: scheme.primary, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr3(
                                  lang,
                                  'Recent History (${store.history.length} / 100)',
                                  'История (${store.history.length} / 100)',
                                  'Ostatnia historia (${store.history.length} / 100)',
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                store.history.take(5).join(', '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              ),
            for (final level in vocab.levels)
              _LevelCard(
                name: levelLabel(lang, vocab.levelNames[level] ?? ''),
                learnedLabel: learnedLabel,
                total: levelTotal[level] ?? 0,
                known: levelKnown[level] ?? 0,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WordListScreen(level: level),
                  ),
                ),
              ),
            if (top3000List.isNotEmpty)
              _LevelCard(
                name: tr(lang, 'top3000'),
                learnedLabel: learnedLabel,
                total: top3000List.length,
                known: top3000Known,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WordListScreen(
                      subset: top3000List,
                      title: tr(lang, 'top3000'),
                    ),
                  ),
                ),
              ),
            _LevelCard(
              name: tr(lang, 'all_words'),
              learnedLabel: learnedLabel,
              total: vocab.words.length,
              known: totalKnown,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const WordListScreen(),
                ),
              ),
            ),
            if (vocab.customGroups.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Text(
                  tr3(
                    lang,
                    'Vocabulary Groups (${vocab.customGroups.length})',
                    'Тематические группы слов (${vocab.customGroups.length})',
                    'Grupy słownictwa (${vocab.customGroups.length})',
                  ),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              if (vocab.customGroups.length > 8)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                  child: TextField(
                    controller: _groupQueryCtrl,
                    onChanged: (v) => setState(() => _groupQuery = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      prefixIcon: searchIcon(context),
                      prefixIconConstraints: searchIconBox,
                      hintText: tr3(
                        lang,
                        'Filter categories…',
                        'Фильтр категорий…',
                        'Filtruj kategorie…',
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: _groupQuery.isEmpty
                          ? null
                          : IconButton(
                              iconSize: atTextSize(context, 18),
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _groupQueryCtrl.clear();
                                setState(() => _groupQuery = '');
                              },
                            ),
                    ),
                  ),
                ),
              ...() {
                final q = _groupQuery;
                final filtered = q.isEmpty
                    ? vocab.customGroups
                    : vocab.customGroups.where((g) {
                        final hay = [
                          g.title,
                          g.titleRu,
                          g.titlePl,
                          g.description,
                          g.descriptionRu,
                          g.descriptionPl,
                        ].join(' ').toLowerCase();
                        return hay.contains(q);
                      }).toList();
                if (filtered.isEmpty) {
                  return [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                      child: Text(
                        tr3(
                          lang,
                          'No categories match "$q".',
                          'Категории по запросу «$q» не найдены.',
                          'Brak kategorii pasujących do „$q”.',
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ];
                }
                return [
                  for (final g in filtered)
                    Builder(
                      builder: (context) {
                        final groupWords = vocab.wordsForGroup(g);
                        var groupKnown = 0;
                        for (final w in groupWords) {
                          if (store.isKnown(w.word)) groupKnown++;
                        }
                        return _LevelCard(
                          name: g.titleFor(lang),
                          learnedLabel: learnedLabel,
                          total: groupWords.length,
                          known: groupKnown,
                          leadingIcon: Icons.folder_special_outlined,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => WordListScreen(
                              subset: groupWords,
                              title: g.titleFor(lang),
                              subtitle: g.descriptionFor(lang).isEmpty
                                  ? null
                                  : g.descriptionFor(lang),
                              ranked: true,
                            ),
                          )),
                        );
                      },
                    ),
                ];
              }(),
            ],
          ],
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  final String name;
  final String learnedLabel;
  final int total;
  final int known;
  final IconData? leadingIcon;
  final VoidCallback onTap;

  const _LevelCard({
    required this.name,
    required this.learnedLabel,
    required this.total,
    required this.known,
    this.leadingIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = total == 0 ? 0.0 : (known / total).clamp(0.0, 1.0);
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
        color: scheme.primary, fontWeight: FontWeight.bold);
    final count = '$known / $total $learnedLabel';
    final scale = MediaQuery.textScalerOf(context).scale(1);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(builder: (context, card) {
                final stacked = card.maxWidth < 340 || scale > 1.25;
                if (!stacked) {
                  return Row(
                    children: [
                      if (leadingIcon != null) ...[
                        TextSizedIcon(leadingIcon!, color: scheme.primary, size: 22),
                        const SizedBox(width: 10),
                      ],
                      Expanded(child: WholeWords(name, style: style)),
                      const SizedBox(width: 8),
                      Text(count, textAlign: TextAlign.end),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (leadingIcon != null) ...[
                          TextSizedIcon(leadingIcon!, color: scheme.primary, size: 22),
                          const SizedBox(width: 10),
                        ],
                        Expanded(child: WholeWords(name, style: style)),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(count),
                  ],
                );
              }),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: pct, minHeight: 6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
