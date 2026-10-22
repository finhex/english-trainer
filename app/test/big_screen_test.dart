import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'every_screen.dart';

/// On a big screen every page reads as a page: its text and its rows a
/// column of a readable width, centred, not stretched across the window.
///
/// On a 2560-pixel monitor a chapter's lines ran 2,500 pixels, a lesson's
/// progress bar 2,000, and a level's name and its count sat 2,000 apart.
/// Every screen is visited on a 1440p monitor and on a 4K one at 200% with
/// larger text, and nothing read or tapped may be wider than a page: 900
/// pixels for a list, 760 for a text, the guides' own 924 - wider with the
/// text size, as the column is.
void main() {
  for (final (lang, scale, size, dpr) in [
    ('en', 1.0, const Size(2560, 1440), 1.0),
    // 4K, the system at 200%: 1920 x 1080 logical pixels, dense
    ('ru', 1.5, const Size(3840, 2160), 2.0),
    // 4K with the system at 100%, the text at its largest; and an ultrawide
    ('en', 4.0, const Size(3840, 2160), 1.0),
    ('pl', 4.0, const Size(3440, 1440), 1.0),
  ]) {
    testWidgets(
        'a page, not the window: ${size.width.round()}x${size.height.round()}'
        ' at ${(dpr * 100).round()}%, text at ${(scale * 100).round()}%',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      // the widest a page's content may be: a guide's page and its margins
      final widest = (924 + 48) * scale;
      final wide = <String, Set<String>>{};
      await everyScreen(tester, lang: lang, scale: scale, look: (screen) {
        void note(String what) => (wide[screen] ??= {}).add(what);
        void visit(RenderObject o) {
          if (o is RenderParagraph &&
              o.hasSize &&
              o.size.width > widest &&
              onScreen(tester, o)) {
            final t = o.text.toPlainText();
            note('text ${o.size.width.round()} px: '
                '"${t.substring(0, t.length < 40 ? t.length : 40)}"');
          }
          o.visitChildren(visit);
        }

        for (final v in tester.binding.renderViews) {
          visit(v);
        }
        // the rows and cards one taps, but the tabs
        for (final e in find
            .byWidgetPredicate((w) => w is InkWell || w is Card)
            .hitTestable()
            .evaluate()) {
          if (e.findAncestorWidgetOfExactType<NavigationBar>() != null) {
            continue;
          }
          final w = (e.renderObject as RenderBox?)?.size.width ?? 0;
          if (w > widest) note('a ${e.widget.runtimeType} ${w.round()} px');
        }
      });
      expect(wide, isEmpty,
          reason: wide.entries
              .map((e) => '${e.key}:\n  ${e.value.take(6).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
