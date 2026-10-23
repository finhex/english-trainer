import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/models.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/practice_screen.dart';
import 'package:english_trainer/screens/lesson_detail_screen.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:english_trainer/screens/settings_screen.dart';
import 'package:english_trainer/screens/word_detail_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/tts_service.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/copyable.dart';
import 'package:english_trainer/widgets/size_slider.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The English the app teaches can be heard - when it is asked for, never
/// by itself: a practice's sentence from the speaker beside its result (as
/// it was built when it is right, the right one when it is not), the
/// reverse practice's English question from the speaker beside it, and any
/// text selected - in a lesson, a practice, a word's page, the book or a
/// guide - from Listen beside Copy, in the voice of its language. A tile
/// picked, an answer checked, a question coming up and the volume moved are
/// silent. As loud as the settings' speech volume, which is kept. (Under
/// `flutter test` nothing is spoken; what would have been is kept in
/// TtsService.spoken.)
void main() {
  test('a text is read in the voice of its language', () {
    expect(languageOf('Will you call?'), 'en-US');
    expect(languageOf('Ты позвонишь?'), 'ru-RU');
    // Polish by its own letters; without them it cannot be told from English
    expect(languageOf('Dziękuję bardzo'), 'pl-PL');
    // a Russian sentence with an English word in it is Russian
    expect(languageOf('Слово call значит «звонить»'), 'ru-RU');
  });

  testWidgets('Listen reads out what is selected', (tester) async {
    for (final (text, word, language) in [
      ('Will you call?', 'call', 'en-US'),
      ('Ты позвонишь?', 'позвонишь', 'ru-RU'),
    ]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: Copyable(child: Text(text, key: ValueKey(text)))))));
      // a long press on the word: it is selected, and the menu shows
      final box = tester.getRect(find.byKey(ValueKey(text)));
      final at = text.indexOf(word) + word.length / 2;
      await tester.longPressAt(
          Offset(box.left + box.width * at / text.length, box.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Listen'), findsOneWidget, reason: text);
      TtsService.spoken.clear();
      await tester.tap(find.text('Listen'));
      await tester.pumpAndSettle();
      expect(TtsService.spoken, [(word, language)], reason: text);
    }
  });

  testWidgets(
      'a right-click with nothing selected: no menu - not Listen alone; on a '
      'word selected: Copy and Listen', (tester) async {
    for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await tester.pumpWidget(const MaterialApp(
            home: Scaffold(
                body: Center(
                    child: Copyable(
                        child: Text('Will you call?', key: ValueKey('t')))))));
        final box = tester.getRect(find.byKey(const ValueKey('t')));
        // on "call", the third word
        final at = Offset(box.left + box.width * 11 / 14, box.center.dy);
        await tester.tapAt(at,
            buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.text('Listen'), findsNothing, reason: '$platform');
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing,
            reason: '$platform: nothing selected, no menu');

        // a double click selects the word; a right-click on it
        await tester.tapAt(at, kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(at, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        await tester.tapAt(at,
            buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.text('Copy'), findsOneWidget, reason: '$platform');
        expect(find.text('Listen'), findsOneWidget, reason: '$platform');
        TtsService.spoken.clear();
        await tester.tap(find.text('Listen'));
        await tester.pumpAndSettle();
        expect(TtsService.spoken, [('call', 'en-US')], reason: '$platform');
        await tester.pumpWidget(const SizedBox());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  testWidgets(
      'Listen wherever text can be selected: a lesson, a word\'s page, the '
      'book, a guide', (tester) async {
    final content = await openApp(tester);
    final lesson = content.courseLessons.first;
    final word = Provider.of<VocabRepository>(
            tester.element(find.byType(Navigator)),
            listen: false)
        .wordNamed('call')!;
    for (final (screen, what) in [
      (LessonDetailScreen(lessonId: lesson.id), 'a lesson\'s text'),
      (WordDetailScreen(word: word), 'a word\'s page'),
      (ChapterReaderScreen(chapters: content.bookOrder, index: 0), 'the book'),
      (ChapterReaderScreen(chapters: content.docsOrder, index: 0), 'a guide'),
    ]) {
      expect(await listens(tester, screen), isTrue, reason: what);
    }
  });

  testWidgets(
      'a practice says nothing by itself: its sentence and its question from '
      'their speakers', (tester) async {
    final content = await openApp(tester);
    final lesson = content.courseLessons.first;
    final pool = lesson.itemsOfType('sentence');
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(
            builder: (_) =>
                PracticeScreen(lessonId: lesson.id, type: 'sentence')));
    await tester.pumpAndSettle();

    // the question on screen, and its sentence built tile by tile - the
    // first word its right one, or [wrongFirst] a wrong one from its row -
    // and checked, all in silence
    Future<(PracticeItem, List<String>)> build(
        {required bool wrongFirst}) async {
      // the row of tiles [words], on screen
      Finder rowOf(List<String> words) => find.byWidgetPredicate((w) =>
          w is Wrap &&
          w.children.length == words.length &&
          listEquals([
            for (final e in find
                .descendant(of: find.byWidget(w), matching: find.byType(Text))
                .evaluate())
              (e.widget as Text).data
          ], words));
      // by its question and by its first two rows - all there are on screen:
      // two items can share a question, "Ты начнёшь?" being "will you
      // start?" and "will you begin?" with tiles of their own
      final item = pool.firstWhere((i) =>
          find
              .text(i.promptFor('en'), findRichText: true)
              .evaluate()
              .isNotEmpty &&
          i.rows.take(2).every((r) => rowOf(r).evaluate().isNotEmpty));
      final picked = <String>[];
      TtsService.spoken.clear();
      // the rows run in the sentence's order, and one the sentence does not
      // use - "did / do / will" in "she bought" - is left
      var next = 0;
      for (var s = 0; s < item.slots.length; s++) {
        final right = item.slots[s];
        var r = next;
        while (r < item.rows.length && !item.rows[r].any(right.contains)) {
          r++;
        }
        // a position that may be left out ("" among its answers) and has no
        // tile of its own: left
        if (r == item.rows.length) continue;
        next = r + 1;
        final word = s == 0 && wrongFirst
            ? item.rows[r].firstWhere((w) => !right.contains(w))
            : item.rows[r].firstWhere(right.contains);
        await tester.tap(find
            .descendant(of: rowOf(item.rows[r]), matching: find.text(word))
            .first);
        await tester.pump();
        picked.add(word);
      }
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();
      expect(TtsService.spoken, isEmpty,
          reason: 'tiles picked and the answer checked: nothing heard');
      return (item, picked);
    }

    // the speaker beside the result, pressed: what it reads
    Future<List<(String, String)>> speaker() async {
      await tester.tap(find.byKey(const ValueKey('speak-result')));
      await tester.pump();
      final heard = [...TtsService.spoken];
      TtsService.spoken.clear();
      return heard;
    }

    final (right, built) = await build(wrongFirst: false);
    expect(find.text('Correct', findRichText: true), findsWidgets,
        reason: '${built.join(' ')} for ${right.answer} (${right.slots})');
    // the speaker in one place however it went: right after the right
    // answer, shown when the learner's was right too
    final button = find.byKey(const ValueKey('speak-result'));
    Finder besideIt(String text) => find.descendant(
        of: find.ancestor(of: button, matching: find.byType(Row)).first,
        matching: find.text(text));
    expect(besideIt(right.answer), findsOneWidget,
        reason: 'built right: the speaker after the right answer');
    // as it was built: "she will do it" as well as "she will make it", and
    // never the answer's "make / do"
    expect(await speaker(),
        [('${PracticeItem.plain(built.join(' '))}${right.endMark}', 'en-US')],
        reason: 'built right: as it was built');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    final (wrong, _) = await build(wrongFirst: true);
    expect(besideIt(wrong.answer), findsOneWidget,
        reason: 'built wrong: the speaker after the right answer');
    expect(await speaker(), [(wrong.english, 'en-US')],
        reason: 'built wrong: the right one');

    // the reverse practice: its English question comes up in silence, and
    // is heard from the speaker beside it; its tiles - Russian - never
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    TtsService.spoken.clear();
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(
            builder: (_) =>
                PracticeScreen(lessonId: lesson.id, type: 'reverse')));
    await tester.pumpAndSettle();
    expect(TtsService.spoken, isEmpty, reason: 'the question comes up: silent');
    await tester.tap(find.byKey(const ValueKey('speak-prompt')));
    await tester.pump();
    expect(TtsService.spoken, hasLength(1), reason: 'the question, asked for');
    final (question, language) = TtsService.spoken.single;
    expect(language, 'en-US');
    expect(find.text(question, findRichText: true), findsWidgets);
    expect(pool.map((i) => i.english), contains(question),
        reason: 'the English sentence the item teaches');

    // answered - a tile, any - its speaker in the same place, after the
    // right answer, which is in the learner's own language: read in its voice
    TtsService.spoken.clear();
    await tester.tap(find
        .descendant(
            of: find.byWidgetPredicate(
                (w) => w is Wrap && w.alignment == WrapAlignment.center),
            matching: find.byType(Text))
        .first);
    await tester.pump();
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(TtsService.spoken, isEmpty, reason: 'checked: silent');
    final heard = await speaker();
    expect(heard, hasLength(1));
    final (answer, voice) = heard.single;
    expect(besideIt(answer), findsOneWidget,
        reason: 'the reverse practice: the speaker after the right answer');
    expect(voice, languageOf(answer));
    expect(voice, isNot('en-US'), reason: 'the answer is not the English');
  });

  testWidgets('Listen turned off in the settings: Copy alone, and kept so',
      (tester) async {
    final content = await openApp(tester);
    addTearDown(() => TtsService.shared.listenInMenu.value = true);
    expect(TtsService.shared.listenInMenu.value, isTrue,
        reason: 'on, until it is turned off');
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    await tester.pumpAndSettle();
    final box = find.byKey(const ValueKey('listen-in-menu'));
    await tester.ensureVisible(box);
    await tester.pumpAndSettle();
    Finder mark(IconData icon) =>
        find.descendant(of: box, matching: find.byIcon(icon));
    expect(mark(Icons.check_box), findsOneWidget, reason: 'checked');
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(mark(Icons.check_box_outline_blank), findsOneWidget,
        reason: 'not checked');
    expect(TtsService.shared.listenInMenu.value, isFalse);
    final prefs =
        (await tester.runAsync(() => SharedPreferences.getInstance()))!;
    expect(prefs.getBool('listen_in_menu'), isFalse);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);

    // a lesson's text selected: Copy, and no Listen beside it
    expect(
        await listens(tester,
            LessonDetailScreen(lessonId: content.courseLessons.first.id)),
        isFalse);

    // the app opened again: still off
    TtsService.shared.listenInMenu.value = true;
    await tester.runAsync(TtsService.shared.load);
    expect(TtsService.shared.listenInMenu.value, isFalse);
  });

  test('the volume reaches Linux\'s speech', () {
    String after(List<String> args, String flag) =>
        args[args.indexOf(flag) + 1];
    // 100%: as loud as it read before there was a choice - spd-say's +100
    // is the voice's own loudness, espeak-ng's 100
    final (spd, espeak) = linuxSpeech('Will you call?', 'en-US', 100);
    expect(after(spd, '--volume'), '100');
    expect(after(espeak, '-a'), '100');
    final (spdHalf, espeakHalf) = linuxSpeech('Ты позвонишь?', 'ru-RU', 50);
    expect(after(spdHalf, '--volume'), '0');
    expect(after(spdHalf, '--language'), 'ru');
    expect(after(espeakHalf, '-a'), '50');
    expect(after(espeakHalf, '-v'), 'ru');
    // the text last, after "--": a sentence beginning with "-" is not an
    // option
    expect(spdHalf.last, 'Ты позвонишь?');
    expect(after(spdHalf, '--'), 'Ты позвонишь?');
    expect(after(espeakHalf, '--'), 'Ты позвонишь?');
  });

  testWidgets('the speech volume, chosen in the settings and kept',
      (tester) async {
    await openApp(tester);
    addTearDown(() => TtsService.shared.volume.value = 100);
    expect(TtsService.shared.volume.value, 100,
        reason: 'as loud as the voice is, until another is chosen');
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Speech volume'), findsOneWidget);
    final typed = find.byKey(const ValueKey('volume-typed'));
    await tester.ensureVisible(typed);
    await tester.pumpAndSettle();

    // 90%, typed: kept - and nothing heard, a volume chosen is silent
    TtsService.spoken.clear();
    await tester.enterText(typed, '90');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(TtsService.shared.volume.value, 90);
    final prefs =
        (await tester.runAsync(() => SharedPreferences.getInstance()))!;
    expect(prefs.getInt('speech_volume'), 90);
    // ...and slid, silent too
    await tester.drag(
        find.descendant(
            of: find.byWidgetPredicate(
                (w) => w is SizeSlider && w.name == 'volume'),
            matching: find.byType(Slider)),
        const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(TtsService.shared.volume.value, lessThan(90));
    expect(TtsService.spoken, isEmpty, reason: 'the volume moved: silent');

    // the speaker beside it reads a sentence at the volume, when pressed
    await tester.tap(find.byKey(const ValueKey('volume-sample')));
    await tester.pump();
    expect(TtsService.spoken, [(SettingsScreen.volumeSample, 'en-US')]);

    // 0%: nothing read out anywhere, and nothing for the speaker to read
    TtsService.spoken.clear();
    await tester.enterText(typed, '0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(TtsService.shared.volume.value, 0);
    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('volume-sample')))
            .onPressed,
        isNull);
    await TtsService.shared.speak('Will you call?');
    expect(TtsService.spoken, isEmpty);

    // the app opened again: the volume it was left at
    TtsService.shared.volume.value = 100;
    await tester.runAsync(TtsService.shared.load);
    expect(TtsService.shared.volume.value, 0);
  });
}

