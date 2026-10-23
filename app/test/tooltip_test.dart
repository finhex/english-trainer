import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/settings_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart';

/// A button's tooltip comes up below it, clear of it, at any text size.
///
/// Flutter puts a tooltip a fixed 24 pixels below its button's middle: the
/// bottom of a 48-pixel button. At 300% on a computer the text size's
/// larger "A" - drawn at the text's own size - was a button 110 pixels tall,
/// and its "+" came up over it, with the "A" against the per cent beside it;
/// every icon button, at twice its size, had its tooltip over its lower part
/// ("Back"); and a tab's, in the bar drawn larger, sat on the tab's icon at
/// the bar's own small size.
///
/// And a title within its bar: in a window as tall as a 1080p screen leaves
/// one, at 300%, a lesson's two-line title - its name and "Lesson 2" - in
/// the height of a bar for one line had its name cut off at the top.
void main() {
  for (final (lang, scale, size) in [
    // a phone, at the most it has
    ('en', 2.0, const Size(411, 860)),
    // a 1080p computer's window at 300%, where it was seen, and at 400%
    ('ru', 3.0, const Size(1920, 998)),
    ('pl', 4.0, const Size(1920, 998)),
  ]) {
    testWidgets(
        'every tooltip clear of its button, every title within its bar: '
        '$lang, '
        '${(scale * 100).round()}%, ${size.width.round()} wide',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final over = <String, Set<String>>{};
      await everyScreen(tester, lang: lang, scale: scale, look: (screen) {
        final o = {...tooltipsOver(tester, scale), ...cutTitles(tester)};
        if (o.isNotEmpty) (over[screen] ??= {}).addAll(o);
      });
      expect(over, isEmpty,
          reason: over.entries
              .map((e) => '${e.key}:\n  ${e.value.take(8).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets('the larger "A" has its "+" below it, at 300% on a computer',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      tester.view.physicalSize = const Size(1920, 998);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(
          {'ui_lang': 'en', 'text_scale_value': 3.0});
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
      await tester.pump();
      tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
      await tester.pumpAndSettle();

      final larger = find.byKey(const ValueKey('size-larger'));
      final button = tester.getRect(larger);
      // the size of the screen's other icon buttons, not the text's
      expect(button.height,
          lessThanOrEqualTo(tester.getSize(find.byType(BackButton)).height));
      expect(
          tester.getRect(find.byKey(const ValueKey('size-typed'))).left -
              button.right,
          greaterThanOrEqualTo(8 - 0.5),
          reason: 'the "A" and the per cent not touching');

      // the mouse on it: its "+" comes up, below it
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(1, 1));
      await mouse.moveTo(button.center);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      final tip = tester.getRect(find.text('+'));
      expect(tip.top, greaterThanOrEqualTo(button.bottom + 4),
          reason: '"+" at $tip, its "A" at $button');
      await mouse.removePointer();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

/// The tooltips on screen that would come up over their own button - placed
/// less than half the button's height from its middle - or at another text
/// size than the app's [scale].
Set<String> tooltipsOver(WidgetTester tester, double scale) {
  final out = <String>{};
  for (final e in find.byType(Tooltip).evaluate()) {
    final tooltip = e.widget as Tooltip;
    final message = tooltip.message ?? tooltip.richMessage?.toPlainText() ?? '';
    // none: a tab's, whose name is under its icon
    if (message.isEmpty) continue;
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !onScreen(tester, box)) continue;
    final rect = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    final offset = tooltip.verticalOffset ??
        TooltipTheme.of(e).verticalOffset ??
        24; // Flutter's own
    if (offset < rect.height / 2 + 2) {
      out.add('"$message" ${offset.round()} pixels from the middle of its '
          '${rect.height.round()}-pixel button');
    }
    final at = MediaQuery.textScalerOf(e).scale(100) / 100;
    if ((at - scale).abs() > 0.01) out.add('"$message" at ${at}x');
  }
  return out;
}
