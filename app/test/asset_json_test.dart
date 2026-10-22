import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:english_trainer/asset_json.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's files are made on threads of their own two at a time, in the
/// order they were asked for (lib/asset_json.dart). Every one at once took
/// every core of the computer at the start.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
      'no more at once than its width, in turn, a failed job letting the '
      'next in', () async {
    final gate = Gate(2);
    var running = 0, most = 0;
    final started = <int>[];
    final release = [for (var i = 0; i < 6; i++) Completer<void>()];
    final jobs = [
      for (var i = 0; i < 6; i++)
        gate.run(() async {
          started.add(i);
          most = math.max(most, ++running);
          await release[i].future;
          running--;
          if (i == 1) throw StateError('job 1 failed');
          return i;
        }),
    ];
    final failed = expectLater(jobs[1], throwsStateError);
    await settle();
    expect(started, [0, 1]);
    release[1].complete();
    await settle();
    expect(started, [0, 1, 2], reason: 'the failed job\'s place, handed on');
    for (final r in release) {
      if (!r.isCompleted) r.complete();
    }
    await failed;
    for (final i in [0, 2, 3, 4, 5]) {
      expect(await jobs[i], i);
    }
    expect(started, [0, 1, 2, 3, 4, 5]);
    expect(most, 2);
  });

  test('a file read and made on a thread of its own; a missing one is null',
      () async {
    final got = await AssetJson.run(
        const ['assets/top3000.json', 'assets/no_such_file.json'], _lengths);
    expect(got, [File('assets/top3000.json').lengthSync(), -1]);
  });
}

List<int> _lengths(List<Uint8List?> files) =>
    [for (final f in files) f?.length ?? -1];
