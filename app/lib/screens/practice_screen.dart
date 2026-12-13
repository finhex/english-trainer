import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../content_repository.dart';
import '../locale_store.dart';
import '../models.dart';
import '../progress_store.dart';
import '../strings.dart';
import '../widgets/page_width.dart';
import 'lesson_detail_screen.dart';
import '../reverse_practice.dart';
import '../tts_service.dart';
import '../widgets/word_order_exercise.dart';
import '../widgets/multi_select_exercise.dart';
import '../widgets/loading.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/multiple_choice_exercise.dart';
import '../widgets/gap_fill_exercise.dart';
import '../widgets/sentence_exercise.dart';
import '../widgets/copyable.dart';
import '../widgets/whole_words.dart';
import '../widgets/chosen_size.dart';

/// The practice engine for ONE practice mode (word_order OR gap_fill).
///
/// Rules:
///  * reach 70 net-correct to complete this practice;
///  * correct +1, wrong -1 (never below 0);
///  * a wrong answer reveals the correct sentence with audio;
///  * the feedback panel always shows YOUR answer and whether it was right;
///  * items cycle (reshuffled each pass) until the goal is reached.
const Color kGood = Color(0xFF3CA84B); // correct — green
const Color kBad = Color(0xFFD32F2F); // incorrect — red

class PracticeScreen extends StatefulWidget {
  final int lessonId;
  final String type; // 'word_order' | 'gap_fill'
  const PracticeScreen({super.key, required this.lessonId, required this.type});
  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final Lesson _lesson;
  late final List<PracticeItem> _pool;
  late final TtsService _tts;
  final _rng = Random();

  late List<int> _order; // indices into _pool for the current pass
  int _pos = 0;
  int _correct = 0;

  bool _ready = false;
  bool _showingFeedback = false;
  bool _lastWasCorrect = false;
  String _userAnswer = '';
  List<String> _userTiles = const [];

  late final bool _finished; // the practice was already done before this run
  late final int _goal;
  late final String _rawPos; // English POS key ('noun'…) for word_type

  @override
  void initState() {
    super.initState();
    final repo = context.read<ContentRepository>();
    _lesson = repo.byId(widget.lessonId);
    _goal = _lesson.goalFor(widget.type); // per-practice goal for this lesson
    _rawPos = _lesson.posFor(widget.type); // word_type part of speech
    _pool = _lesson.itemsOfType(widget.type);
    _tts = TtsService.shared;
    // Already finished: this run is review. The count stays at the goal, so
    // the lesson keeps the number it was finished on and the green mark, and
    // the run never "completes" a second time.
    _finished = context
        .read<ProgressStore>()
        .isPracticeCompleted(widget.lessonId, widget.type);
    // resume from saved progress if the user left mid-practice
    _correct = context
        .read<ProgressStore>()
        .practiceProgress(widget.lessonId, widget.type);
    _newPass();
    Future<void>.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _tts.dispose();
    super.dispose();
  }

  void _newPass() {
    _order = List<int>.generate(_pool.length, (i) => i)..shuffle(_rng);
    _pos = 0;
  }

  PracticeItem get _source => _pool[_order[_pos]];

  bool get _isReverse => widget.type == 'reverse';

  // The reverse practice turns each course item round, and its decoy tiles
  // are drawn at random. That has to happen once per question: done in a
  // getter it would run on every rebuild and the tray would change under the
  // learner's finger. So it is kept, and remade only when the question, the
  // pass or the language changes.
  PracticeItem? _shown;
  Object? _shownKey;
  ReverseBuilder? _builder;

  PracticeItem get _item {
    if (!_isReverse) return _source;
    final lang = _lang;
    final key = (_source, _pos, lang);
    if (_shown != null && _shownKey == key) return _shown!;
    if (_builder?.lang != lang) _builder = ReverseBuilder(_pool, lang);
    _shown = _builder!.build(_source, _rng);
    _shownKey = key;
    return _shown!;
  }

  /// What the speaker after the right answer reads - in the voice of its
  /// language (languageOf): the learner's own sentence when it is right -
  /// "she will do it" is as right as "she will make it" - and the right one
  /// when it is not, as a reader writes it (PracticeItem.english): a tenth
  /// of the answers carry the course's alternatives, "she will make / do
  /// it.", and the voice read the slash out. In the reverse practice the
  /// right answer is the learner's own language, and that is what it reads.
  String _heard = '';

