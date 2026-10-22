import 'dart:io';

import 'package:english_trainer/licenses.dart';
import 'package:english_trainer/version.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Settings' About: the version is the one the app is built as - it said
/// 0.1.0 for months after pubspec.yaml had moved on - and the licences page
/// names everything the app holds that is not its own.
void main() {
  test('the About shows the version the app is built as', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final built = RegExp(r'^version:\s*([0-9.]+)\+\d+', multiLine: true)
        .firstMatch(pubspec)![1];
    expect(appVersion, built);
  });

  testWidgets('the licences page names every source, its text readable',
      (tester) async {
    registerLicenses();
    final entries = (await tester.runAsync(() async {
      final out = <LicenseEntry>[];
      await for (final e in LicenseRegistry.licenses) {
        out.add(e);
      }
      return out;
    }))!;
    final names = {for (final e in entries) ...e.packages};
    for (final name in [
      'Bitter',
      'Golos Text',
      'JetBrains Mono',
      'WordNet 3.0',
      'Open English WordNet',
      'CMU Pronouncing Dictionary',
      'FreeDict English-Russian',
      'FreeDict English-Polish',
      'Wiktionary',
      'WikiPron',
      'Word lists and levels',
      'MUSE',
      'DeepL',
      '1st English — учим английский',
      'Cambridge dictionaries',
      'diki.pl',
      'WooordHunt',
      'Yandex Dictionary',
    ]) {
      expect(names, contains(name));
    }
    // the licences as their sources ship them, read in full
    final text = {
      for (final e in entries)
        for (final p in e.packages)
          p: e.paragraphs.map((p) => p.text).join('\n')
    };
    expect(text['WordNet 3.0'], contains('Copyright 2006 by Princeton'));
    expect(text['CMU Pronouncing Dictionary'], contains('Carnegie Mellon'));
    expect(text['FreeDict English-Russian'], contains('ShareAlike'));
    expect(text['FreeDict English-Polish'], contains('GENERAL PUBLIC LICENSE'));
  });
}
