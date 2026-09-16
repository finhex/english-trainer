import 'package:english_trainer/widgets/sentence_exercise.dart';
import 'package:flutter_test/flutter_test.dart';

/// How a checked answer is coloured: the most tiles that line up with the
/// slots, in order, are green, the rest red.
void main() {
  final slots = [
    ['these'], ['oranges'], ['are not'], ['fresher'], ['than'], ['those'], ['ones'],
  ];

  test('a wrong first tile does not turn the right ones after it red', () {
    // the reported screen: "those" and "these" swapped, "ones" left out
    final marks = markTiles(
        slots, ['those', 'oranges', 'are not', 'fresher', 'than', 'these']);
    expect(marks, [false, true, true, true, true, false]);
  });

  test('a right answer is all green', () {
    expect(
        markTiles(slots,
            ['these', 'oranges', 'are not', 'fresher', 'than', 'those', 'ones']),
        List.filled(7, true));
  });

  test('two tiles swapped: one of them lines up', () {
    expect(markTiles([['he'], ['is'], ['here']], ['is', 'he', 'here']),
        [false, true, true]);
  });

  test('an extra wrong tile in the middle is the only red one', () {
    expect(markTiles([['I'], ['love'], ['you']], ['I', 'do', 'love', 'you']),
        [true, false, true, true]);
  });

  test('the full and the short negative are the same tile', () {
    expect(markTiles([['he'], ["won't be"], ['here']], ['he', 'will not be', 'here']),
        [true, true, true]);
    expect(markTiles([['it'], ['is not'], ['mine']], ['it', 'isn\u2019t', 'mine']),
        [true, true, true]);
    expect(markTiles([['it'], ['is not'], ['mine']], ['it', "wasn't", 'mine']),
        [true, false, true]);
  });
}
