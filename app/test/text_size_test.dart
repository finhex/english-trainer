import 'dart:math' as math;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/chosen_size.dart';
import 'package:english_trainer/widgets/size_slider.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart' show loadRealFonts;

/// The text size chosen in Settings reaches the whole app, on any screen.
///
/// On a computer the screen's title, the tabs and the icons stayed small as
/// the text grew - Flutter holds a title to 134% and a tab's name to 130%,
/// and an icon at its own size - and 200% was the most there was, still too
/// small on a laptop's 1080p screen. Now they grow with the text, as large
/// as the window allows: 200% in a phone's width, 300% from 600 pixels,
/// 400% from 1200; the title bar and the tabs as far as leaves the page
/// most of the window. From a phone at its smallest text to an 8K screen.
void main() {
  late ContentRepository content;
  late VocabRepository vocab;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    await PolishPack.load();
    content = await ContentRepository.load();
    vocab = await VocabRepository.load();
  });

  for (final (name, size, dpr, chosen) in [
    ('a phone', const Size(411, 860), 2.625, 2.0),
    ('a phone, the text at its smallest', const Size(360, 740), 3.0, 0.8),
    ('a phone on its side', const Size(860, 411), 2.625, 3.0),
    (
      'a 1080p laptop, the window as large as it goes',
      const Size(1920, 998),
      1.0,
      4.0
    ),
    ('Linux\'s first window', const Size(1280, 720), 1.0, 4.0),
    ('a window narrowed to a phone\'s width', const Size(500, 800), 1.0, 4.0),
    ('4K with the system at 100%', const Size(3840, 2160), 1.0, 4.0),
    ('4K with the system at 200%', const Size(1920, 1080), 2.0, 3.0),
    ('8K with the system at 200%', const Size(3840, 2160), 2.0, 4.0),
  ]) {
    testWidgets('$name, ${(chosen * 100).round()}% chosen', (tester) async {
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final stores = (await tester.runAsync(() async {
        final s = (
          await ProgressStore.load(),
          await WordsStore.load(),
          await LocaleStore.load(),
          await TextScaleStore.load(),
          await ThemeStore.load(),
        );
        await DocReading.instance.load();
        await s.$4.setScale(chosen);
        return s;
      }))!;
      await tester.pumpWidget(EnglishTrainerApp(
        content: content,
        progress: stores.$1,
        vocab: vocab,
        wordsStore: stores.$2,
        locale: stores.$3,
        textScale: stores.$4,
        theme: stores.$5,
      ));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // the size as chosen - or, in a narrower window, as large as it allows
      final text = math.min(chosen, TextScaleStore.maxFor(size.width));
      final bars = barScaleFor(text, size.height);
      final settings = find.byType(Scaffold).last;
      expect(MediaQuery.textScalerOf(tester.element(settings)).scale(1),
          closeTo(text, 1e-9),
          reason: 'the text at the size chosen');
      expect(stores.$4.scale, chosen,
          reason: 'the size chosen is kept for a wider window');

      // the screen's title at it - not held at 134% - as far as the bars
      // may grow
      final title = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.byType(AppBar).last, matching: find.text('Settings')));
      expect(title.textScaler.scale(1),
          closeTo(math.min(text, math.max(1.34, bars)), 1e-9),
          reason: 'the title');

      // the tabs as large as the bars, or as lets their names fit their
      // tabs: on a computer, the bars' size - and Material's 14 pixels above
      // and below them, not those grown too (30 empty pixels each at 200%)
      final tabs = tester.getRect(find.byType(NavigationBar));
      expect(tabs.height, lessThanOrEqualTo(52 * bars + 28 + 0.5));
      if (size.width >= 1200) {
        expect(tabs.height, closeTo(52 * bars + 28, 0.5), reason: 'the tabs');
      }
      final icon = tester.getRect(find.byIcon(Icons.menu_book_outlined));
      final name = tester.getRect(find.text('Lessons'));
      expect(tabs.bottom - name.bottom, closeTo(14, 1),
          reason: 'the space under the tabs');
      expect(icon.top - tabs.top, lessThanOrEqualTo(14 + 4 * bars + 1),
          reason: 'the space above the tabs');
      // ...and every tab's name inside its tab, whole
      for (final label in ['Lessons', 'Vocabulary', 'Book', 'Docs']) {
        final r = tester.getRect(find.text(label));
        expect(r.width, lessThanOrEqualTo(tabs.width / 5 + 0.5), reason: label);
      }

      // the title bar and the tabs leave the page most of the window
      final bar = tester.getRect(find.byType(AppBar).last);
      expect(bar.height + tabs.height,
          lessThanOrEqualTo(math.max(136.5, 0.3 * size.height)),
          reason: 'bars ${bar.height} + ${tabs.height} in ${size.height}');
      // ...and are never smaller than Material's own
      expect(bar.height, greaterThanOrEqualTo(kToolbarHeight - 0.5));
      expect(tabs.height, greaterThanOrEqualTo(80 * math.min(1, bars) - 25));

      // the icons with the text, up to twice their size
      expect(tester.getSize(find.byIcon(Icons.language)).width,
          closeTo(24 * iconScaleFor(text), 0.5),
          reason: 'an icon');

      // the size control as far as the window allows, at the size as it is
      // (the text size's, not the speech volume's below it)
      final slider = tester.widget<Slider>(find.descendant(
          of: find.byWidgetPredicate((w) => w is SizeSlider && w.name == 'size',
              skipOffstage: false),
          matching: find.byType(Slider, skipOffstage: false)));
      expect(slider.max, TextScaleStore.maxFor(size.width));
      expect(slider.value, closeTo(text, 1e-9));
    });
  }
}
