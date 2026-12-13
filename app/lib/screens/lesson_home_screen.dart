import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_config.dart';
import '../content_repository.dart';
import '../locale_store.dart';
import '../markdown_export.dart';
import '../progress_store.dart';
import '../strings.dart';
import 'lesson_detail_screen.dart';
import 'practice_screen.dart';
import '../widgets/loading.dart';
import '../widgets/page_width.dart';
import '../widgets/chosen_size.dart';

/// What to do with a lesson — read the explanation, or run one of its
/// practices. A full screen rather than a sheet, so each choice gets room for
/// its own progress.
class LessonHomeScreen extends StatefulWidget {
  final int lessonId;
  final bool unlocked;
  const LessonHomeScreen(
      {super.key, required this.lessonId, this.unlocked = true});

  @override
  State<LessonHomeScreen> createState() => _LessonHomeScreenState();
}

class _LessonHomeScreenState extends State<LessonHomeScreen> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ContentRepository>();
    final lesson = repo.byId(widget.lessonId);
    final unlocked = widget.unlocked;
    final progress = context.watch<ProgressStore>();
    final lang = context.watch<LocaleStore>().lang;
    final practices = repo.config.orderedPractices
        .where((p) => lesson.itemsOfType(p.type).isNotEmpty)
        .toList();

    return Scaffold(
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
          if (context.watch<LocaleStore>().downloadsEnabled)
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
          const SizedBox(width: 6),
        ],
      ),
      body: !_ready
          ? Loading(tr3(
              lang,
              'Loading lesson…',
              'Загрузка урока…',
              'Ładowanie lekcji…',
            ))
          : PageList(
          builder: (c, sides) => ListView(
                controller: c,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 16, 16, 48 + MediaQuery.paddingOf(context).bottom) + sides,
                children: [
                  _BigCard(
                    icon: Icons.menu_book_outlined,
                    title: tr(lang, 'read_lesson'),
                    subtitle: tr(lang, 'read_lesson_sub'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => LessonDetailScreen(
                          lessonId: lesson.id, practiceUnlocked: unlocked),
                    )),
                  ),
                  for (final p in practices)
                    _PracticeCard(
                      config: p,
                      lang: lang,
                      goal: lesson.goalFor(p.type),
                      current: progress.practiceProgress(lesson.id, p.type),
                      done: progress.isPracticeCompleted(lesson.id, p.type),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            PracticeScreen(lessonId: lesson.id, type: p.type),
                      )),
                    ),
                ],
              )),
    );
  }
}

class _BigCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _BigCard(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, size: atIconSize(context, 30), color: scheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 13, color: Theme.of(context).hintColor)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeCard extends StatelessWidget {
  final PracticeConfig config;
  final String lang;
  final int goal;
  final int current;
  final bool done;
  final VoidCallback onTap;
  const _PracticeCard({
    required this.config,
    required this.lang,
    required this.goal,
    required this.current,
    required this.done,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = goal == 0 ? 0.0 : (current / goal).clamp(0.0, 1.0);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(iconFor(config.icon),
                      size: atIconSize(context, 30), color: scheme.primary),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(practiceLabel(lang, config.type),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  done
                      ? const Icon(Icons.check_circle, color: Color(0xFF3CA84B))
                      : const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: done ? 1 : value, minHeight: 8),
              ),
              const SizedBox(height: 6),
              Text('${done ? goal : current} / $goal',
                  style: TextStyle(
                      fontSize: 12.5, color: Theme.of(context).hintColor)),
            ],
          ),
        ),
      ),
    );
  }
}
