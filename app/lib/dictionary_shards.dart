import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// A dictionary bundled as one file per letter, as the vocab_pipeline build
/// scripts put it in assets/<folder>/: for each word, a list of objects
/// exactly as the source gave them.
///
/// Both are too big to read at start-up (Cambridge 29 MB, diki 61 MB). A
/// word page asks for its word, and only that word's letter is loaded -
/// once, off the UI thread.
class DictionaryShards {
  final String folder;
  DictionaryShards(this.folder);

  final _shards = <String, Future<Map<String, dynamic>>>{};
  final _words = <String, Future<List<Map<String, dynamic>>>>{};
  final _done = <String, List<Map<String, dynamic>>>{};

  static String _shard(String word) {
    final c = word.isEmpty ? '' : word[0].toLowerCase();
    return c.compareTo('a') >= 0 && c.compareTo('z') <= 0 ? c : '_';
  }

  Future<Map<String, dynamic>> _load(String name) async {
    final raw = await rootBundle.loadString('assets/$folder/$name.json');
    return compute(_decode, raw);
  }

  static Map<String, dynamic> _decode(String raw) =>
      json.decode(raw) as Map<String, dynamic>;

  /// Everything the dictionary has for [word] ([] when it has nothing). The
  /// same future comes back for the same word, so a page can rebuild freely.
  ///
  /// A letter that fails to load (a phone short of memory) is not remembered
  /// as empty: the error reaches the page, and the next ask loads it again.
  Future<List<Map<String, dynamic>>> entriesFor(String word) =>
      _words.putIfAbsent(word, () async {
        final name = _shard(word);
        try {
          final shard = await _shards.putIfAbsent(name, () => _load(name));
          return _done[word] = [
            for (final d in (shard[word] as List?) ?? const [])
              (d as Map).cast<String, dynamic>()
          ];
        } catch (_) {
          _shards.remove(name);
          _words.remove(word);
          rethrow;
        }
      });

  /// The same, when it has already been loaded - so a page that has seen the
  /// word draws it at once instead of flashing a spinner for a frame.
  List<Map<String, dynamic>>? loaded(String word) => _done[word];
}

/// The Cambridge dictionaries (vocab_pipeline/build_cambridge.py).
final cambridge = DictionaryShards('cambridge');

/// The diki.pl English-Polish dictionary (vocab_pipeline/build_diki.py).
final diki = DictionaryShards('diki');
