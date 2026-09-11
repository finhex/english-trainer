/// Data models for the pre-built content bundle (assets/content.json).
/// Nothing here is generated at runtime — items are authored by the
/// content pipeline and simply served.
library;

import 'polish_pack.dart';

class PracticeItem {
  final String type; // 'word_order' | 'gap_fill' | 'word_type' | 'sentence'
  final String prompt;
  final String answer;
  final List<String> tokens; // correct tiles, in order (word_order)
  final List<String> distractors; // extra wrong tiles / MCQ options

  /// 'sentence' only — the accepted alternatives for each position, in order
  /// (a slot that also accepts being left out contains an empty string).
  final List<List<String>> slots;

  /// 'sentence' only — the choices offered for each position, in slot order.
  /// The course presents a row of interchangeable words per position rather
  /// than one shuffled pile.
  final List<List<String>> rows;

  PracticeItem({
    required this.type,
    required this.prompt,
    required this.answer,
    required this.tokens,
    required this.distractors,
    this.slots = const [],
    this.rows = const [],
  });

  /// The sentence to show the learner, in their own language.
  ///
  /// Every screen that puts the prompt on the page has to come through here.
  /// The exercise did its own lookup for a while and the feedback panel did
  /// not, so a Polish learner answered a Polish sentence and was then shown
  /// the Russian one it came from, under Polish headings.
  String promptFor(String lang) {
    if (lang == 'pl') {
      final pl = PolishPack.prompt(prompt);
      if (pl != null && pl.isNotEmpty) return pl;
    }
    return prompt;
  }

  /// The English sentence this item teaches, as a reader would write it.
  ///
  /// [tokens] is already the clean answer, one position per tile; a handful
  /// still carry the course's own alternatives in brackets - "the (taxi, cab)
  /// has arrived" - and those keep only the first.
  String get english {
    final words = tokens
        .map((t) => t.replaceAllMapped(
            RegExp(r'\(([^,)]+)(?:,[^)]*)?\)'), (m) => m.group(1)!.trim()))
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (words.isEmpty) return answer;
    final end = answer.trimRight().endsWith('?') ? '?' : '.';
    return '${words[0].toUpperCase()}${words.substring(1)}$end';
  }

  static final _edge = RegExp(r'''^[\s,.;:!?"„”«»()–—-]+|[\s,.;:!?"„”«»()–—-]+$''');

  /// The words of the learner's own sentence, as tiles.
  ///
  /// The first word is lower-cased: left capitalised, it would sit in the
  /// shuffled tray announcing itself as the one to start with. It keeps its
  /// capital only when the English starts with a name ("Anya went home"),
  /// because then it is a name in the other language too.
  List<String> wordsFor(String lang) {
    final out = <String>[];
    for (final raw in promptFor(lang).split(RegExp(r'\s+'))) {
      final w = raw.replaceAll(_edge, '');
      if (w.isNotEmpty) out.add(w);
    }
    if (out.isEmpty) return out;
    final first = tokens.isEmpty ? '' : tokens.first;
    final isName = first.isNotEmpty &&
        first != 'I' &&
        !first.startsWith("I'") &&
        first[0] == first[0].toUpperCase() &&
        first[0] != first[0].toLowerCase();
    if (!isName) out[0] = out[0].toLowerCase();
    return out;
  }

  /// This item the other way round: the English is shown, and the learner
  /// builds the sentence in their own language from its words - plus a few
  /// [decoys] from other sentences, so a two-word answer is not simply a
  /// matter of putting two tiles in the only possible order.
  ///
  /// The language built is the one the course exercise shows as its prompt:
  /// Polish for a Polish reader, and otherwise Russian, the course's own.
  PracticeItem reversed(String lang, {List<String> decoys = const []}) {
    final words = wordsFor(lang);
    final have = {for (final w in words) w.toLowerCase()};
    return PracticeItem(
      type: 'word_order',
      prompt: english,
      answer: promptFor(lang),
      tokens: words,
      distractors: [
        for (final d in decoys)
          if (!have.contains(d.toLowerCase())) d
      ],
    );
  }

  static List<List<String>> _grid(dynamic v) => ((v as List?) ?? const [])
      .map((e) => ((e as List?) ?? const []).cast<String>())
      .toList();

  factory PracticeItem.fromJson(String type, Map<String, dynamic> j) =>
      PracticeItem(
        type: type,
        prompt: (j['prompt'] as String?) ?? '',
        answer: j['answer'] as String,
        tokens: ((j['tokens'] as List?) ?? const []).cast<String>(),
        distractors: ((j['distractors'] as List?) ?? const []).cast<String>(),
        slots: _grid(j['slots']),
        rows: _grid(j['rows']),
      );
}

/// One practice within a lesson: its own goal, optional part-of-speech
/// (word_type), and its items.
class LessonPractice {
  final int goal;
  final String pos; // word_type target POS ('noun'…); '' otherwise
  final List<PracticeItem> items;

  LessonPractice({required this.goal, required this.pos, required this.items});

  factory LessonPractice.fromJson(String type, Map<String, dynamic> j) =>
      LessonPractice(
        goal: (j['goal'] as int?) ?? 70,
        pos: (j['pos'] as String?) ?? '',
        items: ((j['items'] as List?) ?? const [])
            .map((e) => PracticeItem.fromJson(type, e as Map<String, dynamic>))
            .toList(),
      );
}

