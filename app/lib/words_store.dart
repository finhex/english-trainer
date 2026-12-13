import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks which words the learner has marked as "known".
class WordsStore extends ChangeNotifier {
  static const _kKnown = 'known_words';
  static const _kHistory = 'word_history';
  static const maxHistory = 100;
  final SharedPreferences _prefs;

  WordsStore(this._prefs);

  static Future<WordsStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return WordsStore(prefs);
  }

  // stored in the ORDER words were marked known (append on mark), so the last
  // entry is the most recently learned. Cached so a fast scroll (which calls
  // isKnown once per visible row, every frame) does not rebuild a Set from
  // SharedPreferences on every single call.
  List<String>? _listCache;
  Set<String>? _setCache;
  Map<String, int>? _orderCache;

  List<String> get _knownList =>
      _listCache ??= _prefs.getStringList(_kKnown) ?? const [];
  Set<String> get _known => _setCache ??= _knownList.toSet();
  Map<String, int> get _order => _orderCache ??= {
        for (var i = 0; i < _knownList.length; i++) _knownList[i]: i,
      };

  void _invalidate() {
    _listCache = null;
    _setCache = null;
    _orderCache = null;
  }

  bool isKnown(String word) => _known.contains(word);

  int knownCount(Iterable<String> words) {
    final k = _known;
    return words.where(k.contains).length;
  }

  /// Position a word was marked known (higher = more recent); -1 if not known.
  /// Used to sort learned words "last-added first".
  int knownOrder(String word) => _order[word] ?? -1;

  Future<void> setKnown(String word, bool known) async {
    final list = List<String>.from(_knownList);
    list.remove(word); // avoid duplicates / refresh recency
    if (known) list.add(word); // newest goes to the end
    await _prefs.setStringList(_kKnown, list);
    _invalidate();
    notifyListeners();
  }

  List<String> get history => _prefs.getStringList(_kHistory) ?? const [];

  Future<void> recordViewed(String word) async {
    final w = word.trim();
    if (w.isEmpty) return;
    final list = List<String>.from(history);
    list.removeWhere((e) => e.toLowerCase() == w.toLowerCase());
    list.insert(0, w);
    if (list.length > maxHistory) {
      list.removeRange(maxHistory, list.length);
    }
    await _prefs.setStringList(_kHistory, list);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await _prefs.remove(_kHistory);
    notifyListeners();
  }

  Map<String, dynamic> exportData() => {
        'knownWords': (_prefs.getStringList(_kKnown) ?? const <String>[]).toList(),
        'history': history.toList(),
      };

  Future<({int known, int history})> importData(
    Map<String, dynamic> data, {
    bool replace = false,
  }) async {
    final incomingKnown = ((data['knownWords'] as List?) ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final incomingHistory = ((data['history'] as List?) ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final knownSet = replace
        ? <String>{}
        : (_prefs.getStringList(_kKnown) ?? const <String>[]).toSet();
    knownSet.addAll(incomingKnown);
    await _prefs.setStringList(_kKnown, knownSet.toList());
    final mergedHist = <String>[];
    final seen = <String>{};
    for (final w in [...incomingHistory, if (!replace) ...history]) {
      final low = w.toLowerCase();
      if (seen.add(low)) mergedHist.add(w);
      if (mergedHist.length >= maxHistory) break;
    }
    await _prefs.setStringList(_kHistory, mergedHist);
    _invalidate();
    notifyListeners();
    return (known: knownSet.length, history: mergedHist.length);
  }

  Future<void> reset() async {
    await _prefs.remove(_kKnown);
    _invalidate();
    notifyListeners();
  }
}
