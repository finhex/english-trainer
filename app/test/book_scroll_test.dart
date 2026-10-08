import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The book's contents list gives every row its height in advance, so a jump
/// from the top to the end does not lay out the thousands of rows between.
/// A height measured too small would cut a wrapped title off: every row on
/// screen must fit its content, at the start, the middle and the end, in both
/// languages and at a large text size.
void main() {
  for (final lang in ['en', 'ru']) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('book rows fit their text ($lang, text x$scale)',
          (tester) async {
        SharedPreferences.setMockInitialValues({'ui_lang': lang});
        tester.view.physicalSize = const Size(360 * 3, 720 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final stores = await tester.runAsync(() async {
          await PolishPack.load();
          return [
            await ContentRepository.load(),
            await LocaleStore.load(),
            await ProgressStore.load(),
          ];
        });
        final locale = stores![1] as LocaleStore;
        await tester.runAsync(() => locale.setLang(lang));
        await tester.pumpWidget(MultiProvider(
          providers: [
            Provider.value(value: stores[0] as ContentRepository),
            ChangeNotifierProvider.value(value: locale),
            ChangeNotifierProvider.value(value: stores[2] as ProgressStore),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const BookScreen(),
          ),
        ));
        await tester.pumpAndSettle();

        final scrollable =
            tester.state<ScrollableState>(find.byType(Scrollable).last);

        void expectRowsFit() {
          final list = tester.renderObject<RenderSliverMultiBoxAdaptor>(
              find.byWidgetPredicate((w) => w is SliverVariedExtentList,
                  skipOffstage: false));
          var checked = 0;
          var covered = 0.0;
          list.visitChildren((child) {
            final box = child as RenderBox;
            final need = box.getMaxIntrinsicHeight(box.size.width);
            expect(need, lessThanOrEqualTo(box.size.height + 0.5),
                reason: 'a row is cut off');
            covered += box.size.height;
            checked++;
          });
          // the rows laid out fill the screen - the point of measuring them.
          // Their number is no measure of that: a wrapped Russian title at
          // x1.6 is 212px tall, so five of them are a full screen where
          // twenty short English ones would be.
          expect(checked, greaterThan(0));
          expect(covered,
              greaterThanOrEqualTo(scrollable.position.viewportDimension - 1),
              reason: 'the screen is not filled with rows');
        }

        /// The end of the list is an estimate until the rows before it have
        /// been measured, and each jump sharpens it; with 337 chapters it
        /// takes three. A reader flinging to the end gets the same correction.
        Future<void> jumpToEnd() async {
          for (var last = -1.0; last != scrollable.position.maxScrollExtent;) {
            last = scrollable.position.maxScrollExtent;
            scrollable.position.jumpTo(last);
            await tester.pump();
          }
        }

        expectRowsFit();
        final max = scrollable.position.maxScrollExtent;
        final sw = Stopwatch()..start();
        scrollable.position.jumpTo(max);
        await tester.pump();
        sw.stop();
        await jumpToEnd();
        expectRowsFit();
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent / 2);
        await tester.pump();
        expectRowsFit();
        // the jump lays out only what is on screen
        expect(sw.elapsedMilliseconds, lessThan(500));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
