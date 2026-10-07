import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/models.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Any text in the app can be selected and copied: the whole app sits inside
/// one SelectionArea, so a lesson, a word page or a practice sentence can be
/// taken out of it rather than only read.
void main() {
  testWidgets('a long press selects a word and offers Copy', (tester) async {
    SharedPreferences.setMockInitialValues({});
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

    // the home screen is inside the selection area
    expect(find.byType(SelectionArea), findsOneWidget);

    // a word on it selects on a long press, and the menu offers to copy it
    final text = find.byType(Text).first;
    await tester.longPress(text);
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
  });

  // The lesson pages are HTML and the book is Markdown, each drawn by its own
  // package. Both have to take part in the selection, or the two longest
  // texts in the app would be the two that cannot be copied.
  testWidgets('the HTML of a lesson takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SelectionArea(
        child: Scaffold(
          body: HtmlWidget('<p>The verb <b>to be</b> has its own pattern.</p>'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('pattern', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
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
        ['understand']
      ],
      rows: const [
        ['did', 'does'],
        ['you', 'he'],
        ['understand', 'understood']
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: SelectionArea(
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

  testWidgets('the Markdown of the book takes part in the selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SelectionArea(
        child: Scaffold(
          body: MarkdownBody(data: 'A sentence from the book.'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('sentence', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
  });
}