/// The app on a phone, its content loaded - as it opens.
Future<ContentRepository> openApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(411, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final loaded = (await tester.runAsync(() async {
    await PolishPack.load();
    final l = (
      await ContentRepository.load(),
      await ProgressStore.load(),
      await VocabRepository.load(),
      await WordsStore.load(),
      await LocaleStore.load(),
      await TextScaleStore.load(),
      await ThemeStore.load(),
    );
    await DocReading.instance.load();
    await TtsService.shared.load();
    return l;
  }))!;
  await tester.pumpWidget(EnglishTrainerApp(
    content: loaded.$1,
    progress: loaded.$2,
    vocab: loaded.$3,
    wordsStore: loaded.$4,
    locale: loaded.$5,
    textScale: loaded.$6,
    theme: loaded.$7,
  ));
  await tester.pump();
  return loaded.$1;
}

/// The frames a screen takes to load and settle, its text read in the
/// background.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
    if (i > 4 &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        !tester.binding.hasScheduledFrame) {
      break;
    }
  }
}

/// A long press on the text of [screen]: whether the menu has Listen - in it
/// at all, not only in what a phone's narrow toolbar shows of it.
Future<bool> listens(WidgetTester tester, Widget screen) async {
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(MaterialPageRoute<void>(builder: (_) => screen));
  await settle(tester);
  final text = find
      .byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().trim().length > 20)
      .hitTestable();
  // on its first word: a text's middle can fall between two lines
  await tester.longPressAt(tester.getTopLeft(text.first) + const Offset(6, 6));
  await tester.pumpAndSettle();
  expect(find.text('Copy'), findsOneWidget, reason: '$screen');
  final items = tester
      .widget<AdaptiveTextSelectionToolbar>(
          find.byType(AdaptiveTextSelectionToolbar))
      .buttonItems!;
  // and no Select all: not wanted
  expect(items.where((i) => i.type == ContextMenuButtonType.selectAll), isEmpty,
      reason: '$screen');
  final has = items.any((i) => i.label == 'Listen');
  // and where it is, on the toolbar itself: as its last item it was put
  // under "more" on a phone
  expect(find.text('Listen').evaluate().isNotEmpty, has, reason: '$screen');
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await settle(tester);
  return has;
}
