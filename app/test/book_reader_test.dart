import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/markdown_style.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opening a long chapter shows the page at once, with a spinner, and the
/// text as soon as it is laid out. Appendix M is 138 KB of Markdown: built on
/// the frame of the tap, the contents list simply sat there and the tap
/// looked like it had missed.
void main() {
  Future<List<Object>> load(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return (await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await ContentRepository.load(),
        await LocaleStore.load(),
        await ProgressStore.load(),
      ];
    }))!;
  }

  Widget app(List<Object> stores, Widget home) => MultiProvider(
        providers: [
          Provider.value(value: stores[0] as ContentRepository),
          ChangeNotifierProvider.value(value: stores[1] as LocaleStore),
          ChangeNotifierProvider.value(value: stores[2] as ProgressStore),
        ],
        child: MaterialApp(home: home),
      );

  testWidgets('a long chapter opens on a spinner, then shows its text',
      (tester) async {
    final stores = await load(tester);
    final repo = stores[0] as ContentRepository;
    final book = repo.bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    expect(heavy.title, contains('Appendix M'));

    await tester.pumpWidget(app(stores,
        ChapterReaderScreen(chapters: book, index: book.indexOf(heavy))));
    // the frame the page opens on: the text is not built yet
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Appendix M', findRichText: true), findsWidgets);
  });

  testWidgets('a long chapter is laid out behind its spinner, then shown whole',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    // how many pieces the reader cuts the appendix into
    var pieces = 0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      pieces = buildMarkdownBlocks(context, heavy.grammarMd)
          .whereType<MarkdownBody>()
          .length;
      return const SizedBox();
    })));
    expect(pieces, greaterThan(100), reason: 'the text is cut finely');
    int laidOut() =>
        find.byType(MarkdownBody, skipOffstage: false).evaluate().length;
    final spinner = find.byType(CircularProgressIndicator);

    await tester.pumpWidget(app(stores,
        ChapterReaderScreen(chapters: book, index: book.indexOf(heavy))));
    // frame by frame: the spinner stays until the text is whole, and the
    // text is never there to be scrolled while it is still being laid out
    var frames = 0;
    while (spinner.evaluate().isNotEmpty) {
      // (the app bar carries the title; the text is what must wait)
      expect(find.byType(MarkdownBody).hitTestable(), findsNothing);
      await tester.pump();
      expect(++frames, lessThan(500), reason: 'it never finished');
    }
    expect(laidOut(), pieces, reason: 'shown before it was whole');
    expect(frames, greaterThan(1), reason: 'laid out over several frames');
  });

  testWidgets('scrolling does not change how long the text is', (tester) async {
    // the reported scrollbar: a list that measured only what was near the
    // screen re-estimated its length on every scroll, and the thumb jumped
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    for (final chapter in [
      book.firstWhere((l) => l.grammarMd.length > 100000), // Appendix M
      book.firstWhere((l) =>
          l.grammarMd.length > 15000 &&
          l.grammarMd.length < 30000), // an ordinary long chapter
    ]) {
      await tester.pumpWidget(app(
          stores,
          ChapterReaderScreen(
              key: UniqueKey(), chapters: book, index: book.indexOf(chapter))));
      await tester.pumpAndSettle();
      final position =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      final length = position.maxScrollExtent;
      expect(length, greaterThan(0));
      for (final at in [0.3, 0.9, 0.1, 1.0, 0.5]) {
        position.jumpTo(length * at);
        await tester.pump();
        expect(position.maxScrollExtent, length, reason: chapter.title);
      }
    }
  });

  testWidgets('a subsection far down a long chapter is scrolled to',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    // the last numbered subsection of the appendix, and its heading
    final last = RegExp(r'^###\s+([A-Z]\.\d+)\s+(.*)$', multiLine: true)
        .allMatches(heavy.grammarMd)
        .last;

    await tester.pumpWidget(app(
        stores,
        ChapterReaderScreen(
            chapters: book, index: book.indexOf(heavy), anchor: last[1])));
    await tester.pumpAndSettle();
    // the list builds only what is near the screen, so the heading exists
    // only if the reader actually went there - and it has to be on screen
    final heading =
        find.textContaining(last[2]!.split(' ').first, findRichText: true);
    expect(heading, findsWidgets);
    final y = tester.getTopLeft(heading.first).dy;
    expect(y, inInclusiveRange(0, tester.view.physicalSize.height));
  });

  testWidgets('a short chapter shows its text straight away', (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final light = book.firstWhere((l) => l.grammarMd.length < 20000);

    await tester.pumpWidget(app(stores,
        ChapterReaderScreen(chapters: book, index: book.indexOf(light))));
    // no spinner for a chapter that lays out in a blink: it would only flash
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
