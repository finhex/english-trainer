import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/word_detail_screen.dart';
import 'package:english_trainer/screens/word_list_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A word's related words (assets/related.json, from
/// vocab_pipeline/build_related.py): its page's rows - Same meaning,
/// Opposite, Word family, Same topic, Goes with - each opening a list of
/// them to sort and filter, a word there opening its own page - and Back
/// from it going to the word it all started from, not through every page
/// on the way.
void main() {
  final related = (jsonDecode(File('assets/related.json').readAsStringSync())
          as Map<String, dynamic>)
      .map((k, v) => MapEntry(
          k,
          (v as Map<String, dynamic>)
              .map((r, ws) => MapEntry(r, List<String>.from(ws as List)))));
  final vocab = {
    for (final e in (jsonDecode(File('assets/words.json').readAsStringSync())
        as Map<String, dynamic>)['words'] as List)
      (e as Map<String, dynamic>)['word'] as String
  };

  test('every related word is a word of the vocabulary, once, not itself', () {
    final bad = <String>[];
    for (final MapEntry(key: w, value: rows) in related.entries) {
      if (!vocab.contains(w)) bad.add('$w: not a word');
      final seen = <String>{};
      for (final MapEntry(key: row, value: ws) in rows.entries) {
        if (!VocabRepository.relatedRows.contains(row)) bad.add('$w: $row');
        for (final x in ws) {
          if (x == w) bad.add('$w: itself in $row');
          if (!vocab.contains(x)) bad.add('$w: $x not a word');
          if (!seen.add(x)) bad.add('$w: $x twice');
        }
      }
    }
    expect(bad, isEmpty, reason: bad.take(20).join('\n'));
  });

  test('an opposite is an opposite both ways', () {
    final one = <String>[];
    for (final MapEntry(key: w, value: rows) in related.entries) {
      for (final x in rows['opp'] ?? const <String>[]) {
        final back = related[x]?['opp'] ?? const <String>[];
        // a full row (12) may have had no room for it
        if (!back.contains(w) && back.length < 12) one.add('$w - $x');
      }
    }
    expect(one, isEmpty, reason: one.take(20).join('\n'));
  });

  test('what the raw links got wrong', () {
    List<String> of(String w, String row) => related[w]?[row] ?? const [];
    // another word's forms for it
    expect(
        of('begin', 'opp'),
        isNot(anyOf(
            contains('broke'), contains('broken'), contains('breaking'))));
    expect(of('begin', 'opp'), contains('end'));
    // a word's own forms
    expect(
        of('begin', 'syn'), isNot(anyOf(contains('began'), contains('begun'))));
    // look-alikes for a family
    expect(of('apple', 'fam'),
        isNot(anyOf(contains('apply'), contains('grapple'))));
    expect(of('eat', 'fam'), isNot(contains('breathe')));
    expect(of('read', 'fam'), isNot(contains('spread')));
    expect(of('happy', 'fam'), containsAll(['happiness', 'happily']));
    // a rare meaning's opposites: the quick and the dead
    expect(of('quick', 'opp'), isNot(contains('dead')));
    // a topic that is one
    expect(of('apple', 'topic'), containsAll(['banana', 'pear']));
    // a word of the grammar for another written alike - a symbol, a letter:
    // "A" the ampere, "He" helium, "US", "in" an inch, "I" iodine and one;
    // "At", astatine, had the elements for its topic
    expect(of('a', 'syn'), isNot(contains('amp')));
    expect(of('he', 'syn'), isNot(contains('helium')));
    expect(of('us', 'syn'), isNot(contains('america')));
    expect(of('in', 'syn'), isNot(contains('inch')));
    expect(of('I', 'syn'), isNot(anyOf(contains('iodine'), contains('one'))));
    expect(of('at', 'topic'), isEmpty);
    // and its own opposites kept
    expect(of('no', 'opp'), contains('yes'));
    expect(of('on', 'opp'), contains('off'));
    // a word's rare meanings kept out of its own rows: "heel", a cad;
    // "hold", appreciation, custody, to deem - the other word, whose first
    // meaning it may be, keeps it
    expect(of('heel', 'syn'),
        isNot(anyOf(contains('cad'), contains('hound'), contains('dog'))));
    expect(
        of('hold', 'syn'),
        isNot(anyOf(contains('appreciation'), contains('detention'),
            contains('deem'), contains('adjudge'))));
    expect(of('hold', 'syn'), containsAll(['grasp', 'keep', 'grip']));
    expect(of('cad', 'syn'), contains('heel'));
    // nor a thesaurus's dozens for an opposite: "animate", to set moving -
    // halt, stop, hold
    expect(of('hold', 'opp'), isNot(contains('animate')));
    // a first meaning's word first: "qualified", certified before limited
    final qualified = of('qualified', 'syn');
    expect(qualified.indexOf('certified'),
        lessThan(qualified.indexOf('restricted')));
    // opposites of a meaning that is not a word's first, both ways
    expect(of('demand', 'opp'), contains('supply'));
    expect(of('solid', 'opp'), contains('liquid'));
    // a subject's other words are no topic: "side" and "played" are of
    // games; nor are a field's ("heel" and "list" are a sailor's)
    expect(of('played', 'topic'), isNot(contains('side')));
    expect(of('heel', 'topic'), isNot(contains('list')));
    expect(of('implementation', 'topic'),
        isNot(anyOf(contains('electronic'), contains('via'))));
    // a part of speech a word is seldom: "heel" is a noun 98% of the time,
    // and its verb's "list" no synonym of it; "dog" no "chase", "harass" -
    // but "book" is to book, "reserve"
    expect(of('heel', 'syn'), isNot(contains('list')));
    expect(
        of('dog', 'syn'), isNot(anyOf(contains('chase'), contains('harass'))));
    expect(of('dog', 'syn'), contains('canine'));
    expect(of('book', 'syn'), contains('reserve'));
    // a form that is a word of its own counted for itself, and a numeral
    // as the noun it is: "running" functioning, "six" among the numbers
    expect(of('running', 'syn'), contains('functioning'));
    expect(of('six', 'topic'), containsAll(['five', 'seven']));
    // and a word's row kept where another's has both it and its word:
    // "game" has "play" and "played"
    expect(of('played', 'with'), contains('game'));
    // what people say first for a word (Small World of Words): coffee - a
    // cup, a mug
    expect(of('coffee', 'with'), containsAll(['cup', 'mug']));
    // "can", the most said for "able": Wiktionary's "able", a form of "can"
    // standing in for one (being able), had kept the two apart; and its own
    // before what it was said for in another's - Google Books' "able to
    // harness" without "to"
    expect(of('able', 'with'), containsAll(['can', 'will']));
    expect(of('can', 'with'), contains('able'));
    expect(of('able', 'with'), isNot(contains('harness')));
    // and not what their associations carried: a bad word, in another
    // word's row; an insult or a stereotype; a word that only sounds the
    // same; what was said for another word ("cad": heel)
    for (final MapEntry(key: w, value: rows) in related.entries) {
      for (final ws in rows.values) {
        for (final bad in ['penis', 'orgasm', 'retarded', 'dyke']) {
          if (w != bad) expect(ws, isNot(contains(bad)), reason: w);
        }
      }
    }
    expect(of('people', 'with'), isNot(contains('stupid')));
    expect(
        of('blonde', 'with'), isNot(anyOf(contains('dumb'), contains('joke'))));
    expect(
        of('black', 'with'), isNot(anyOf(contains('slave'), contains('rap'))));
    expect(of('heel', 'with'), isNot(anyOf(contains('heal'), contains('cad'))));
    // a meaning never met in text (SemCor) is a rare one: "bear" no
    // "nurse" - but an opposite keeps its own: "first" - "second"
    expect(of('bear', 'syn'), isNot(contains('nurse')));
    expect(of('first', 'opp'), contains('second'));
    // no topics of a part of speech SemCor never met a word in, nor its
    // main: "go", a noun and an adjective (a turn of duty, "all systems
    // go"); "see", a bishop's; "like", a kind
    expect(
        of('go', 'topic'),
        isNot(anyOf(contains('interstellar'), contains('spaceship'),
            contains('trick'), contains('watch'))));
    expect(of('see', 'topic'),
        isNot(anyOf(contains('pope'), contains('parish'), contains('bishop'))));
    expect(of('like', 'topic'),
        isNot(anyOf(contains('genus'), contains('genre'))));
    // - and a seldom part of speech only under 3% of a word's uses: "take",
    // the money taken, but not "only", "the only one", nor "content",
    // satisfied, which SemCor never met either
    expect(of('take', 'syn'),
        isNot(anyOf(contains('proceeds'), contains('payoff'))));
    expect(of('take', 'syn'), containsAll(['tolerate', 'endure']));
    expect(of('only', 'syn'), contains('single'));
    expect(of('content', 'syn'), contains('satisfied'));
    expect(of('daily', 'syn'), contains('everyday'));
    // a thin row's filling is Datamuse's "means like" too
    expect(of('heel', 'syn'),
        isNot(anyOf(contains('toe'), contains('stud'), contains('scum'))));
    expect(of('thinker', 'syn'), contains('philosopher'));
    // Wiktionary's groups: not a number's, a sex's, a story's types, nor a
    // word's in them for a meaning aside - but a group's own words
    for (final w in ['first', 'only']) {
      expect(
          of(w, 'topic'),
          isNot(anyOf(contains('autocracy'), contains('monochrome'),
              contains('loner'))),
          reason: w);
    }
    expect(of('king', 'topic'),
        isNot(anyOf(contains('fisherman'), contains('colt'))));
    expect(of('professor', 'topic'),
        isNot(anyOf(contains('idiot'), contains('magician'))));
    expect(of('complain', 'topic'),
        isNot(anyOf(contains('boom'), contains('crash'))));
    expect(of('late', 'topic'),
        isNot(anyOf(contains('kill'), contains('remains'))));
    expect(
        of('last', 'topic'), isNot(anyOf(contains('saw'), contains('drill'))));
    expect(of('long', 'topic'),
        isNot(anyOf(contains('golf'), contains('referee'))));
    expect(of('watch', 'topic'),
        isNot(anyOf(contains('asleep'), contains('bedroom'))));
    expect(of('watch', 'topic'), contains('clock'));
    expect(of('fig', 'topic'), containsAll(['melon', 'plum']));
    expect(of('red', 'topic'), contains('coral'));
    // rude words, whatever meaning brought them
    for (final rows in related.values) {
      for (final ws in rows.values) {
        expect(ws, isNot(anyOf(contains('fuck'), contains('shit'))));
      }
    }
  });

  testWidgets('a row opens its words, sorted and filtered; a word its page',
      (tester) async {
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
    // the word page loads its dictionaries in the background: frames until
    // it has, not until nothing moves (a spinner always does)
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

    final repo = loaded.$3;
    final happy = repo.wordNamed('happy')!;
    final rows = repo.relatedFor('happy');
    expect(rows.keys, containsAll(['syn', 'opp', 'fam']));
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => WordDetailScreen(word: happy)));
    await settle();

    // a row for each kind there is, with how many
    for (final MapEntry(key: row, value: ws) in rows.entries) {
      final tile = find.byKey(ValueKey('related-$row'));
      await tester.ensureVisible(tile);
      expect(find.descendant(of: tile, matching: find.text('${ws.length}')),
          findsOneWidget,
          reason: row);
    }

    // Same meaning: every word of it, best first
    final syn = rows['syn']!;
    await tester.ensureVisible(find.byKey(const ValueKey('related-syn')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('related-syn')));
    await tester.pumpAndSettle();
    expect(find.text('Same meaning'), findsOneWidget);
    expect(find.text('${syn.length} words'), findsOneWidget);
    List<String> shown() => [
          for (final e in find
              .descendant(
                  of: find.byKey(const ValueKey('word-list')),
                  matching: find.byType(Text))
              .evaluate())
            if (syn.any((w) => w.word == (e.widget as Text).data))
              (e.widget as Text).data!
        ];
    expect(shown().first, syn.first.word, reason: 'best match first');

    // A–Z
    await tester.tap(find.byKey(const ValueKey('sort-menu')));
    await tester.pumpAndSettle();
    // the menu item round it takes the tap
    await tester.tap(find.text('A–Z').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    final az = shown();
    expect(az,
        [...az]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

    // a part of speech: only its words
    await tester.tap(find.byKey(const ValueKey('pos-menu')));
    await tester.pumpAndSettle();
    // the menu item round it takes the tap
    await tester.tap(find.text('adjective').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    final adjectives = syn.where((w) => w.pos.contains('adjective')).length;
    expect(find.text('$adjectives words'), findsOneWidget);

    // search within them
    await tester.enterText(find.byType(TextField), 'glad');
    await tester.pumpAndSettle();
    expect(find.text('1 words'), findsOneWidget);

    // a word opens its page, with rows of its own
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await settle();
    // the page on top - the routes under it are offstage
    String top() => tester
        .widget<WordDetailScreen>(find.byType(WordDetailScreen))
        .word
        .word;
    expect(top(), 'glad');
    expect(find.byKey(const ValueKey('related-syn')), findsOneWidget);

    // further on: one of glad's rows, a word of it
    final row = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('related-'));
    await tester.ensureVisible(row.first);
    await settle();
    await tester.tap(row.first);
    await settle();
    // a word of it other than the two already seen: the first row that is
    // neither
    final listed = find.descendant(
        of: find.byKey(const ValueKey('word-list')),
        matching: find.byType(InkWell));
    final other = listed.evaluate().firstWhere((e) {
      final texts = find
          .descendant(of: find.byWidget(e.widget), matching: find.byType(Text))
          .evaluate()
          .map((t) => (t.widget as Text).data);
      return !texts.contains('happy') && !texts.contains('glad');
    });
    await tester.tap(find.byWidget(other.widget));
    await settle();
    expect(top(), isNot(anyOf('glad', 'happy')));

    // Back: the word it all started from - not glad, nor the lists between
    await tester.tap(find.byType(BackButton));
    await settle();
    expect(top(), 'happy');
    expect(find.byType(WordListScreen), findsNothing);
    // and Back again: where happy was opened from
    await tester.tap(find.byType(BackButton));
    await settle();
    expect(find.byType(WordDetailScreen), findsNothing);
  });
}
