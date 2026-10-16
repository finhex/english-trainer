import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/markdown_style.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:flutter/material.dart';
import 'package:english_trainer/models.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A chapter opens at once however long it is, scrolls without catching up
/// on anything, and its scrollbar keeps pace with the text.
///
/// Four reports led here. Appendix M (138 KB) built whole on the frame of
/// the tap left the contents list sitting there. Built only near the screen,
/// its scrollbar - drawn from a length in pixels the list could only
/// estimate - resized and jumped. Laid out whole to know that length, it made
/// a phone wait for seconds, and laid out while being read, it lagged. Then
/// the scrollbar counted pieces instead of pixels, and leapt wherever small
/// ones passed - at the top of every chapter, and all through Appendix L.
/// Now every text but the longest few is laid out whole and its scrollbar is
/// exact; the longest build only what is on screen, and their scrollbar goes
/// by each piece's height worked out from its text.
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

  Widget reader(List<Lesson> book, Lesson ch, {String? anchor}) =>
      ChapterReaderScreen(
          key: UniqueKey(),
          chapters: book,
          index: book.indexOf(ch),
          anchor: anchor);

  int laidOut() =>
      find.byType(MarkdownBody, skipOffstage: false).evaluate().length;

  /// The thumb's top, from the top of its track.
  double thumb(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('reading-thumb'))).top -
      tester.getRect(find.byKey(const ValueKey('reading-scrollbar'))).top;

  /// How far the thumb can travel: its track less its own 52 pixels.
  double travel(WidgetTester tester) =>
      tester.getSize(find.byKey(const ValueKey('reading-scrollbar'))).height -
      52;

  /// The text's own scroll position.
  ScrollPosition text(WidgetTester tester) => tester
      .stateList<ScrollableState>(find.descendant(
          of: find.byType(ScrollablePositionedList),
          matching: find.byType(Scrollable)))
      .firstWhere((s) => s.position.axis == Axis.vertical)
      .position;

  /// Where a text laid out whole is, 0 at the top and 1 at the end.
  double exact(ScrollPosition p) =>
      (p.pixels - p.minScrollExtent) / (p.maxScrollExtent - p.minScrollExtent);

  testWidgets('the thumb keeps pace with the text from its first line',
      (tester) async {
    final stores = await load(tester);
    tester.view.physicalSize = const Size(400, 800); // a phone
    final book = (stores[0] as ContentRepository).bookOrder;
    Lesson id(int n) => book.firstWhere((l) => l.id == n);
    // Appendix L, reported: a glossary in few pieces, between which the
    // thumb leapt; a long appendix of headings; a chapter of tables; and the
    // longest two, laid out only near the screen
    for (final ch in [id(944), id(903), id(1), id(945), id(64)]) {
      await tester.pumpWidget(app(stores, reader(book, ch)));
      await tester.pumpAndSettle();
      final whole = ch.grammarMd.length <= 30000;
      expect(thumb(tester), closeTo(0, 0.5), reason: ch.title);
      final paces = <double>[];
      for (var i = 0; i < 10; i++) {
        final from = text(tester).pixels, at = thumb(tester);
        await tester.timedDrag(find.byType(ScrollablePositionedList),
            const Offset(0, -150), const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        final p = text(tester);
        paces.add((thumb(tester) - at) / (p.pixels - from));
        if (whole) {
          // to the pixel: where the text is, of how far it goes
          expect(thumb(tester), closeTo(exact(p) * travel(tester), 1),
              reason: '${ch.title}, step $i');
        }
      }
      // and at one speed: no leap where a small piece passes
      final mean = paces.reduce((a, b) => a + b) / paces.length;
      for (final pace in paces) {
        expect(pace / mean, inInclusiveRange(whole ? 0.98 : 0.7, 1.4),
            reason: '${ch.title}: $paces');
      }
    }
  });

  testWidgets('opened at a subsection, the thumb is where the text is',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final ch = book.firstWhere((l) => l.id == 944); // Appendix L
    await tester.pumpWidget(app(stores, reader(book, ch, anchor: 'L.3')));
    await tester.pumpAndSettle();
    expect(find.text('L.3 J–P', findRichText: true), findsOneWidget);
    expect(exact(text(tester)), greaterThan(0.3));
    expect(thumb(tester), closeTo(exact(text(tester)) * travel(tester), 1));
  });

  testWidgets('the thumb dragged to the middle puts the text at its middle',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final ch = book.firstWhere((l) => l.id == 903); // Appendix C, laid whole
    await tester.pumpWidget(app(stores, reader(book, ch)));
    await tester.pumpAndSettle();
    final track =
        tester.getRect(find.byKey(const ValueKey('reading-scrollbar')));
    final grab =
        await tester.startGesture(Offset(track.center.dx, track.top + 26));
    await grab.moveTo(Offset(track.center.dx, track.center.dy));
    await tester.pump();
    expect(exact(text(tester)), closeTo(0.5, 0.01));
    await grab.up();
    await tester.pumpAndSettle();
    expect(thumb(tester), closeTo(travel(tester) / 2, 1));
  });

  testWidgets('the longest chapter opens at once and builds only what is seen',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    expect(heavy.title, contains('Appendix M'));
    var pieces = 0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      pieces = buildMarkdownBlocks(context, heavy.grammarMd)
          .whereType<MarkdownBody>()
          .length;
      return const SizedBox();
    })));
    expect(pieces, greaterThan(100), reason: 'the text is cut finely');

    await tester.pumpWidget(app(stores, reader(book, heavy)));
    // the page opens saying what it is waiting for
    expect(find.text('Loading the chapter…'), findsOneWidget);
    // a frame for the page, one for the text: no waiting on the whole of it
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(MarkdownBody), findsWidgets);
    expect(laidOut(), lessThan(pieces ~/ 5));
  });

  testWidgets('the scrollbar only moves on, and reaches the end',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    for (final ch in [
      book.firstWhere((l) => l.grammarMd.length > 100000), // Appendix M
      book.firstWhere(
          (l) => l.grammarMd.length > 15000 && l.grammarMd.length < 30000),
    ]) {
      await tester.pumpWidget(app(stores, reader(book, ch)));
      await tester.pumpAndSettle();
      final list = find.byType(ScrollablePositionedList);
      // scrolled down a screen at a time, the thumb never steps back - the
      // pixel-length scrollbar resized and jumped right here
      var last = thumb(tester);
      expect(last, closeTo(0, 1), reason: ch.title);
      for (var i = 0; i < 40; i++) {
        await tester.drag(list, const Offset(0, -900));
        await tester.pump(const Duration(milliseconds: 50));
        final now = thumb(tester);
        expect(now, greaterThanOrEqualTo(last - 0.5),
            reason: '${ch.title}: stepped back at screen $i');
        last = now;
      }
      // and flung to the very end, it is at the bottom of its track
      final bar =
          tester.getRect(find.byKey(const ValueKey('reading-scrollbar')));
      for (var i = 0; i < 80 && thumb(tester) + 52 < bar.bottom - 2; i++) {
        await tester.fling(list, const Offset(0, -4000), 8000);
        await tester.pumpAndSettle();
      }
      expect(thumb(tester) + 52, closeTo(bar.height, 2), reason: ch.title);
    }
  });

  testWidgets('dragging the thumb jumps through the text', (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    await tester.pumpWidget(app(stores, reader(book, heavy)));
    await tester.pumpAndSettle();
    final positions = tester
        .widget<ScrollablePositionedList>(find.byType(ScrollablePositionedList))
        .itemPositionsNotifier!
        .itemPositions;
    int firstShown() => positions.value
        .where((p) => p.itemTrailingEdge > 0)
        .map((p) => p.index)
        .reduce((a, b) => a < b ? a : b);
    expect(firstShown(), 0);
    // from the top of the track to the middle, then to the bottom
    final track =
        tester.getRect(find.byKey(const ValueKey('reading-scrollbar')));
    final grab =
        await tester.startGesture(Offset(track.center.dx, track.top + 26));
    await grab.moveTo(Offset(track.center.dx, track.center.dy));
    await tester.pump();
    final middle = firstShown();
    await grab.moveTo(Offset(track.center.dx, track.bottom - 26));
    await tester.pump();
    final end = firstShown();
    await grab.up();
    await tester.pumpAndSettle();
    expect(middle, greaterThan(50), reason: 'the middle of 200+ pieces');
    expect(end, greaterThan(middle));
  });

  testWidgets('a subsection far down a long chapter opens in place',
      (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    final subsections = RegExp(r'^###\s+([A-Z]\.\d+)\s+(.*)$', multiLine: true)
        .allMatches(heavy.grammarMd)
        .toList();
    Finder heading(RegExpMatch m) =>
        find.text('${m[1]} ${m[2]}', findRichText: true);
    final screen = tester.view.physicalSize.height;

    // one from the middle opens at the top of the screen
    final middle = subsections[subsections.length ~/ 2];
    await tester
        .pumpWidget(app(stores, reader(book, heavy, anchor: middle[1])));
    await tester.pumpAndSettle();
    expect(heading(middle), findsOneWidget);
    expect(tester.getTopLeft(heading(middle)).dy, lessThan(300));

    // the last one is on screen, with the end of the text below it: there is
    // less than a screen of it left to scroll by
    final last = subsections.last;
    await tester.pumpWidget(app(stores, reader(book, heavy, anchor: last[1])));
    await tester.pumpAndSettle();
    expect(heading(last), findsOneWidget);
    expect(tester.getTopLeft(heading(last)).dy, inExclusiveRange(56, screen));
  });

  testWidgets('a short chapter shows its text straight away', (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final light = book.firstWhere((l) => l.grammarMd.length < 20000);
    await tester.pumpWidget(app(stores, reader(book, light)));
    // no spinner for a chapter that lays out in a blink: it would only flash
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(MarkdownBody), findsWidgets);
  });

  test('appendices are numbered 1 to 15 in the contents', () async {
    // the course holds ids 912-943, so Appendix L is id 944: the list once
    // numbered appendices 901...911, 944...947
    final repo = await ContentRepository.load();
    final appendices = repo.bookOrder.where((l) => l.isAppendix).toList();
    expect(appendices.length, 15);
    expect([for (final a in appendices) a.number],
        [for (var i = 1; i <= 15; i++) '$i']);
    expect(appendices.first.title, startsWith('Appendix A.'));
    expect(appendices.last.title, startsWith('Appendix O.'));
  });

  testWidgets('the Book tab says it is loading the book', (tester) async {
    final stores = await load(tester);
    await tester.pumpWidget(app(stores, const BookScreen()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading the book…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Loading the book…'), findsNothing);
  });

  testWidgets('a correction starts its own line, its ✓ where the arrow was',
      (tester) async {
    // "✗ wrong → ✓ right" ran on as one line, the arrow pointing at the
    // right one; the guides put it under the wrong one, and the book does
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ReadingView(
          title: 'T',
          levelName: '',
          meta: '',
          markdown: '- ✗ *He go.* → ✓ *He goes.* **Cause:** -s.\n\n'
              '| Wrong | Right |\n|---|---|\n'
              '| ✗ *She go.* → ✓ *She goes.* | → ✓ *They go.* |\n',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final texts = [
      for (final r in tester.widgetList<RichText>(find.byType(RichText)))
        r.text.toPlainText()
    ];
    String line(String word) => texts.firstWhere((t) => t.contains(word));
    // one text still, the right one on the next line; no arrow left
    expect(line('He go.'), matches(RegExp(r'He go\.\n￼?He goes\. Cause')));
    expect(line('She go.'), matches(RegExp(r'She go\.\n￼?She goes\.')));
    // a cell that starts with the arrow just loses it
    expect(line('They go.'), isNot(startsWith('\n')));
    expect(texts.where((t) => t.contains('→')), isEmpty);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));
  });
}
