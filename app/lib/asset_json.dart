import 'dart:async';
import 'dart:collection';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

/// The app's JSON files, read as bytes and made into what the app holds on
/// threads of their own - two at a time.
///
/// 0.2.2 decoded every file at once: a dozen threads, each file's text made
/// in one and its JSON in another. It took every core of the computer -
/// 3.9 s of work for a 1.4 s start - and the most memory. Two at a time,
/// from the bytes in one pass and with the word page's dictionaries only
/// found (JsonIndex), the same start is 0.7 s and 1.5 s of work, measured
/// on an 8-thread laptop; the screen's own thread and the rest of the
/// system keep cores of their own throughout.
abstract final class AssetJson {
  /// How many files are made at once: two, or one on a two-core device.
  static Gate gate = _gate();

  static Gate _gate() =>
      Gate(math.max(1, math.min(2, Platform.numberOfProcessors - 1)));

  /// A fresh [gate]: a test that ended while its files were still being
  /// made would hold its places for good.
  @visibleForTesting
  static void resetGate() => gate = _gate();

  /// [assets]' bytes - null for one that is not bundled - made into
  /// [make]'s value on a thread of its own, once there is room. [make] is
  /// sent to that thread, so it is a static or top-level function.
  static Future<T> run<T>(
          List<String> assets, T Function(List<Uint8List?> bytes) make) =>
      gate.run(() async {
        // read only now: no more files' bytes are held than are being made
        final bytes = <Uint8List?>[for (final a in assets) await readBytes(a)];
        return _made(bytes, make);
      });

  // Apart from [run], so that what the thread is sent is the bytes and
  // [make] alone. A closure made inside [run] would carry everything [run]'s
  // closures reach; one that reached the loading screen could not be sent
  // at all.
  static Future<T> _made<T>(
          List<Uint8List?> bytes, T Function(List<Uint8List?>) make) =>
      Isolate.run(() => make(bytes));

  /// The bytes of [asset], or null when it is not bundled. Not kept by the
  /// bundle: read once, they are let go once made into what the app holds.
  static Future<Uint8List?> readBytes(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      return null;
    }
  }
}

/// At most [width] jobs at a time; the others wait their turn, in the order
/// they came.
class Gate {
  final int width;
  int _running = 0;
  final _waiting = Queue<Completer<void>>();

  Gate(this.width) : assert(width > 0);

  Future<T> run<T>(Future<T> Function() job) async {
    if (_running < width) {
      _running++;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      // a finished job's place, handed on: still counted as running
      await turn.future;
    }
    try {
      return await job();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _running--;
      }
    }
  }
}
