import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists per-(lesson, practice-type) completion and enforces the unlock
/// rule: the next lesson unlocks once AT LEAST ONE of the current lesson's
/// practices is completed. Grammar explanations are always readable.
class ProgressStore extends ChangeNotifier {
  static const _kCompleted = 'completed_practices'; // "lessonId:type" entries
  final SharedPreferences _prefs;

  ProgressStore(this._prefs);

  static Future<ProgressStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ProgressStore(prefs);
  }

  Set<String> get _completed =>
      (_prefs.getStringList(_kCompleted) ?? const []).toSet();

  String _key(int lessonId, String type) => '$lessonId:$type';

  bool isPracticeCompleted(int lessonId, String type) =>
      _completed.contains(_key(lessonId, type));

  String _progKey(int lessonId, String type) => 'prog:$lessonId:$type';

  /// Saved net-correct count for a practice: the goal once it is finished,
  /// what was reached so far while it is not, 0 before it is begun.
  int practiceProgress(int lessonId, String type) =>
      _prefs.getInt(_progKey(lessonId, type)) ?? 0;

  /// Persist mid-practice progress so it survives closing the app.
  ///
  /// A finished practice keeps its count: it is done, and going through it
  /// again is review. Without this a wrong answer in a practice already
  /// finished counted down from the goal, so a lesson sat at "138 / 140" with
  /// the green mark still on it.
  Future<void> setPracticeProgress(
      int lessonId, String type, int count) async {
    if (isPracticeCompleted(lessonId, type)) return;
    await _prefs.setInt(_progKey(lessonId, type), count);
    notifyListeners();
  }

  /// Whether any practice of a lesson has been completed.
  bool lessonHasAnyCompleted(int lessonId) =>
      _completed.any((e) => e.startsWith('$lessonId:'));

  /// Practice is unlocked for the first lesson, or if the immediately
  /// preceding lesson has at least one completed practice.
  bool practiceUnlocked({required int ord, required int? prevLessonId}) {
    if (ord <= 1) return true;
    if (prevLessonId == null) return true;
    return lessonHasAnyCompleted(prevLessonId);
  }

  /// Marks a practice finished, and leaves its count standing at [goal]
  /// instead of clearing it, so the screens that show a number show the one
  /// it was finished on.
  Future<void> markPracticeCompleted(int lessonId, String type,
      {required int goal}) async {
    final set = _completed..add(_key(lessonId, type));
    await _prefs.setStringList(_kCompleted, set.toList());
    await _prefs.setInt(_progKey(lessonId, type), goal);
    notifyListeners();
  }

  Map<String, dynamic> exportData() {
    final prog = <String, int>{};
    for (final k in _prefs.getKeys()) {
      if (k.startsWith('prog:')) {
        final v = _prefs.getInt(k);
        if (v != null && v > 0) {
          prog[k.substring(5)] = v;
        }
      }
    }
    final completedList = _completed.toList()..sort();
    return {
      'completedPractices': completedList,
      'practiceProgress': prog,
    };
  }

  Future<({int completed, int inProgress})> importData(
    Map<String, dynamic> data, {
    bool replace = false,
  }) async {
    if (replace) {
      await _prefs.remove(_kCompleted);
      for (final k in _prefs.getKeys().where((k) => k.startsWith('prog:')).toList()) {
        await _prefs.remove(k);
      }
    }
    final set = replace ? <String>{} : _completed;
    final rawCompleted = data['completedPractices'];
    if (rawCompleted is List) {
      for (final item in rawCompleted) {
        final s = item.toString().trim();
        if (s.contains(':')) set.add(s);
      }
    }
    await _prefs.setStringList(_kCompleted, set.toList()..sort());
    var inProgCount = 0;
    final rawProg = data['practiceProgress'];
    if (rawProg is Map) {
      for (final e in rawProg.entries) {
        final key = e.key.toString().trim();
        final val = e.value is int
            ? e.value as int
            : int.tryParse(e.value.toString());
        if (key.isEmpty || val == null || val < 0) continue;
        final prefKey = key.startsWith('prog:') ? key : 'prog:$key';
        final prev = _prefs.getInt(prefKey) ?? 0;
        final nextVal = replace ? val : (val > prev ? val : prev);
        await _prefs.setInt(prefKey, nextVal);
        if (nextVal > 0) inProgCount++;
      }
    }
    notifyListeners();
    return (completed: set.length, inProgress: inProgCount);
  }

  Future<void> reset() async {
    await _prefs.remove(_kCompleted);
    for (final k in _prefs.getKeys().where((k) => k.startsWith('prog:')).toList()) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }
}