  void _onResult(bool correct, String given) {
    setState(() {
      _userAnswer = given;
      _lastWasCorrect = correct;
      _showingFeedback = true;
      // nothing read out by itself - only from the speaker, when asked for
      _heard = _isReverse
          ? _item.answer
          : correct && _item.type == 'sentence'
              ? '${PracticeItem.plain(given)}${_item.endMark}'
              : _item.english;
      if (_finished) return; // review: the number stays where it was
      _correct = correct ? min(_goal, _correct + 1) : max(0, _correct - 1);
    });
    // persist after every answer so closing the app keeps your place
    context
        .read<ProgressStore>()
        .setPracticeProgress(widget.lessonId, widget.type, _correct);
  }

  void _next() {
    if (!_finished && _correct >= _goal) {
      context
          .read<ProgressStore>()
          .markPracticeCompleted(_lesson.id, widget.type, goal: _goal);
      _showComplete();
      return;
    }
    setState(() {
      _showingFeedback = false;
      _pos++;
      if (_pos >= _order.length) _newPass();
    });
  }

  String get _lang => context.read<LocaleStore>().lang;
  String get _label => practiceLabel(_lang, widget.type);
  String get _posLoc => posName(_lang, _rawPos);

  void _showComplete() {
    final lang = _lang;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('${tr(lang, 'practice_complete')} 🎉'),
        content: Text(
            '"${practiceLabel(lang, widget.type)}" · $_goal ${tr(lang, 'correct_answers')}'),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop(); // dialog
              Navigator.of(context).pop(); // practice screen
            },
            child: OneLine(tr(lang, 'done')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleStore>(); // rebuild on language change
    final lang = _lang;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: twoLineBarHeight(context),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_lesson.topicFor(lang),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${tr(lang, 'lesson')} ${_lesson.displayNo} · $_label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.primary)),
          ],
        ),
        actions: [
          // Look the rule up without losing the run: the lesson opens over the
          // practice and closing it comes straight back, score and position
          // intact.
          IconButton(
            icon: const Icon(Icons.menu_book_outlined),
            tooltip: tr(lang, 'read_lesson'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => LessonDetailScreen(
                  lessonId: _lesson.id, showPractices: false),
            )),
          ),
        ],
        bottom: PreferredSize(
          // the count's line at the text size, and the space under it
          preferredSize: Size.fromHeight(8 + atTextSize(context, 20)),
          child: PageWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: _correct / _goal,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('$_correct / $_goal'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: !_ready
          ? Loading(tr3(
              lang,
              'Loading practice…',
              'Загрузка практики…',
              'Ładowanie ćwiczeń…',
            ))
          : SafeArea(
        child: PageWidth(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _showingFeedback ? _feedback() : _exercise(),
          ),
        ),
      ),
    );
  }

  Widget _exercise() {
    final item = _item;
    final key = ValueKey('${_pos}_${_correct}_${item.answer}');
    switch (item.type) {
      case 'sentence':
        return SentenceExercise(
            key: key,
            item: item,
            lang: _lang,
            // in the reverse practice the English is the question: heard
            // from the speaker beside it, when asked for
            onSpeakPrompt: _isReverse ? () => _tts.speak(item.prompt) : null,
            onResult: (correct, given, tiles) {
              _userTiles = tiles;
              _onResult(correct, given);
            });
      case 'multiple_choice':
        return MultipleChoiceExercise(
            key: key, item: item, lang: _lang, onResult: _onResult);
      case 'multi_select':
        return MultiSelectExercise(
            key: key, item: item, lang: _lang, onResult: _onResult);
      case 'gap_fill':
      case 'word_type':
        return GapFillExercise(
            key: key,
            item: item,
            pos: _posLoc,
            lang: _lang,
            onResult: _onResult);
      case 'word_order':
      default:
        return WordOrderExercise(
            key: key, item: item, lang: _lang, onResult: _onResult);
    }
  }

  Widget _feedback() {
    final ok = _lastWasCorrect;
    final lang = _lang;
    // the speaker in one place, whatever the practice and however it went:
    // right after the right answer, which is shown every time - it was after
    // the question, after the learner's tiles or after the right answer,
    // depending
    final speaker = NotCopyable(
      child: IconButton(
        key: const ValueKey('speak-result'),
        tooltip: tr(lang, 'listen'),
        icon: const Icon(Icons.volume_up),
        onPressed: () => _tts.speak(_heard, language: languageOf(_heard)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SideScrolled(
            builder: (c) => SingleChildScrollView(
              controller: c,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(0, 0, 12, 64),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ok ? kGood : kBad,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(ok ? Icons.check_circle : Icons.cancel, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ok ? tr(lang, 'correct') : tr(lang, 'incorrect'),
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // Show the question that was asked.
        Text(tr(lang, 'question'),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: Theme.of(context).hintColor)),
        const SizedBox(height: 2),
        // the question and the right answer can be copied and heard; the
        // tiles and the buttons around them cannot
        Copyable(
            child: Text(
          // the reverse practice asked with an English sentence, so that is
          // the question to show, not the generic "put the words in order"
          _isReverse
              ? _item.prompt
              : _item.type == 'word_order'
                  ? tr(lang, 'put_words_order')
                  : _item.type == 'word_type'
                      ? (_item.isMultiSelect
                          ? '${tr(lang, 'select_all_of_type')} $_posLoc'
                          : '${tr(lang, 'select_the')} $_posLoc')
                      : _item.promptFor(lang),
          style: Theme.of(context).textTheme.titleMedium,
        )),
        const SizedBox(height: 16),
        // What the learner answered. For the course exercise each placed tile
        // is marked right or wrong, the way the original highlights a checked
        // answer rather than only passing or failing it.
        if (_item.type == 'sentence' && _userTiles.isNotEmpty) ...[
          _MarkedTiles(
              label: tr(lang, 'your_answer'),
              tiles: _userTiles,
              marks: markTiles(_item.slots, _userTiles),
              end: _item.endMark),
          const SizedBox(height: 12),
          Copyable(
              child: _AnswerRow(
                  label: tr(lang, 'correct_answer'),
                  text: _item.displayAnswer,
                  good: true,
                  action: speaker)),
        ] else if (ok) ...[
          Copyable(
              child: _AnswerRow(
                  label: tr(lang, 'your_answer'),
                  text: _item.displayAnswer.isNotEmpty
                      ? _item.displayAnswer
                      : (_userAnswer.isEmpty ? '—' : _userAnswer),
                  good: true,
                  action: speaker)),
        ] else ...[
          _AnswerRow(
            label: tr(lang, 'your_answer'),
            text: _userAnswer.isEmpty ? '—' : _userAnswer,
            good: false,
          ),
          const SizedBox(height: 12),
          Copyable(
              child: _AnswerRow(
                  label: tr(lang, 'correct_answer'),
                  text: _item.displayAnswer,
                  good: true,
                  action: speaker)),
        ],
        if (_item.explanationFor(lang).trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Copyable(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_item.explanationFor(lang), style: Theme.of(context).textTheme.bodyMedium),
              ),
            ),
          ),
        ],
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        const SizedBox(height: 12),
        SafeArea(
          top: false,
          bottom: true,
          minimum: const EdgeInsets.only(bottom: 4),
          child: FilledButton(
            onPressed: _next,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr(lang, 'next')),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnswerRow extends StatelessWidget {
  final String label;
  final String text;
  final bool good;
  final Widget? action; // the speaker, right after the sentence it reads
  const _AnswerRow(
      {required this.label,
      required this.text,
      required this.good,
      this.action});

  @override
  Widget build(BuildContext context) {
    final color = good ? kGood : kBad;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: Theme.of(context).hintColor)),
        const SizedBox(height: 2),
        Row(
          children: [
            TextSizedIcon(good ? Icons.check : Icons.close,
                size: 18, color: color),
            const SizedBox(width: 6),
            // as wide as the sentence, so the speaker comes right after it,
            // not at the far side of the screen
            Flexible(
              child: Text(text,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: color, fontWeight: FontWeight.w600)),
            ),
            if (action != null) action!,
          ],
        ),
      ],
    );
  }
}

/// The learner's placed tiles, each colored by whether it fits the sentence.
class _MarkedTiles extends StatelessWidget {
  final String label;
  final List<String> tiles;
  final List<bool> marks;
  final String end; // the sentence's "?" or "!", after the last tile
  const _MarkedTiles(
      {required this.label,
      required this.tiles,
      required this.marks,
      this.end = ''});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style:
                TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < tiles.length; i++)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: (i < marks.length && marks[i] ? kGood : kBad)
                      .withValues(alpha: 0.15),
                  border: Border.all(
                      color: i < marks.length && marks[i] ? kGood : kBad),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(tiles[i],
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: i < marks.length && marks[i] ? kGood : kBad)),
              ),
            if (end.isNotEmpty)
              Text(end,
                  style: TextStyle(
                      fontSize: 20,
                      color: Theme.of(context).colorScheme.onSurface)),
          ],
        ),
      ],
    );
  }
}
