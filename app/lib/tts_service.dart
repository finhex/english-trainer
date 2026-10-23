import 'dart:async';
import 'dart:io' show Platform, Process, ProcessException, ProcessStartMode;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Speech ("озвучка"): English, what the app teaches, or the language a
/// text is written in ([languageOf]), in the system's own voices - Android's,
/// iOS's, macOS's and Windows' through flutter_tts. On Linux, which
/// flutter_tts does not reach, every speaker in the app was silent; there
/// the desktop's speech service reads instead, speech-dispatcher, or
/// espeak-ng itself. Where there is no voice at all it is silent rather
/// than failing.
class TtsService {
  /// One for the whole app: an utterance stops the one before it, wherever
  /// that was started.
  static final shared = TtsService();

  /// What would have been read out, under `flutter test`: there nothing is
  /// spoken - not on the machine the tests run on, through its speakers.
  @visibleForTesting
  static final spoken = <(String text, String language)>[];
  static final _testing =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  final FlutterTts _tts = FlutterTts();
  String? _language;
  final _linux = !kIsWeb && Platform.isLinux ? _SpeechDispatcher() : null;

  /// How loud it reads, in per cent of the voice's own loudness: 100, as
  /// loud as it read before there was a choice, down to 0, where nothing is
  /// read. Chosen in the settings, and kept.
  final volume = ValueNotifier<int>(100);
  static const _volumeKey = 'speech_volume';

  /// Whether selected text has Listen beside Copy (Copyable): on, unless
  /// turned off in the settings.
  final listenInMenu = ValueNotifier<bool>(true);
  static const _listenKey = 'listen_in_menu';
  // the volume the system's voice was last given
  int? _volumeSet;

  /// The volume chosen before, and whether Listen is in the menu, read as
  /// the app starts.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    volume.value = (prefs.getInt(_volumeKey) ?? 100).clamp(0, 100);
    listenInMenu.value = prefs.getBool(_listenKey) ?? true;
  }

  Future<void> setListenInMenu(bool on) async {
    listenInMenu.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_listenKey, on);
  }

  Future<void> setVolume(int percent) async {
    volume.value = percent.clamp(0, 100);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_volumeKey, volume.value);
  }

  Future<void> _ensure(String language) async {
    if (_language == language) return;
    try {
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(0.45);
      _language = language;
    } catch (e) {
      debugPrint('TTS unavailable: $e');
    }
  }

  /// Reads [text] out, in [language] - English by default - at the volume
  /// chosen.
  Future<void> speak(String text, {String language = 'en-US'}) async {
    final loud = volume.value;
    if (text.trim().isEmpty || loud == 0) return;
    if (_testing) {
      spoken.add((text, language));
      return;
    }
    final linux = _linux;
    if (linux != null) return linux.speak(text, language, loud);
    try {
      await _ensure(language);
      if (_volumeSet != loud) {
        await _tts.setVolume(loud / 100);
        _volumeSet = loud;
      }
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS speak failed: $e');
    }
  }

  Future<void> dispose() async {
    if (_testing) return;
    try {
      await (_linux?.stop() ?? _tts.stop());
    } catch (_) {}
  }
}

/// The language [text] is written in, for a voice to read it: Russian in
/// Cyrillic, Polish with its own letters, English otherwise.
String languageOf(String text) {
  final cyrillic = _cyrillic.allMatches(text).length;
  final latin = _latin.allMatches(text).length;
  if (cyrillic > latin) return 'ru-RU';
  if (_polish.hasMatch(text)) return 'pl-PL';
  return 'en-US';
}

final _cyrillic = RegExp('[Ѐ-ӿ]');
final _latin = RegExp('[A-Za-z]');
final _polish = RegExp('[ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]');

/// Linux's speech: speech-dispatcher, the desktop's speech service (what a
/// screen reader speaks through, and the voice its settings chose), or -
/// where it is not installed - espeak-ng itself. A little slower than
/// either speaks by default, for a learner's ear.
class _SpeechDispatcher {
  bool? _dispatcher;
  Process? _espeak;

  Future<void> speak(String text, String language, int volume) async {
    await stop();
    final (dispatcher, espeak) = linuxSpeech(text, language, volume);
    if (_dispatcher ?? true) {
      try {
        await Process.start('spd-say', dispatcher,
            mode: ProcessStartMode.detached);
        _dispatcher = true;
        return;
      } on ProcessException {
        _dispatcher = false;
      }
    }
    try {
      final p = await Process.start('espeak-ng', espeak);
      unawaited(p.stdout.drain<void>());
      unawaited(p.stderr.drain<void>());
      _espeak = p;
    } on ProcessException catch (e) {
      debugPrint('No speech on this system: $e');
    }
  }

  Future<void> stop() async {
    _espeak?.kill();
    _espeak = null;
    if (_dispatcher ?? false) {
      try {
        await Process.run('spd-say', ['--cancel']);
      } on ProcessException {
        _dispatcher = false;
      }
    }
  }
}

/// What Linux's speech is given to read [text] in [language] at [volume] per
/// cent: speech-dispatcher's spd-say, and espeak-ng's. spd-say's volume runs
/// from -100 to +100, and +100 is the voice's own loudness (DefaultVolume in
/// speechd.conf), so 100% is +100, as loud as it read before; espeak-ng's
/// from 0 to 200, its own loudness at 100.
@visibleForTesting
(List<String> spdSay, List<String> espeakNg) linuxSpeech(
    String text, String language, int volume) {
  // en-US, ru, pl: the codes its voices go by
  final lang = language.startsWith('en') ? 'en-US' : language.split('-').first;
  return (
    [
      '--language', lang, '--rate', '-30', //
      '--volume', '${2 * volume - 100}', '--', text,
    ],
    [
      '-v', lang == 'en-US' ? 'en-us' : lang, '-s', '140', //
      '-a', '$volume', '--', text,
    ],
  );
}
