import 'package:english_trainer/list_header.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/screens/word_list_screen.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart';

/// Searching the vocabulary pays no attention to case.
///
/// The word list keeps a headword's own case - "Africa", "VIP", "Celsius" -
/// and the search compared the query, lowered, against it as written. So the
/// 78 capitalised words answered to nothing typed, in any case.
///
/// And a search - an order, a filter - shows the list from its top, the
/// search staying where it is over it: the list stayed where it had been
/// scrolled to. Or, turned off in the settings, the search and filters are
/// the top of the list's page, where they stay: scrolled away with it, and
/// there again at its top - not floating back over it as it is scrolled up.
void main() {
  testWidgets('a capitalised word is found however it is typed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final loaded = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await VocabRepository.load(),
        await LocaleStore.load(),
        await WordsStore.load(),
      ];
    });
    final vocab = loaded![0] as VocabRepository;
    expect(vocab.wordNamed('Africa'), isNotNull, reason: 'the word to search');

    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: vocab),
        ChangeNotifierProvider.value(value: loaded[1] as LocaleStore),
        ChangeNotifierProvider.value(value: loaded[2] as WordsStore),
      ],
      child: const MaterialApp(home: WordListScreen()),
    ));
    await tester.pumpAndSettle();

    for (final typed in ['africa', 'Africa', 'AFRICA', 'AfRiCa']) {
      await tester.enterText(find.byType(TextField).first, typed);
      await tester.pumpAndSettle();
      expect(find.text('Africa'), findsWidgets, reason: 'searched "$typed"');
    }

    // and an all-capitals word the same way
    await tester.enterText(find.byType(TextField).first, 'vip');
    await tester.pumpAndSettle();
    expect(find.text('VIP'), findsWidgets);
  });

  testWidgets('a search, an order or a filter shows the list from its top',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(411, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final loaded = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await VocabRepository.load(),
        await LocaleStore.load(),
        await WordsStore.load(),
      ];
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: loaded![0] as VocabRepository),
        ChangeNotifierProvider.value(value: loaded[1] as LocaleStore),
        ChangeNotifierProvider.value(value: loaded[2] as WordsStore),
      ],
      child: const MaterialApp(home: WordListScreen()),
    ));
    await tester.pumpAndSettle();

    final list = find.byKey(const ValueKey('word-list'));
    double scrolled() => tester
        .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)))
        .position
        .pixels;
    final search = tester.getRect(find.byType(TextField));
    Future<void> down() async {
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(scrolled(), greaterThan(1000));
      expect(tester.getRect(find.byType(TextField)), search);
    }

    await down();
    await tester.enterText(find.byType(TextField), 'ab');
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'a search');
    expect(tester.getRect(find.byType(TextField)), search);
    await down();
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'the search cleared');

    await down();
    await tester.tap(find.byKey(const ValueKey('sort-menu')));
    await tester.pumpAndSettle();
    // the menu item round it takes the tap
    await tester.tap(find.text('Z–A').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'an order');

    await down();
    await tester.tap(find.byKey(const ValueKey('pos-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('noun').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'a part of speech');

    await down();
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'to learn, known, all');
    expect(tester.getRect(find.byType(TextField)), search);
  });

  testWidgets('turned off: the search scrolls away with the list, and stays',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(411, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ListHeader.instance.stays.value = false;
    addTearDown(() => ListHeader.instance.stays.value = true);
    final loaded = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await VocabRepository.load(),
        await LocaleStore.load(),
        await WordsStore.load(),
      ];
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: loaded![0] as VocabRepository),
        ChangeNotifierProvider.value(value: loaded[1] as LocaleStore),
        ChangeNotifierProvider.value(value: loaded[2] as WordsStore),
      ],
      child: const MaterialApp(home: WordListScreen()),
    ));
    await tester.pumpAndSettle();

    final list = find.byKey(const ValueKey('word-list-moving'));
    double scrolled() => tester
        .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first)
        .position
        .pixels;
    final search = find.byType(TextField);
    final top = tester.getRect(search).top;

    await tester.drag(list, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsNothing, reason: 'scrolled away');
    // scrolled up a little: still where it was, above
    await tester.drag(list, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(scrolled(), greaterThan(0), reason: 'the list not at its top');
    expect(search.hitTestable(), findsNothing, reason: 'not floating back');
    // and at the list's top, there again
    await tester.drag(list, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(scrolled(), 0);
    expect(tester.getRect(search).top, top, reason: 'at the top of the page');

    await tester.drag(list, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'ab');
    await tester.pumpAndSettle();
    expect(scrolled(), 0, reason: 'a search: the list from its top');
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
        "a row's number fits its box at the list's end, at ${(scale * 100).round()}%",
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      final loaded = await tester.runAsync(() async {
        await PolishPack.load();
        return [
          await VocabRepository.load(),
          await LocaleStore.load(),
          await WordsStore.load(),
        ];
      });
      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider.value(value: loaded![0] as VocabRepository),
          ChangeNotifierProvider.value(value: loaded[1] as LocaleStore),
          ChangeNotifierProvider.value(value: loaded[2] as WordsStore),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const WordListScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      // the last words, numbered in the thousands
      final position = tester
          .state<ScrollableState>(find.descendant(
              of: find.byKey(const ValueKey('word-list')),
              matching: find.byType(Scrollable)))
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final count = (loaded[0] as VocabRepository).words.length;
      expect(find.text('$count'), findsOneWidget, reason: 'the last row');
      expect(overflowingTexts(tester), isEmpty);
    });
  }

  test('a word is found by name whatever case the dictionary wrote it in',
      () async {
    final vocab = await VocabRepository.load();
    expect(vocab.wordNamed('africa')?.word, 'Africa');
    expect(vocab.wordNamed('AFRICA')?.word, 'Africa');
    expect(vocab.wordNamed('Africa')?.word, 'Africa');
    expect(vocab.wordNamed('London')?.word, 'london'); // written lower case
    expect(vocab.wordNamed('no-such-word-here'), isNull);
  });
}
