import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/markdown_style.dart' show HScroll;
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart' show loadRealFonts, nestedScrollbars;

/// A guide's wide table has one scrollbar, under its card, and dragging it
/// moves the table. "Verb complementation" had two: the card's, and one
/// inside it the card's width that hardly moved - the table a little wider
/// than the card's scrolling area, scrolled again inside it.
void main() {
  for (final (scale, size) in [
    (1.0, const Size(411, 860)),
    (2.0, const Size(411, 860)),
  ]) {
    testWidgets(
        'the verb table: one scrollbar, under the card, and it scrolls '
        '(${(scale * 100).round()}%)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(
          {'ui_lang': 'en', 'text_scale_value': scale});
      DocPages.forget();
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
      final order = loaded.$1.docsOrder;
      final at =
          order.indexWhere((p) => p.title.startsWith('Verb complementation'));
      expect(at, greaterThanOrEqualTo(0));
      tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
              builder: (_) => ChapterReaderScreen(chapters: order, index: at)));
      await settle();

      // down the page until its table's scrollbar is on screen
      final page = find
          .byType(Scrollable)
          .evaluate()
          .map((e) => (e as StatefulElement).state as ScrollableState)
          .where((s) => s.position.axis == Axis.vertical)
          .reduce((a, b) =>
              a.position.maxScrollExtent >= b.position.maxScrollExtent ? a : b)
          .position;
      Finder bar() => find.byKey(const ValueKey('hscroll-bar'));
      var found = false;
      for (var y = 0.0; y <= page.maxScrollExtent; y += 300) {
        page.jumpTo(y);
        await tester.pump();
        await settle();
        expect(nestedScrollbars(tester), isEmpty, reason: 'at $y');
        final bars = bar().hitTestable().evaluate().toList();
        if (bars.isEmpty) continue;
        found = true;
        // the card's own scroll, and its table moved by dragging the bar
        final hs = find.ancestor(
            of: find.byWidget(bars.first.widget),
            matching: find.byType(HScroll));
        final scroll = tester
            .state<ScrollableState>(find
                .descendant(of: hs.first, matching: find.byType(Scrollable))
                .first)
            .position;
        expect(scroll.maxScrollExtent, greaterThan(0));
        final before = scroll.pixels;
        final r = tester.getRect(find.byWidget(bars.first.widget));
        await tester.dragFrom(
            Offset(r.left + 20, r.center.dy), const Offset(120, 0));
        await tester.pumpAndSettle();
        expect(scroll.pixels, greaterThan(before),
            reason: 'the scrollbar moved the table');
        break;
      }
      expect(found, isTrue, reason: 'the table and its scrollbar');
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
