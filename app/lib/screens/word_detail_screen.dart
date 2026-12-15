import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../dictionary_shards.dart';
import '../locale_store.dart';
import '../strings.dart';
import '../vocab_models.dart';
import '../vocab_repository.dart';
import '../words_store.dart';
import '../tts_service.dart';
import '../widgets/cambridge_entry.dart';
import '../widgets/diki_entry.dart';
import '../widgets/wooordhunt_entry.dart';
import '../widgets/yadictionary_entry.dart';
import '../widgets/copyable.dart';
import '../widgets/ctrl_f_listener.dart';
import '../widgets/loading.dart';
import '../widgets/reader_find_bar.dart';
import '../widgets/whole_list.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/whole_words.dart';
import '../widgets/page_width.dart';
import '../widgets/chosen_size.dart';
import 'word_list_screen.dart';

/// FreeDict's Wiktionary data names parts of speech in shorthand; the page
/// shows them in full.
const _shortPos = {
  'adj': 'adjective',
  'adv': 'adverb',
  'intj': 'interjection',
  'prep': 'preposition',
  'pron': 'pronoun',
  'det': 'determiner',
  'conj': 'conjunction',
  'num': 'numeral',
  'name': 'proper noun',
  'prep_phrase': 'prepositional phrase',
  'postp': 'postposition',
};

String _fullPos(String pos) => _shortPos[pos] ?? pos.replaceAll('_', ' ');

/// Part-of-speech label: English in EN mode, "прилагательное (adjective)" in RU
/// mode so both languages are visible (Russian first, English in parens).
/// Cambridge can give two at once ("adjective, adverb"); each is named.
String _posLabel(String lang, String pos) => [
      for (final part in pos.split(', '))
        if (lang == 'ru' && posName('ru', _fullPos(part)) != _fullPos(part))
          '${posName('ru', _fullPos(part))} (${_fullPos(part)})'
        else
          posName(lang, _fullPos(part)),
    ].join(', ');

/// A distinct color per part of speech (chips / headers).
Color _posColor(String pos) {
  switch (_fullPos(pos)) {
    case 'noun':
      return const Color(0xFF2F80ED); // blue
    case 'verb':
      return const Color(0xFF27AE60); // green
    case 'adjective':
      return const Color(0xFFE67E22); // orange
    case 'adverb':
      return const Color(0xFF9B51E0); // purple
    default:
      return const Color(0xFF7F8C8D); // grey
  }
}

/// A word with a plain-English explanation (when available), its part(s) of
/// speech, pronunciation (TTS), and all its dictionary meanings.
/// When opened in "random" mode (a pool is given) it shows a Next button.
class WordDetailScreen extends StatefulWidget {
  final Word word;
  final List<Word>? randomPool; // non-null → discovery mode with "Next word"
  final bool randomIncludeKnown; // start with learned words included?
  const WordDetailScreen(
      {super.key,
      required this.word,
      this.randomPool,
      this.randomIncludeKnown = false});
  @override
  State<WordDetailScreen> createState() => _WordDetailScreenState();
}

class _WordDetailScreenState extends State<WordDetailScreen> {
  final TtsService _tts = TtsService.shared;
  final ScrollController _scroll = ScrollController();
  final List<Word> _randomBackStack = [];
  bool _ready = false;
  bool _findOpen = false;
  final _findCtrl = TextEditingController();
  final _findFocus = FocusNode();
  int _activeMatch = 0;
  List<String> _findSnippets = const [];
  final _rng = Random();
  late Word _word;
  late bool _includeKnown; // toggle: include learned words in the rotation

  // Which dictionary the meanings come from: Cambridge when the word has it
  // (it has by far the most), remembered across words for the session.
  static String _srcChoice = 'cambridge'; // one of [_allSources]
  static const _allSources = [
    'cambridge',
    'diki',
    'wooordhunt',
    'yadictionary',
    'wordnet',
    'freedict'
  ];
  // the dictionaries read from files, in the order they are loaded
  static final _files = [cambridge, diki, wooordhunt, yadictionary];
  // the dictionary tapped on this page - shown even when it lacks the word
  String? _tapped;
  bool _dictSwitching = false;
  int _dictSwitchSeq = 0;

