import 'package:english_trainer/progress_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A finished practice keeps the number it was finished on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProgressStore> store() async {
    SharedPreferences.setMockInitialValues({});
    return ProgressStore.load();
  }

  test('an unfinished practice counts up and down', () async {
    final p = await store();
    expect(p.practiceProgress(1, 'sentence'), 0);
    await p.setPracticeProgress(1, 'sentence', 12);
    expect(p.practiceProgress(1, 'sentence'), 12);
    await p.setPracticeProgress(1, 'sentence', 11);
    expect(p.practiceProgress(1, 'sentence'), 11);
  });

  test('finishing leaves the count at the goal, not at zero', () async {
    final p = await store();
    await p.setPracticeProgress(1, 'sentence', 69);
    await p.markPracticeCompleted(1, 'sentence', goal: 70);
    expect(p.isPracticeCompleted(1, 'sentence'), isTrue);
    expect(p.practiceProgress(1, 'sentence'), 70);
  });

  test('a finished practice keeps its number through more practice', () async {
    final p = await store();
    await p.markPracticeCompleted(1, 'sentence', goal: 70);
    // going through it again, right and wrong
    await p.setPracticeProgress(1, 'sentence', 69);
    await p.setPracticeProgress(1, 'sentence', 0);
    expect(p.practiceProgress(1, 'sentence'), 70);
    expect(p.isPracticeCompleted(1, 'sentence'), isTrue);
  });

  test('both practices finished make the lesson 140 of 140', () async {
    final p = await store();
    await p.markPracticeCompleted(3, 'sentence', goal: 70);
    await p.markPracticeCompleted(3, 'reverse', goal: 70);
    final total = p.practiceProgress(3, 'sentence') +
        p.practiceProgress(3, 'reverse');
    expect(total, 140);
    await p.setPracticeProgress(3, 'reverse', 5); // a wrong answer later on
    expect(p.practiceProgress(3, 'sentence') + p.practiceProgress(3, 'reverse'),
        140);
  });

  test('reset clears both the marks and the counts', () async {
    final p = await store();
    await p.markPracticeCompleted(1, 'sentence', goal: 70);
    await p.reset();
    expect(p.isPracticeCompleted(1, 'sentence'), isFalse);
    expect(p.practiceProgress(1, 'sentence'), 0);
  });
}
