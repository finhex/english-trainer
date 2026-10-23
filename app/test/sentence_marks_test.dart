import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:flutter_test/flutter_test.dart';

/// How a checked answer is coloured: the most tiles that line up with the
/// slots, in order, are green, the rest red.
void main() {
  final slots = [
    ['these'],
    ['oranges'],
    ['are not'],
    ['fresher'],
    ['than'],
    ['those'],
    ['ones'],
  ];

  test('a wrong first tile does not turn the right ones after it red', () {
    // the reported screen: "those" and "these" swapped, "ones" left out
    final marks = markTiles(
        slots, ['those', 'oranges', 'are not', 'fresher', 'than', 'these']);
    expect(marks, [false, true, true, true, true, false]);
  });

  test('a right answer is all green', () {
    expect(
        markTiles(slots, [
          'these',
          'oranges',
          'are not',
          'fresher',
          'than',
          'those',
          'ones'
        ]),
        List.filled(7, true));
  });

  test('two tiles swapped: one of them lines up', () {
    expect(
        markTiles([
          ['he'],
          ['is'],
          ['here']
        ], [
          'is',
          'he',
          'here'
        ]),
        [false, true, true]);
  });

  test('an extra wrong tile in the middle is the only red one', () {
    expect(
        markTiles([
          ['I'],
          ['love'],
          ['you']
        ], [
          'I',
          'do',
          'love',
          'you'
        ]),
        [true, false, true, true]);
  });

  test('a word left out leaves the tiles placed right green', () {
    // «Он не увидит её нигде» built without «не»: four green tiles - the
    // right answer under them says what is missing
    final nowhere = [
      ['он'],
      ['не'],
      ['увидит'],
      ['её'],
      ['нигде']
    ];
    expect(markTiles(nowhere, ['он', 'увидит', 'её', 'нигде']),
        [true, true, true, true]);
    // a position the sentence may do without
    expect(
        markTiles([
          ['I'],
          [''],
          ['love'],
          ['you']
        ], [
          'I',
          'love',
          'you'
        ]),
        [true, true, true]);
  });

  test('the full and the short negative are the same tile', () {
    expect(
        markTiles([
          ['he'],
          ["won't be"],
          ['here']
        ], [
          'he',
          'will not be',
          'here'
        ]),
        [true, true, true]);
    expect(
        markTiles([
          ['it'],
          ['is not'],
          ['mine']
        ], [
          'it',
          'isn\u2019t',
          'mine'
        ]),
        [true, true, true]);
    expect(
        markTiles([
          ['it'],
          ['is not'],
          ['mine']
        ], [
          'it',
          "wasn't",
          'mine'
        ]),
        [true, false, true]);
  });
}
