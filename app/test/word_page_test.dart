import 'dart:math';

import 'package:english_trainer/dictionary_shards.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/screens/word_detail_screen.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:english_trainer/widgets/cambridge_entry.dart';
import 'package:english_trainer/widgets/diki_entry.dart';
import 'package:english_trainer/widgets/wooordhunt_entry.dart';
import 'package:english_trainer/widgets/yadictionary_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens the real word page for a spread of words - old and new, capitalised,
/// several words long, function words - and switches through every
/// dictionary it offers, in all three languages. Nothing may throw, and no
/// part of speech or form label may be left in shorthand.
void main() {
  testWidgets('every dictionary tab draws, in every language, in full words',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // every word's files stay loaded: the page draws on the test's clock,
    // where a file dropped and loaded again would never arrive
    DictionaryShards.keep = 1000;
    // a screen tall enough that the lazy list builds the whole page, not
    // only its top - otherwise nothing below the first headings is checked
    tester.view.physicalSize = const Size(1200, 60000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final setup = await tester.runAsync(() async {
      await PolishPack.load();
      return [
        await VocabRepository.load(),
        await LocaleStore.load(),
        await WordsStore.load(),
      ];
    });
    final repo = setup![0] as VocabRepository;
    final locale = setup[1] as LocaleStore;
    final store = setup[2] as WordsStore;

    final chosen = [
      'abandon', 'set', 'be', 'into', 'aback', 'broke', 'Africa', 'CIA',
      'attorney general', 'behind bars', 'amid', 'bloodshed', "ma'am",
      'court of appeals', 'hunched',
    ];
    final rng = Random(11);
    final all = repo.words.map((w) => w.word).toList();
    final words = [...chosen, for (var i = 0; i < 40; i++) all[rng.nextInt(all.length)]];
    // loaded ahead, off the test clock, so the page draws them at once
    await tester.runAsync(() async {
      for (final w in words) {
        for (final d in [cambridge, diki, wooordhunt, yadictionary]) {
          await d.entriesFor(w);
        }
      }
    });

    final shorthand = RegExp(
        r'^(adj|adv|intj|prep|pron|det|conj|num|name|prep_phrase|postp)(\s*\(|$)|past part\.|3rd person');
    final bad = <String>[];
    for (final lang in ['en', 'ru', 'pl']) {
      await tester.runAsync(() => locale.setLang(lang));
      for (final w in words) {
        final word = repo.wordNamed(w);
        if (word == null) {
          bad.add('$w is not in the word list');
          continue;
        }
        await tester.pumpWidget(MultiProvider(providers: [
          Provider<VocabRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: locale),
          ChangeNotifierProvider.value(value: store),
        // a key per word and language: without one the page keeps its first
        // word's state and every later word would be that one again
        ], child: MaterialApp(
            home: WordDetailScreen(key: ValueKey('$lang/$w'), word: word))));
        await tester.pump();
        // the dictionary chooser's chips, by name: each tab adds chips of
        // its own, so counting them would shift under the taps
        final tabs = [
          for (final name in [
            'Cambridge', 'Diki', 'WooordHunt', 'YaDictionary', 'WordNet',
            'FreeDict'
          ])
            if (find.widgetWithText(ChoiceChip, name).evaluate().isNotEmpty) name
        ];
        // every dictionary can be chosen on every page
        if (tabs.length != 6) bad.add('$lang $w: dictionaries offered $tabs');
        final inFiles = await tester.runAsync(() async => [
              for (final d in [cambridge, diki, wooordhunt, yadictionary])
                await d.entriesFor(w)
            ]);
        // everyday words are in all four: an empty answer means a file failed
        if (['abandon', 'set', 'be', 'into', 'bloodshed'].contains(w) &&
            inFiles!.any((d) => d.isEmpty)) {
          bad.add('$lang $w: ${[for (final d in inFiles) d.length]} entries');
        }
        for (final tab in tabs) {
          await tester.tap(find.widgetWithText(ChoiceChip, tab).first,
              warnIfMissed: false);
          await tester.pump();
          // a dictionary that has the word draws it when chosen
          if (tab == 'Cambridge' &&
              inFiles![0].isNotEmpty &&
              find.byType(CambridgeEntry).evaluate().isEmpty) {
            bad.add('$lang $w: Cambridge has it, but it is not drawn');
          }
          if (tab == 'Diki' &&
              inFiles![1].isNotEmpty &&
              find.byType(DikiEntry).evaluate().isEmpty) {
            bad.add('$lang $w: diki has it, but it is not drawn');
          }
          if (tab == 'WooordHunt' &&
              inFiles![2].isNotEmpty &&
              find.byType(WooordHuntEntry).evaluate().isEmpty) {
            bad.add('$lang $w: WooordHunt has it, but it is not drawn');
          }
          if (tab == 'YaDictionary' &&
              inFiles![3].isNotEmpty &&
              find.byType(YaDictionaryEntry).evaluate().isEmpty) {
            bad.add('$lang $w: YaDictionary has it, but it is not drawn');
          }
          final ex = tester.takeException();
          if (ex != null) bad.add('$lang $w $tab: $ex');
          for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
            final text = t.text.toPlainText().trim();
            if (shorthand.hasMatch(text)) bad.add('$lang $w $tab: "$text"');
          }
        }
      }
    }
    expect(bad, isEmpty, reason: bad.take(30).join('\n'));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
