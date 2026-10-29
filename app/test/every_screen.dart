import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/markdown_style.dart' show HScroll;
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/strings.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens the app - in [lang], its text at [scale] - and goes to every screen
/// it has, a reset's yes-or-no question among them, and calls [look] on each:
/// at its top, and at each step down its longest list. The app is drawn in
/// real fonts (the test font draws every letter an em wide, twice a real
/// one), on whatever screen the test has set up.
Future<void> everyScreen(WidgetTester tester,
    {required String lang,
    required double scale,
    required FutureOr<void> Function(String screen) look,
    bool dark = false,
    GlobalKey? boundary}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.runAsync(loadRealFonts);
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
    await (l[6] as ThemeStore).setMode(dark ? 'dark' : 'light');
    return l;
  }))!;
  // a boundary round the app, for a picture of it
  Widget framed(Widget app) =>
      boundary == null ? app : RepaintBoundary(key: boundary, child: app);
  await tester.pumpWidget(framed(EnglishTrainerApp(
    content: loaded[0] as ContentRepository,
    progress: loaded[1] as ProgressStore,
    vocab: loaded[2] as VocabRepository,
    wordsStore: loaded[3] as WordsStore,
    locale: loaded[4] as LocaleStore,
    textScale: loaded[5] as TextScaleStore,
    theme: loaded[6] as ThemeStore,
  )));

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

  Future<void> check(String screen) async {
    await look(screen);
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
      await look(screen);
    }
    p.jumpTo(0);
    await tester.pump();
  }

  Future<bool> open(Finder f) async {
    if (f.evaluate().isEmpty) return false;
    await tester.ensureVisible(f.first);
    await tester.pump(); // where the scroll put it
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

  // a word of a word list, scrolled to if none is on screen - on a phone on
  // its side the search and filters take half its height
  Future<bool> openWord() async {
    // a word's row on screen, one that can be tapped - not one only built
    // below it - in its middle: the chevron at its end is under the side
    // scrollbar
    final words = find
        .descendant(
            of: find.byKey(const ValueKey('word-list')),
            matching: find.byType(InkWell))
        .hitTestable();
    // the list the words are in (not the search and filters over it)
    final list = find.descendant(
        of: find.byKey(const ValueKey('word-list')),
        matching: find.byType(Scrollable));
    if (list.evaluate().isEmpty) return false;
    for (var i = 0; i < 40 && words.evaluate().isEmpty; i++) {
      await tester.drag(list.first, const Offset(0, -120));
      await tester.pump();
    }
    await settle();
    return open(words);
  }

  Finder kind(String name) =>
      find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
  // a row of a list on screen: the i-th, or the last there is room for -
  // or, where a text so large leaves no row wholly in view, the i-th of the
  // list on screen, to be scrolled to
  Finder row(int i) {
    var rows = find
        .descendant(of: find.byType(Scrollable), matching: find.byType(InkWell))
        .hitTestable();
    if (rows.evaluate().isEmpty) {
      rows = find.descendant(
          of: find.byType(Scrollable).hitTestable(),
          matching: find.byType(InkWell),
          skipOffstage: false);
    }
    return rows.at(math.min(i, rows.evaluate().length - 1));
  }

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
  // a word with related words - the first, "a", has none - searched for
  await tester.enterText(find.byType(TextField), 'happy');
  await settle();
  expect(await openWord(), isTrue);
  await check('a word');
  // (further down the page, out of view on a phone on its side: scrolled to)
  for (final tab in ['Cambridge', 'Diki', 'WooordHunt', 'YaDictionary']) {
    if (await open(find.widgetWithText(ChoiceChip, tab, skipOffstage: false))) {
      await check('a word: $tab');
    }
  }
  // its related words: a row of them, a list to sort and filter, a word
  final related = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('related-'),
      skipOffstage: false);
  expect(await open(related), isTrue);
  await check('related words');
  expect(await open(find.byKey(const ValueKey('sort-menu'))), isTrue);
  await check('related words: the sort menu');
  // closed as a key does: a tap in the corner is the system's buttons'
  // strip on a phone on its side, outside the app and its menu
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pump();
  await settle();
  expect(await openWord(), isTrue);
  await check('a related word');
  // Back: the word it started from - the list between is not kept
  await back();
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
  // closed: a tap on the dark of the page above it
  await tester.tapAt(Offset(
      tester.view.physicalSize.width / tester.view.devicePixelRatio / 2, 20));
  await settle();
  await tester.runAsync(() => DocReading.instance.setPlain(true));
  await settle();
  await check('a guide as plain text');
  await tester.runAsync(() => DocReading.instance.setPlain(false));
  await back();

  await open(find.byIcon(Icons.settings_outlined));
  await check('the Settings tab');
  // a reset asks first: yes or no
  expect(
      await open(find.byIcon(Icons.restart_alt, skipOffstage: false)), isTrue);
  await check('a reset question');
  expect(await open(find.text(tr(lang, 'no'))), isTrue);
  expect(await open(find.byIcon(Icons.language, skipOffstage: false)), isTrue);
  await check('the languages');
}

/// Whether [box] is on screen: hit at some point of what shows of it - not
/// under the page on top, nor in a tab that is not showing.
bool onScreen(WidgetTester tester, RenderBox box) {
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final r = MatrixUtils.transformRect(
          box.getTransformTo(null), Offset.zero & box.size)
      .intersect(screen);
  if (r.isEmpty || r.width < 1 || r.height < 1) return false;
  for (final at in [
    r.center,
    r.topCenter + const Offset(0, 4),
    r.bottomCenter - const Offset(0, 4)
  ]) {
    final result = HitTestResult();
    tester.binding.hitTestInView(result, at, view.viewId);
    if (result.path.any((e) => e.target == box)) return true;
  }
  return false;
}

