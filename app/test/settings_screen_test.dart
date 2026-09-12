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
  testWidgets('settings fit a narrow phone and the language list works', (tester) async {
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
}
