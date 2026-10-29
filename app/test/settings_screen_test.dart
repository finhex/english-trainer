import 'package:english_trainer/list_header.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/settings_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The language used to be a segmented bar whose three names ran off the side
/// of a phone. Settings must fit a small screen in every language.
void main() {
  testWidgets('settings fit a narrow phone and the language list works',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // real async work outside the test's fake clock
    final stores = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await LocaleStore.load(),
        await ProgressStore.load(),
        await WordsStore.load(),
        await TextScaleStore.load(),
        await ThemeStore.load(),
      ];
    });
    final locale = stores![0] as LocaleStore;
    final progress = stores[1] as ProgressStore;
    final words = stores[2] as WordsStore;
    final scale = stores[3] as TextScaleStore;
    final theme = stores[4] as ThemeStore;
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: locale),
      ChangeNotifierProvider.value(value: progress),
      ChangeNotifierProvider.value(value: words),
      ChangeNotifierProvider.value(value: scale),
      ChangeNotifierProvider.value(value: theme),
    ], child: const MaterialApp(home: SettingsScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Polski'), findsOneWidget);
    await tester.tap(find.text('Русский'));
    await tester.pumpAndSettle();
    expect(locale.lang, 'ru');
    expect(tester.takeException(), isNull);
    // and in Polish, whose labels are the longest
    await tester.tap(find.text('Русский'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Polski'));
    await tester.pumpAndSettle();
    expect(locale.lang, 'pl');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the search and filters on top, or not: chosen, and kept',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(411, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => ListHeader.instance.stays.value = true);
    final stores = await tester.runAsync(() async {
      await ListHeader.instance.load();
      return [
        await LocaleStore.load(),
        await ProgressStore.load(),
        await WordsStore.load(),
        await TextScaleStore.load(),
        await ThemeStore.load(),
      ];
    });
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: stores![0] as LocaleStore),
      ChangeNotifierProvider.value(value: stores[1] as ProgressStore),
      ChangeNotifierProvider.value(value: stores[2] as WordsStore),
      ChangeNotifierProvider.value(value: stores[3] as TextScaleStore),
      ChangeNotifierProvider.value(value: stores[4] as ThemeStore),
    ], child: const MaterialApp(home: SettingsScreen())));
    await tester.pumpAndSettle();
    final box = find.byKey(const ValueKey('list-header-stays'));
    await tester.ensureVisible(box);
    await tester.pumpAndSettle();
    Finder mark(IconData icon) =>
        find.descendant(of: box, matching: find.byIcon(icon));
    expect(mark(Icons.check_box), findsOneWidget,
        reason: 'on, until it is turned off');
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(mark(Icons.check_box_outline_blank), findsOneWidget);
    expect(ListHeader.instance.stays.value, isFalse);
    // the app opened again: still off
    ListHeader.instance.stays.value = true;
    await tester.runAsync(ListHeader.instance.load);
    expect(ListHeader.instance.stays.value, isFalse);
  });

  testWidgets('a reset asks first, and "no" leaves the progress alone',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final stores = await tester.runAsync(() async => [
          await LocaleStore.load(),
          await ProgressStore.load(),
          await WordsStore.load(),
          await TextScaleStore.load(),
          await ThemeStore.load(),
        ]);
    final words = stores![2] as WordsStore;
    await tester.runAsync(() => words.setKnown('aback', true));
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: stores[0] as LocaleStore),
      ChangeNotifierProvider.value(value: stores[1] as ProgressStore),
      ChangeNotifierProvider.value(value: words),
      ChangeNotifierProvider.value(value: stores[3] as TextScaleStore),
      ChangeNotifierProvider.value(value: stores[4] as ThemeStore),
    ], child: const MaterialApp(home: SettingsScreen())));
    await tester.pumpAndSettle();

    // further down than a small window shows: scrolled to
    final reset = find.text('Reset learned words', skipOffstage: false);
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    // the safe answer is the bigger button
    final no = tester.getSize(find.widgetWithText(FilledButton, 'No'));
    final yes = tester.getSize(find.widgetWithText(FilledButton, 'Yes'));
    expect(no.width, greaterThan(yes.width));
    expect(no.height, yes.height);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(words.isKnown('aback'), isTrue);

    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(words.isKnown('aback'), isFalse);
  });
}
