import 'dart:convert';
import 'dart:io';

import 'package:english_trainer/dictionary_shards.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app finds a word's file by hashing the word; the build scripts put it
/// there by the same hash (vocab_pipeline/shard_name.py). If the two ever
/// disagreed, the word would silently have no entry in that dictionary - so
/// every word of every split dictionary must sit in the file the app opens.
void main() {
  for (final folder in ['cambridge', 'diki', 'wooordhunt', 'yadictionary']) {
    test('$folder: every word is in the file the app looks in', () {
      final files = Directory('assets/$folder').listSync().whereType<File>().toList();
      expect(files.length, DictionaryShards.buckets);
      final misplaced = <String>[];
      var words = 0;
      for (final f in files) {
        final name = f.uri.pathSegments.last.replaceAll('.json', '');
        final data = json.decode(f.readAsStringSync()) as Map<String, dynamic>;
        for (final w in data.keys) {
          words++;
          if (DictionaryShards.shardOf(w) != name) misplaced.add('$w in $name');
        }
      }
      expect(words, greaterThan(18000));
      expect(misplaced, isEmpty, reason: misplaced.take(20).join(', '));
    });
  }

  test('non-English letters hash as in the build', () {
    // values from vocab_pipeline/shard_name.py
    expect(DictionaryShards.shardOf('café'), _py['café']);
    expect(DictionaryShards.shardOf("ma'am"), _py["ma'am"]);
    expect(DictionaryShards.shardOf('fiancée'), _py['fiancée']);
  });
}

const _py = {"café": '49', "ma'am": '06', "fiancée": '4b'};
