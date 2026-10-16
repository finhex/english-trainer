import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/dictionary_shards.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:english_trainer/screens/word_detail_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/side_scrollbar.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No list changes its length while it is scrolled, on any platform.
///
/// A scrollbar is drawn from a list's length, and a list that lays out only
/// what is near the screen estimates that length and changes the estimate
/// with each row it meets: the thumb grew, shrank and jumped. On a desktop,
/// where every list gets a scrollbar, that was the lessons and the
/// vocabulary's levels, and a word page with long dictionary entries; the
/// reader was fixed first and the others reported after. Every scrolling
/// screen is scrolled from top to bottom here, on every platform and at the
/// largest text size, and its length must not move; the reader, whose
/// scrollbar counts pieces instead, must only move on.
void main() {
  late List<Object> loaded;

  Future<void> loadAll(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    loaded = (await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await ContentRepository.load(),
        await ProgressStore.load(),
        await VocabRepository.load(),
        await WordsStore.load(),
        await LocaleStore.load(),
        await TextScaleStore.load(),
        await ThemeStore.load(),
      ];
    }))!;
  }

  /// The longest vertical list on screen: the one the screen scrolls by.
  ScrollPosition mainList(WidgetTester tester) => (find
          .byType(Scrollable)
          .hitTestable()
          .evaluate()
          .map((e) => (e as StatefulElement).state as ScrollableState)
          .map((s) => s.position)
          .where((p) => p.axis == Axis.vertical)
          .toList()
        ..sort((a, b) => b.maxScrollExtent.compareTo(a.maxScrollExtent)))
      .first;

  /// Whether the screen's list has a scrollbar to see and drag on every
  /// platform (SideScrollbar) - the Lessons had none, where the Book had.
  bool hasBar(WidgetTester tester) {
    final p = mainList(tester);
    final list = find.byType(Scrollable).hitTestable().evaluate().firstWhere(
        (e) => ((e as StatefulElement).state as ScrollableState).position == p);
    var found = false;
    list.visitAncestorElements((a) {
      found = a.widget is SideScrollbar;
      return !found;
    });
    return found;
  }

  /// Scrolls the screen's list from top to bottom and returns how much its
  /// length moved on the way: 0 for a list that knows it.
  Future<double> drift(WidgetTester tester) async {
    final p = mainList(tester);
    var lo = p.maxScrollExtent, hi = p.maxScrollExtent;
    // a list that guesses its length guesses anew at each step
    for (var i = 1; i <= 12; i++) {
      p.jumpTo(p.maxScrollExtent * i / 12);
      await tester.pump();
      if (p.maxScrollExtent < lo) lo = p.maxScrollExtent;
      if (p.maxScrollExtent > hi) hi = p.maxScrollExtent;
    }
    p.jumpTo(0);
    await tester.pump();
    return hi - lo;
  }

  for (final platform in TargetPlatform.values) {
    for (final size in [1.0, 2.0]) {
      // the largest text on one platform: wrapping changes rows' heights
      if (size != 1.0 && platform != TargetPlatform.android) continue;
      testWidgets(
          'no list changes its length while scrolled: ${platform.name}, '
          'text at ${(size * 100).round()}%', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.physicalSize = const Size(400, 800);
          tester.view.devicePixelRatio = 1;
          await loadAll(tester);
          await tester
              .runAsync(() => (loaded[5] as TextScaleStore).setScale(size));
          await tester.pumpWidget(EnglishTrainerApp(
            content: loaded[0] as ContentRepository,
            progress: loaded[1] as ProgressStore,
            vocab: loaded[2] as VocabRepository,
            wordsStore: loaded[3] as WordsStore,
            locale: loaded[4] as LocaleStore,
            textScale: loaded[5] as TextScaleStore,
            theme: loaded[6] as ThemeStore,
          ));
          await tester.pumpAndSettle();
          final moved = <String, double>{};
          final noBar = <String>[];
          Future<void> check(String screen) async {
            if (!hasBar(tester)) noBar.add(screen);
            moved[screen] = await drift(tester);
          }

          Future<void> open(Finder f) async {
            await tester.tap(f.first);
            await tester.pumpAndSettle();
          }

          Future<void> back() async {
            await tester.pageBack();
            await tester.pumpAndSettle();
          }

          await check('the lessons');
          await open(find.textContaining('The base form'));
          await check('a lesson');
          await open(find.textContaining('Read'));
          await check("a course lesson's text");
          await back();
          await back();
          await open(find.byIcon(Icons.auto_stories_outlined));
          await check("the book's contents");
          await open(find.byIcon(Icons.style_outlined));
          await check("the vocabulary's levels");
          await open(find.textContaining('A1'));
          await check('a level of words');
          await back();
          await open(find.byIcon(Icons.description_outlined));
          await check("the guides' contents");
          await open(find.byIcon(Icons.settings_outlined));
          await check('the settings');
          expect({
            for (final e in moved.entries)
              if (e.value > 1) e.key: e.value
          }, isEmpty, reason: 'lengths that moved while scrolling, in pixels');
          expect(noBar, isEmpty, reason: 'lists without a scrollbar to drag');

          // the longest chapter: read a screen at a time, its thumb never
          // steps back
          final book = (loaded[0] as ContentRepository).bookOrder;
          final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
          Navigator.of(tester.element(find.byType(Scaffold).first)).push(
              MaterialPageRoute(
                  builder: (_) => ChapterReaderScreen(
                      chapters: book, index: book.indexOf(heavy))));
          await tester.pumpAndSettle();
          double thumb() =>
              tester.getRect(find.byKey(const ValueKey('reading-thumb'))).top -
              tester
                  .getRect(find.byKey(const ValueKey('reading-scrollbar')))
                  .top;
          var last = thumb();
          for (var i = 0; i < 12; i++) {
            await tester.drag(
                find.byType(ScrollablePositionedList), const Offset(0, -700));
            await tester.pump(const Duration(milliseconds: 50));
            expect(thumb(), greaterThanOrEqualTo(last - 0.5),
                reason: 'the reader stepped back at screen $i');
            last = thumb();
          }
          expect(last, greaterThan(0), reason: 'the reader moved on');

          // a text laid out whole - nearly every one - has its thumb exactly
          // where the text is: Appendix L's leapt where its few pieces met
          await tester.pageBack();
          await tester.pumpAndSettle();
          final glossary = book.firstWhere((l) => l.id == 944);
          Navigator.of(tester.element(find.byType(Scaffold).first)).push(
              MaterialPageRoute(
                  builder: (_) => ChapterReaderScreen(
                      chapters: book, index: book.indexOf(glossary))));
          await tester.pumpAndSettle();
          final travel = tester
                  .getSize(find.byKey(const ValueKey('reading-scrollbar')))
                  .height -
              52;
          for (var i = 0; i < 8; i++) {
            await tester.drag(
                find.byType(ScrollablePositionedList), const Offset(0, -250));
            await tester.pumpAndSettle();
            final p = tester
                .stateList<ScrollableState>(find.descendant(
                    of: find.byType(ScrollablePositionedList),
                    matching: find.byType(Scrollable)))
                .firstWhere((s) => s.position.axis == Axis.vertical)
                .position;
            final at = (p.pixels - p.minScrollExtent) /
                (p.maxScrollExtent - p.minScrollExtent);
            expect(thumb(), closeTo(at * travel, 1),
                reason: 'Appendix L, step $i');
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          tester.view.reset();
        }
      });
    }
  }

  testWidgets('a long word page keeps its length, on every platform',
      (tester) async {
    // "set": pages of Cambridge, diki, WooordHunt and Yandex entries
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // the word's files stay loaded: the page draws on the test's clock,
    // where a file dropped and loaded again would never arrive
    DictionaryShards.keep = 1000;
    await loadAll(tester);
    final repo = loaded[2] as VocabRepository;
    await tester.runAsync(() async {
      for (final d in [cambridge, diki, wooordhunt, yadictionary]) {
        await d.entriesFor('set');
      }
    });
    final moved = <String, double>{};
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await tester.pumpWidget(MultiProvider(
            providers: [
              Provider<VocabRepository>.value(value: repo),
              ChangeNotifierProvider.value(value: loaded[4] as LocaleStore),
              ChangeNotifierProvider.value(value: loaded[3] as WordsStore),
            ],
            child: MaterialApp(
                // a new page per platform, drawn for it
                key: ValueKey(platform),
                home: WordDetailScreen(word: repo.wordNamed('set')!))));
        await tester.pump();
        for (final tab in ['Cambridge', 'Diki', 'WooordHunt', 'YaDictionary']) {
          final chip = find.widgetWithText(ChoiceChip, tab).first;
          await tester.ensureVisible(chip);
          await tester.tap(chip);
          await tester.pump();
          expect(mainList(tester).maxScrollExtent, greaterThan(800),
              reason: '$tab: a page several screens long');
          expect(hasBar(tester), isTrue, reason: '$tab: a scrollbar to drag');
          moved['${platform.name} $tab'] = await drift(tester);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
    expect({
      for (final e in moved.entries)
        if (e.value > 1) e.key: e.value
    }, isEmpty, reason: 'lengths that moved while scrolling, in pixels');
  });
}