  void _selectDictionary(String source) {
    final seq = ++_dictSwitchSeq;
    setState(() {
      _srcChoice = source;
      _tapped = source;
      _dictSwitching = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 28), () {
        if (!mounted || seq != _dictSwitchSeq) return;
        setState(() => _dictSwitching = false);
      });
    });
  }

  // The dictionaries in files for a word, loaded together, one future per
  // word so rebuilding the page does not start the load again.
  final _dictionaries = <String, Future<List<List<Map<String, dynamic>>>>>{};

  Future<List<List<Map<String, dynamic>>>> _dictionariesFor(String word) =>
      _dictionaries.putIfAbsent(word,
          () => Future.wait([for (final f in _files) f.entriesFor(word)]));

  List<List<Map<String, dynamic>>>? _loadedFor(String word) {
    final all = [for (final f in _files) f.loaded(word)];
    return all.contains(null) ? null : [for (final d in all) d!];
  }

  @override
  void initState() {
    super.initState();
    _word = widget.word;
    _includeKnown = widget.randomIncludeKnown;
    Future<void>.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _ready = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<WordsStore>().recordViewed(_word.word);
    });
  }

  @override
  void dispose() {
    _tts.dispose();
    _findCtrl.dispose();
    _findFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // In random mode the next word is picked ahead and its dictionaries start
  // loading at once, so "Next word" opens a page that is already there.
  Word? _upcoming;

  Word? _pick(WordsStore store) {
    final pool = widget.randomPool;
    if (pool == null || pool.isEmpty) return null;
    bool other(Word w) => w.word != _word.word;
    // honor the "show learned" toggle; fall back to any (except current)
    var pick = pool
        .where((w) => other(w) && (_includeKnown || !store.isKnown(w.word)))
        .toList();
    if (pick.isEmpty) pick = pool.where(other).toList();
    return pick.isEmpty ? null : pick[_rng.nextInt(pick.length)];
  }

  void _prepareNext(WordsStore store) {
    final next = _pick(store);
    _upcoming = next;
    if (next == null) return;
    // a failed load is not kept: opening the word will try again
    _dictionariesFor(next.word)
        .then((_) {}, onError: (_) => _dictionaries.remove(next.word));
  }

  void _next(WordsStore store) {
    var next = _upcoming;
    if (next == null ||
        next.word == _word.word ||
        (!_includeKnown && store.isKnown(next.word))) {
      next = _pick(store);
    }
    if (next == null) return;
    final prevWord = _word;
    setState(() {
      _randomBackStack.add(prevWord);
      if (_randomBackStack.length > 100) _randomBackStack.removeAt(0);
      _dictionaries.remove(_word.word);
      _word = next!;
      _tapped = null; // the next word opens on a dictionary that has it
      _dictSwitching = false;
      _dictSwitchSeq++;
      _activeMatch = 0;
    });
    store.recordViewed(_word.word);
    _prepareNext(store);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }


  void _prevRandom(WordsStore store) {
    if (_randomBackStack.isEmpty) return;
    final prev = _randomBackStack.removeLast();
    setState(() {
      _word = prev;
      _tapped = null;
      _dictSwitching = false;
      _dictSwitchSeq++;
      _activeMatch = 0;
    });
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    store.recordViewed(_word.word);
  }

  void _openFind() {
    setState(() => _findOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _findFocus.requestFocus();
        _findCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _findCtrl.text.length,
        );
      }
    });
  }

  List<String> _collectWordMatches(
      Word w, VocabRepository repo, String lang, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final trForLang = w.translationsFor(lang);
    final pool = <String>[
      w.word,
      if (w.simple.isNotEmpty) w.simple,
      if (trForLang.isNotEmpty) trForLang.join(', '),
      if (w.ru.isNotEmpty && lang != 'ru') w.ru.join(', '),
      for (final ex in w.myExamples) ex,
      for (final s in w.senses) ...[
        if (s.definition.isNotEmpty) '${s.pos}: ${s.definition}',
        if (s.example.isNotEmpty) s.example,
        if (s.ru.isNotEmpty) s.ru.join(', '),
      ],
      for (final e in repo.extraTranslationsFor(w.word).entries)
        '${repo.dictionaryLanguageName(e.key)}: ${e.value.join(', ')}',
    ];
    final hits = <String>[];
    for (final chunk in pool) {
      if (chunk.toLowerCase().contains(q)) {
        hits.add(chunk);
      }
    }
    return hits;
  }

  void _stepWordMatch(int delta) {
    if (_findSnippets.isEmpty) return;
    setState(() {
      _activeMatch = (_activeMatch + delta) % _findSnippets.length;
      if (_activeMatch < 0) _activeMatch += _findSnippets.length;
    });
    if (_scroll.hasClients && _findSnippets.length > 1) {
      final frac = _activeMatch / (_findSnippets.length - 1);
      final target = (_scroll.position.maxScrollExtent * frac)
          .clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.animateTo(target,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  TextSpan _highlightedSnippet(String text, String query, TextStyle? base) {
    final q = query.trim();
    if (q.isEmpty) return TextSpan(text: text, style: base);
    final re = RegExp(RegExp.escape(q), caseSensitive: false);
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: base));
      }
      spans.add(TextSpan(
        text: m.group(0),
        style: (base ?? const TextStyle()).copyWith(
          backgroundColor: const Color(0xFFFF9800),
          color: Colors.black,
          fontWeight: FontWeight.bold,
        ),
      ));
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: base));
    }
    return TextSpan(children: spans);
  }
  Future<void> _toggleKnownWithConfirm(
      WordsStore store, LocaleStore locale, Word w, bool known) async {
    if (!locale.askKnownConfirm) {
      await store.setKnown(w.word, !known);
      return;
    }
    final lang = locale.lang;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          known
              ? tr3(
                  lang,
                  'Remove from known?',
                  'Убрать из изученных?',
                  'Usunąć ze znanych?',
                )
              : tr3(
                  lang,
                  'Mark as known?',
                  'Отметить как изученное?',
                  'Oznaczyć jako znane?',
                ),
        ),
        content: Text(
          known
              ? tr3(
                  lang,
                  'Unmark "${w.word}" as known?',
                  'Убрать слово «${w.word}» из изученных?',
                  'Usunąć słowo «${w.word}» ze znanych?',
                )
              : tr3(
                  lang,
                  'Mark "${w.word}" as known?',
                  'Отметить слово «${w.word}» как изученное?',
                  'Oznaczyć słowo «${w.word}» jako znane?',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr3(lang, 'No', 'Нет', 'Nie')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr3(lang, 'Yes', 'Да', 'Tak')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await store.setKnown(w.word, !known);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _word;
    final store = context.watch<WordsStore>();
    final locale = context.watch<LocaleStore>();
    final lang = locale.lang;
    final known = store.isKnown(w.word);
    final scheme = Theme.of(context).colorScheme;
    final isRandom = widget.randomPool != null;
    if (isRandom && _upcoming == null) _prepareNext(store);

    // group dictionary senses by part of speech
    final byPos = <String, List<Sense>>{};
    for (final s in w.senses) {
      byPos.putIfAbsent(s.pos, () => []).add(s);
    }

    final repoForFind = context.watch<VocabRepository>();
    _findSnippets = _findOpen ? _collectWordMatches(w, repoForFind, lang, _findCtrl.text) : const [];
    if (_findSnippets.isNotEmpty && _activeMatch >= _findSnippets.length) {
      _activeMatch = 0;
    }
    return CtrlFScope(
      onCtrlF: _openFind,
      child: Scaffold(
      extendBody: false,
      appBar: AppBar(
        title: Text(isRandom ? tr(lang, 'random_word') : w.word, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: tr3(lang, 'Find (Ctrl+F)', 'Поиск (Ctrl+F)', 'Szukaj (Ctrl+F)'),
            onPressed: () {
              if (_findOpen) {
                setState(() {
                  _findOpen = false;
                  _findCtrl.clear();
                  _activeMatch = 0;
                });
              } else {
                _openFind();
              }
            },
          ),
          if (isRandom)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                selected: _includeKnown,
                showCheckmark: false,
                avatar: TextSizedIcon(
                    _includeKnown ? Icons.done_all : Icons.school_outlined,
                    size: 18),
                label: Text(tr(lang, 'show_known')),
                onSelected: (v) => setState(() => _includeKnown = v),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_findOpen)
            ReaderFindBar(
              controller: _findCtrl,
              focusNode: _findFocus,
              matchCount: _findSnippets.length,
              activeMatch: _activeMatch,
              onChanged: () => setState(() => _activeMatch = 0),
              onPrev: () => _stepWordMatch(-1),
              onNext: () => _stepWordMatch(1),
              onClose: () => setState(() {
                _findOpen = false;
                _findCtrl.clear();
                _activeMatch = 0;
              }),
            ),
          if (_findOpen && _findSnippets.isNotEmpty)
            Material(
              color: scheme.secondaryContainer.withValues(alpha: 0.65),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        _highlightedSnippet(
                          _findSnippets[_activeMatch],
                          _findCtrl.text,
                          Theme.of(context).textTheme.bodyMedium,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: !_ready
                ? Loading(tr3(
                    lang,
                    'Loading word…',
                    'Загрузка слова…',
                    'Ładowanie słowa…',
                  ))
                : Copyable(
          child: SideScrollbar(
              controller: _scroll,
              child: LayoutBuilder(
                  builder: (context, box) => ListView(
                        controller: _scroll,
                        scrollCacheExtent:
                            wholeList, // a still scrollbar (whole_list.dart)
                        padding: EdgeInsets.fromLTRB(16, 16, 16, 140 + MediaQuery.paddingOf(context).bottom) +
                            pageSides(box.maxWidth, pageWidth(context)),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(w.word,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold)),
                              ),
                              IconButton.filledTonal(
                                icon: const Icon(Icons.volume_up),
                                onPressed: () => _tts.speak(w.word),
                              ),
                            ],
                          ),
                          // IPA transcription — British (UK) and American (US), when available
                          Builder(builder: (context) {
                            final repo = context.read<VocabRepository>();
                            final uk = repo.ipaUk(w.word);
                            final us = repo.ipaUs(w.word);
                            if (uk.isEmpty && us.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            final hint = Theme.of(context).hintColor;
                            final scheme = Theme.of(context).colorScheme;
                            TextSpan part(String label, String ipa) =>
                                TextSpan(children: [
                                  TextSpan(
                                      text: '$label ',
                                      style: TextStyle(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12)),
                                  TextSpan(
                                      children: unbrokenSpans(
                                          '/$ipa/  ',
                                          TextStyle(
                                              color: hint, fontSize: 15))),
                                ]);
                            // if both sides are identical, show it once without labels
                            if (uk == us || uk.isEmpty || us.isEmpty) {
                              final one = uk.isNotEmpty ? uk : us;
                              return Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text.rich(TextSpan(
                                    children: unbrokenSpans('/$one/',
                                        TextStyle(color: hint, fontSize: 15)))),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text.rich(TextSpan(
                                  children: [part('UK', uk), part('US', us)])),
                            );
                          }),
                          // Extra custom language dictionaries (ES, DE, FR, UK, etc.)
                          Builder(builder: (context) {
                            final repo = context.watch<VocabRepository>();
                            final extra = repo.extraTranslationsFor(w.word);
                            if (extra.isEmpty) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final entry in extra.entries)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Text.rich(
                                        TextSpan(
                                          style: Theme.of(context).textTheme.titleMedium,
                                          children: [
                                            TextSpan(
                                              text: '${repo.dictionaryLanguageName(entry.key)}: ',
                                              style: TextStyle(
                                                color: Theme.of(context).hintColor,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                            TextSpan(
                                              text: entry.value.join(', '),
                                              style: TextStyle(
                                                color: scheme.primary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                          // Polish translations, when the pack has this word
                          if (lang == 'pl' &&
                              w.translationsFor(lang).isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(w.translationsFor(lang).join(' · '),
                                style: Theme.of(context).textTheme.titleMedium),
                          ],
                          // Russian translations grouped by part of speech (once, not repeated)
                          if (lang == 'ru' && w.ruByPos.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            for (final entry in w.ruByPos.entries)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                // Text.rich, not RichText: a bare RichText takes no part in a
                                // selection, so this one line - the Russian translations -
                                // was the only text on the page that could not be copied
                                child: Text.rich(
                                  TextSpan(
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                    children: [
                                      TextSpan(
                                        text: '${_posLabel(lang, entry.key)}: ',
                                        style: TextStyle(
                                            color: Theme.of(context).hintColor,
                                            fontStyle: FontStyle.italic),
                                      ),
                                      TextSpan(
                                        text: entry.value.join(', '),
                                        style: TextStyle(
                                            color: scheme.primary,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          const SizedBox(height: 10),
                          NotCopyable(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Chip(
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  label: Text(levelLabel(lang, w.levelName)),
                                ),
                                const SizedBox(height: 12),
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                    backgroundColor: known
                                        ? const Color(0xFF3CA84B)
                                        : null,
                                    foregroundColor:
                                        known ? Colors.white : null,
                                  ),
                                  icon: Icon(known
                                      ? Icons.check_circle
                                      : Icons.school_outlined),
                                  label: OneLine(known
                                      ? tr(lang, 'known')
                                      : tr(lang, 'mark_known')),
                                  onPressed: () => _toggleKnownWithConfirm(
                                      store, locale, w, known),
                                ),
                                if (w.pos.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      for (final p in w.pos)
                                        Chip(
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          label: Text(
                                              posName(lang, _fullPos(p)),
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight:
                                                      FontWeight.w600)),
                                          backgroundColor: _posColor(p),
                                          side: BorderSide.none,
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // irregular verb forms (V1 · V2 · V3), when the word is one
                          Builder(builder: (context) {
                            final forms = context
                                .read<VocabRepository>()
                                .irregularForms(w.word);
                            if (forms == null || forms.length < 3) {
                              return const SizedBox.shrink();
                            }
                            final scheme = Theme.of(context).colorScheme;
                            Widget cell(String label, String form) => Expanded(
                                  child: Column(
                                    children: [
                                      Text(label,
                                          style: TextStyle(
                                              color: scheme.primary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 2),
                                      Text(form,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              color: scheme.onSurface,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                );
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 12, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: scheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    Text(tr(lang, 'irregular_verb'),
                                        style: TextStyle(
                                            color: scheme.onSecondaryContainer,
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic)),
                                    const SizedBox(height: 8),
                                    Row(children: [
                                      cell('V1', forms[0]),
                                      cell('V2', forms[1]),
                                      cell('V3', forms[2]),
                                    ]),
                                  ],
                                ),
                              ),
                            );
                          }),

                          // the words related to it, a row of each kind: Same
                          // meaning, Opposite, Word family, Same topic, Goes
                          // with - a row opens its words, a word its page
                          _RelatedRows(word: w, lang: lang),

                          // my own plain-English explanation, when available
                          if (w.simple.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      TextSizedIcon(Icons.lightbulb_outline,
                                          size: 18,
                                          color: scheme.onPrimaryContainer),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(tr(lang, 'in_simple_words'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge
                                                ?.copyWith(
                                                    color: scheme
                                                        .onPrimaryContainer)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(w.simple,
                                      style: TextStyle(
                                          color: scheme.onPrimaryContainer)),
                                  for (final ex in w.myExamples)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          TextSizedIcon(Icons.chevron_right,
                                              size: 18,
                                              color: scheme.onPrimaryContainer),
                                          Expanded(
                                            child: Text('“$ex”',
                                                style: TextStyle(
                                                    fontStyle: FontStyle.italic,
                                                    color: scheme
                                                        .onPrimaryContainer)),
                                          ),
                                          InkWell(
                                            onTap: () => _tts.speak(ex),
                                            child: TextSizedIcon(
                                                Icons.volume_up,
                                                size: 18,
                                                color:
                                                    scheme.onPrimaryContainer),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],

                          FutureBuilder<List<List<Map<String, dynamic>>>>(
                              future: _dictionariesFor(w.word),
                              initialData: _loadedFor(w.word),
                              builder: (context, snap) {
                                final repo = context.read<VocabRepository>();
                                final full = repo.fullFor(w.word);
                                final richSenses =
                                    (full?['senses'] as List?) ?? const [];
                                final hasRich = richSenses.isNotEmpty;
                                final hasWordNet = w.senses.isNotEmpty;
                                // Every dictionary can be chosen at any time, loaded or not, and
                                // whether or not it has the word; the page opens on the one last
                                // chosen, or else the first that has the word.
                                final loading =
                                    snap.data == null && !snap.hasError;
                                final failed =
                                    snap.data == null && snap.hasError;
                                final cambridgeData = snap.data?[0] ??
                                    const <Map<String, dynamic>>[];
                                final dikiData = snap.data?[1] ??
                                    const <Map<String, dynamic>>[];
                                final whData = snap.data?[2] ??
                                    const <Map<String, dynamic>>[];
                                final yaData = snap.data?[3] ??
                                    const <Map<String, dynamic>>[];
                                final customCodes = repo.customDictionaryCodes;
                                final allSources = <String>[
                                  ..._allSources,
                                  for (final c in customCodes) 'custom:$c',
                                ];
                                final has = <String, bool>{
                                  'cambridge': cambridgeData.isNotEmpty,
                                  'diki': dikiData.isNotEmpty,
                                  'wooordhunt': whData.isNotEmpty,
                                  'yadictionary': yaData.isNotEmpty,
                                  'wordnet': hasWordNet,
                                  'freedict': hasRich,
                                  for (final c in customCodes)
                                    'custom:$c': repo.customDictionaryEntryFor(c, w.word) != null,
                                };
                                String sourceLabel(String s) {
                                  if (s.startsWith('custom:')) {
                                    return repo.dictionaryLanguageName(s.substring(7));
                                  }
                                  return tr(lang, 'src_$s');
                                }
                                final validChoice = allSources.contains(_srcChoice)
                                    ? _srcChoice
                                    : _allSources.first;
                                final validTapped = (_tapped != null && allSources.contains(_tapped))
                                    ? _tapped
                                    : null;
                                final shown = validTapped ??
                                    (loading || (has[validChoice] ?? false)
                                        ? validChoice
                                        : allSources.firstWhere((s) => has[s] ?? false,
                                            orElse: () => validChoice));
                                final chooser = Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: NotCopyable(
                                      child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      Text('${tr(lang, 'dictionary')}:',
                                          style: TextStyle(
                                              color:
                                                  Theme.of(context).hintColor,
                                              fontSize: 13)),
                                      for (final s in allSources)
                                        ChoiceChip(
                                          label: Text(sourceLabel(s)),
                                          selected: s == shown,
                                          showCheckmark: false,
                                          onSelected: (_) {
                                            if (s == shown && !_dictSwitching) return;
                                            _selectDictionary(s);
                                          },
                                        ),
                                    ],
                                  )),
                                );

                                Widget note(String text) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      child: Text(text,
                                          style: TextStyle(
                                              color:
                                                  Theme.of(context).hintColor)),
                                    );
                                final fromFiles = const {
                                  'cambridge',
                                  'diki',
                                  'wooordhunt',
                                  'yadictionary'
                                }.contains(shown);
                                if (_dictSwitching || (fromFiles && loading)) {
                                  final loadingName = sourceLabel(shown);
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      chooser,
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 28),
                                        child: Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(
                                                width: 28,
                                                height: 28,
                                                child: CircularProgressIndicator(
                                                    strokeWidth: 2.8),
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                tr3(
                                                  lang,
                                                  'Loading $loadingName…',
                                                  'Загрузка «$loadingName»…',
                                                  'Ładowanie «$loadingName»…',
                                                ),
                                                style: TextStyle(
                                                    color: Theme.of(context)
                                                        .hintColor),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }
                                if (fromFiles && failed) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      chooser,
                                      note(tr(lang, 'dictionary_failed')),
                                      NotCopyable(
                                          child: OutlinedButton.icon(
                                        icon: const Icon(Icons.refresh),
                                        label: Text(tr(lang, 'retry')),
                                        onPressed: () => setState(
                                            () => _dictionaries.remove(w.word)),
                                      )),
                                    ],
                                  );
                                }
                                if (!(has[shown] ?? false)) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      chooser,
                                      note(tr(lang, 'not_in_dictionary')
                                          .replaceAll('{name}',
                                              sourceLabel(shown))),
                                    ],
                                  );
                                }
                                if (shown.startsWith('custom:')) {
                                  final cCode = shown.substring(7);
                                  final cEntry = repo.customDictionaryEntryFor(cCode, w.word) ?? const <String, dynamic>{};
                                  final cTrs = (cEntry['translations'] as List<String>?) ?? const <String>[];
                                  final cPos = (cEntry['pos'] as String?) ?? '';
                                  final cDef = (cEntry['definition'] as String?) ?? '';
                                  final cExs = (cEntry['examples'] as List<String>?) ?? const <String>[];
                                  final cNotes = (cEntry['notes'] as String?) ?? '';
                                  final cDesc = repo.dictionaryDescription(cCode);
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      chooser,
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    sourceLabel(shown),
                                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                          fontWeight: FontWeight.bold,
                                                          color: scheme.primary,
                                                        ),
                                                  ),
                                                ),
                                                if (cPos.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: _posColor(cPos).withValues(alpha: 0.14),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      cPos,
                                                      style: TextStyle(
                                                        color: _posColor(cPos),
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w600,
                                                        fontStyle: FontStyle.italic,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            if (cDesc.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(cDesc, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor)),
                                            ],
                                            if (cTrs.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Text(
                                                cTrs.join(' · '),
                                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                              ),
                                            ],
                                            if (cDef.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Text(cDef, style: Theme.of(context).textTheme.bodyLarge),
                                            ],
                                            if (cExs.isNotEmpty) ...[
                                              const SizedBox(height: 12),
                                              for (final ex in cExs)
                                                Padding(
                                                  padding: const EdgeInsets.only(bottom: 6),
                                                  child: Row(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      const Text('•  '),
                                                      Expanded(
                                                        child: Text(
                                                          ex,
                                                          style: const TextStyle(fontStyle: FontStyle.italic),
                                                        ),
                                                      ),
                                                      NotCopyable(
                                                        child: InkWell(
                                                          onTap: () => _tts.speak(ex),
                                                          child: Padding(
                                                            padding: const EdgeInsets.only(left: 6),
                                                            child: TextSizedIcon(Icons.volume_up, size: 18, color: scheme.primary),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                            if (cNotes.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Container(
                                                width: double.infinity,
                                                padding: const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(cNotes, style: Theme.of(context).textTheme.bodyMedium),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }

                                final Widget meanings = shown == 'cambridge'
                                    ? CambridgeEntry(
                                        word: w.word,
                                        dictionaries: cambridgeData,
                                        lang: lang,
                                        onSpeak: _tts.speak,
                                        canOpen: (x) =>
                                            repo.wordNamed(x) != null,
                                        onOpenWord: (x) => Navigator.of(context)
                                            .push(MaterialPageRoute(
                                                builder: (_) =>
                                                    WordDetailScreen(
                                                        word: repo
                                                            .wordNamed(x)!))),
                                        ruDefinition: repo.ruDefinition,
                                        ruExample: repo.ruExample,
                                        posLabel: (p) => _posLabel(lang, p),
                                        posColor: _posColor,
                                      )
                                    : shown == 'diki'
                                        ? DikiEntry(
                                            word: w.word,
                                            sections: dikiData,
                                            lang: lang,
                                            onSpeak: _tts.speak,
                                            canOpen: (x) =>
                                                repo.wordNamed(x) != null,
                                            onOpenWord: (x) =>
                                                Navigator.of(context).push(
                                                    MaterialPageRoute(
                                                        builder: (_) =>
                                                            WordDetailScreen(
                                                                word: repo
                                                                    .wordNamed(
                                                                        x)!))),
                                            posColor: _posColor,
                                          )
                                        : shown == 'wooordhunt'
                                            ? WooordHuntEntry(
                                                word: w.word,
                                                entries: whData,
                                                lang: lang,
                                                onSpeak: _tts.speak,
                                                canOpen: (x) =>
                                                    repo.wordNamed(x) != null,
                                                onOpenWord: (x) => Navigator.of(
                                                        context)
                                                    .push(MaterialPageRoute(
                                                        builder: (_) =>
                                                            WordDetailScreen(
                                                                word: repo
                                                                    .wordNamed(
                                                                        x)!))),
                                                posColor: _posColor,
                                              )
                                            : shown == 'yadictionary'
                                                ? YaDictionaryEntry(
                                                    word: w.word,
                                                    entries: yaData,
                                                    lang: lang,
                                                    onSpeak: _tts.speak,
                                                    canOpen: (x) =>
                                                        repo.wordNamed(x) !=
                                                        null,
                                                    onOpenWord: (x) => Navigator
                                                            .of(context)
                                                        .push(MaterialPageRoute(
                                                            builder: (_) =>
                                                                WordDetailScreen(
                                                                    word: repo
                                                                        .wordNamed(
                                                                            x)!))),
                                                    posColor: _posColor,
                                                  )
                                                : shown == 'freedict'
                                                    ? _RichEntry(
                                                        word: w.word,
                                                        full: full!,
                                                        lang: lang,
                                                        tts: _tts)
                                                    : Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          if (hasWordNet)
                                                            Text(
                                                                tr(lang,
                                                                    'dictionary_meanings'),
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .labelMedium
                                                                    ?.copyWith(
                                                                        color: Theme.of(context)
                                                                            .hintColor)),
                                                          const SizedBox(
                                                              height: 6),
                                                          for (final entry
                                                              in byPos
                                                                  .entries) ...[
                                                            Text(
                                                                _posLabel(lang,
                                                                    entry.key),
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .titleMedium
                                                                    ?.copyWith(
                                                                        color: _posColor(entry
                                                                            .key),
                                                                        fontWeight:
                                                                            FontWeight
                                                                                .bold,
                                                                        fontStyle:
                                                                            FontStyle.italic)),
                                                            const SizedBox(
                                                                height: 6),
                                                            for (var i = 0;
                                                                i <
                                                                    entry.value
                                                                        .length;
                                                                i++)
                                                              _SenseTile(
                                                                  index: i + 1,
                                                                  sense: entry
                                                                      .value[i],
                                                                  lang: lang,
                                                                  ruExample: context
                                                                      .read<
                                                                          VocabRepository>()
                                                                      .ruExample(entry
                                                                          .value[
                                                                              i]
                                                                          .example),
                                                                  ruDefinition: context
                                                                      .read<
                                                                          VocabRepository>()
                                                                      .ruDefinition(entry
                                                                          .value[
                                                                              i]
                                                                          .definition),
                                                                  tts: _tts),
                                                            const SizedBox(
                                                                height: 14),
                                                          ],
                                                        ],
                                                      );

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [chooser, meanings],
                                );
                              }),
                        ],
                      )))),
          ),
        ],
      ),
      bottomNavigationBar: !isRandom
          ? null
          : Material(
        color: scheme.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
          child: SafeArea(
        top: false,
        bottom: true,
        minimum: const EdgeInsets.only(bottom: 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: PageWidth(
            max: pageWidth(context, reading: true),
            child: LayoutBuilder(builder: (context, box) {
              final narrow = box.maxWidth < 460;
              final gap = narrow ? 8.0 : 12.0;
              final btnShape = RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14));
              const btnTextStyle = TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600);
              final btnPad = narrow
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 14)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 16);
              final prevBtn = OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 58),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: btnShape,
                  padding: btnPad,
                  textStyle: btnTextStyle,
                  side: BorderSide(
                    color: _randomBackStack.isNotEmpty
                        ? scheme.outline
                        : scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                icon: Icon(Icons.chevron_left, size: narrow ? 20 : 22),
                label: OneLine(tr3(lang, 'Prev', 'Назад', 'Poprz.')),
                onPressed: _randomBackStack.isNotEmpty
                    ? () => _prevRandom(store)
                    : null,
              );
              final nextBtn = FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 58),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: btnShape,
                  padding: btnPad,
                  textStyle: btnTextStyle,
                ),
                icon: Icon(Icons.casino_outlined, size: narrow ? 20 : 22),
                label: OneLine(tr(lang, 'next_word')),
                onPressed: () => _next(store),
              );
              final knownBarBtn = FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 58),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: btnShape,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 14),
                  textStyle: btnTextStyle,
                  backgroundColor: known
                      ? const Color(0xFF3CA84B)
                      : scheme.secondaryContainer,
                  foregroundColor:
                      known ? Colors.white : scheme.onSecondaryContainer,
                ),
                onPressed: () =>
                    _toggleKnownWithConfirm(store, locale, w, known),
                child: OneLine(tr3(lang, 'Know', 'Знаю', 'Znam')),
              );
              if (locale.knownInBottomBar) {
                return Row(
                  children: [
                    Expanded(flex: 2, child: knownBarBtn),
                    SizedBox(width: gap),
                    Expanded(flex: 3, child: prevBtn),
                    SizedBox(width: gap),
                    Expanded(flex: 3, child: nextBtn),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: prevBtn),
                  SizedBox(width: gap),
                  Expanded(child: nextBtn),
                ],
              );
            }),
          ),
        ),
      ),
        ),
      ),
      ),
    );
  }
}

