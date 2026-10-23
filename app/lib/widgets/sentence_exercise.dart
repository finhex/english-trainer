import 'package:flutter/material.dart';

import '../models.dart';
import '../strings.dart';
import 'copyable.dart';
import 'side_scrollbar.dart';

// Polish letters have to be kept: stripped, "łóżko" and "żko" both come out
// as "ko", and a wrong tile in the reverse practice would be marked right.
// A full and a short negative are the same answer: "will not be" and
// "won't be", "is not" and "isn't" - the course writes both.
String _normTile(String s) {
  var t = s
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .replaceAll(RegExp(r"[^a-zа-яёąćęłńóśźż0-9'\s]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  t = t.replaceAllMapped(_fullNegative, (m) => _shortNegative[m[1]]!);
  return t;
}

const _shortNegative = {
  'will not': "won't",
  'shall not': "shan't",
  'can not': "can't",
  'cannot': "can't",
  'is not': "isn't",
  'are not': "aren't",
  'was not': "wasn't",
  'were not': "weren't",
  'do not': "don't",
  'does not': "doesn't",
  'did not': "didn't",
  'have not': "haven't",
  'has not': "hasn't",
  'had not': "hadn't",
  'could not': "couldn't",
  'should not': "shouldn't",
  'would not': "wouldn't",
  'must not': "mustn't",
};
final _fullNegative = RegExp(r'\b(' + _shortNegative.keys.join('|') + r')\b');

/// Marks each placed tile right or wrong, the way the original highlights a
/// checked answer rather than only passing or failing it: the longest run of
/// tiles that can be lined up against the slots, in order, counts as right.
List<bool> markTiles(List<List<String>> slots, List<String> chosen) =>
    _align(slots, chosen).marks;

/// The words the learner left out, each with the place in their answer it
/// belongs: (index among the placed tiles it goes before, the word).
///
/// Check can be pressed before every row is used, so "он увидит её нигде"
/// against «Он не увидит её нигде» came back Incorrect with all four tiles
/// green and nothing to say why. Only a shortfall is shown: a wrong word in
/// a right place is already the red tile, and naming the right one beside
/// it would say the same thing twice.
List<(int, String)> missingTiles(
    List<List<String>> slots, List<String> chosen) {
  final needed = slots.where((s) => s.isNotEmpty && !s.contains('')).length;
  if (chosen.length >= needed) return const [];
  return _align(slots, chosen).missing;
}

({List<bool> marks, List<(int, String)> missing}) _align(
    List<List<String>> slots, List<String> chosen) {
  final want = [
    for (final slot in slots) [for (final o in slot) _normTile(o)]
  ];
  final got = [for (final t in chosen) _normTile(t)];
  // dp[i][j] = most tiles still matchable using slots i.. and tiles j..
  // A wrong tile has to be skippable as well as a slot: "those oranges are
  // not fresher than these" against "these oranges are not fresher than
  // those" lines up five tiles, not the one "those" that skipping only slots
  // would find - which painted every right tile after it red.
  final dp = List.generate(
      want.length + 1, (_) => List<int>.filled(got.length + 1, 0));
  for (var i = want.length - 1; i >= 0; i--) {
    for (var j = got.length - 1; j >= 0; j--) {
      var best = dp[i + 1][j]; // skip this slot
      if (dp[i][j + 1] > best) best = dp[i][j + 1]; // skip this tile
      if (want[i].contains(got[j])) {
        final take = 1 + dp[i + 1][j + 1];
        if (take > best) best = take;
      }
      dp[i][j] = best;
    }
  }
  final marks = List<bool>.filled(got.length, false);
  final missing = <(int, String)>[];
  void skip(int slot, int at) {
    if (!slots[slot].contains('') && slots[slot].isNotEmpty) {
      missing.add((at, slots[slot].first));
    }
  }

  var i = 0, j = 0;
  while (i < want.length && j < got.length) {
    if (want[i].contains(got[j]) && dp[i][j] == 1 + dp[i + 1][j + 1]) {
      marks[j] = true;
      i++;
      j++;
    } else if (dp[i][j] == dp[i][j + 1]) {
      j++; // a wrong tile
    } else {
      skip(i++, j); // a slot left unfilled
    }
  }
  while (i < want.length) {
    skip(i++, got.length);
  }
  return (marks: marks, missing: missing);
}

/// The course's build-the-phrase exercise, laid out like the original: the
/// Russian sentence on top, the answer building up under it as tiles, and the
/// choices for the CURRENT position pinned to the bottom above the check
/// button — one row at a time (`did · do · does · will`), not one pile.
///
/// Tapping a placed tile takes it back, so you can correct a step.
class SentenceExercise extends StatefulWidget {
  final PracticeItem item;
  final String lang;
  final void Function(bool correct, String given, List<String> tiles) onResult;

  /// The sentence read out from a speaker beside it - an English one, in the
  /// reverse practice.
  final VoidCallback? onSpeakPrompt;
  const SentenceExercise(
      {super.key,
      required this.item,
      required this.lang,
      required this.onResult,
      this.onSpeakPrompt});

  @override
  State<SentenceExercise> createState() => _SentenceExerciseState();
}

class _SentenceExerciseState extends State<SentenceExercise> {
  // Which row each position was filled from (null = still to fill), and the
  // words in the order they were actually TAPPED. Keeping the tap order
  // matters: assembling the answer in row order instead would quietly move a
  // word into its right place, so a wrong order could never be marked wrong.
  late final List<String?> _picked =
      List<String?>.filled(widget.item.rows.length, null);
  final List<int> _sequence = []; // row indices, in the order they were picked

  List<String> get _chosen => [for (final r in _sequence) _picked[r] ?? ''];

  /// The positions still to fill, earliest first - only the first two show.
  List<int> get _openRows => [
        for (var r = 0; r < _picked.length; r++)
          if (_picked[r] == null) r
      ];

  bool get _finished => _openRows.isEmpty;

  void _pick(int row, String word) {
    setState(() {
      if (_picked[row] == null) _sequence.add(row);
      _picked[row] = word;
    });
  }

  /// Take back the tile at [i] in the assembled answer.
  void _unpick(int i) => setState(() {
        final row = _sequence.removeAt(i);
        _picked[row] = null;
      });

  static String _norm(String s) => _normTile(s);

  /// The sentence to translate, in the learner's own language.
  String get _prompt => widget.item.promptFor(widget.lang);

  /// Walks the slots in order, consuming a chosen word when it matches one of
  /// the options and skipping a slot that may be left out.
  bool _matches() {
    final want = [
      for (final slot in widget.item.slots) [for (final o in slot) _norm(o)]
    ];
    final got = [for (final t in _chosen) _norm(t)];
    final seen = <int>{};

    bool walk(int slot, int tile) {
      if (slot == want.length) return tile == got.length;
      final key = slot * (got.length + 1) + tile;
      if (!seen.add(key)) return false;
      final options = want[slot];
      if (tile < got.length && options.contains(got[tile])) {
        if (walk(slot + 1, tile + 1)) return true;
      }
      if (options.contains('')) {
        if (walk(slot + 1, tile)) return true;
      }
      return false;
    }

    return walk(0, 0);
  }

  void _check() {
    final given = _chosen.join(' ');
    widget.onResult(
        _matches(), given.isEmpty ? '—' : given, List<String>.from(_chosen));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = widget.item;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the sentence to build, in the learner's own language - the one
        // thing here worth copying; the tiles are pressed, not selected
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Copyable(
                  child: Text(_prompt,
                      style: TextStyle(
                          fontSize: 17,
                          height: 1.3,
                          color: scheme.onSurface,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted))),
            ),
            if (widget.onSpeakPrompt != null)
              IconButton(
                key: const ValueKey('speak-prompt'),
                tooltip: tr(widget.lang, 'listen'),
                icon: const Icon(Icons.volume_up),
                onPressed: widget.onSpeakPrompt,
              ),
          ],
        ),
        const SizedBox(height: 12),
        // the answer so far — tap a tile to take it back
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < _sequence.length; i++)
              _Tile(
                label: _picked[_sequence[i]] ?? '',
                onTap: () => _unpick(i),
              ),
            if (_sequence.isNotEmpty && item.endMark.isNotEmpty)
              Text(item.endMark,
                  style: TextStyle(fontSize: 20, color: scheme.onSurface)),
          ],
        ),
        // Every position still to fill, in sentence order — one row each, the
        // way the original stacks them (picking from a row removes it).
        //
        // It takes all the room left over so the check button below keeps
        // still instead of walking up the screen as the rows are used up, and
        // `reverse` settles the rows at the BOTTOM of that room: they sit
        // right above the button, where the thumb already is, rather than
        // floating at the top with a gap under them. When the words do not fit
        // it scrolls from the bottom, so the row being filled stays in view.
        Expanded(
          child: !_finished
              ? SideScrolled(
                  builder: (c) => SingleChildScrollView(
                        controller: c,
                        reverse: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Divider(height: 1),
                            // only two positions are on screen at a time, earliest
                            // first; filling either one reveals the next
                            for (final r in _openRows.take(2)) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final word in item.rows[r])
                                      _Tile(
                                        label: word,
                                        onTap: () => _pick(r, word),
                                      ),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                            ],
                          ],
                        ),
                      ))
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _chosen.isEmpty ? null : _check,
          child: Text(tr(widget.lang, 'check')),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _Tile({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: 1,
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        elevation: 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Text(label,
                style: TextStyle(fontSize: 15, color: scheme.onSurface)),
          ),
        ),
      ),
    );
  }
}
