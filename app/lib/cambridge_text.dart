/// The Cambridge data writes in a dictionary's shorthand: "[ C or U ]",
/// "[ T usually passive ]", "infml", "mainly UK", "HR", "-pp-",
/// "made | made", "uk/meɪd/". None of it is explained on the page, so all of
/// it is spelled out here in full words.
///
/// The grammar codes are grammar a learner needs, so they are given in the
/// learner's language; the labels, subjects and forms stay in English, like
/// the definitions and examples around them, with only the abbreviations
/// written out.
///
/// test/cambridge_text_test.dart runs every code, label and form in the data
/// through these, and fails if any shorthand is left or a word is lost.
library;

/// Grammar code pieces, longest first so "sing/pl verb" wins over "sing".
const Map<String, Map<String, String>> _grammar = {
  'in infinitive and imperative': {
    'en': 'in the infinitive and the imperative',
    'ru': 'в инфинитиве и повелительном наклонении',
    'pl': 'w bezokoliczniku i trybie rozkazującym',
  },
  'before or after noun': {
    'en': 'before or after a noun',
    'ru': 'перед существительным или после него',
    'pl': 'przed rzeczownikiem lub po nim',
  },
  'adverb or preposition': {
    'en': 'an adverb or a preposition',
    'ru': 'наречие или предлог',
    'pl': 'przysłówek lub przyimek',
  },
  'singular or plural verb': {
    'en': 'a singular or plural verb',
    'ru': 'глагол в единственном или множественном числе',
    'pl': 'czasownik w liczbie pojedynczej lub mnogiej',
  },
  'infinitive without to': {
    'en': 'an infinitive without “to”',
    'ru': 'инфинитив без «to»',
    'pl': 'bezokolicznik bez „to”',
  },
  'as form of address': {
    'en': 'when speaking to someone',
    'ru': 'как обращение',
    'pl': 'jako zwrot do kogoś',
  },
  'in past tenses': {
    'en': 'in past tenses',
    'ru': 'в прошедших временах',
    'pl': 'w czasach przeszłych',
  },
  'past participle': {
    'en': 'a past participle',
    'ru': 'причастие прошедшего времени',
    'pl': 'imiesłów bierny',
  },
  '(that) clause': {
    'en': 'a clause with (“that”)',
    'ru': 'придаточное с («that»)',
    'pl': 'zdanie z („that”)',
  },
  '-er/-est only': {
    'en': 'compared only with -er and -est',
    'ru': 'сравнение только через -er и -est',
    'pl': 'stopniowany tylko przez -er i -est',
  },
  'before pronoun': {
    'en': 'before a pronoun',
    'ru': 'перед местоимением',
    'pl': 'przed zaimkiem',
  },
  'question word': {
    'en': 'a question word',
    'ru': 'вопросительное слово',
    'pl': 'słowo pytające',
  },
  '(to) infinitive': {
    'en': '(“to”) + an infinitive',
    'ru': '(«to») + инфинитив',
    'pl': '(„to”) + bezokolicznik',
  },
  'before a noun': {
    'en': 'before a noun',
    'ru': 'перед существительным',
    'pl': 'przed rzeczownikiem',
  },
  'in negatives': {
    'en': 'in negative sentences',
    'ru': 'в отрицательных предложениях',
    'pl': 'w zdaniach przeczących',
  },
  'sing/pl verb': {
    'en': 'a singular or plural verb',
    'ru': 'глагол в единственном или множественном числе',
    'pl': 'czasownik w liczbie pojedynczej lub mnogiej',
  },
  'to infinitive': {
    'en': '“to” + an infinitive',
    'ru': '«to» + инфинитив',
    'pl': '„to” + bezokolicznik',
  },
  'adverb/prep': {
    'en': 'an adverb or a preposition',
    'ru': 'наречие или предлог',
    'pl': 'przysłówek lub przyimek',
  },
  'before noun': {
    'en': 'before a noun',
    'ru': 'перед существительным',
    'pl': 'przed rzeczownikiem',
  },
  'that clause': {
    'en': 'a clause with “that”',
    'ru': 'придаточное с «that»',
    'pl': 'zdanie z „that”',
  },
  'two objects': {
    'en': 'two objects',
    'ru': 'два дополнения',
    'pl': 'dwa dopełnienia',
  },
  'after noun': {
    'en': 'after a noun',
    'ru': 'после существительного',
    'pl': 'po rzeczowniku',
  },
  'adv./prep.': {
    'en': 'an adverb or a preposition',
    'ru': 'наречие или предлог',
    'pl': 'przysłówek lub przyimek',
  },
  'continuous': {
    'en': 'in continuous tenses',
    'ru': 'в длительных временах',
    'pl': 'w czasach ciągłych',
  },
  'after verb': {
    'en': 'after a verb',
    'ru': 'после глагола',
    'pl': 'po czasowniku',
  },
  'infinitive': {
    'en': 'an infinitive',
    'ru': 'инфинитив',
    'pl': 'bezokolicznik',
  },
  'especially': {'en': 'especially', 'ru': 'особенно', 'pl': 'zwłaszcza'},
  'after the': {'en': 'after “the”', 'ru': 'после «the»', 'pl': 'po „the”'},
  'singular': {
    'en': 'singular',
    'ru': 'в единственном числе',
    'pl': 'w liczbie pojedynczej',
  },
  'gradable': {
    'en': 'used with “very” or “more”',
    'ru': 'употребляется с «very» и «more»',
    'pl': 'używany z „very” i „more”',
  },
  'noun/adj': {
    'en': 'a noun or an adjective',
    'ru': 'существительное или прилагательное',
    'pl': 'rzeczownik lub przymiotnik',
  },
  '-ing verb': {
    'en': 'a verb ending in -ing',
    'ru': 'глагол на -ing',
    'pl': 'czasownik z końcówką -ing',
  },
  'adv/prep': {
    'en': 'an adverb or a preposition',
    'ru': 'наречие или предлог',
    'pl': 'przysłówek lub przyimek',
  },
  'after n': {
    'en': 'after a noun',
    'ru': 'после существительного',
    'pl': 'po rzeczowniku',
  },
  '(to be)': {'en': '(“to be”)', 'ru': '(«to be»)', 'pl': '(„to be”)'},
  'passive': {
    'en': 'in the passive',
    'ru': 'в пассиве',
    'pl': 'w stronie biernej',
  },
  'usually': {'en': 'usually', 'ru': 'обычно', 'pl': 'zwykle'},
  'adverb': {'en': 'an adverb', 'ru': 'наречие', 'pl': 'przysłówek'},
  'plural': {
    'en': 'plural',
    'ru': 'во множественном числе',
    'pl': 'w liczbie mnogiej',
  },
  'always': {'en': 'always', 'ru': 'всегда', 'pl': 'zawsze'},
  '(that)': {'en': '(“that”)', 'ru': '(«that»)', 'pl': '(„that”)'},
  'speech': {
    'en': 'direct speech',
    'ru': 'прямая речь',
    'pl': 'mowa niezależna',
  },
  'often': {'en': 'often', 'ru': 'часто', 'pl': 'często'},
  'never': {'en': 'never', 'ru': 'никогда не', 'pl': 'nigdy nie'},
  'that': {'en': '“that”', 'ru': '«that»', 'pl': '„that”'},
  'sing': {
    'en': 'singular',
    'ru': 'в единственном числе',
    'pl': 'w liczbie pojedynczej',
  },
  'noun': {'en': 'a noun', 'ru': 'существительное', 'pl': 'rzeczownik'},
  'only': {'en': 'only', 'ru': 'только', 'pl': 'tylko'},
  'prep': {'en': 'a preposition', 'ru': 'предлог', 'pl': 'przyimek'},
  'adj': {'en': 'an adjective', 'ru': 'прилагательное', 'pl': 'przymiotnik'},
  'obj': {'en': 'an object', 'ru': 'дополнение', 'pl': 'dopełnienie'},
  'not': {'en': 'not', 'ru': 'не', 'pl': 'nie'},
  'pl': {
    'en': 'plural',
    'ru': 'во множественном числе',
    'pl': 'w liczbie mnogiej',
  },
  'or': {'en': 'or', 'ru': 'или', 'pl': 'lub'},
  '/': {'en': 'or', 'ru': 'или', 'pl': 'lub'},
  '+': {'en': '+', 'ru': '+', 'pl': '+'},
  'c': {'en': 'countable', 'ru': 'исчисляемое', 'pl': 'policzalny'},
  'u': {'en': 'uncountable', 'ru': 'неисчисляемое', 'pl': 'niepoliczalny'},
  's': {
    'en': 'singular',
    'ru': 'в единственном числе',
    'pl': 'w liczbie pojedynczej',
  },
  't': {
    'en': 'with an object',
    'ru': 'с дополнением',
    'pl': 'z dopełnieniem',
  },
  'i': {
    'en': 'without an object',
    'ru': 'без дополнения',
    'pl': 'bez dopełnienia',
  },
  'l': {
    'en': 'linking verb',
    'ru': 'глагол-связка',
    'pl': 'czasownik łączący',
  },
};

