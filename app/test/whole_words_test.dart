import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'every_screen.dart';

/// No word is broken across two lines, on any screen, at a large text size
/// on a phone.
///
/// Flutter breaks a word that is wider than its line where the line ends,
/// and at a large text size a long word in a small place is: the tabs read
/// "Vocabular / y" and "Настройк / и", and so did level names, lesson
/// titles, the reader's buttons, the theme's name in Settings, table columns
/// and the Yes and No of a reset ("Ye / s"). A word now wraps whole, or its
/// text gets a little smaller. Every screen is visited, and every word on it
/// must sit on one line - except one wider than a whole line of the screen,
/// which nothing can fit. And no title runs past its bar: a lesson's, of two
/// lines, had its name cut off at the top of the bar it was given.
void main() {
  for (final (lang, scale, width, dpr) in [
    ('ru', 2.0, 360.0, 1.0),
    ('pl', 2.0, 360.0, 1.0),
    ('en', 1.5, 360.0, 1.0),
    ('en', 2.0, 411.0, 1.0),
    // a dense phone: 1080 pixels at 2.625 each, 411.43 wide - a width a
    // word can fall just short of
    ('ru', 1.3, 1080 / 2.625, 2.625),
    // the largest sizes, where they begin (TextScaleStore.maxFor): 300% from
    // 600 pixels - a small tablet, a phone on its side, a narrow window -
    // and 400% from 1200, a computer's; Linux's first window, and the whole
    // of a 1080p screen
    ('ru', 3.0, 600.0, 1.0),
    ('pl', 3.0, 860.0, 1.0),
    ('ru', 4.0, 1200.0, 1.0),
    ('pl', 4.0, 1280.0, 1.0),
    ('en', 4.0, 1920.0, 1.0),
  ]) {
    testWidgets(
        'every word whole: $lang, text at ${(scale * 100).round()}%, '
        'a ${width.round()}-pixel ${width < 600 ? 'phone' : 'window'} '
        'at ${dpr}x', (tester) async {
      tester.view.physicalSize = Size(width * dpr, 800 * dpr);
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      final broken = <String, Set<String>>{};
      await everyScreen(tester, lang: lang, scale: scale, look: (screen) {
        final b = {
          ...brokenWords(tester),
          ...brokenMarks(tester),
          ...overflowingTexts(tester),
          ...cutTitles(tester),
        };
        if (b.isNotEmpty) (broken[screen] ??= {}).addAll(b);
      });
      expect(broken, isEmpty,
          reason: broken.entries
              .map((e) => '${e.key}:\n  ${e.value.take(8).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