/// The fonts the app is drawn in: the system's - Roboto from Flutter's own
/// copy, standing in under each platform's name - and the guides' bundled
/// ones.
Future<void> loadRealFonts() async {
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

/// A sideways scrollbar inside another's scrolling area, on screen: a guide's
/// table card scrolled sideways, and the table in it - a little wider than
/// the card's area - had a scrollbar of its own, a bar the card's width that
/// hardly moved, over the card's own one under it.
Set<String> nestedScrollbars(WidgetTester tester) {
  final out = <String>{};
  for (final e in find.byKey(const ValueKey('hscroll-bar')).evaluate()) {
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !onScreen(tester, box)) continue;
    var outer = 0;
    e.visitAncestorElements((a) {
      if (a.widget is HScroll) outer++;
      return true;
    });
    if (outer > 1) {
      final r = MatrixUtils.transformRect(
          box.getTransformTo(null), Offset.zero & box.size);
      out.add('a scrollbar inside a scrolled area at ${r.top.round()}');
    }
  }
  // any sideways scrolling that can move inside another's
  for (final e in find.byType(Scrollable).evaluate()) {
    final st = (e as StatefulElement).state as ScrollableState;
    // one with nothing to scroll is no scrollbar: the HTML renderer wraps
    // a table cell's blocks so, and they never move
    if (st.position.axis != Axis.horizontal ||
        st.position.maxScrollExtent <= 0.5) {
      continue;
    }
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !onScreen(tester, box)) continue;
    var outer = false;
    e.visitAncestorElements((a) {
      if (a is StatefulElement &&
          a.state is ScrollableState &&
          (a.state as ScrollableState).position.axis == Axis.horizontal) {
        outer = true;
        return false;
      }
      return true;
    });
    if (outer) {
      final r = MatrixUtils.transformRect(
          box.getTransformTo(null), Offset.zero & box.size);
      out.add('sideways scrolling inside sideways scrolling at '
          '${r.top.round()}');
    }
  }
  return out;
}

/// Text in a title bar on screen drawn against the bar's edges or past them:
/// a title of two lines - a lesson's name and "Lesson 2" - in the height of
/// a bar for one filled it to the pixel here, and with a system font's
/// taller lines its name was cut off at the top.
Set<String> cutTitles(WidgetTester tester) {
  final out = <String>{};
  for (final e in find.byType(AppBar).evaluate()) {
    final bar = e.renderObject;
    if (bar is! RenderBox || !bar.hasSize || !onScreen(tester, bar)) continue;
    final edges = MatrixUtils.transformRect(
        bar.getTransformTo(null), Offset.zero & bar.size);
    void visit(RenderObject o) {
      if (o is RenderParagraph && o.hasSize) {
        final r = MatrixUtils.transformRect(
            o.getTransformTo(null), Offset.zero & o.size);
        // a bar keeps 12 pixels or more above and below its title
        if (r.top < edges.top + 4 || r.bottom > edges.bottom - 4) {
          out.add('"${o.text.toPlainText()}" at ${r.top.round()}-'
              '${r.bottom.round()} in a bar at ${edges.top.round()}-'
              '${edges.bottom.round()}');
        }
      }
      o.visitChildren(visit);
    }

    bar.visitChildren(visit);
  }
  return out;
}

/// The words on screen drawn across two lines, and where.
Set<String> brokenWords(WidgetTester tester) {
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

/// Text on screen drawn past its own box, over what is beside it: a word
/// list's numbers had a box for three figures, and "18390" at 150% ran
/// into its word. A text that wraps, or ends in "…", stays in its box.
Set<String> overflowingTexts(WidgetTester tester) {
  final out = <String>{};
  void visit(RenderObject o) {
    if (o is RenderParagraph &&
        o.hasSize &&
        !o.softWrap &&
        o.overflow == TextOverflow.visible &&
        onScreen(tester, o)) {
      final need = o.getMaxIntrinsicWidth(double.infinity);
      if (need > o.size.width + 0.5) {
        out.add('"${o.text.toPlainText()}" needs ${need.round()} pixels, '
            'in ${o.size.width.round()}');
      }
    }
    o.visitChildren(visit);
  }

  for (final v in tester.binding.renderViews) {
    visit(v);
  }
  return out;
}

/// A list's numbers and bullets on screen drawn over more than one line:
/// in the column it had, a "3." at 200% fell apart into "3" and "." and a
/// "10." into three lines.
Set<String> brokenMarks(WidgetTester tester) {
  final out = <String>{};
  final mark = RegExp(r'^(\d+[.)]|\u2022)$');
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize && onScreen(tester, o)) {
      final text = o.text.toPlainText().trim();
      if (mark.hasMatch(text)) {
        final boxes = o.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length));
        for (var i = 1; i < boxes.length; i++) {
          if (boxes[i].top >= boxes[i - 1].bottom - 1) {
            out.add('"$text" over ${boxes.length} lines in a '
                '${o.size.width.round()}-pixel column');
            break;
          }
        }
      }
    }
    o.visitChildren(visit);
  }

  for (final v in tester.binding.renderViews) {
    visit(v);
  }
  return out;
}
