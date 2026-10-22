import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'every_screen.dart';

/// A phone on its side: Android's three-button bar - and on some phones the
/// camera's cut-out - stands at its left or right edge, over whatever the
/// app draws there. Upright the bars are above and below, and the app kept
/// clear of those; on its side, text, lists and the scrollbars at their
/// right ran under the buttons. Every screen is visited with the bar at the
/// right and at the left, and nothing that is read or touched may lie under
/// it.
void main() {
  for (final (side, lang, scale, dpr) in [
    ('right', 'en', 1.0, 1.0),
    // a dense phone, its bar 48 logical pixels of 2.75 each
    ('left', 'ru', 1.3, 2.75),
    // the largest size a phone on its side has (TextScaleStore.maxFor)
    ('right', 'pl', 3.0, 2.625),
  ]) {
    testWidgets('a phone on its side, the buttons at the $side, ${dpr}x',
        (tester) async {
      const size = Size(800, 360), bar = 48.0;
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      final inset = side == 'right'
          ? FakeViewPadding(right: bar * dpr)
          : FakeViewPadding(left: bar * dpr);
      tester.view.padding = inset;
      tester.view.viewPadding = inset;
      addTearDown(tester.view.reset);
      final strip = side == 'right'
          ? Rect.fromLTRB(size.width - bar, 0, size.width, size.height)
          : Rect.fromLTRB(0, 0, bar, size.height);
      final under = <String, Set<String>>{};
      await everyScreen(tester, lang: lang, scale: scale, look: (screen) {
        final found = _underTheBar(tester, strip);
        if (found.isNotEmpty) (under[screen] ??= {}).addAll(found);
      });
      expect(under, isEmpty,
          reason: under.entries
              .map((e) => '${e.key}:\n  ${e.value.take(8).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

/// What a finger or an eye finds in [strip]: text, a field, a list, a
/// scrollbar - touched at points all down it.
Set<String> _underTheBar(WidgetTester tester, Rect strip) {
  final out = <String>{};
  for (var y = strip.top + 2; y < strip.bottom; y += 6) {
    for (final x in [strip.left + 2, strip.center.dx, strip.right - 2]) {
      final result = HitTestResult();
      tester.binding.hitTestInView(result, Offset(x, y), tester.view.viewId);
      for (final entry in result.path) {
        final t = entry.target;
        if (t is RenderParagraph) {
          final text = t.text.toPlainText().trim();
          if (text.isNotEmpty) {
            out.add('text "${text.substring(0, math.min(30, text.length))}"');
          }
        } else if (t is RenderEditable) {
          out.add('a text field');
        } else if (t is RenderViewportBase) {
          out.add('a ${t.axis == Axis.vertical ? '' : 'sideways '}list');
        } else if (t is RenderCustomPaint &&
            t.foregroundPainter is ScrollbarPainter) {
          out.add('a scrollbar');
        }
      }
    }
  }
  return out;
}
