import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/markdown_style.dart';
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

/// What the screenshots of every screen showed in Russian and Polish: a
/// word's parts of speech and its level in English ("noun", "A1 ·
/// Beginner"), Flutter's own words in English in Polish ("About English
/// Trainer"), the levels' cards laid out two ways at once, and justified
/// text spread a few words a line on a phone at a large text size.
void main() {
  late List<Object> loaded;

  Future<void> start(WidgetTester tester, String lang, double scale,
      [Size size = const Size(390, 844)]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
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
      await (l[5] as TextScaleStore).setScale(scale);
      await (l[4] as LocaleStore).setLang(lang);
      return l;
    }))!;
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
  }

  Future<void> openFirstWord(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.style_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('A1').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    // its dictionaries load meanwhile, their spinner never still: frames,
    // not settling
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final (lang, noun, level) in [
    ('ru', 'существительное', 'A1 · Начальный'),
    ('pl', 'rzeczownik', 'A1 · Początkujący'),
  ]) {
    testWidgets('a word page names its kind and level in $lang',
        (tester) async {
      await start(tester, lang, 1.0);
      await openFirstWord(tester);
      final chips = [
        for (final c in tester.widgetList<Chip>(find.byType(Chip)))
          if (c.label is Text) (c.label as Text).data
      ];
      expect(chips, contains(noun));
      expect(chips, contains(level));
      expect(chips, isNot(contains('noun')));
      expect(chips, isNot(contains('A1 · Beginner')));
    });
  }

  testWidgets('the word list names the kinds of words in Polish',
      (tester) async {
    await start(tester, 'pl', 1.0);
    await tester.tap(find.byIcon(Icons.style_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('A1').first);
    await tester.pumpAndSettle();
    // a word without a Polish translation shows its kinds instead: in Polish
    expect(find.textContaining('noun'), findsNothing);
    expect(find.textContaining('adjective'), findsNothing);
  });

  testWidgets("Flutter's own words in Polish: the About", (tester) async {
    await start(tester, 'pl', 1.0);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(AboutListTile), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('English Trainer – informacje'), findsOneWidget);
    expect(find.text('About English Trainer'), findsNothing);
  });

  testWidgets('every level card is laid out the same way', (tester) async {
    // at 150% on a small phone the first card kept its count beside its name,
    // both broken in two, and the others had theirs under it
    await start(tester, 'ru', 1.5, const Size(360, 800));
    await tester.tap(find.byIcon(Icons.style_outlined));
    await tester.pumpAndSettle();
    final cards = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_LevelCard',
        skipOffstage: false);
    final under = <bool>{};
    var seen = 0;
    for (final card in cards.evaluate()) {
      // its name, and its count ("0 / 1502 выучено"); the chevron is
      // text too. A card below the screen may not be laid out yet.
      Rect? text(bool count) {
        final f = find.descendant(
            of: find.byElementPredicate((e) => e == card, skipOffstage: false),
            matching: find.byWidgetPredicate((w) =>
                w is RichText &&
                w.text.toPlainText().contains(' / ') == count &&
                w.text.toPlainText().trim().length > 1),
            skipOffstage: false);
        return f.evaluate().isEmpty ? null : tester.getRect(f.first);
      }

      final name = text(false), count = text(true);
      if (name == null || count == null) continue;
      seen++;
      under.add(count.top >= name.bottom - 1);
    }
    expect(seen, greaterThanOrEqualTo(4));
    expect(under, hasLength(1), reason: 'some cards one way, some the other');
  });

  testWidgets('text is justified only where a line holds enough words',
      (tester) async {
    Future<WrapAlignment> align(Size size, double scale) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      late WrapAlignment got;
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: Builder(builder: (context) {
          got = appMarkdownStyle(context).textAlign;
          return const SizedBox();
        }),
      ));
      return got;
    }

    addTearDown(tester.view.reset);
    expect(await align(const Size(411, 900), 1.0), WrapAlignment.spaceBetween);
    expect(await align(const Size(1440, 900), 1.0), WrapAlignment.spaceBetween);
    expect(await align(const Size(360, 800), 1.5), WrapAlignment.start);
    expect(await align(const Size(411, 900), 2.0), WrapAlignment.start);
  });

  testWidgets(
      'another language: a word that it is coming, and only the tab on '
      'screen drawn in it', (tester) async {
    // choosing one stood the app still for a second or two: every tab
    // opened before was laid out again behind the one on screen
    await start(tester, 'en', 1.0);
    await tester.tap(find.byIcon(Icons.auto_stories_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(BookScreen, skipOffstage: false), findsOneWidget);
    await tester.tap(find.byIcon(Icons.language));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Русский'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Загрузка языка…'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.text('Загрузка языка…'), findsNothing);
    expect(find.text('Уроки'), findsOneWidget);
    // the book behind was let go: it is built in Russian when opened
    expect(find.byType(BookScreen, skipOffstage: false), findsNothing);
    await tester.tap(find.byIcon(Icons.auto_stories_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Поиск по книге'), findsOneWidget);
  });
}