class _SenseTile extends StatelessWidget {
  final int index;
  final Sense sense;
  final String lang;
  final String ruExample; // DeepL Russian translation of the example ('' none)
  final String ruDefinition; // DeepL Russian translation of the def ('' none)
  final TtsService tts;
  const _SenseTile(
      {required this.index,
      required this.sense,
      required this.lang,
      required this.ruExample,
      required this.ruDefinition,
      required this.tts});

  @override
  Widget build(BuildContext context) {
    final ru = lang == 'ru';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$index. ${sense.definition}',
              style: Theme.of(context).textTheme.bodyLarge),
          // Russian translation of the definition (DeepL), under the English
          if (ru && ruDefinition.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(ruDefinition,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: Theme.of(context).colorScheme.primary)),
            ),
          if (sense.example.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3, left: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('“${sense.example}”',
                            style: TextStyle(
                                fontStyle: FontStyle.italic,
                                color: Theme.of(context).hintColor)),
                        // Russian translation of the example (DeepL), when shown
                        if (ru && ruExample.isNotEmpty)
                          Text('“$ruExample”',
                              style: TextStyle(
                                  fontStyle: FontStyle.italic,
                                  color:
                                      Theme.of(context).colorScheme.primary)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => tts.speak(sense.example),
                    child: TextSizedIcon(Icons.volume_up,
                        size: 18, color: Theme.of(context).hintColor),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Rich dictionary entry (FreeDict/Wiktionary): word forms, senses grouped by
/// part of speech with English definition, Russian translation, examples and
/// synonyms, plus etymology.
class _RichEntry extends StatelessWidget {
  final String word;
  final Map<String, dynamic> full;
  final String lang;
  final TtsService tts;
  const _RichEntry(
      {required this.word,
      required this.full,
      required this.lang,
      required this.tts});

  /// The headword plus its inflected forms, lower-cased, for highlighting the
  /// target word inside example sentences (as the reference site does).
  Set<String> _targets() {
    final t = <String>{word.toLowerCase()};
    final forms = (full['forms'] as Map?) ?? const {};
    for (final v in forms.values) {
      if (v is String && v.trim().isNotEmpty) t.add(v.toLowerCase());
    }
    // common regular inflections so "spot" also lights up "spots"/"spotting"
    final w = word.toLowerCase();
    t.addAll([
      '${w}s',
      '${w}es',
      '${w}ed',
      '${w}ing',
      if (w.endsWith('e')) '${w.substring(0, w.length - 1)}ing',
    ]);
    return t;
  }

  /// Renders [text] as italic, bolding any whole-word occurrence of a target.
  Widget _highlight(String text, Set<String> targets, ColorScheme scheme) {
    final spans = <TextSpan>[];
    final re = RegExp(r"[A-Za-z']+|[^A-Za-z']+");
    for (final m in re.allMatches(text)) {
      final tok = m.group(0)!;
      final hit = targets.contains(tok.toLowerCase());
      spans.add(TextSpan(
          text: tok,
          style: hit
              ? TextStyle(
                  fontStyle: FontStyle.normal,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary)
              : null));
    }
    return Text.rich(TextSpan(children: spans),
        style: TextStyle(
            fontStyle: FontStyle.italic,
            color: scheme.onSurface.withValues(alpha: .8),
            fontSize: 14));
  }

  // each form's label, in full, in the page's language
  static const _formLabels = {
    'plural': 'form_plural',
    'past': 'form_past',
    'past participle': 'form_past_participle',
    'present_3s': 'form_third_person',
    'gerund': 'form_ing',
    'comparative': 'form_comparative',
    'superlative': 'form_superlative',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;
    final senses = (full['senses'] as List).cast<dynamic>();
    final forms = (full['forms'] as Map?) ?? const {};
    final ety = ((full['etymology'] as String?) ?? '').trim();

    final byPos = <String, List<Map<String, dynamic>>>{};
    for (final s in senses) {
      final m = (s as Map).cast<String, dynamic>();
      byPos.putIfAbsent((m['pos'] as String?) ?? '', () => []).add(m);
    }

    final formItems = [
      for (final e in _formLabels.entries)
        if (forms[e.key] != null && (forms[e.key] as String).isNotEmpty)
          MapEntry(tr(lang, e.value), forms[e.key] as String)
    ];
    // synonyms aggregated across senses into one list (as on the site)
    final allSyn = <String>[];
    for (final s in senses) {
      for (final sy in (((s as Map)['synonyms'] as List?) ?? const [])) {
        final t = (sy as String).trim();
        if (t.isNotEmpty && !allSyn.contains(t)) allSyn.add(t);
      }
    }

    Widget label(String key) => Text(tr(lang, key),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: hint));

    final targets = _targets();
    // The first sense used to be repeated here as a highlighted callout. It
    // said nothing new: "dictionary meanings" below lists every sense in
    // byPos, starting with that same one and the same example, so the page
    // opened by explaining the word twice.

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 0.5) ALL FreeDict Russian meanings (complete set, as on freedict.com).
        // Russian readers only: these chips are Russian words, and they were
        // being shown whatever language the app was in, so an English or a
        // Polish learner got a row of Cyrillic they could not read.
        Builder(builder: (context) {
          if (lang != 'ru') return const SizedBox.shrink();
          final all = context.read<VocabRepository>().freedictRuFor(word);
          if (all.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label('all_meanings'),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final t in all)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                    decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(t,
                        style: TextStyle(
                            color: scheme.onSecondaryContainer, fontSize: 13)),
                  ),
              ]),
              const SizedBox(height: 18),
            ],
          );
        }),
        // 1) word forms (moved above the meanings, per request)
        if (formItems.isNotEmpty) ...[
          label('word_forms'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final it in formItems)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8)),
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${it.key}: ',
                      style: TextStyle(color: hint, fontSize: 12)),
                  TextSpan(
                      text: it.value,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13)),
                ])),
              ),
          ]),
          const SizedBox(height: 16),
        ],
        // 2) synonyms — one list, also above the meanings
        if (allSyn.isNotEmpty) ...[
          label('synonyms'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final sy in allSyn.take(18))
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(20)),
                child: Text(sy,
                    style: TextStyle(
                        color: scheme.onSecondaryContainer, fontSize: 13)),
              ),
          ]),
          const SizedBox(height: 18),
        ],
        // 3) definitions grouped by part of speech (with examples + Russian)
        label('dictionary_meanings'),
        const SizedBox(height: 6),
        for (final entry in byPos.entries) ...[
          Text(_posLabel(lang, entry.key),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: _posColor(entry.key),
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic)),
          const SizedBox(height: 6),
          for (var i = 0; i < entry.value.length; i++)
            _sense(context, i + 1, entry.value[i], scheme, hint, targets),
          const SizedBox(height: 14),
        ],
        // 4) etymology
        if (ety.isNotEmpty) ...[
          label('etymology'),
          const SizedBox(height: 4),
          Text(ety,
              style: TextStyle(
                  color: scheme.onSurface.withValues(alpha: .72),
                  fontSize: 13.5,
                  height: 1.4)),
          const SizedBox(height: 16),
        ],
        // 5) common pairings (frequency-ranked collocations) at the end
        Builder(builder: (context) {
          final pairs = context.read<VocabRepository>().pairingsFor(word);
          if (pairs.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label('common_pairings'),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final p in pairs)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                    decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8)),
                    child: _highlight(p, targets, scheme),
                  ),
              ]),
            ],
          );
        }),
      ],
    );
  }

  Widget _sense(BuildContext context, int idx, Map<String, dynamic> s,
      ColorScheme scheme, Color hint, Set<String> targets) {
    final def = (s['def'] as String?) ?? '';
    final ru = ((s['ru'] as List?) ?? const []).cast<String>();
    final ex = ((s['examples'] as List?) ?? const []).cast<String>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (def.isNotEmpty)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$idx. ',
                  style: TextStyle(color: hint, fontWeight: FontWeight.w600)),
              Expanded(
                  child: Text(def,
                      style: const TextStyle(fontSize: 15.5, height: 1.35))),
            ]),
          if (ru.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 2),
              child: Text(ru.join(', '),
                  style: TextStyle(
                      color: scheme.primary, fontWeight: FontWeight.w600)),
            ),
          for (final e in ex)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _highlight('“$e”', targets, scheme)),
                InkWell(
                    onTap: () => tts.speak(e),
                    child:
                        TextSizedIcon(Icons.volume_up, size: 16, color: hint)),
              ]),
            ),
        ],
      ),
    );
  }
}

