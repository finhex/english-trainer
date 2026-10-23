import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/markdown_style.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Docs tab: the illustrated guides from docs/, found as the book's
/// chapters are and drawn as their pages look - on a phone as on a wide
/// screen, in both themes and both languages - at any size, or as plain text.
void main() {
  late List<Object> loaded;

  Future<void> loadAll(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    DocPages.forget();
    loaded = (await tester.runAsync(() async {
      await PolishPack.load();
      final l = [
        await ContentRepository.load(),
        await ProgressStore.load(),
        await VocabRepository.load(),
        await WordsStore.load(),
        await LocaleStore.load(),
        await TextScaleStore.load(),
        await ThemeStore.load(),
      ];
      await DocReading.instance.load();
      return l;
    }))!;
  }

  Widget app() => EnglishTrainerApp(
        content: loaded[0] as ContentRepository,
        progress: loaded[1] as ProgressStore,
        vocab: loaded[2] as VocabRepository,
        wordsStore: loaded[3] as WordsStore,
        locale: loaded[4] as LocaleStore,
        textScale: loaded[5] as TextScaleStore,
        theme: loaded[6] as ThemeStore,
      );

  /// Frames until a guide's page has loaded and drawn its diagrams.
  Future<void> settlePage(WidgetTester tester) async {
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
      if (i > 5 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    // the diagrams, and the scrollbar's fade
    for (var i = 0; i < 40 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the guides: listed, searched and opened at a subsection',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadAll(tester);
    final docs = (loaded[0] as ContentRepository).docsOrder;
    expect(docs.length, 83, reason: 'the Parts of the five guides');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.description_outlined));
    await tester.pump();
    expect(find.text('Loading the docs…'), findsOneWidget);
    await tester.pumpAndSettle();
    // a guide stands where a Part of the book does, its Parts its chapters
    expect(find.text('The Sentence Blueprint'), findsOneWidget);
    expect(find.text('The atom: a subject and a predicate'), findsOneWidget);

    // found as the book's chapters are, capitals or not
    await tester.enterText(find.byType(TextField).first, 'PRESENT SIMPLE');
    await tester.pumpAndSettle();
    final card = find.textContaining('Present Simple', findRichText: true);
    expect(card, findsWidgets);
    await tester.tap(find.text('2.1  Present Simple', findRichText: true));
    await tester.pump();
    await settlePage(tester);
    // drawn as its page: the card's name near the top, its timeline under it
    final title = find.text('Present Simple', findRichText: true).hitTestable();
    expect(title, findsWidgets);
    expect(tester.getTopLeft(title.first).dy, lessThan(300));
    expect(find.byType(SvgPicture), findsWidgets);
  });

  testWidgets('a row of the contents is as tall as its text, wide or narrow',
      (tester) async {
    // on a computer a chapter's row had a second line, empty: its number,
    // "A12", measured wrapped in the 40 pixels it was given, counted two
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadAll(tester);
    final tall = <String>[];
    for (final (width, scale) in [(1350.0, 1.0), (1350.0, 1.5), (400.0, 1.3)]) {
      tester.view.physicalSize = Size(width, 1600);
      await tester
          .runAsync(() => (loaded[5] as TextScaleStore).setScale(scale));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      for (final tab in [
        Icons.description_outlined,
        Icons.auto_stories_outlined
      ]) {
        await tester.tap(find.byIcon(tab));
        await tester.pumpAndSettle();
        // the rows on screen at steps all down the list: the wide numbers
        // ("A12", "100") are far from its top
        final list = tester
            .state<ScrollableState>(find
                .descendant(
                    of: find.byType(ListView),
                    matching: find.byType(Scrollable))
                .first)
            .position;
        for (var step = 0; step <= 20; step++) {
          list.jumpTo(list.maxScrollExtent * step / 20);
          await tester.pump();
          final rows = find
              .descendant(
                  of: find.byType(ListView), matching: find.byType(InkWell))
              .hitTestable();
          for (final row in rows.evaluate()) {
            final box = row.renderObject! as RenderBox;
            var text = 0.0;
            void visit(RenderObject o) {
              if (o is RenderParagraph && o.size.height > text) {
                text = o.size.height;
              }
              o.visitChildren(visit);
            }

            visit(box);
            // a chapter's padding is 10 above and below, a subsection's 6
            if (box.size.height - text > 21) {
              final words = find
                  .descendant(
                      of: find.byElementPredicate((e) => e == row),
                      matching: find.byType(RichText))
                  .evaluate()
                  .map((e) => (e.widget as RichText).text.toPlainText())
                  .join(' ');
              tall.add('${width.round()} at ${scale * 100}%: '
                  '${box.size.height.round()} px for ${text.round()} of text: '
                  '"$words"');
            }
          }
        }
      }
    }
    expect(tall, isEmpty, reason: tall.take(10).join('\n'));
  });

  testWidgets('a guide at any size, typed; or as plain text', (tester) async {
    // wide enough for the heading's longest word at 150% in the test font,
    // which draws every letter an em wide: in less, the word is drawn a
    // little smaller to keep it whole (DocRenderer._wordsFit), and the
    // heading does not grow as the page does
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadAll(tester);
    addTearDown(() async {
      await DocReading.instance.setZoom(1);
      await DocReading.instance.setPlain(false);
    });
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.description_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The atom: a subject and a predicate'));
    await tester.pump();
    await settlePage(tester);
    final heading = find.text('The Sentence Blueprint', findRichText: true);
    final before = tester.getSize(heading.first).height;

    await tester.tap(find.byKey(const ValueKey('reading-options')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('size-typed')), '150');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(DocReading.instance.zoom, 1.5);
    // a size beyond the range is the largest there is
    await tester.enterText(find.byKey(const ValueKey('size-typed')), '900');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(DocReading.instance.zoom, DocReading.max);
    await tester.enterText(find.byKey(const ValueKey('size-typed')), '150');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await settlePage(tester);
    expect(tester.getSize(heading.first).height, greaterThan(before * 1.3),
        reason: 'the page drawn half as large again');

    // the plain text, in the book's reader, and back
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    expect(DocReading.instance.plain, isTrue);
    expect(find.byType(MarkdownBody), findsWidgets);
    expect(find.byType(DocPartView), findsNothing);
    await tester.tap(find.text('Page'));
    await tester.pumpAndSettle();
    await settlePage(tester);
    expect(find.byType(DocPartView), findsOneWidget);
  });

  testWidgets('Settings: the text size typed, or moved a step', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadAll(tester);
    final store = loaded[5] as TextScaleStore;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('size-typed')), '135');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store.scale, 1.35);
    // a step up goes to the next step, 140%; down from there to 135%... 135
    await tester.tap(find.byKey(const ValueKey('size-larger')));
    await tester.pumpAndSettle();
    expect(store.scale, 1.4);
    await tester.tap(find.byKey(const ValueKey('size-smaller')));
    await tester.pumpAndSettle();
    expect(store.scale, 1.35);
    await tester.runAsync(() => store.setScale(1));
  });

  testWidgets(
      'every Part of every guide draws: phone and wide, both themes, '
      'both languages', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DocPages.forget();
    final ids = [
      for (final l
          in (await tester.runAsync(ContentRepository.load))!.docsOrder)
        l.id
    ];
    final bad = <String>[];
    Future<void> draw(int id, String lang, double width, bool dark,
        [double text = 1]) async {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        // the app's text size
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: child!),
        home: Scaffold(
            body: DocPartView(
                key: ValueKey('$id$lang$width$dark$text'), id: id, lang: lang)),
      ));
      for (var i = 0; i < 300; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 20));
        if (i > 3 &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      for (var i = 0; i < 20 && tester.binding.hasScheduledFrame; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final what = '$id $lang ${width.round()}${dark ? ' dark' : ''}'
          '${text == 1 ? '' : ' text ${text * 100}%'}';
      final ex = tester.takeException();
      if (ex != null) bad.add('$what: $ex');
      if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
        bad.add('$what: not drawn');
        return;
      }
      // no text squeezed into a sliver, a letter a line: a Russian list's
      // bullet once took the column its text should have had
      void look(RenderObject o) {
        if (o is RenderParagraph) {
          final words = o.text.toPlainText().trim();
          final size = o.text.style?.fontSize ?? 14;
          if (words.length >= 8 &&
              o.size.width < 3 * size &&
              o.size.height > 4 * size) {
            bad.add('$what: "${words.substring(0, 20.clamp(0, words.length))}"'
                ' squeezed into ${o.size.width.round()} px');
          }
        }
        o.visitChildren(look);
      }

      look(tester.renderObject(find.byType(DocPartView)));
    }

    for (final id in ids) {
      await draw(id, 'en', 390, false); // a phone
      await draw(id, 'ru', 390, false);
    }
    // wide, and dark: a Part of each guide
    for (final id in [3100, 3120, 3202, 3206, 3302, 3402, 3501]) {
      await draw(id, 'en', 1280, false);
      await draw(id, 'ru', 1280, true);
      await draw(id, 'en', 390, true);
      // the app's text larger: the page zoomed with it
      await draw(id, 'ru', 1000, true, 1.25);
      await draw(id, 'ru', 390, false, 1.5);
    }
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  }, timeout: const Timeout(Duration(minutes: 15)));

  testWidgets('a coloured word stays in its sentence; ✗ and ✓ are badges',
      (tester) async {
    // a coloured mark was a box of its own: its sentence broke round it,
    // a line for each part, and a justified line stretched apart
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => MarkdownBody(
            data: 'one !!two!! three ==four== {{#2F6DB8/#6FB0F2:five}} six\n\n'
                '✗ Wrong one.  \n✓ Right one.',
            extensionSet: appExtensionSet,
            builders: markdownBuilders(context),
          ),
        ),
      ),
    ));
    expect(find.text('one two three four five six', findRichText: true),
        findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  test('a correction starts its own line, not after an arrow', () async {
    // "✗ wrong → ✓ right" read as one run-on line on a phone
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final repo = await ContentRepository.load();
    for (final l in repo.docsOrder) {
      for (final md in [l.grammarMd, l.grammarMdRu]) {
        expect(RegExp(r'→\s*\**\s*✓').hasMatch(md), isFalse, reason: l.title);
      }
    }
  });

  testWidgets(
      'a table: its columns as a browser shares them, its scrollbar '
      'under its card', (tester) async {
    // on a phone the passive's table broke "they will have been building"
    // in two, a browser does not; and its scrollbar was inside its card,
    // where the book has its tables' under them. In the guides' own fonts
    // (last in this file: they stay loaded)
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 900);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final (family, file) in [
        ('Golos Text', 'GolosText-wght.ttf'),
        ('Bitter', 'Bitter-wght.ttf'),
        ('JetBrains Mono', 'JetBrainsMono-wght.ttf'),
      ]) {
        await (FontLoader(family)
              ..addFont(rootBundle.load('assets/fonts/$file')))
            .load();
      }
    });
    DocPages.forget();
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: DocPartView(id: 3301, lang: 'ru'))));
    await settlePage(tester);
    final line =
        find.text('they will have been building', findRichText: true).first;
    expect(tester.getSize(line).height, lessThan(13 * 1.6)); // one line
    final table = find.byType(Table).first;
    final card = find
        .ancestor(
            of: table,
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).borderRadius != null))
        .first;
    final bar = find.descendant(
        of: find.ancestor(of: table, matching: find.byType(HScroll)).first,
        matching: find.byKey(const ValueKey('hscroll-bar')));
    expect(bar, findsOneWidget);
    expect(tester.getRect(bar).top,
        greaterThanOrEqualTo(tester.getRect(card).bottom - 0.5));
  });
}