final List<String> _grammarKeys = _grammar.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

final _letter = RegExp(r'[a-z]');

/// The code in words, or null when some piece of it is not known.
String? _grammarWords(String lang, String code) {
  var s = code.trim();
  if (s.startsWith('[')) s = s.substring(1);
  if (s.endsWith(']')) s = s.substring(0, s.length - 1);
  s = s
      .toLowerCase()
      // a few codes came out of the source with their pieces split by commas
      .replaceAll(', +, to, infinitive', ' + to infinitive')
      .replaceAll(', +, that', ' + that')
      .replaceAll('+ (, that, )', '+ (that)')
      .replaceAll(RegExp(r'\+(?=\S)'), '+ ');
  final segments = <String>[];
  for (final raw in s.split(RegExp(r'[,;]'))) {
    var rest = raw.trim();
    if (rest.isEmpty) continue;
    final words = <String>[];
    while (rest.isNotEmpty) {
      final key = _grammarKeys.firstWhere(
          (k) =>
              rest.startsWith(k) &&
              // "c" must not match the start of "continuous"
              !(_letter.hasMatch(k[k.length - 1]) &&
                  rest.length > k.length &&
                  _letter.hasMatch(rest[k.length])),
          orElse: () => '');
      if (key.isEmpty) return null;
      words.add(_grammar[key]![lang] ?? _grammar[key]!['en']!);
      rest = rest.substring(key.length).trimLeft();
    }
    segments.add(words.join(' '));
  }
  return segments.isEmpty ? null : segments.join(', ');
}