/// A related row's colour: a dot beside its name, on its page's title.
const relatedColors = {
  'syn': Color(0xFF2F6FE4),
  'opp': Color(0xFFD9541A),
  'fam': Color(0xFF14917F),
  'topic': Color(0xFF8B5CF6),
  'with': Color(0xFF7A8699),
};

/// "Related words": a row for each kind a word has, with how many - Same
/// meaning 5, Opposite 3 - each opening a list of them to scroll, search,
/// sort and filter; a word there opens its own page, with its own rows.
class _RelatedRows extends StatelessWidget {
  final Word word;
  final String lang;
  const _RelatedRows({required this.word, required this.lang});

  @override
  Widget build(BuildContext context) {
    final related = context.read<VocabRepository>().relatedFor(word.word);
    if (related.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: NotCopyable(
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: WholeWords(tr(lang, 'related_words'),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ),
              for (final row in VocabRepository.relatedRows)
                if (related[row] case final words?)
                  InkWell(
                    key: ValueKey('related-$row'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      settings: const RouteSettings(name: relatedRoute),
                      builder: (_) => WordListScreen(
                        subset: words,
                        title: tr(lang, 'rel_$row'),
                        subtitle: word.word,
                        ranked: true,
                      ),
                    )),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: atIconSize(context, 12),
                              height: atIconSize(context, 12),
                              decoration: BoxDecoration(
                                  color: relatedColors[row],
                                  shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: WholeWords(tr(lang, 'rel_$row'),
                                  style: Theme.of(context).textTheme.bodyLarge),
                            ),
                            const SizedBox(width: 8),
                            Text('${words.length}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w600)),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right,
                                color: scheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}