/// Human labels for the practice modes (order = display order).
const List<String> kPracticeOrder = ['word_order', 'gap_fill', 'word_type'];
const Map<String, String> kPracticeLabel = {
  'word_order': 'Build the sentence',
  'gap_fill': 'Fill the gap',
  'word_type': 'Word types',
};
const Map<String, String> kPracticeSubtitle = {
  'word_order': 'Arrange the word tiles into the correct sentence',
  'gap_fill': 'Choose the correct grammar word for the gap',
  'word_type': 'Pick the word of the right type (noun, verb, …)',
};

class Lesson {
  final int id;
  final int ord;
  final String part;
  final String title;
  final String grammarMd;
  final int uniqueSentences;
  final int level; // 1..6 (A1..C2); 0 for guides
  final String levelName;
  final String section; // 'grammar' | 'other' | 'course'
  final int? courseNo; // 1..33 for imported course lessons (not the global ord)
  /// The imported course keeps its ORIGINAL HTML, pre-split into the pieces
  /// its own app stacks on screen (one variant per theme). Course lessons are
  /// rendered from these so they look exactly as they do there.
  final List<String> htmlLight;
  final List<String> htmlDark;
  final List<String> htmlEnLight;
  final List<String> htmlEnDark;
  final String titleRu; // Russian chapter title ('' if none)
  final String grammarMdRu; // Russian grammar explanation ('' if none)
  final Map<String, LessonPractice> practices; // per-practice goal/pos/items

  Lesson({
    required this.id,
    required this.ord,
    required this.part,
    required this.title,
    required this.grammarMd,
    required this.uniqueSentences,
    required this.level,
    required this.levelName,
    required this.section,
    this.courseNo,
    this.htmlLight = const [],
    this.htmlDark = const [],
    this.htmlEnLight = const [],
    this.htmlEnDark = const [],
    required this.titleRu,
    required this.grammarMdRu,
    required this.practices,
  });

  /// Goal for a given practice in this lesson (default 70).
  int goalFor(String type) => practices[type]?.goal ?? 70;

  /// word_type target part of speech for this lesson ('' if none).
  String posFor(String type) => practices[type]?.pos ?? '';

  static String _strip(String t) =>
      t.replaceFirst(RegExp(r'^Chapter\s+\d+\.\s*'), '');

  /// The topic without the "Chapter 53." prefix, e.g. "Present Perfect Simple".
  String get topic => _strip(title);

  /// Topic in the given UI language (Russian when available).
  String topicFor(String lang) {
    if (lang == 'pl' && courseNo != null) {
      final pl = PolishPack.lessonTitle(courseNo!);
      if (pl != null && pl.isNotEmpty) return _strip(pl);
    }
    return lang == 'ru' && titleRu.isNotEmpty ? _strip(titleRu) : topic;
  }

  /// Grammar explanation in the given UI language (Russian when available).
  String grammarFor(String lang) =>
      lang == 'ru' && grammarMdRu.isNotEmpty ? grammarMdRu : grammarMd;

  /// The original HTML pieces for the current theme ([] when this lesson has
  /// none and should be rendered from markdown).
  List<String> htmlFor(bool dark, {String lang = 'ru'}) {
    if (lang == 'pl' && courseNo != null) {
      // a lesson still awaiting translation falls through to English below
      final pl = PolishPack.lessonHtml(courseNo!, dark);
      if (pl != null) return pl;
    }
    if (lang == 'en' || lang == 'pl') {
      final en = dark
          ? (htmlEnDark.isNotEmpty ? htmlEnDark : htmlEnLight)
          : htmlEnLight;
      if (en.isNotEmpty) return en;
    }
    return dark ? (htmlDark.isNotEmpty ? htmlDark : htmlLight) : htmlLight;
  }

  /// The number to show for this lesson (course lessons number 1..33).
  int get displayNo => courseNo ?? ord;

  /// The items for a practice. "reverse" has none of its own - it is the
  /// "sentence" items turned round, which PracticeItem.reversed does once the
  /// learner's language is known - so it answers with those, and a lesson
  /// offers it exactly when it offers the course exercise.
  List<PracticeItem> itemsOfType(String type) => type == 'reverse'
      ? (practices['sentence']?.items ?? const [])
      : practices[type]?.items ?? const [];

  factory Lesson.fromJson(Map<String, dynamic> j) => Lesson(
        id: j['id'] as int,
        ord: j['ord'] as int,
        part: j['part'] as String,
        title: j['title'] as String,
        grammarMd: j['grammarMd'] as String,
        uniqueSentences: j['uniqueSentences'] as int,
        level: (j['level'] as int?) ?? 6,
        levelName: (j['levelName'] as String?) ?? '',
        section: (j['section'] as String?) ?? 'grammar',
        courseNo: j['courseNo'] as int?,
        htmlLight: ((j['htmlLight'] as List?) ?? const []).cast<String>(),
        htmlDark: ((j['htmlDark'] as List?) ?? const []).cast<String>(),
        htmlEnLight: ((j['htmlEnLight'] as List?) ?? const []).cast<String>(),
        htmlEnDark: ((j['htmlEnDark'] as List?) ?? const []).cast<String>(),
        titleRu: (j['titleRu'] as String?) ?? '',
        grammarMdRu: (j['grammarMdRu'] as String?) ?? '',
        practices: ((j['practices'] as Map<String, dynamic>?) ?? const {}).map(
          (type, v) => MapEntry(
              type, LessonPractice.fromJson(type, v as Map<String, dynamic>)),
        ),
      );
}
