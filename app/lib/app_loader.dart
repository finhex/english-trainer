import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'content_repository.dart';
import 'docs/doc_reading.dart';
import 'list_header.dart';
import 'locale_store.dart';
import 'main.dart' show EnglishTrainerApp;
import 'polish_pack.dart';
import 'progress_store.dart';
import 'strings.dart';
import 'text_scale_store.dart';
import 'theme_store.dart';
import 'tts_service.dart';
import 'vocab_repository.dart';
import 'widgets/chosen_size.dart';
import 'words_store.dart';
import 'window_pin_store.dart';

/// The app's start: its window at once, showing how its loading goes - a
/// line filling up, the per cent, and what is being loaded - and the app
/// itself once everything it reads is in.
///
/// The files were read on the screen's own thread before the first frame:
/// a phone sat on its splash and a computer on an empty window for seconds,
/// and the app was slow to take its first taps after (Settings would not
/// open). They are made on threads of their own now, two at a time
/// (AssetJson).
class AppLoader extends StatefulWidget {
  final LocaleStore locale;
  final TextScaleStore textScale;
  final ThemeStore theme;
  const AppLoader(
      {super.key,
      required this.locale,
      required this.textScale,
      required this.theme});

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader> {
  // each part's share of the whole, and how far it has got, 0 to 1
  static const _share = {'content': 0.35, 'vocab': 0.55, 'rest': 0.10};
  final _done = {'content': 0.0, 'vocab': 0.0, 'rest': 0.0};
  Widget? _app;
  bool _failed = false;

  double get _progress =>
      _share.keys.fold(0.0, (a, part) => a + _share[part]! * _done[part]!);

  /// What is being loaded: the first part, in this order, not yet in.
  String get _step {
    if (_done['content']! < 1) return 'loading_content';
    if (_done['vocab']! < 1) return 'loading_vocab';
    if (_done['rest']! < 1) return 'loading_progress';
    return 'loading_done';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _set(String part, double done) {
    if (mounted) setState(() => _done[part] = math.max(_done[part]!, done));
  }

  Future<void> _load() async {
    try {
      // in this order in the line of files made two at a time (AssetJson):
      // the lessons, the first screen; the Polish layers, small; the
      // vocabulary
      final content = ContentRepository.load().then((c) {
        _set('content', 1);
        return c;
      });
      final polish = PolishPack.load();
      final vocab = VocabRepository.load(onProgress: (v) => _set('vocab', v));
      await polish;
      final progress = await ProgressStore.load();
      final words = await WordsStore.load();
      final windowPin = await WindowPinStore.load();
      await DocReading.instance.load();
      await TtsService.shared.load();
      await ListHeader.instance.load();
      _set('rest', 1);
      final c = await content, v = await vocab;
      if (!mounted) return;
      setState(() => _app = EnglishTrainerApp(
            content: c,
            progress: progress,
            vocab: v,
            wordsStore: words,
            windowPin: windowPin,
            locale: widget.locale,
            textScale: widget.textScale,
            theme: widget.theme,
          ));
    } catch (e, stack) {
      FlutterError.reportError(FlutterErrorDetails(
          exception: e, stack: stack, library: 'the app loader'));
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() {
      _failed = false;
      _done.updateAll((_, __) => 0);
    });
    _load();
  }

  @override
  Widget build(BuildContext context) =>
      _app ??
      MaterialApp(
        title: 'English Trainer',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: widget.theme.mode,
        // the chosen size on this screen, as in the app (chosen_size.dart)
        builder: (context, child) =>
            ChosenSize(chosen: widget.textScale.scale, child: child!),
        home: _Loading(
          lang: widget.locale.lang,
          progress: _progress,
          step: _step,
          failed: _failed,
          onRetry: _retry,
        ),
      );
}

/// The loading screen: the app's icon and name, a line that fills up, and
/// under it what is being loaded and how far, in per cent.
class _Loading extends StatelessWidget {
  final String lang;
  final double progress;
  final String step;
  final bool failed;
  final VoidCallback onRetry;
  const _Loading(
      {required this.lang,
      required this.progress,
      required this.step,
      required this.failed,
      required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (progress * 100).floor();
    // wider with the text size, as every page is (page_width.dart)
    final width = 420 * MediaQuery.textScalerOf(context).scale(14) / 14;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset('assets/icon/icon.png',
                        width: 80,
                        height: 80,
                        // decoded at the size it is drawn: the file is
                        // 1024 pixels square
                        cacheWidth:
                            (80 * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        // faded in once read, a frame or two in, where it
                        // would pop up
                        frameBuilder: (context, child, frame, sync) => sync
                            ? child
                            : AnimatedOpacity(
                                opacity: frame == null ? 0 : 1,
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut,
                                child: child)),
                  ),
                  const SizedBox(height: 16),
                  Text('English Trainer',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 28),
                  if (!failed) ...[
                    Semantics(
                      label: tr(lang, step),
                      value: '$percent%',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                            key: const ValueKey('loading-bar'),
                            value: progress,
                            minHeight: 8),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(tr(lang, step))),
                        const SizedBox(width: 12),
                        Text('$percent%',
                            style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ] else ...[
                    Text(tr(lang, 'loading_failed'),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: onRetry, child: Text(tr(lang, 'retry'))),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
