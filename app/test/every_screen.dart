import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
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
