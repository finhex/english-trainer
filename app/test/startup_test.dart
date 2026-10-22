import 'package:english_trainer/app_loader.dart';
import 'package:english_trainer/asset_json.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app opens at once and shows how its loading goes, and once in, it
/// takes a tap at once.
///
/// It read some 80 MB of files on the screen's own thread before its first
/// frame: a phone sat on its splash and a computer on an empty window for
/// seconds, with nothing to say it was working, and right after it opened
/// Settings did not open when pressed.
void main() {
  // a test that ended while its files were being made would keep their
  // places in the line for good
  setUp(AssetJson.resetGate);
  for (final (lang, loading) in [
    ('en', 'Loading the lessons, the book and the guides…'),
    ('ru', 'Загрузка уроков, книги и пособий…'),
  ]) {
    testWidgets('it opens at once and shows its loading: $lang',
        (tester) async {
      tester.view.physicalSize = const Size(411, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'lang': lang});
      // what main() reads before the first frame
      final (locale, textScale, theme) = (await tester.runAsync(() async {
        await PolishPack.loadUi();
        return (
          await LocaleStore.load(),
          await TextScaleStore.load(),
          await ThemeStore.load()
        );
      }))!;
      await locale.setLang(lang);
      await tester.pumpWidget(
          AppLoader(locale: locale, textScale: textScale, theme: theme));

      // the first frame: the app's name, the line, the per cent, what is
      // being loaded
      // (the lessons have bars of their own once the app is in)
      final loadingBar = find.byKey(const ValueKey('loading-bar'));
      expect(find.text('English Trainer'), findsOneWidget);
      expect(loadingBar, findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text(loading), findsOneWidget);

      // the line fills up while the files are read, never going back
      // (as long as it takes, with other tests sharing the computer, up to
      // two minutes)
      final seen = <double>[0];
      final waited = Stopwatch()..start();
      while (find.byType(NavigationBar).evaluate().isEmpty &&
          waited.elapsed < const Duration(minutes: 2)) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
        if (loadingBar.evaluate().isNotEmpty) {
          seen.add(tester.widget<LinearProgressIndicator>(loadingBar).value!);
        }
      }
      expect(find.byType(NavigationBar), findsOneWidget,
          reason: 'the app opened');
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
      }
      expect(seen.toSet().length, greaterThan(2),
          reason: 'it filled up in steps: $seen');

      // and in, it takes a tap at once: Settings opens
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.language), findsOneWidget);
    });
  }
}
