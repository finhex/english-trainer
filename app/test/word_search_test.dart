import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/screens/word_list_screen.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Searching the vocabulary pays no attention to case.
///
/// The word list keeps a headword's own case - "London", "APB", "Celsius" -
/// and the search compared the query, lowered, against it as written. So the
/// 78 capitalised words answered to nothing typed, in any case.
void main() {
  testWidgets('a capitalised word is found however it is typed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final loaded = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await VocabRepository.load(),
        await LocaleStore.load(),
        await WordsStore.load(),
      ];
    });
    final vocab = loaded![0] as VocabRepository;
    expect(vocab.wordNamed('Africa'), isNotNull, reason: 'the word to search');

    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: vocab),
        ChangeNotifierProvider.value(value: loaded[1] as LocaleStore),
        ChangeNotifierProvider.value(value: loaded[2] as WordsStore),
      ],
      child: const MaterialApp(home: WordListScreen()),
    ));
    await tester.pumpAndSettle();

    for (final typed in ['africa', 'Africa', 'AFRICA', 'AfRiCa']) {
      await tester.enterText(find.byType(TextField).first, typed);
      await tester.pumpAndSettle();
      expect(find.text('Africa'), findsWidgets, reason: 'searched "$typed"');
    }

    // and the best match is still first: "APB" over "capability"
    await tester.enterText(find.byType(TextField).first, 'apb');
    await tester.pumpAndSettle();
    expect(find.text('APB'), findsWidgets);
  });

  test('a word is found by name whatever case the dictionary wrote it in',
      () async {
    final vocab = await VocabRepository.load();
    expect(vocab.wordNamed('africa')?.word, 'Africa');
    expect(vocab.wordNamed('AFRICA')?.word, 'Africa');
    expect(vocab.wordNamed('Africa')?.word, 'Africa');
    expect(vocab.wordNamed('London')?.word, 'london'); // written lower case
    expect(vocab.wordNamed('no-such-word-here'), isNull);
  });
}
