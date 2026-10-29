import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:english_trainer/content_repository.dart';
import 'package:english_trainer/docs/doc_reading.dart';
import 'package:english_trainer/docs/doc_view.dart';
import 'package:english_trainer/locale_store.dart';
import 'package:english_trainer/main.dart';
import 'package:english_trainer/models.dart';
import 'package:english_trainer/polish_pack.dart';
import 'package:english_trainer/progress_store.dart';
import 'package:english_trainer/screens/book_screen.dart';
import 'package:english_trainer/text_scale_store.dart';
import 'package:english_trainer/theme_store.dart';
import 'package:english_trainer/vocab_repository.dart';
import 'package:english_trainer/words_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'every_screen.dart';

/// The book's chapters and the guides' pages, read through at a large text
/// size on a phone and on a computer: every list's numbers on one line, no
/// word broken over two, nothing laid out past its room.
///
/// At 200% a numbered list's "3." fell apart into "3" and "." and a "10."
/// into three lines - in 188 of the book's 339 chapters, and the guides'
/// lists past nine at any size. A few pages are read here, the ones that
/// showed it among them; `SWEEP_ALL=1` reads every one (an hour or two), and
/// `SWEEP_SHOTS=<folder>` keeps a picture of each page's top there.
void main() {
  final env = Platform.environment;
  final all = env['SWEEP_ALL'] == '1';
  final shots = env['SWEEP_SHOTS'];
  late ContentRepository content;
  late VocabRepository vocab;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    await PolishPack.load();
    content = await ContentRepository.load();
    vocab = await VocabRepository.load();
  });

  for (final (lang, scale, size) in [
    // a phone, the most a phone has; the longest words
    ('ru', 2.0, const Size(411, 860)),
    // a 1080p laptop's window at 200%, and at the most it has
    ('en', 2.0, const Size(1920, 998)),
    ('ru', 4.0, const Size(1920, 998)),
    // the narrowest window 300% is had in
    ('en', 3.0, const Size(600, 900)),
  ]) {
    for (final docs in [false, true]) {
      testWidgets(
          '${docs ? 'the guides' : 'the book'}: $lang, '
          '${(scale * 100).round()}%, ${size.width.round()}x'
          '${size.height.round()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        DocPages.forget();
        final stores = (await tester.runAsync(() async {
          final s = (
            await ProgressStore.load(),
            await WordsStore.load(),
            await LocaleStore.load(),
            await TextScaleStore.load(),
            await ThemeStore.load(),
          );
          await DocReading.instance.load();
          await s.$3.setLang(lang);
          await s.$4.setScale(scale);
          await s.$5.setMode('dark');
          return s;
        }))!;
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: EnglishTrainerApp(
            content: content,
            progress: stores.$1,
            vocab: vocab,
            wordsStore: stores.$2,
            locale: stores.$3,
            textScale: stores.$4,
            theme: stores.$5,
          ),
        ));

        Future<void> settle() async {
          for (var i = 0; i < 80; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)));
            await tester.pump(const Duration(milliseconds: 50));
            if (i > 4 &&
                find.byType(CircularProgressIndicator).evaluate().isEmpty &&
                !tester.binding.hasScheduledFrame) {
              break;
            }
          }
        }

        await settle();
        final order = docs ? content.docsOrder : content.bookOrder;
        final picks = all
            ? [for (var i = 0; i < order.length; i++) i]
            : _sample(order, docs);
        final problems = <String, Set<String>>{};
        for (final i in picks) {
          final page = order[i];
          final name = '${page.id} ${page.title}';
          tester.state<NavigatorState>(find.byType(Navigator)).push(
              MaterialPageRoute<void>(
                  builder: (_) =>
                      ChapterReaderScreen(chapters: order, index: i)));
          await settle();
          if (shots != null) {
            await _shot(tester, key, shots, docs, lang, scale, size, page);
          }
          // down the page, a screen at a time, as far as 30 screens
          final lists = find
              .byType(Scrollable)
              .evaluate()
              .map((e) => (e as StatefulElement).state as ScrollableState)
              .where((s) => s.position.axis == Axis.vertical)
              .toList()
            ..sort((a, b) => b.position.maxScrollExtent
                .compareTo(a.position.maxScrollExtent));
          final p = lists.isEmpty ? null : lists.first.position;
          final steps = p == null
              ? 0
              : math.min(30, (p.maxScrollExtent / (size.height * 0.8)).ceil());
          for (var step = 0; step <= steps; step++) {
            if (p != null && steps > 0) {
              p.jumpTo(p.maxScrollExtent * step / steps);
              await tester.pump();
              await settle();
            }
            final found = {
              ...brokenMarks(tester),
              ...brokenWords(tester),
              ...nestedScrollbars(tester),
            };
            if (found.isNotEmpty) (problems[name] ??= {}).addAll(found);
          }
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await settle();
        }
        expect(problems, isEmpty,
            reason: problems.entries
                .map((e) => '${e.key}:\n  ${e.value.take(6).join('\n  ')}')
                .join('\n'));
      }, timeout: Timeout(Duration(minutes: all ? 240 : 15)));
    }
  }
}

/// A few pages: the one the broken numbers were seen on (Connected Speech),
/// the longest list (Appendix F, its 100 idioms), the two whose
/// transcriptions broke where the text's were kept whole - in code (Chapter
/// 3, `/ˌʌn.dəˈstænd/`) and in a table (Chapter 11, /təˈmeɪtoʊ/), the
/// guide whose table had a scrollbar inside its card's (Verb
/// complementation) - and others spread through.
List<int> _sample(List<Lesson> order, bool docs) {
  final picks = <int>{};
  if (docs) {
    for (var i = 0; i < order.length; i++) {
      if (order[i].title.startsWith('Verb complementation')) picks.add(i);
    }
  } else {
    for (var i = 0; i < order.length; i++) {
      final t = order[i].title;
      if (['Chapter 3.', 'Chapter 10.', 'Chapter 11.', 'Appendix F.']
          .any(t.startsWith)) {
        picks.add(i);
      }
    }
  }
  final rng = math.Random(7);
  while (picks.length < (docs ? 6 : 8)) {
    picks.add(rng.nextInt(order.length));
  }
  return picks.toList()..sort();
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String folder, bool docs,
    String lang, double scale, Size size, Lesson page) async {
  final bytes = await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await b.toImage(pixelRatio: 0.5);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!;
  });
  Directory(folder).createSync(recursive: true);
  File('$folder/${docs ? 'guide' : 'book'}-$lang-${(scale * 100).round()}'
          '-${size.width.round()}-${page.id}.png')
      .writeAsBytesSync(bytes!.buffer.asUint8List());
}
