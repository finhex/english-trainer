import 'dart:convert';
import 'dart:typed_data';

/// UTF-8 bytes to JSON in one pass, with no text made in between - the
/// Dart VM's own fast path for it. Decoding a file's text first made a
/// second copy of it, as large again, only to be thrown away.
final Converter<List<int>, Object?> jsonFromBytes =
    const Utf8Decoder().fuse(const JsonDecoder());

/// A JSON object whose members are found but not decoded: each is decoded
/// when it is asked for.
///
/// The word page's dictionaries - the full entries, the Russian definitions
/// and examples, the IPA, the collocations and FreeDict's Russian, 41 MB -
/// were decoded whole at every start: some 150 MB of maps, and most of the
/// start's work, for the few entries one word page shows. Found and not
/// decoded they keep only their bytes and a slot for each name, in a quarter
/// of the time, and an entry is decoded in microseconds when its page opens.
class JsonIndex {
  final Uint8List _bytes;
  final Map<String, int> _slot;
  // where each member's value starts and ends in [_bytes]
  final Uint32List _starts, _ends;

  JsonIndex._(this._bytes, this._slot, this._starts, this._ends);

  /// An object with no members: for a file that is not there.
  static final empty =
      JsonIndex._(Uint8List(0), const {}, Uint32List(0), Uint32List(0));

  int get length => _slot.length;

  bool containsKey(String key) => _slot.containsKey(key);

  /// The value of [key], decoded now; null when there is none.
  Object? operator [](String key) {
    final i = _slot[key];
    if (i == null) return null;
    return jsonFromBytes
        .convert(Uint8List.sublistView(_bytes, _starts[i], _ends[i]));
  }

  /// The value of [key] if it is a string.
  String? string(String key) {
    final v = this[key];
    return v is String ? v : null;
  }

  /// The value of [key] if it is a list, its items as strings.
  List<String>? strings(String key) {
    final v = this[key];
    return v is List ? List<String>.from(v) : null;
  }

  /// The value of [key] if it is an object.
  Map<String, dynamic>? object(String key) {
    final v = this[key];
    return v is Map<String, dynamic> ? v : null;
  }

  /// The members of the JSON object [bytes] holds, found. A name given twice
  /// is the later one's, as a whole decode has it. Throws a
  /// [FormatException] when [bytes] does not hold an object.
  static JsonIndex scan(Uint8List bytes) {
    final b = bytes;
    final slot = <String, int>{};
    final starts = <int>[], ends = <int>[];
    var i = _space(b, 0);
    if (i >= b.length || b[i] != _openBrace) {
      throw const FormatException('not a JSON object');
    }
    i++;
    while (true) {
      i = _space(b, i);
      if (i >= b.length) throw const FormatException('unterminated object');
      if (b[i] == _closeBrace) break;
      if (b[i] == _comma) {
        i++;
        continue;
      }
      if (b[i] != _quote) throw FormatException('expected a name', null, i);
      final nameEnd = _string(b, i);
      final name = _name(b, i, nameEnd);
      i = _space(b, nameEnd);
      if (i >= b.length || b[i] != _colon) {
        throw FormatException('expected ":"', null, i);
      }
      i = _space(b, i + 1);
      final start = i;
      i = _value(b, i);
      final at = slot[name];
      if (at == null) {
        slot[name] = starts.length;
        starts.add(start);
        ends.add(i);
      } else {
        starts[at] = start;
        ends[at] = i;
      }
    }
    return JsonIndex._(
        b, slot, Uint32List.fromList(starts), Uint32List.fromList(ends));
  }

  static const _quote = 0x22, _backslash = 0x5C, _comma = 0x2C;
  static const _colon = 0x3A, _openBrace = 0x7B, _closeBrace = 0x7D;
  static const _openBracket = 0x5B, _closeBracket = 0x5D;

  static int _space(Uint8List b, int i) {
    while (i < b.length) {
      final c = b[i];
      if (c != 0x20 && c != 0x0A && c != 0x0D && c != 0x09) break;
      i++;
    }
    return i;
  }

  /// The end of the string that starts at [i], past its closing quote. A
  /// backslash takes the byte after it along, so an escaped quote does not
  /// end it; the bytes of a multi-byte character are never a quote or a
  /// backslash.
  static int _string(Uint8List b, int i) {
    i++;
    while (i < b.length) {
      final c = b[i];
      if (c == _quote) return i + 1;
      i += c == _backslash ? 2 : 1;
    }
    throw const FormatException('unterminated string');
  }

  /// The name whose quoted string runs from [start] to [end].
  static String _name(Uint8List b, int start, int end) {
    for (var k = start + 1; k < end - 1; k++) {
      // escapes: decoded as JSON
      if (b[k] == _backslash) {
        return jsonFromBytes.convert(Uint8List.sublistView(b, start, end))
            as String;
      }
    }
    return utf8.decode(Uint8List.sublistView(b, start + 1, end - 1));
  }

  /// The end of the value that starts at [i]: a string, an object or a list
  /// - brackets inside strings not counted - or a number, true, false, null.
  static int _value(Uint8List b, int i) {
    if (i >= b.length) throw const FormatException('expected a value');
    final c = b[i];
    if (c == _quote) return _string(b, i);
    if (c == _openBrace || c == _openBracket) {
      var depth = 0;
      while (i < b.length) {
        final d = b[i];
        if (d == _quote) {
          i = _string(b, i);
          continue;
        }
        if (d == _openBrace || d == _openBracket) {
          depth++;
        } else if (d == _closeBrace || d == _closeBracket) {
          if (--depth == 0) return i + 1;
        }
        i++;
      }
      throw const FormatException('unterminated value');
    }
    while (i < b.length) {
      final d = b[i];
      if (d == _comma ||
          d == _closeBrace ||
          d == _closeBracket ||
          d == 0x20 ||
          d == 0x0A ||
          d == 0x0D ||
          d == 0x09) {
        break;
      }
      i++;
    }
    return i;
  }
}
