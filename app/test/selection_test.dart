import 'dart:io';

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/models.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/copyable.dart';
import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What is there to be read can be copied - a lesson's text, a chapter, a
/// word's page - and what is there to be pressed cannot: the lists of lessons
/// and chapters, buttons, tiles.
///
/// Copying is checked by what reaches the clipboard, on a phone and on a
/// desktop alike, because the two select in different ways: a long press and
/// then Copy, or a drag and then Ctrl+C (⌘C on a Mac).
void main() {
  /// What the app put on the clipboard during [body].
  Future<String?> clipboardAfter(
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

  /// Lets a second of frames go by. pumpAndSettle waits for everything to be
  /// still, and a word page is never still in a test: it spins while its
  /// dictionary files load, which they do not on the test's clock.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Tries to select the word [finder] starts with and copy it, the way the
  /// platform does; returns what was copied, or null when nothing was.
  Future<String?> tryCopy(WidgetTester tester, Finder finder,
      {required bool mobile, required bool apple}) async {
    final box = tester.getRect(finder);
    final at = Offset(box.left + 8, box.center.dy);
    final copied = await clipboardAfter(tester, () async {
      if (mobile) {
        final press = await tester.startGesture(at);
        await tester.pump(const Duration(milliseconds: 700));
        await press.up();
        await settle(tester);
        final copy = find.text('Copy');
        if (copy.evaluate().isNotEmpty) await tester.tap(copy);
      } else {
        final drag =
            await tester.startGesture(at, kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 100));
        await drag.moveTo(Offset(box.right - 2, box.center.dy));
        await tester.pump(const Duration(milliseconds: 100));
        await drag.up();
        await settle(tester);
        final key = apple
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft;
        await tester.sendKeyDownEvent(key);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(key);
      }
      await settle(tester);
    });
    // leave nothing selected for the next try
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(1, 1));
    await settle(tester);
    return copied;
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

  /// The text on the page in front: not on a page it was pushed over, not
  /// on a tab that is kept but hidden.
  Finder shown(String contains) =>
      find.textContaining(contains, findRichText: true).hitTestable().first;

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  for (final platform in TargetPlatform.values) {
    final mobile = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    final apple = platform == TargetPlatform.macOS;

    testWidgets('text that is read copies, lists do not, on $platform',
        (tester) async {
      // reset inside the body: the framework checks this before a tearDown
      // would run, and reports the leftover instead of what the test found
      debugDefaultTargetPlatformOverride = platform;
      try {
        await pumpApp(tester);
        Future<String?> copy(Finder f) =>
            tryCopy(tester, f, mobile: mobile, apple: apple);

        // what is pressed does not copy: its own words never reach the
        // clipboard (Ctrl+C on a desktop still copies an earlier selection)
        Future<void> notCopied(Finder f, String label) async =>
            expect(await copy(f) ?? '', isNot(contains(label)));

        // the lessons list is for choosing one
        await notCopied(shown('The base form'), 'base form');

        // a lesson's own text copies
        await tester.tap(shown('The base form'));
        await tester.pumpAndSettle();
        await tester.tap(shown('Read'));
        await tester.pumpAndSettle();
        expect(await copy(shown('verb')), isNotEmpty);
        await back(tester);
        await back(tester);

        // the book's contents are for finding a chapter...
        await tester.tap(find.byIcon(Icons.auto_stories_outlined));
        await tester.pumpAndSettle();
        await notCopied(shown('What Phonetics Is'), 'What Phonetics');
        // ...and the chapter itself copies, while its buttons do not
        await tester.tap(shown('What Phonetics Is'));
        await tester.pumpAndSettle();
        expect(await copy(shown('phonetics')), isNotEmpty);
        final button = find.byType(OutlinedButton).first;
        final label = tester
            .widget<Text>(
                find.descendant(of: button, matching: find.byType(Text)))
            .data!;
        await notCopied(button, label);
        await back(tester);

        // a word's page copies
        await tester.tap(find.byIcon(Icons.style_outlined));
        await tester.pumpAndSettle();
        await tester.tap(shown('A1'));
        await tester.pumpAndSettle();
        // the first word of the list - past the To learn / Known / All
        // filters, the sort and filter chips, and the row's number
        final word = find
            .descendant(
                of: find.descendant(
                    of: find.byKey(const ValueKey('word-list')),
                    matching: find.byType(InkWell)),
                matching: find.byType(Text))
            .hitTestable()
            .evaluate()
            .map((e) => find.byWidget(e.widget))
            .firstWhere((f) {
          final t = tester.widget<Text>(f).data ?? '';
          return RegExp(r'^[A-Za-z]').hasMatch(t) &&
              !const {'To learn', 'Known', 'All'}.contains(t);
        });
        final headword = (tester.widget<Text>(word).data ?? '').trim();
        await tester.tap(word);
        await settle(tester);
        // the headword in the page, not the same word in the app bar
        expect(
            await copy(find
                .descendant(
                    of: find.byType(Copyable),
                    matching: find.textContaining(headword))
                .hitTestable()
                .first),
            isNotEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  test('lists are not Copyable, and what is read is', () {
    // A screen for choosing - lessons, chapters, words, settings - would only
    // select its labels; the screens that show text to read must offer it.
    String src(String f) => File('lib/$f').readAsStringSync();
    for (final list in [
      'screens/lessons_screen.dart',
      'screens/words_screen.dart',
      'screens/word_list_screen.dart',
      'screens/settings_screen.dart',
      'screens/lesson_home_screen.dart',
      'screens/home_screen.dart',
    ]) {
      expect(src(list), isNot(contains('Copyable(')), reason: list);
    }
    for (final read in [
      'markdown_style.dart', // ReadingView: the book, the guides, lessons
      'screens/lesson_detail_screen.dart', // the course lessons' HTML
      'screens/word_detail_screen.dart',
      'widgets/sentence_exercise.dart', // the sentence to build
    ]) {
      expect(src(read), contains('Copyable('), reason: read);
    }
  });

  // The two packages that draw the longest texts in the app have to take part
  // in a selection, or the lesson pages and the book would be the only places
  // a learner cannot copy from.
  testWidgets('the HTML of a lesson takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Copyable(
          child:
              HtmlWidget('<p>The verb <b>to be</b> has its own pattern.</p>'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        await tryCopy(
            tester, find.textContaining('pattern', findRichText: true),
            mobile: true, apple: false),
        isNotEmpty);
  });

  testWidgets('the Markdown of the book takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Copyable(child: MarkdownBody(data: 'A sentence from the book.')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        await tryCopy(
            tester, find.textContaining('sentence', findRichText: true),
            mobile: true, apple: false),
        isNotEmpty);
  });

  testWidgets('a practice tile is tapped, never selected', (tester) async {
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
    Future<void> fresh() => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SentenceExercise(
              key: UniqueKey(),
              item: item,
              lang: 'en',
              onResult: (correct, answer, tiles) => given = answer,
            ),
          ),
        ));
    await fresh();
    // the sentence to build can be copied
    expect(
        await tryCopy(tester, find.text('Ты понял?'),
            mobile: true, apple: false),
        isNotEmpty);
    // the tiles answer taps
    for (final word in ['did', 'you', 'understand']) {
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(given, 'did you understand');
    // and a long press on a tile copies nothing: with nothing to select it
    // is just a press, and the tile goes into the answer
    await fresh();
    expect(await tryCopy(tester, find.text('does'), mobile: true, apple: false),
        isNull);
  });
}
