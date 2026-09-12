import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// The Cambridge dictionary data, as vocab_pipeline/build_cambridge.py put it
/// in assets/cambridge/: for each word, every dictionary that has it, exactly
/// as the source gave it.
///
/// It is 29 MB, so it is not read at start-up. A word page asks for its word,
/// and only that word's letter is loaded - once, off the UI thread.
class Cambridge {
  static final _shards = <String, Future<Map<String, dynamic>>>{};
  static final _words = <String, Future<List<Map<String, dynamic>>>>{};

  static String _shard(String word) {
    final c = word.isEmpty ? '' : word[0].toLowerCase();
    return c.compareTo('a') >= 0 && c.compareTo('z') <= 0 ? c : '_';
  }

  static Future<Map<String, dynamic>> _load(String name) async {
    try {
      final raw = await rootBundle.loadString('assets/cambridge/$name.json');
      return await compute(_decode, raw);
    } catch (_) {
      return const {};
    }
  }

  static Map<String, dynamic> _decode(String raw) =>
      json.decode(raw) as Map<String, dynamic>;

  /// Every dictionary's entry for [word] ([] when Cambridge has none). The
  /// same future comes back for the same word, so a page can rebuild freely.
  static Future<List<Map<String, dynamic>>> dictionariesFor(String word) =>
      _words.putIfAbsent(word, () async {
        final shard = await _shards.putIfAbsent(
            _shard(word), () => _load(_shard(word)));
        return _done[word] = [
          for (final d in (shard[word] as List?) ?? const [])
            (d as Map).cast<String, dynamic>()
        ];
      });

  static final _done = <String, List<Map<String, dynamic>>>{};

  /// The same, when it has already been loaded - so a page that has seen the
  /// word draws it at once instead of flashing a spinner for a frame.
  static List<Map<String, dynamic>>? loaded(String word) => _done[word];
}
