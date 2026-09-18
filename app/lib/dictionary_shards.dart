import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// A dictionary bundled as many small files, as the vocab_pipeline build
/// scripts put it in assets/<folder>/: for each word, a list of objects
/// exactly as the source gave them.
///
/// Each is too big to read at start-up (Cambridge 30 MB, diki 64 MB,
/// WooordHunt 66 MB, Yandex Dictionary 61 MB), and a
/// file per letter was too big to wait for (diki's "s" is 7.5 MB). So each is
/// split into [buckets] files by a hash of the word - a few hundred KB each -
/// and a word page loads only its word's file, off the UI thread.
class DictionaryShards {
  final String folder;
  DictionaryShards(this.folder);

  static const buckets = 256;

  /// Files kept in memory: the most recently used, so paging through words
  /// on a phone does not end up holding the whole dictionary. A test that
  /// opens many words at once raises it.
  static int keep = 32;

  // a map literal keeps insertion order: first key = least recently used
  final _shards = <String, Future<Map<String, dynamic>>>{};
  final _words = <String, Future<List<Map<String, dynamic>>>>{};
  final _done = <String, List<Map<String, dynamic>>>{};
  // the words asked for, by file, so dropping a file drops only its words
  final _asked = <String, Set<String>>{};

  /// The file [word] is in: FNV-1a (32 bits) over its UTF-8 bytes, modulo
  /// [buckets], as two hex digits - the same as vocab_pipeline/shard_name.py.
  static String shardOf(String word) {
    var h = 0x811C9DC5;
    for (final b in utf8.encode(word)) {
      h ^= b;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return (h % buckets).toRadixString(16).padLeft(2, '0');
  }

  Future<Map<String, dynamic>> _load(String name) async {
    final raw = await rootBundle.loadString('assets/$folder/$name.json');
    return compute(_decode, raw);
  }

  static Map<String, dynamic> _decode(String raw) =>
      json.decode(raw) as Map<String, dynamic>;

  Future<Map<String, dynamic>> _shard(String name) {
    final hit = _shards.remove(name); // re-inserted last: most recently used
    final future = hit ?? _load(name);
    _shards[name] = future;
    while (_shards.length > keep) {
      final old = _shards.keys.first;
      _shards.remove(old);
      for (final w in _asked.remove(old) ?? const <String>{}) {
        _words.remove(w);
        _done.remove(w);
      }
    }
    return future;
  }

  /// Everything the dictionary has for [word] ([] when it has nothing). The
  /// same future comes back for the same word, so a page can rebuild freely.
  ///
  /// A file that fails to load (a phone short of memory) is not remembered
  /// as empty: the error reaches the page, and the next ask loads it again.
  Future<List<Map<String, dynamic>>> entriesFor(String word) =>
      _words.putIfAbsent(word, () async {
        final name = shardOf(word);
        (_asked[name] ??= {}).add(word);
        try {
          final shard = await _shard(name);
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

/// WooordHunt, English-Russian (vocab_pipeline/build_wooordhunt.py).
final wooordhunt = DictionaryShards('wooordhunt');

/// Yandex Dictionary, English-Russian (vocab_pipeline/build_yadictionary.py).
final yadictionary = DictionaryShards('yadictionary');
