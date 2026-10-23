import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shared by the WooordHunt and Yandex Dictionary tests: the data as the app
/// reads it, a walk over its values, and the words to draw.

Map<String, List<Map<String, dynamic>>> loadShards(String folder) {
  final data = <String, List<Map<String, dynamic>>>{};
  for (final f in Directory('assets/$folder').listSync()) {
    final shard = jsonDecode(File(f.path).readAsStringSync()) as Map;
    shard.forEach((k, v) => data[k as String] = [
          for (final d in v as List) (d as Map).cast<String, dynamic>()
        ]);
  }
  return data;
}

/// Every value in [v], with its key, its path and the map it sits in.
void leaves(dynamic v, String key, String path, Map parent,
    void Function(String key, String path, Object value, Map parent) visit) {
  if (v is Map) {
    v.forEach((k, x) => leaves(x, k as String, '$path.$k', v, visit));
  } else if (v is List) {
    for (final x in v) {
      leaves(x, key, '$path[]', parent, visit);
    }
  } else if (v != null) {
    visit(key, path, v, parent);
  }
}

/// The first word to use each field, and [sample] random ones - or every
/// word.
List<String> chooseWords(
    Map<String, List<Map<String, dynamic>>> data, bool all, Random rng,
    {int sample = 300}) {
  final sorted = data.keys.toList()..sort();
  if (all) return sorted;
  final pick = <String>{};
  final seen = <String>{};
  for (final word in sorted) {
    leaves(data[word], '', '', const {}, (key, path, value, parent) {
      if (seen.add(path)) pick.add(word);
    });
  }
  return {...pick, ...(sorted.toList()..shuffle(rng)).take(sample)}.toList();
}

/// All the text on the screen.
String shownText(WidgetTester tester) {
  final b = StringBuffer();
  for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
    b.writeln(readText(t.text));
  }
  return b.toString();
}

/// [span]'s text as it reads on screen: a word drawn whole inside it - a
/// transcription, "/ˈvedʒtəbəl/" (unbrokenSpans) - as its own text, not the
/// placeholder Flutter's plain text puts in its place.
String readText(InlineSpan span) {
  final b = StringBuffer();
  span.visitChildren((s) {
    if (s is TextSpan) {
      b.write(s.text ?? '');
    } else if (s is WidgetSpan) {
      final w = s.child;
      b.write(w is Text
          ? (w.data ?? (w.textSpan == null ? '' : readText(w.textSpan!)))
          : w is RichText
              ? readText(w.text)
              : '\uFFFC');
    }
    return true;
  });
  return b.toString();
}
