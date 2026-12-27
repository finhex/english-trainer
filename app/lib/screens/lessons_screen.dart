import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../content_repository.dart';
import '../locale_store.dart';
import '../markdown_export.dart';
import '../models.dart';
import '../progress_store.dart';
import '../strings.dart';
import 'lesson_home_screen.dart';
import '../widgets/ctrl_f_listener.dart';
import '../widgets/loading.dart';
import '../widgets/whole_list.dart';
import '../widgets/whole_words.dart';
import '../widgets/page_width.dart';
import '../widgets/chosen_size.dart';

/// Lessons home: clean group selection just like Vocabulary (Main Lessons +
/// any Custom Lesson Groups). Shows instant Loading frame so tab switches never freeze.
class LessonsScreen extends StatefulWidget {
  const LessonsScreen({super.key});

  @override
  State<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends State<LessonsScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 80), () {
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
        appBar: AppBar(title: Text(tr(lang, 'lessons'))),
        body: Loading(tr3(
          lang,
          'Loading lessons…',
          'Загрузка уроков…',
          'Ładowanie lekcji…',
        )),
      );
    }
    final content = context.watch<ContentRepository>();
    final progress = context.watch<ProgressStore>();
    final groups = content.lessonGroups;
    final q = showSearch ? _query.trim().toLowerCase() : '';

    final matchingGroups = q.isEmpty
        ? groups
        : groups.where((g) {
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

    final matchingLessons = <({LessonGroup group, Lesson lesson})>[];
    if (q.isNotEmpty) {
      for (final g in groups) {
        for (final l in g.lessons) {
          final hay = [
            l.title,
            l.titleRu,
            l.titlePl,
            l.topicFor(lang),
            l.part,
            content.partNameFor(l, lang),
            '${l.displayNo}',
          ].join(' ').toLowerCase();
          if (hay.contains(q)) {
            matchingLessons.add((group: g, lesson: l));
          }
        }
      }
    }

    final scheme = Theme.of(context).colorScheme;
    final hasMatches = matchingGroups.isNotEmpty || matchingLessons.isNotEmpty;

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
        appBar: AppBar(title: Text(tr(lang, 'lessons'))),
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
                        'Search lessons or groups…',
                        'Поиск уроков и разделов…',
                        'Szukaj lekcji lub działów…',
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
                            'No lessons or groups match "$_query".',
                            'По запросу «$_query» уроки и разделы не найдены.',
                            'Brak lekcji i działów pasujących do „$_query”.',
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
                                12, 8, 12, 40 + MediaQuery.paddingOf(context).bottom) +
                            sides,
                        children: [
                          if (q.isNotEmpty && matchingGroups.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                              child: Text(
                                tr3(
                                  lang,
                                  'Lesson groups (${matchingGroups.length})',
                                  'Разделы уроков (${matchingGroups.length})',
                                  'Działy lekcji (${matchingGroups.length})',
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
                          for (final group in matchingGroups)
                            _LessonGroupCard(
                              group: group,
                              lang: lang,
                              content: content,
                              progress: progress,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      _LessonGroupDetailScreen(groupId: group.id),
                                ),
                              ),
                            ),
                          if (q.isNotEmpty && matchingLessons.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                              child: Text(
                                tr3(
                                  lang,
                                  'Matching lessons (${matchingLessons.length})',
                                  'Найденные уроки (${matchingLessons.length})',
                                  'Pasujące lekcje (${matchingLessons.length})',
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
                            for (final hit in matchingLessons)
                              Builder(
                                builder: (context) {
                                  final lesson = hit.lesson;
                                  var goal = 0, current = 0;
                                  var allDone = true;
                                  for (final p in content.config.orderedPractices) {
                                    if (lesson.itemsOfType(p.type).isEmpty) continue;
                                    goal += lesson.goalFor(p.type);
                                    final done = progress.isPracticeCompleted(
                                        lesson.id, p.type);
                                    current += done
                                        ? lesson.goalFor(p.type)
                                        : progress.practiceProgress(
                                            lesson.id, p.type);
                                    if (!done) allDone = false;
                                  }
                                  return _LessonTile(
                                    lesson: lesson,
                                    number: lesson.displayNo,
                                    lang: lang,
                                    goal: goal,
                                    current: current,
                                    done: goal > 0 && allDone,
                                    groupLabel: hit.group.titleFor(lang),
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

class _LessonGroupCard extends StatelessWidget {
  final LessonGroup group;
  final String lang;
  final ContentRepository content;
  final ProgressStore progress;
  final VoidCallback onTap;

  const _LessonGroupCard({
    required this.group,
    required this.lang,
    required this.content,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;
    final total = group.lessons.length;
    var completed = 0;
    for (final lesson in group.lessons) {
      var hasAny = false;
      var allDone = true;
      for (final p in content.config.orderedPractices) {
        if (lesson.itemsOfType(p.type).isEmpty) continue;
        hasAny = true;
        if (!progress.isPracticeCompleted(lesson.id, p.type)) {
          allDone = false;
        }
      }
      if (hasAny && allDone) completed++;
    }
    final pct = total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0).toDouble();
    final desc = group.descriptionFor(lang).trim();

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
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    group.isMain
                        ? Icons.menu_book_outlined
                        : Icons.folder_special_outlined,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: WholeWords(
                      group.titleFor(lang),
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  desc,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: hint),
                ),
              ],
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: pct, minHeight: 6),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    tr3(
                      lang,
                      '$total lessons · $completed completed',
                      '$total уроков · пройдено $completed',
                      '$total lekcji · ukończono $completed',
                    ),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: hint),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LessonGroupDetailScreen extends StatefulWidget {
  final String groupId;
  const _LessonGroupDetailScreen({required this.groupId});

  @override
  State<_LessonGroupDetailScreen> createState() =>
      _LessonGroupDetailScreenState();
}

class _LessonGroupDetailScreenState extends State<_LessonGroupDetailScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 100), () {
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
    final content = context.watch<ContentRepository>();
    final progress = context.watch<ProgressStore>();
    final lang = context.watch<LocaleStore>().lang;
    final group = content.lessonGroups.firstWhere(
      (g) => g.id == widget.groupId,
      orElse: () => content.lessonGroups.first,
    );
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            group.titleFor(lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: Loading(tr3(
          lang,
          'Loading lessons…',
          'Загрузка уроков…',
          'Ładowanie lekcji…',
        )),
      );
    }
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? group.lessons
        : group.lessons
            .where((l) =>
                l.title.toLowerCase().contains(q) ||
                l.titleRu.toLowerCase().contains(q) ||
                l.titlePl.toLowerCase().contains(q) ||
                l.topicFor(lang).toLowerCase().contains(q) ||
                l.part.toLowerCase().contains(q) ||
                '${l.displayNo}'.contains(q))
            .toList();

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
            group.titleFor(lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (context.watch<LocaleStore>().downloadsEnabled &&
                group.lessons.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.download_outlined),
                tooltip: tr3(
                  lang,
                  'Export lessons as .md',
                  'Экспорт уроков в .md',
                  'Eksportuj lekcje jako .md',
                ),
                onPressed: () => exportLessonGroupAsMarkdown(
                  context,
                  group: group,
                  repo: content,
                  lang: lang,
                ),
              ),
            const SizedBox(width: 6),
          ],
        ),
        body: Column(
          children: [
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
                      'Search lessons...',
                      'Поиск уроков...',
                      'Szukaj lekcji...',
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
              child: filtered.isEmpty
                  ? Center(
                      child: Text(tr3(
                        lang,
                        'No lessons found',
                        'Уроки не найдены',
                        'Nie znaleziono lekcji',
                      )),
                    )
                  : PageList(
                      builder: (c, sides) => ListView.builder(
                        controller: c,
                        physics: const AlwaysScrollableScrollPhysics(),
                        scrollCacheExtent: wholeList,
                        padding: EdgeInsets.only(
                                bottom: 32 + MediaQuery.paddingOf(context).bottom) +
                            sides,
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final lesson = filtered[i];
                          var goal = 0, current = 0;
                          var allDone = true;
                          for (final p in content.config.orderedPractices) {
                            if (lesson.itemsOfType(p.type).isEmpty) continue;
                            goal += lesson.goalFor(p.type);
                            final done =
                                progress.isPracticeCompleted(lesson.id, p.type);
                            current += done
                                ? lesson.goalFor(p.type)
                                : progress.practiceProgress(lesson.id, p.type);
                            if (!done) allDone = false;
                          }
                          return _LessonTile(
                            lesson: lesson,
                            number: lesson.displayNo,
                            lang: lang,
                            goal: goal,
                            current: current,
                            done: goal > 0 && allDone,
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonTile extends StatelessWidget {
  final Lesson lesson;
  final int number;
  final String lang;
  final int goal;
  final int current;
  final bool done;
  final String? groupLabel;

  const _LessonTile({
    required this.lesson,
    required this.number,
    required this.lang,
    required this.goal,
    required this.current,
    required this.done,
    this.groupLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;
    final value = goal == 0 ? 0.0 : (current / goal).clamp(0.0, 1.0).toDouble();
    final hasGroupLabel = groupLabel != null && groupLabel!.trim().isNotEmpty;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      leading: SizedBox(
        width: math.min(atTextSize(context, 44), 56),
        height: math.min(atTextSize(context, 44), 56),
        child: Container(
          decoration: BoxDecoration(
            color: done ? const Color(0xFF3CA84B) : scheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: done
                ? TextSizedIcon(Icons.check, color: scheme.onPrimary, size: 22)
                : Text(
                    '$number',
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
        ),
      ),
      title: WholeWords(
        lesson.topicFor(lang),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: (goal == 0 && !hasGroupLabel)
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasGroupLabel)
                    Padding(
                      padding: EdgeInsets.only(bottom: goal > 0 ? 6 : 0),
                      child: Text(
                        groupLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  if (goal > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: value, minHeight: 6),
                    ),
                    const SizedBox(height: 4),
                    Text('$current / $goal', style: TextStyle(fontSize: 12, color: hint)),
                  ],
                ],
              ),
            ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LessonHomeScreen(lessonId: lesson.id),
        ),
      ),
    );
  }
}
