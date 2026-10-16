import 'dart:io';
import 'dart:math' as math;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No word is broken across two lines, on any screen, at a large text size
/// on a phone.
///
/// Flutter breaks a word that is wider than its line where the line ends,
/// and at a large text size a long word in a small place is: the tabs read
/// "Vocabular / y" and "Настройк / и", and so did level names, lesson
/// titles, the reader's buttons, the theme's name in Settings and table
/// columns. A word now wraps whole, or its text gets a little smaller. Every
/// screen is visited in the guides' and the system's real fonts - the test
/// font draws every letter an em wide, twice a real one - and every word on
/// it must sit on one line, except one wider than a whole line of the
/// screen, which nothing can fit.
void main() {
  for (final (lang, scale, width) in [
    ('ru', 2.0, 360.0),
    ('pl', 2.0, 360.0),
    ('en', 1.5, 360.0),
    ('en', 2.0, 411.0),
  ]) {
    testWidgets(
        'every word whole: $lang, text at ${(scale * 100).round()}%, '
        'a ${width.round()}-pixel phone', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(_loadFonts);
      DocPages.forget();
      final loaded = (await tester.runAsync(() async {
        await PolishPack.load();
        final l = [
          await ContentRepository.load(),
          await ProgressStore.load(),
          await VocabRepository.load(),
          await WordsStore.load(),
          await LocaleStore.load(),
          await TextScaleStore.load(),
          await ThemeStore.load(),
        ];
        await DocReading.instance.load();
        await (l[5] as TextScaleStore).setScale(scale);
        await (l[4] as LocaleStore).setLang(lang);
        return l;
      }))!;
      await tester.pumpWidget(EnglishTrainerApp(
        content: loaded[0] as ContentRepository,
        progress: loaded[1] as ProgressStore,
        vocab: loaded[2] as VocabRepository,
        wordsStore: loaded[3] as WordsStore,
        locale: loaded[4] as LocaleStore,
        textScale: loaded[5] as TextScaleStore,
        theme: loaded[6] as ThemeStore,
      ));

      Future<void> settle() async {
        for (var i = 0; i < 60; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 50));
          if (i > 4 &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              !tester.binding.hasScheduledFrame) {
            break;
          }
        }
      }

      final broken = <String, Set<String>>{};
      // the screen, and its longest list scrolled through
      Future<void> check(String screen) async {
        void look() {
          final b = _brokenWords(tester);
          if (b.isNotEmpty) (broken[screen] ??= {}).addAll(b);
        }

        look();
        final lists = find
            .byType(Scrollable)
            .hitTestable()
            .evaluate()
            .map((e) => ((e as StatefulElement).state as ScrollableState))
            .map((s) => s.position)
            .where((p) => p.axis == Axis.vertical)
            .toList()
          ..sort((a, b) => b.maxScrollExtent.compareTo(a.maxScrollExtent));
        if (lists.isEmpty) return;
        final p = lists.first;
        final steps = math.min(12, (p.maxScrollExtent / 500).ceil());
        for (var i = 1; i <= steps; i++) {
          p.jumpTo(p.maxScrollExtent * i / steps);
          await tester.pump();
          await settle();
          look();
        }
        p.jumpTo(0);
        await tester.pump();
      }

      Future<bool> open(Finder f) async {
        if (f.evaluate().isEmpty) return false;
        await tester.ensureVisible(f.first);
        await tester.tap(f.first, warnIfMissed: false);
        await tester.pump();
        await settle();
        return true;
      }

      Future<void> back() async {
        await tester.tap(find.byType(BackButton).hitTestable().first);
        await tester.pump();
        await settle();
      }

      Finder kind(String name) =>
          find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
      Finder row(int i) => find
          .descendant(
              of: find.byType(Scrollable), matching: find.byType(InkWell))
          .hitTestable()
          .at(i);

      await settle();
      await check('the Lessons tab');
      expect(await open(find.byType(ListTile)), isTrue);
      await check('a lesson');
      expect(await open(kind('_BigCard')), isTrue);
      await check("a lesson's text");
      await back();
      final practices = kind('_PracticeCard').evaluate().length;
      for (var i = 0; i < practices; i++) {
        await open(kind('_PracticeCard').at(i));
        await check('a practice');
        await back();
      }
      await back();

      await open(find.byIcon(Icons.style_outlined));
      await check('the Vocabulary tab');
      expect(await open(find.textContaining('A1')), isTrue);
      await check('a level of words');
      expect(await open(find.byIcon(Icons.chevron_right)), isTrue);
      await check('a word');
      for (final tab in ['Cambridge', 'Diki', 'WooordHunt', 'YaDictionary']) {
        if (await open(find.widgetWithText(ChoiceChip, tab))) {
          await check('a word: $tab');
        }
      }
      await back();
      await back();

      await open(find.byIcon(Icons.auto_stories_outlined));
      await check('the Book tab');
      expect(await open(row(2)), isTrue);
      await check('a chapter');
      await back();

      await open(find.byIcon(Icons.description_outlined));
      await check('the Docs tab');
      expect(await open(row(2)), isTrue);
      await check('a guide');
      expect(await open(find.byIcon(Icons.text_fields)), isTrue);
      await check("a guide's reading options");
      await tester.tapAt(const Offset(10, 10)); // closed
      await settle();
      await tester.runAsync(() => DocReading.instance.setPlain(true));
      await settle();
      await check('a guide as plain text');
      await tester.runAsync(() => DocReading.instance.setPlain(false));
      await back();

      await open(find.byIcon(Icons.settings_outlined));
      await check('the Settings tab');
      expect(await open(find.byIcon(Icons.language)), isTrue);
      await check('the languages');

      expect(broken, isEmpty,
          reason: broken.entries
              .map((e) => '${e.key}:\n  ${e.value.take(8).join('\n  ')}')
              .join('\n'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

/// The fonts the app is drawn in: the system's - Roboto from Flutter's own
/// copy, standing in under each platform's name - and the guides' bundled
/// ones.
Future<void> _loadFonts() async {
  final sdk = '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/'
      'material_fonts';
  ByteData bytes(String path) =>
      ByteData.view(File(path).readAsBytesSync().buffer);
  final roboto = [
    for (final style in [
      'Regular',
      'Medium',
      'Bold',
      'Italic',
      'MediumItalic',
      'BoldItalic'
    ])
      if (File('$sdk/Roboto-$style.ttf').existsSync()) '$sdk/Roboto-$style.ttf'
  ];
  for (final name in [
    'Roboto',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.AppleSystemUIFont',
    'Segoe UI',
  ]) {
    final loader = FontLoader(name);
    for (final path in roboto) {
      loader.addFont(Future.value(bytes(path)));
    }
    await loader.load();
  }
  for (final (name, files) in [
    ('Golos Text', ['GolosText-wght.ttf']),
    ('Bitter', ['Bitter-wght.ttf', 'Bitter-Italic-wght.ttf']),
    (
      'JetBrains Mono',
      ['JetBrainsMono-wght.ttf', 'JetBrainsMono-Italic-wght.ttf']
    ),
    ('monospace', ['JetBrainsMono-wght.ttf']),
    ('Doc Symbols', ['DocSymbols.ttf']),
    ('Doc Math', ['DocMath.ttf']),
  ]) {
    final loader = FontLoader(name);
    for (final file in files) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
}

/// The words on screen drawn across two lines, and where.
Set<String> _brokenWords(WidgetTester tester) {
  final out = <String>{};
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  // on screen: hit at some point of its visible part - not under the page
  // on top, nor in a tab that is not showing
  bool seen(RenderParagraph p) {
    final r =
        MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size)
            .intersect(screen);
    if (r.isEmpty || r.width < 1 || r.height < 1) return false;
    for (final at in [
      r.center,
      r.topCenter + const Offset(0, 4),
      r.bottomCenter - const Offset(0, 4)
    ]) {
      final result = HitTestResult();
      tester.binding.hitTestInView(result, at, view.viewId);
      if (result.path.any((e) => e.target == p)) return true;
    }
    return false;
  }

  final word = RegExp(r"[\p{L}\p{N}'’]{2,}", unicode: true);
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize && seen(o)) {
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
        // a word wider than a whole line of the screen breaks: nothing fits it
        final wide = boxes.fold(0.0, (a, b) => a + b.right - b.left);
        if (wide > o.size.width && o.size.width >= screen.width - 72) continue;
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
