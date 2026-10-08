import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opening a long chapter shows the page at once, with a spinner, and the
/// text as soon as it is laid out. Appendix M is 138 KB of Markdown: built on
/// the frame of the tap, the contents list simply sat there and the tap
/// looked like it had missed.
void main() {
  Future<List<Object>> load(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return (await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await ContentRepository.load(),
        await LocaleStore.load(),
        await ProgressStore.load(),
      ];
    }))!;
  }

  Widget app(List<Object> stores, Widget home) => MultiProvider(
        providers: [
          Provider.value(value: stores[0] as ContentRepository),
          ChangeNotifierProvider.value(value: stores[1] as LocaleStore),
          ChangeNotifierProvider.value(value: stores[2] as ProgressStore),
        ],
        child: MaterialApp(home: home),
      );

  testWidgets('a long chapter opens on a spinner, then shows its text',
      (tester) async {
    final stores = await load(tester);
    final repo = stores[0] as ContentRepository;
    final book = repo.bookOrder;
    final heavy = book.firstWhere((l) => l.grammarMd.length > 100000);
    expect(heavy.title, contains('Appendix M'));

    await tester.pumpWidget(app(stores,
        ChapterReaderScreen(chapters: book, index: book.indexOf(heavy))));
    // the frame the page opens on: the text is not built yet
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Appendix M', findRichText: true), findsWidgets);
  });

  testWidgets('a short chapter shows its text straight away', (tester) async {
    final stores = await load(tester);
    final book = (stores[0] as ContentRepository).bookOrder;
    final light = book.firstWhere((l) => l.grammarMd.length < 20000);

    await tester.pumpWidget(app(stores,
        ChapterReaderScreen(chapters: book, index: book.indexOf(light))));
    // no spinner for a chapter that lays out in a blink: it would only flash
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
