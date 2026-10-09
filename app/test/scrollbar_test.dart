import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One scrollbar per screen, on a desktop too.
///
/// On a desktop Flutter puts a scrollbar on every list by itself. The
/// chapter reader has its own, which counts pieces of the text and keeps
/// still, and a course lesson has its own; each showed Flutter's beside it,
/// and in the reader that one - drawn from a length in pixels the list can
/// only estimate - was the one that glitched.
void main() {
  testWidgets('every screen has one scrollbar on a desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1100, 2200);
      tester.view.devicePixelRatio = 1;
      final l = await tester.runAsync(() async {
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
        content: l![0] as ContentRepository,
        progress: l[1] as ProgressStore,
        vocab: l[2] as VocabRepository,
        wordsStore: l[3] as WordsStore,
        locale: l[4] as LocaleStore,
        textScale: l[5] as TextScaleStore,
        theme: l[6] as ThemeStore,
      ));
      await tester.pumpAndSettle();

      void one(String screen) {
        final flutters =
            find.byWidgetPredicate((w) => w is RawScrollbar).hitTestable();
        final pieces = find.byKey(const ValueKey('reading-scrollbar'));
        expect(flutters.evaluate().length + pieces.evaluate().length, 1,
            reason: screen);
      }

      Future<void> open(Finder f) async {
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      one('the lessons');
      await open(find.textContaining('The base form'));
      one('a lesson');
      await open(find.textContaining('Read'));
      one("a course lesson's text");
      await back();
      await back();
      await open(find.byIcon(Icons.auto_stories_outlined));
      one("the book's contents");
      await open(find.textContaining('What Phonetics Is'));
      one('a chapter');
      // and the chapter's own is the one that counts pieces
      expect(find.byKey(const ValueKey('reading-scrollbar')), findsOneWidget);
      await back();
      await open(find.byIcon(Icons.style_outlined));
      one('the vocabulary');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    }
  });
}