/// A grammar code - "[ C or U ]" - in words: "countable or uncountable".
String grammarText(String lang, String code) =>
    _grammarWords(lang, code) ?? code;

/// Whether every piece of [code] has words for it.
bool grammarKnown(String code) => _grammarWords('en', code) != null;

String _regions(String s) => s
    // gaps the source lost
    .replaceAll('mainlyUK', 'mainly UK')
    .replaceAll('mainlyUS', 'mainly US')
    .replaceAll('alsoUK', 'also UK')
    .replaceAll('alsoUS', 'also US')
    .replaceAll('informalUK', 'informal UK')
    .replaceAll('specalized', 'specialized')
    .replaceAll('CANADIAN ENGLISH', 'Canadian English')
    // pairs first, so they read as one phrase
    .replaceAll(RegExp(r'\bCdn Br\b'), 'Canadian and British English')
    .replaceAll(RegExp(r'\bUS Aus\b'), 'American and Australian English')
    .replaceAll(RegExp(r'\bUK US\b'), 'British and American English')
    .replaceAll(RegExp(r'\bU[Kk]\b|\bBr\b'), 'British English')
    .replaceAll(RegExp(r'\bUS\b'), 'American English')
    .replaceAll(RegExp(r'\bCdn\b'), 'Canadian English')
    .replaceAll(RegExp(r'\bAus\b'), 'Australian English')
    .replaceAll(RegExp(r'\binfml\b'), 'informal')
    .replaceAll(RegExp(r'\bfml\b'), 'formal')
    .replaceAll(RegExp(r'\besp\.'), 'especially');

/// A register or region label - "mainly UK infml" - in full words.
String labelText(String lang, String label) {
  // three labels are grammar codes that ended up among the labels
  if (RegExp(r'^[CITUSL]( or [CITUSL])*$').hasMatch(label)) {
    return grammarText(lang, label);
  }
  // regions first: "UK" is capitals too, but not shouting
  final s = _regions(label);
  return s == s.toUpperCase() ? s.toLowerCase() : s;
}

const _domains = {
  'HR': 'human resources',
  'IT': 'information technology',
  'US history': 'American history',
};

