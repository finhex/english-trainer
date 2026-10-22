import 'dart:math' as math;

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
/// which nothing can fit.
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
        final b = _brokenWords(tester);
        if (b.isNotEmpty) (broken[screen] ??= {}).addAll(b);
      });
      expect(broken, isEmpty,
          reason: broken.entries
              .map((e) => '${e.key}:\n  ${e.value.take(8).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

/// The words on screen drawn across two lines, and where.
Set<String> _brokenWords(WidgetTester tester) {
  final out = <String>{};
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final word = RegExp(r"[\p{L}\p{N}'’]{2,}", unicode: true);
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize && onScreen(tester, o)) {
      final text = o.text.toPlainText();
      for (final m in word.allMatches(text)) {
        final boxes = o.getBoxesForSelection(
            TextSelection(baseOffset: m.start, extentOffset: m.end));
        var split = false;
        for (var i = 1; i < boxes.length && !split; i++) {
          // a box wholly under the one before: a second line
          split = boxes[i].top >= boxes[i - 1].bottom - 1;
        }
        if (!split) continue;
        // a word wider than a whole line of the screen breaks: nothing fits
        // it - with what is written against it, as "(артикуляторы)"
        var start = m.start, end = m.end;
        while (start > 0 && text[start - 1].trim().isNotEmpty) {
          start--;
        }
        while (end < text.length && text[end].trim().isNotEmpty) {
          end++;
        }
        final wide = o
            .getBoxesForSelection(
                TextSelection(baseOffset: start, extentOffset: end))
            .fold(0.0, (a, b) => a + b.right - b.left);
        if (wide > o.size.width && o.size.width >= width - 72) continue;
        out.add('"${m[0]}" in a ${o.size.width.round()}-pixel box: '
            '"${text.substring(0, math.min(40, text.length))}"');
      }
    }
    o.visitChildren(visit);
  }

  for (final v in tester.binding.renderViews) {
    visit(v);
  }
  return out;
}
