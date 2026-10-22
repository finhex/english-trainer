import 'package:english_trainer/widgets/size_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The text size control: the smaller and larger "A" each move a step from
/// any size - divided as it came, 115% / 5% fell a hair short and the
/// larger "A" left it at 115% - and the slider's size is taken when it is
/// let go, not at every step under the finger.
void main() {
  late List<double> taken;

  Widget host(double start) {
    taken = [];
    var value = start;
    return MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, set) => SizeSlider(
            value: value,
            min: 0.8,
            max: 2.0,
            step: 0.05,
            onChanged: (v) {
              taken.add(v);
              // kept to the per cent, as the text size and the guides'
              // zoom keep it
              set(() => value = double.parse(v.toStringAsFixed(2)));
            },
          ),
        ),
      ),
    );
  }

  testWidgets(
      'the larger and the smaller "A" each move one step, from any '
      'size', (tester) async {
    await tester.pumpWidget(host(0.8));
    // up from 80% to 200%, a step a press
    for (var i = 1; i <= 24; i++) {
      await tester.tap(find.byKey(const ValueKey('size-larger')));
      await tester.pump();
      expect(taken.last, closeTo(0.8 + i * 0.05, 1e-9), reason: 'press $i');
    }
    // and down again
    for (var i = 1; i <= 24; i++) {
      await tester.tap(find.byKey(const ValueKey('size-smaller')));
      await tester.pump();
      expect(taken.last, closeTo(2.0 - i * 0.05, 1e-9), reason: 'press $i');
    }
  });

  testWidgets('the slider is taken when it is let go', (tester) async {
    await tester.pumpWidget(host(1.0));
    final slider = tester.getRect(find.byType(Slider));
    final gesture = await tester.startGesture(slider.center);
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump();
    }
    expect(taken, isEmpty, reason: 'nothing taken while it is held');
    // the per cent shown follows the finger meanwhile
    expect(find.text('100'), findsNothing);
    await gesture.up();
    await tester.pump();
    expect(taken, hasLength(1));
    expect(taken.single, greaterThan(1.0));
  });
}
