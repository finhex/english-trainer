import 'dart:io';
import 'dart:math' as math;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/lesson_detail_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart' show loadRealFonts, nestedScrollbars;

/// Every lesson's text read through, its tables with one sideways
/// scrollbar each - none inside another's, as a guide's table had.
/// A few lessons by default; `LESSONS_ALL=1` reads every one.
void main() {
  final all = Platform.environment['LESSONS_ALL'] == '1';
  for (final (lang, scale) in [('ru', 1.0), ('en', 2.0)]) {
    testWidgets(
        'lesson tables: one scrollbar each ($lang, ${(scale * 100).round()}%)',
        (tester) async {
      tester.view.physicalSize = const Size(411, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(
          {'ui_lang': lang, 'text_scale_value': scale});
      final loaded = (await tester.runAsync(() async {
        await loadRealFonts();
        await PolishPack.load();
        final l = (
          await ContentRepository.load(),
          await ProgressStore.load(),
          await VocabRepository.load(),
          await WordsStore.load(),
          await LocaleStore.load(),
          await TextScaleStore.load(),
          await ThemeStore.load(),
        );
        await DocReading.instance.load();
        return l;
      }))!;
      await tester.pumpWidget(EnglishTrainerApp(
        content: loaded.$1,
        progress: loaded.$2,
        vocab: loaded.$3,
        wordsStore: loaded.$4,
        locale: loaded.$5,
        textScale: loaded.$6,
        theme: loaded.$7,
      ));
      Future<void> settle() async {
        for (var i = 0; i < 80; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 50));
          if (i > 4 &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              !tester.binding.hasScheduledFrame) {
            break;
          }
        }
      }

      await settle();
      final lessons = loaded.$1.courseLessons;
      final picks = all
          ? [for (var i = 0; i < lessons.length; i++) i]
          : [0, 1, 5, lessons.length ~/ 2, lessons.length - 1];
      final problems = <String, Set<String>>{};
      for (final i in picks) {
        final lesson = lessons[i];
        tester.state<NavigatorState>(find.byType(Navigator)).push(
            MaterialPageRoute<void>(
                builder: (_) => LessonDetailScreen(lessonId: lesson.id)));
        await settle();
        final lists = find
            .byType(Scrollable)
            .evaluate()
            .map((e) => (e as StatefulElement).state as ScrollableState)
            .where((s) => s.position.axis == Axis.vertical)
            .toList()
          ..sort((a, b) =>
              b.position.maxScrollExtent.compareTo(a.position.maxScrollExtent));
        final p = lists.first.position;
        final steps = math.min(40, (p.maxScrollExtent / 600).ceil());
        for (var step = 0; step <= steps; step++) {
          if (steps > 0) {
            p.jumpTo(p.maxScrollExtent * step / steps);
            await tester.pump();
            await settle();
          }
          final found = nestedScrollbars(tester);
          if (found.isNotEmpty) {
            (problems['${lesson.id} ${lesson.title}'] ??= {}).addAll(found);
          }
        }
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle();
      }
      expect(problems, isEmpty,
          reason: problems.entries
              .map((e) => '${e.key}: ${e.value.take(4).join('; ')}')
              .join('\n'));
    }, timeout: Timeout(Duration(minutes: all ? 60 : 10)));
  }
}
