import 'dart:math';

import 'models.dart';

/// Builds the reverse of the course exercise: the English is shown, and the
/// sentence is put together in the learner's own language, one position at a
/// time, from a row of choices - the same screen as "Build the phrase", turned
/// round.
///
/// The course ships those rows for English only. For the other direction they
/// are made the way the course made its own: a row offers words that can stand
/// in that place. In a lesson those are the words other sentences put in the
/// same position - lesson 1 is all "pronoun + verb", so the first row gets
/// other pronouns and the second other forms of the verb - and within those,
/// words that share a stem with the right one come first, because telling
/// "przyszła" from "przyszli" is the lesson, not telling it from "okno".
class ReverseBuilder {
  final String lang;
  final Map<String, List<String>> _byShape = {}; // "length:position" -> words
  final Map<int, List<String>> _byPosition = {};
  final List<String> _all = [];

  // The names in this lesson. Every other word is shown lower case, the way
  // the course writes its own rows, so that a capital never marks which tile
  // opens the sentence.
  //
  // A word is a name when the lesson capitalises it mid-sentence, or when
  // every sentence it opens has a name somewhere in its English. The second
  // test is what catches questions: "Does John study…" does not start with
  // the name, but "Джон учится?" does, and "Джон" only ever opens sentences
  // about John. "Будет" opens "Will John…" and "Will he…" alike, so it is
  // not one. Asking merely whether a word is ever lower case gets pronouns
  // wrong - lesson 1 opens every sentence with one and uses them nowhere
  // else.
  final Set<String> _names = {};

  static bool _capital(String w) =>
      w.isNotEmpty && w[0] != w[0].toLowerCase();

  static bool _hasName(PracticeItem item) => item.tokens.any((t) =>
      _capital(t) && t != 'I' && !t.startsWith("I'") && !t.startsWith('I '));

  ReverseBuilder(List<PracticeItem> pool, this.lang) {
    final opensNamed = <String, int>{};
    final opensPlain = <String, int>{};
    for (final item in pool) {
      final raw = item.wordsFor(lang);
      for (var i = 1; i < raw.length; i++) {
        if (_capital(raw[i])) _names.add(raw[i]);
      }
      if (raw.isEmpty || !_capital(raw.first)) continue;
      final to = _hasName(item) ? opensNamed : opensPlain;
      to[raw.first] = (to[raw.first] ?? 0) + 1;
    }
    for (final w in opensNamed.keys) {
      if (!opensPlain.containsKey(w)) _names.add(w);
    }
    final shapeSeen = <String, Set<String>>{};
    final posSeen = <int, Set<String>>{};
    final allSeen = <String>{};
    for (final item in pool) {
      final words = _words(item);
      for (var i = 0; i < words.length; i++) {
        final w = words[i];
        final key = w.toLowerCase();
        final shape = '${words.length}:$i';
        if ((shapeSeen[shape] ??= {}).add(key)) {
          (_byShape[shape] ??= []).add(w);
        }
        if ((posSeen[i] ??= {}).add(key)) (_byPosition[i] ??= []).add(w);
        if (allSeen.add(key)) _all.add(w);
      }
    }
  }

  /// The sentence's words, with the first lower-cased unless it is a name.
  List<String> _words(PracticeItem item) {
    final w = item.wordsFor(lang);
    if (w.isNotEmpty && !_names.contains(w.first)) w[0] = w.first.toLowerCase();
    return w;
  }

  _Kind _kind(String w) => _names.contains(w)
      ? _Kind.name
      : RegExp(r'\d').hasMatch(w)
          ? _Kind.number
          : _Kind.word;

  static const _choices = 4; // the course's rows offer four words

  static bool _stem(String a, String b) {
    final n = min(3, min(a.length, b.length));
    return n >= 3 && a.substring(0, n) == b.substring(0, n);
  }

  /// The reverse question for [item]. Its rows are drawn at random, so a
  /// caller that rebuilds should keep the result rather than ask again.
  PracticeItem build(PracticeItem item, Random rng) {
    final words = _words(item);
    final inSentence = {for (final w in words) w.toLowerCase()};
    final rows = <List<String>>[];
    for (var i = 0; i < words.length; i++) {
      final right = words[i];
      final low = right.toLowerCase();
      final picks = <String>[];
      final taken = <String>{low};
      // A capital marks a name and a digit a number, so either among
      // ordinary words - or the other way round - picks itself out. Decoys
      // come from the right word's own kind; only a name or a number may
      // fall back to other words, when the lesson has too few to fill a row.
      final kind = _kind(right);

      void take(Iterable<String> from, {bool anyKind = false}) {
        final options = from
            .where((w) =>
                !taken.contains(w.toLowerCase()) &&
                // a word the sentence uses elsewhere would look right here
                !inSentence.contains(w.toLowerCase()) &&
                (anyKind || _kind(w) == kind))
            .toList()
          ..shuffle(rng);
        for (final w in options) {
          if (picks.length >= _choices - 1) return;
          picks.add(w);
          taken.add(w.toLowerCase());
        }
      }

      // Every tier looks in the same place in same-length sentences first,
      // then the same place in any sentence, then the whole lesson.
      final shape = _byShape['${words.length}:$i'] ?? const <String>[];
      final position = _byPosition[i] ?? const <String>[];
      void tier(bool Function(String w) test) {
        take(shape.where(test));
        take(position.where(test));
        take(_all.where(test));
      }

      // Other forms of the same word are the best decoys there are. A short
      // word only shares a stem with a word of about its own size: "это" and
      // "этот" are one word, "nie" and "niemiecku" are not.
      tier((w) =>
          _stem(w.toLowerCase(), low) &&
          (right.length > 3 || w.length <= right.length + 2));
      if (right.length <= 3) {
        // A short word - "не", "nie", "в" - has no stem to share, and
        // offering it beside long verbs gives it away. Words of about its
        // own length come first, so it stands among its own kind.
        tier((w) => (w.length - right.length).abs() <= 1);
      } else {
        // An ending says roughly what kind of word it is - "-ил" a past
        // verb, "-ать" and "-ć" an infinitive, "-ого" an adjective - so a
        // word sharing it looks as if it could stand here too.
        final end = low.substring(low.length - 2);
        tier((w) => w.length > 3 && w.toLowerCase().endsWith(end));
      }
      take(shape);
      take(position);
      take(_all);
      if (kind != _Kind.word) {
        take(shape, anyKind: true);
        take(position, anyKind: true);
        take(_all, anyKind: true);
      }
      rows.add([right, ...picks]..shuffle(rng));
    }
    return PracticeItem(
      type: 'sentence',
      prompt: item.english,
      answer: item.promptFor(lang),
      tokens: words,
      distractors: const [],
      slots: [for (final w in words) [w]],
      rows: rows,
    );
  }
}

enum _Kind { name, number, word }
