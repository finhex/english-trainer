import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/models.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/selectable_page.dart';
import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:english_trainer/words_store.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Text anywhere in the app can be selected and copied.
///
/// Copying is checked by what reaches the clipboard, not by the menu
/// appearing, and on a phone and on a desktop alike, because the two select
/// in different ways: a long press and then Copy, or a drag and then Ctrl+C.
void main() {
  /// What the app put on the clipboard during [body].
  Future<String?> copied(
      WidgetTester tester, Future<void> Function() body) async {
    String? text;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        text = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    await body();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    return text;
  }

  /// Selects the word [finder] starts with and copies it, the way the
  /// platform in hand does it.
  Future<String?> selectAndCopy(WidgetTester tester, Finder finder,
      {required bool mobile, bool apple = false}) async {
    final box = tester.getRect(finder);
    final at = Offset(box.left + 8, box.center.dy);
    return copied(tester, () async {
      if (mobile) {
        final press = await tester.startGesture(at);
        await tester.pump(const Duration(milliseconds: 700));
        await press.up();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy'));
      } else {
        final drag =
            await tester.startGesture(at, kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 100));
        await drag.moveTo(Offset(box.right - 2, box.center.dy));
        await tester.pump(const Duration(milliseconds: 100));
        await drag.up();
        await tester.pumpAndSettle();
        // ⌘C on a Mac, Ctrl+C everywhere else
        final copyKey = apple
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft;
        await tester.sendKeyDownEvent(copyKey);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(copyKey);
      }
      await tester.pumpAndSettle();
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1100, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final loaded = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await ContentRepository.load(),
        await ProgressStore.load(),
        await VocabRepository.load(),
        await WordsStore.load(),
        await LocaleStore.load(),
        await TextScaleStore.load(),
        await ThemeStore.load(),
      ];
    });
    await tester.pumpWidget(EnglishTrainerApp(
      content: loaded![0] as ContentRepository,
      progress: loaded[1] as ProgressStore,
      vocab: loaded[2] as VocabRepository,
      wordsStore: loaded[3] as WordsStore,
      locale: loaded[4] as LocaleStore,
      textScale: loaded[5] as TextScaleStore,
      theme: loaded[6] as ThemeStore,
    ));
    await tester.pumpAndSettle();
  }

  /// The text on the page in front, not on the one it was pushed over.
  Finder onTop(String contains) => find
      .descendant(
          of: find.byType(SelectablePage).last,
          matching: find.textContaining(contains, findRichText: true))
      .first;

  for (final platform in TargetPlatform.values) {
    final mobile = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    final apple = platform == TargetPlatform.macOS;

    testWidgets('a lesson, its text and a word page copy on $platform',
        (tester) async {
      // reset inside the body: the framework checks this before a tearDown
      // would run, and reports the leftover instead of what the test found
      debugDefaultTargetPlatformOverride = platform;
      try {
        await pumpApp(tester);

        // the lessons list
        expect(
            await selectAndCopy(tester, onTop('The base form'),
                mobile: mobile, apple: apple),
            contains('The'));

        // the lesson's own screen, and the lesson text itself - which is HTML,
        // drawn by another package
        await tester.tap(find.textContaining('The base form').first);
        await tester.pumpAndSettle();
        expect(
            await selectAndCopy(tester, onTop('Read'),
                mobile: mobile, apple: apple),
            isNotEmpty);
        await tester.tap(find.textContaining('Read').first);
        await tester.pumpAndSettle();
        expect(
            await selectAndCopy(tester, onTop('verb'),
                mobile: mobile, apple: apple),
            isNotEmpty);

        // back to the list, then over to the vocabulary
        for (var i = 0; i < 2; i++) {
          Navigator.of(tester.element(find.byType(SelectablePage).last)).pop();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byIcon(Icons.style_outlined));
        await tester.pumpAndSettle();
        expect(
            await selectAndCopy(tester, onTop('A1'),
                mobile: mobile, apple: apple),
            isNotEmpty);

        // and the book
        await tester.tap(find.byIcon(Icons.auto_stories_outlined));
        await tester.pumpAndSettle();
        expect(
            await selectAndCopy(tester, onTop('PHONETICS'),
                mobile: mobile, apple: apple),
            isNotEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  test('every screen is a SelectablePage', () {
    // A screen that forgets it is a screen whose text cannot be copied, and
    // only using it would say so. The shell that holds the four tabs is the
    // exception: each tab is a SelectablePage of its own, and nesting them
    // would put two selections over the same words.
    final missing = [
      for (final f in Directory('lib/screens').listSync().whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.endsWith('home_screen.dart') &&
            !f.readAsStringSync().contains('SelectablePage'))
          f.uri.pathSegments.last
    ];
    expect(missing, isEmpty);
  });

  // The two packages that draw the longest texts in the app have to take part
  // in a selection, or the lesson pages and the book would be the only places
  // a learner cannot copy from.
  testWidgets('the HTML of a lesson takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SelectablePage(
        child: Scaffold(
          body: HtmlWidget('<p>The verb <b>to be</b> has its own pattern.</p>'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        await selectAndCopy(
            tester, find.textContaining('pattern', findRichText: true),
            mobile: true),
        isNotEmpty);
  });

  testWidgets('the Markdown of the book takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SelectablePage(
        child: Scaffold(body: MarkdownBody(data: 'A sentence from the book.')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        await selectAndCopy(
            tester, find.textContaining('sentence', findRichText: true),
            mobile: true),
        isNotEmpty);
  });

  testWidgets('a practice tile is still tapped, not selected', (tester) async {
    var given = '';
    final item = PracticeItem(
      type: 'sentence',
      prompt: 'Ты понял?',
      answer: 'did you understand?',
      tokens: const ['did', 'you', 'understand'],
      distractors: const [],
      slots: const [
        ['did'],
        ['you'],
        ['understand'],
      ],
      rows: const [
        ['did', 'does'],
        ['you', 'he'],
        ['understand', 'understood'],
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: SelectablePage(
        child: Scaffold(
          body: SentenceExercise(
            item: item,
            lang: 'en',
            onResult: (correct, answer, tiles) => given = answer,
          ),
        ),
      ),
    ));
    for (final word in ['did', 'you', 'understand']) {
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(given, 'did you understand');
  });
}