/// A subject - "HR", "STOCK MARKET" - in full, ordinary words.
String domainText(String domain) =>
    _domains[domain] ??
    (domain == domain.toUpperCase() ? domain.toLowerCase() : domain);

String _forms(String s) => cleanText(_regions(s
        // "uk/meɪd/ us/meɪd/" - the pronunciations inside a form
        .replaceAllMapped(RegExp(r'\b(uk|us)\s*(/|$)'),
            (m) => '${m[1] == 'uk' ? 'British' : 'American'} ${m[2]}'.trimRight()))
    // "-pp-": the consonant doubles before an ending
    .replaceAllMapped(RegExp(r'(?<![\w])-([a-z])\1-?(?![\w])'),
        (m) => 'the “${m[1]}” doubles (${m[0]})')
    // "-l-": it stays single
    .replaceAllMapped(RegExp(r'(?<![\w])-([a-z])-(?![\w])'),
        (m) => 'a single “${m[1]}” (${m[0]})')
    .replaceAll(RegExp(r'\s*\|\s*'), '; ')
    // "British English the “l” doubles" reads as one phrase without a colon
    .replaceAllMapped(
        RegExp(r'(^|; )((?:British|American) English)(?: usually)? (?=the “|a single “)'),
        (m) => '${m[1]}${m[2]}${m[0]!.contains('usually') ? ' usually' : ''}: ')
    // a grammar code inside a form: "the upper classes [ plural ]"
    .replaceAllMapped(RegExp(r'\[[^\]]*\]'),
        (m) => grammarKnown(m[0]!) ? grammarText('en', m[0]!) : m[0]!));

/// Inflected forms - "made | made", "-pp-", "plural -men us/-mən/" - in full.
String inflectionText(String inflections) => _forms(inflections);

/// Another spelling or name - "(UK also Nth)" - in full.
String variantText(String variant) => _forms(variant);

/// The region of a pronunciation.
String regionText(String lang, String region) => switch (region.toLowerCase()) {
      'uk' => const {'en': 'British', 'ru': 'британское', 'pl': 'brytyjska'}[lang] ??
          'British',
      'us' => const {
            'en': 'American',
            'ru': 'американское',
            'pl': 'amerykańska'
          }[lang] ??
          'American',
      _ => region,
    };

const _cefr = {
  'A1': 'A1 · Beginner',
  'A2': 'A2 · Elementary',
  'B1': 'B1 · Intermediate',
  'B2': 'B2 · Upper-Intermediate',
  'C1': 'C1 · Advanced',
  'C2': 'C2 · Proficiency',
};

/// A CEFR level named as the rest of the app names it.
String cefrText(String level) => _cefr[level] ?? level;

/// The text with the spacing the source lost tidied: "( also formal
/// analytic)" and "system )" and doubled spaces.
String cleanText(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(RegExp(r'([(\[])\s+'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'\s+([)\]])'), (m) => m[1]!)
    .trim();

/// Labels that are half of a phrase whose other half the source lost.
///
/// In the dictionaries these introduce a word: "(also Aborigine)",
/// "UK also any time", "plural antennae", "symbol Al", "comparative worse",
/// "written abbreviation a/c", "US spelling of defence", "before l: il-".
/// The file kept the label and dropped the word, so on its own the label
/// says nothing - "also", "plural" - and is not shown. (A word's weak forms,
/// whose "weak" mark was moved the same way, are put back beside their
/// pronunciations instead: there the forms themselves survived.)
bool danglingLabel(String label) {
  final l = label.trim();
  if (RegExp(r'\balso\b|also[A-Z]').hasMatch(l)) return true;
  if (RegExp(r'(^|\s)(or|for|of)$').hasMatch(l)) return true;
  return _halves.contains(l.toLowerCase());
}

const _halves = {
  'plural',
  'symbol',
  'comparative',
  'superlative',
  'past tense',
  'past participle',
  'present participle',
  'present tense',
  'past tense and past participle',
  'abbreviation',
  'informal abbreviation',
  'written abbreviation',
  'written abbreviation especially us',
  'uk written abbreviation',
  'us written abbreviation',
  'short form',
  'female',
  'male',
  'usually female',
  'usually',
  'often',
  'before l',
  'before r',
  'before b, m or p',
};
