/// The diki.pl data labels everything in Polish, some of it in shorthand:
/// parts of speech ("rzeczownik"), grammar ("przechodni"), register
/// ("potocznie"), varieties ("BrE"), form groups, reference types, subject
/// dictionaries, "+2 znaczenia", "(skrót)" and collocation strength lines.
///
/// Those are closed lists, so each is given here in full words in the app's
/// three languages: Polish keeps diki's own wording, with only its shorthand
/// written out. The dictionary itself - translations, examples and notes -
/// stays as diki wrote it.
///
/// test/diki_text_test.dart fails if any value in the data has no words here.
library;

String _pick(Map<String, Map<String, String>> table, String lang, String key) {
  final row = table[key];
  if (row == null) return key;
  return row[lang] ?? (lang == 'pl' ? key : row['en']!);
}

bool _has(Map<String, Map<String, String>> table, String key) =>
    table.containsKey(key);

/// Parts of speech, with the English key the page colours them by.
const Map<String, Map<String, String>> _pos = {
  'rzeczownik': {'en': 'noun', 'ru': 'существительное'},
  'czasownik': {'en': 'verb', 'ru': 'глагол'},
  'przymiotnik': {'en': 'adjective', 'ru': 'прилагательное'},
  'przysłówek': {'en': 'adverb', 'ru': 'наречие'},
  'idiom': {'en': 'idiom', 'ru': 'идиома'},
  'phrasal verb': {'en': 'phrasal verb', 'ru': 'фразовый глагол'},
  'wykrzyknik': {'en': 'exclamation', 'ru': 'междометие'},
  'nazwa własna': {'en': 'proper noun', 'ru': 'имя собственное'},
  'przyimek': {'en': 'preposition', 'ru': 'предлог'},
  'suffiks': {'en': 'suffix', 'ru': 'суффикс'},
  'zaimek': {'en': 'pronoun', 'ru': 'местоимение'},
  'liczebnik': {'en': 'number', 'ru': 'числительное'},
  'prefiks': {'en': 'prefix', 'ru': 'приставка'},
  'spójnik': {'en': 'conjunction', 'ru': 'союз'},
  'określnik': {'en': 'determiner', 'ru': 'определитель'},
  'particle': {'en': 'particle', 'ru': 'частица'},
  'powiedzenie': {'en': 'saying', 'ru': 'поговорка'},
  'przysłowie': {'en': 'proverb', 'ru': 'пословица'},
  'przedimek': {'en': 'article', 'ru': 'артикль'},
  'inne': {'en': 'other', 'ru': 'другое'},
  'kolokacja': {'en': 'collocation', 'ru': 'словосочетание'},
};

String dikiPos(String lang, String pos) => _pick(_pos, lang, pos);

/// The English name of a part of speech, for its colour.
String dikiPosKey(String pos) => _pos[pos]?['en'] ?? pos;

const Map<String, Map<String, String>> _grammar = {
  'COUNTABLE': {'en': 'countable', 'ru': 'исчисляемое'},
  'UNCOUNTABLE': {'en': 'uncountable', 'ru': 'неисчисляемое'},
  'COUNTABLE_AND_UNCOUNTABLE': {
    'en': 'countable or uncountable',
    'ru': 'исчисляемое или неисчисляемое',
  },
  'COUNTABLE_USUALLY_PLURAL': {
    'en': 'countable, usually plural',
    'ru': 'исчисляемое, обычно во множественном числе',
  },
  'SINGULAR': {
    'en': 'only singular',
    'ru': 'только в единственном числе',
  },
  'PLURAL': {
    'en': 'only plural',
    'ru': 'только во множественном числе',
  },
  'TRANSITIVE': {'en': 'with an object', 'ru': 'с дополнением'},
  'INTRANSITIVE': {'en': 'without an object', 'ru': 'без дополнения'},
  'TRANSITIVE/INTRANSITIVE': {
    'en': 'with or without an object',
    'ru': 'с дополнением или без',
  },
};

/// A grammar note: diki's Polish [label] for Polish, words from [code]
/// (which the source stores URL-encoded, "TRANSITIVE%2FINTRANSITIVE") for
/// the others.
String dikiGrammar(String lang, String code, String label) {
  if (lang == 'pl' && label.isNotEmpty) return label;
  return _pick(_grammar, lang == 'pl' ? 'en' : lang, Uri.decodeComponent(code));
}

bool dikiGrammarKnown(String code) =>
    _has(_grammar, Uri.decodeComponent(code));

const Map<String, Map<String, String>> _register = {
  'potocznie': {'en': 'informal', 'ru': 'разговорное'},
  'oficjalnie': {'en': 'formal', 'ru': 'официальное'},
  'slang': {'en': 'slang', 'ru': 'сленг'},
  'przestarzale': {'en': 'old-fashioned', 'ru': 'устаревшее'},
  'dawne użycie': {'en': 'old use', 'ru': 'старинное употребление'},
  'dialekt': {'en': 'dialect', 'ru': 'диалектное'},
  'język mówiony': {'en': 'spoken language', 'ru': 'устная речь'},
  'język pisany': {'en': 'written language', 'ru': 'письменная речь'},
  'termin techniczny': {'en': 'technical term', 'ru': 'технический термин'},
  'termin literacki': {'en': 'literary term', 'ru': 'литературное'},
  'znak handlowy': {'en': 'trademark', 'ru': 'торговая марка'},
  'obraźliwie': {'en': 'offensive', 'ru': 'оскорбительное'},
  'wulgarnie': {'en': 'vulgar', 'ru': 'вульгарное'},
  'żartobliwie': {'en': 'humorous', 'ru': 'шутливое'},
  'słowo zapożyczone': {'en': 'borrowed word', 'ru': 'заимствованное слово'},
  'rzadko': {'en': 'rare', 'ru': 'редкое'},
};

String dikiRegister(String lang, String r) => _pick(_register, lang, r);

/// Varieties are shorthand in every language, so Polish gets words too.
const Map<String, Map<String, String>> _variety = {
  'BrE': {
    'en': 'British English',
    'ru': 'британский английский',
    'pl': 'brytyjski angielski',
  },
  'AmE': {
    'en': 'American English',
    'ru': 'американский английский',
    'pl': 'amerykański angielski',
  },
  'ScoE': {
    'en': 'Scottish English',
    'ru': 'шотландский английский',
    'pl': 'szkocki angielski',
  },
  'AusE': {
    'en': 'Australian English',
    'ru': 'австралийский английский',
    'pl': 'australijski angielski',
  },
  'NZE': {
    'en': 'New Zealand English',
    'ru': 'новозеландский английский',
    'pl': 'nowozelandzki angielski',
  },
  'AAVE': {
    'en': 'African American English',
    'ru': 'афроамериканский английский',
    'pl': 'afroamerykański angielski',
  },
  'SAE': {
    'en': 'South African English',
    'ru': 'южноафриканский английский',
    'pl': 'południowoafrykański angielski',
  },
  'CanE': {
    'en': 'Canadian English',
    'ru': 'канадский английский',
    'pl': 'kanadyjski angielski',
  },
  'IrlE': {
    'en': 'Irish English',
    'ru': 'ирландский английский',
    'pl': 'irlandzki angielski',
  },
  'latin': {'en': 'Latin', 'ru': 'латынь', 'pl': 'łacina'},
};

String dikiVariety(String lang, String v) => _pick(_variety, lang, v);

const Map<String, Map<String, String>> _formsType = {
  'Formy nieregularne': {'en': 'Irregular forms', 'ru': 'Неправильные формы'},
  'Liczba mnoga': {'en': 'Plural', 'ru': 'Множественное число'},
  'Stopniowanie': {'en': 'Comparison', 'ru': 'Степени сравнения'},
};

String dikiFormsType(String lang, String t) => _pick(_formsType, lang, t);

const Map<String, Map<String, String>> _formLabel = {
  'past tense': {'en': 'past tense', 'ru': 'прошедшее время'},
  'past participle': {
    'en': 'past participle',
    'ru': 'причастие прошедшего времени',
  },
  'present participle': {
    'en': 'present participle',
    'ru': 'причастие настоящего времени',
  },
  'stopień wyższy': {'en': 'comparative', 'ru': 'сравнительная степень'},
  'stopień najwyższy': {'en': 'superlative', 'ru': 'превосходная степень'},
  'singular': {
    'en': 'singular',
    'ru': 'единственное число',
    'pl': 'liczba pojedyncza',
  },
  'plural': {
    'en': 'plural',
    'ru': 'множественное число',
    'pl': 'liczba mnoga',
  },
};

final _labelWithNote = RegExp(r'^(.*?)\s*\((\w+)\)$');

/// "past tense (AmE)" -> "past tense (American English)".
String dikiFormLabel(String lang, String label) {
  final m = _labelWithNote.firstMatch(label);
  if (m == null) return _pick(_formLabel, lang, label);
  final inner = _variety.containsKey(m[2])
      ? dikiVariety(lang, m[2]!)
      : _pick(_formLabel, lang, m[2]!);
  return '${_pick(_formLabel, lang, m[1]!)} ($inner)';
}

bool dikiFormLabelKnown(String label) {
  final m = _labelWithNote.firstMatch(label);
  if (m == null) return _has(_formLabel, label);
  return _has(_formLabel, m[1]!) &&
      (_variety.containsKey(m[2]) || _has(_formLabel, m[2]!));
}

const Map<String, Map<String, String>> _refType = {
  'synonim': {'en': 'synonym', 'ru': 'синоним'},
  'synonimy': {'en': 'synonyms', 'ru': 'синонимы'},
  'przeciwieństwo': {'en': 'opposite', 'ru': 'антоним'},
  'przeciwieństwa': {'en': 'opposites', 'ru': 'антонимы'},
  'zobacz także': {'en': 'see also', 'ru': 'см. также'},
  'nie mylić z': {'en': 'do not confuse with', 'ru': 'не путать с'},
};

String dikiRefType(String lang, String t) =>
    // "см." is shorthand too
    t == 'zobacz także' && lang == 'ru'
        ? 'смотрите также'
        : _pick(_refType, lang, t);

const Map<String, Map<String, String>> _category = {
  'Czasowniki złożone (phrasal verbs)': {
    'en': 'Phrasal verbs',
    'ru': 'Фразовые глаголы',
  },
  'Drukarstwo i poligrafia - słownik tematyczny': {
    'en': 'Printing and publishing',
    'ru': 'Печать и полиграфия',
  },
  'Idiomy': {'en': 'Idioms', 'ru': 'Идиомы'},
  'Słownik agrokultury i terminów rolniczych': {
    'en': 'Agriculture and farming',
    'ru': 'Сельское хозяйство',
  },
  'Słownik astronomiczny': {'en': 'Astronomy', 'ru': 'Астрономия'},
  'Słownik biologiczny': {'en': 'Biology', 'ru': 'Биология'},
  'Słownik biznesu i finansów': {
    'en': 'Business and finance',
    'ru': 'Бизнес и финансы',
  },
  'Słownik branży lotniczej': {'en': 'Aviation', 'ru': 'Авиация'},
  'Słownik ekonomii': {'en': 'Economics', 'ru': 'Экономика'},
  'Słownik finansowy': {'en': 'Finance', 'ru': 'Финансы'},
  'Słownik geologiczny': {'en': 'Geology', 'ru': 'Геология'},
  'Słownik handlu': {'en': 'Trade', 'ru': 'Торговля'},
  'Słownik imion': {'en': 'First names', 'ru': 'Имена'},
  'Słownik marketingu': {'en': 'Marketing', 'ru': 'Маркетинг'},
  'Słownik matematyczny': {'en': 'Mathematics', 'ru': 'Математика'},
  'Słownik medyczny': {'en': 'Medicine', 'ru': 'Медицина'},
  'Słownik nowych technologii': {
    'en': 'New technologies',
    'ru': 'Новые технологии',
  },
  'Słownik socjologiczny': {'en': 'Sociology', 'ru': 'Социология'},
  'Słownik terminów administracyjnych': {
    'en': 'Administration',
    'ru': 'Администрация',
  },
  'Słownik terminów anatomicznych': {'en': 'Anatomy', 'ru': 'Анатомия'},
  'Słownik terminów archeologicznych': {
    'en': 'Archaeology',
    'ru': 'Археология',
  },
  'Słownik terminów architektonicznych': {
    'en': 'Architecture',
    'ru': 'Архитектура',
  },
  'Słownik terminów astrologicznych': {'en': 'Astrology', 'ru': 'Астрология'},
  'Słownik terminów astronautycznych': {
    'en': 'Space flight',
    'ru': 'Космонавтика',
  },
  'Słownik terminów biblijnych': {'en': 'The Bible', 'ru': 'Библия'},
  'Słownik terminów botanicznych': {'en': 'Botany', 'ru': 'Ботаника'},
  'Słownik terminów budowlanych': {'en': 'Construction', 'ru': 'Строительство'},
  'Słownik terminów chemicznych': {'en': 'Chemistry', 'ru': 'Химия'},
  'Słownik terminów dziennikarskich': {
    'en': 'Journalism',
    'ru': 'Журналистика',
  },
  'Słownik terminów etnograficznych – słownik angielsko-polski i polsko-angielski':
      {'en': 'Ethnography', 'ru': 'Этнография'},
  'Słownik terminów farmakologicznych': {
    'en': 'Pharmacology',
    'ru': 'Фармакология',
  },
  'Słownik terminów filozoficznych': {'en': 'Philosophy', 'ru': 'Философия'},
  'Słownik terminów fizjologicznych': {'en': 'Physiology', 'ru': 'Физиология'},
  'Słownik terminów fizycznych': {'en': 'Physics', 'ru': 'Физика'},
  'Słownik terminów fotograficznych': {
    'en': 'Photography',
    'ru': 'Фотография',
  },
  'Słownik terminów geograficznych': {'en': 'Geography', 'ru': 'География'},
  'Słownik terminów górniczych': {'en': 'Mining', 'ru': 'Горное дело'},
  'Słownik terminów historycznych': {'en': 'History', 'ru': 'История'},
  'Słownik terminów informatycznych i komputerowych': {
    'en': 'Computers and information technology',
    'ru': 'Информатика и компьютеры',
  },
  'Słownik terminów kolejowych': {'en': 'Railways', 'ru': 'Железная дорога'},
  'Słownik terminów kulinarnych': {'en': 'Cooking', 'ru': 'Кулинария'},
  'Słownik terminów leśniczych': {'en': 'Forestry', 'ru': 'Лесное хозяйство'},
  'Słownik terminów literackich': {'en': 'Literature', 'ru': 'Литература'},
  'Słownik terminów logistycznych': {'en': 'Logistics', 'ru': 'Логистика'},
  'Słownik terminów medycyny weterynaryjnej': {
    'en': 'Veterinary medicine',
    'ru': 'Ветеринария',
  },
  'Słownik terminów meteorologicznych': {
    'en': 'Meteorology',
    'ru': 'Метеорология',
  },
  'Słownik terminów mitologicznych': {'en': 'Mythology', 'ru': 'Мифология'},
  'Słownik terminów motoryzacyjnych': {
    'en': 'Cars and motoring',
    'ru': 'Автомобили',
  },
  'Słownik terminów muzycznych': {'en': 'Music', 'ru': 'Музыка'},
  'Słownik terminów myśliwskich i rybołówczych': {
    'en': 'Hunting and fishing',
    'ru': 'Охота и рыболовство',
  },
  'Słownik terminów ogrodniczych': {'en': 'Gardening', 'ru': 'Садоводство'},
  'Słownik terminów ornitologicznych': {
    'en': 'Ornithology',
    'ru': 'Орнитология',
  },
  'Słownik terminów politycznych': {'en': 'Politics', 'ru': 'Политика'},
  'Słownik terminów prawnicznych': {'en': 'Law', 'ru': 'Право'},
  'Słownik terminów przemysłowych': {'en': 'Industry', 'ru': 'Промышленность'},
  'Słownik terminów psychologicznych': {
    'en': 'Psychology',
    'ru': 'Психология',
  },
  'Słownik terminów religijnych': {'en': 'Religion', 'ru': 'Религия'},
  'Słownik terminów sportowych': {'en': 'Sport', 'ru': 'Спорт'},
  'Słownik terminów stomatologicznych': {
    'en': 'Dentistry',
    'ru': 'Стоматология',
  },
  'Słownik terminów szachowych': {'en': 'Chess', 'ru': 'Шахматы'},
  'Słownik terminów teatralnych': {'en': 'Theatre', 'ru': 'Театр'},
  'Słownik terminów telekomunikacyjnych': {
    'en': 'Telecommunications',
    'ru': 'Телекоммуникации',
  },
  'Słownik terminów telewizyjnych': {'en': 'Television', 'ru': 'Телевидение'},
  'Słownik terminów wojskowych': {'en': 'Military', 'ru': 'Военное дело'},
  'Słownik terminów zoologicznych': {'en': 'Zoology', 'ru': 'Зоология'},
  'Słownik terminów związanych z Human Resources (HR)': {
    'en': 'Human resources',
    'ru': 'Управление персоналом',
    'pl': 'Słownik terminów związanych z Human Resources (zarządzaniem zasobami ludzkimi)',
  },
  'Słownik terminów związanych z Internetem': {
    'en': 'The Internet',
    'ru': 'Интернет',
  },
  'Słownik terminów związanych z biotechnologią': {
    'en': 'Biotechnology',
    'ru': 'Биотехнология',
  },
  'Słownik terminów związanych z edukacją': {
    'en': 'Education',
    'ru': 'Образование',
  },
  'Słownik terminów związanych z ekologią': {'en': 'Ecology', 'ru': 'Экология'},
  'Słownik terminów związanych z elektroniką': {
    'en': 'Electronics',
    'ru': 'Электроника',
  },
  'Słownik terminów związanych z językoznawstwem': {
    'en': 'Linguistics',
    'ru': 'Лингвистика',
  },
  'Słownik terminów związanych z kinematografią': {
    'en': 'Cinema',
    'ru': 'Кино',
  },
  'Słownik terminów związanych z kosmetologią i makijażem': {
    'en': 'Cosmetics and make-up',
    'ru': 'Косметология и макияж',
  },
  'Słownik terminów związanych z księgowością': {
    'en': 'Accounting',
    'ru': 'Бухгалтерия',
  },
  'Słownik terminów związanych z mediami': {
    'en': 'Media',
    'ru': 'Средства массовой информации',
  },
  'Słownik terminów związanych z modą i krawiectwem': {
    'en': 'Fashion and tailoring',
    'ru': 'Мода и шитьё',
  },
  'Słownik terminów związanych z naukami przyrodniczymi': {
    'en': 'Natural sciences',
    'ru': 'Естественные науки',
  },
  'Słownik terminów związanych z techniką i mechaniką': {
    'en': 'Engineering and mechanics',
    'ru': 'Техника и механика',
  },
  'Słownik terminów związanych z turystyką': {'en': 'Tourism', 'ru': 'Туризм'},
  'Słownik terminów związanych ze statystyką': {
    'en': 'Statistics',
    'ru': 'Статистика',
  },
  'Słownik terminów związanych ze sztuką': {'en': 'Art', 'ru': 'Искусство'},
  'Słownik tytułów filmów, seriali oraz programów telewizyjnych': {
    'en': 'Titles of films, series and television programmes',
    'ru': 'Названия фильмов, сериалов и телепрограмм',
  },
  'Słownik ubezpieczeń': {'en': 'Insurance', 'ru': 'Страхование'},
  'Słownik wymowy marek spożywczych': {
    'en': 'How food brand names are pronounced',
    'ru': 'Произношение названий продуктовых брендов',
  },
  'Słownik wymowy nazw firm informatycznych': {
    'en': 'How computer company names are pronounced',
    'ru': 'Произношение названий компьютерных компаний',
  },
  'Słownik wymowy nazw marek odzieżowych': {
    'en': 'How clothing brand names are pronounced',
    'ru': 'Произношение названий брендов одежды',
  },
  'Słownik wymowy nazw znanych firm i organizacji': {
    'en': 'How the names of well-known companies and organisations are pronounced',
    'ru': 'Произношение названий известных компаний и организаций',
  },
  'Słownik znaków i komunikatów': {
    'en': 'Signs and notices',
    'ru': 'Знаки и объявления',
  },
  'Słownik żeglarski': {'en': 'Sailing', 'ru': 'Парусный спорт'},
  'Wymowa marek samochodów': {
    'en': 'How car brand names are pronounced',
    'ru': 'Произношение марок автомобилей',
  },
  'Wymowa nazw popularnych marek': {
    'en': 'How popular brand names are pronounced',
    'ru': 'Произношение популярных брендов',
  },
  'Wymowa nazw serwisów internetowych': {
    'en': 'How website names are pronounced',
    'ru': 'Произношение названий сайтов',
  },
  'Wymowa nazw zespołów muzycznych': {
    'en': 'How band names are pronounced',
    'ru': 'Произношение названий музыкальных групп',
  },
};

String dikiCategory(String lang, String c) => _pick(_category, lang, c);

const Map<String, Map<String, String>> _direction = {
  'en-pl': {
    'en': 'English → Polish',
    'ru': 'Английский → польский',
    'pl': 'Angielsko-polski',
  },
  'pl-en': {
    'en': 'Polish → English',
    'ru': 'Польский → английский',
    'pl': 'Polsko-angielski',
  },
};

String dikiDirection(String lang, String d) => _pick(_direction, lang, d);

/// Notes are diki's own Polish text, except two that are labels: "(skrót)"
/// and "także:".
String dikiNote(String lang, String note) => switch (note) {
      '(skrót)' => const {
            'en': '(abbreviation)',
            'ru': '(сокращение)',
            'pl': '(skrót)'
          }[lang] ??
          note,
      'także:' => const {'en': 'also:', 'ru': 'также:', 'pl': 'także:'}[lang] ??
          note,
      _ => note,
    };

/// "+2 znaczenia" -> "2 more meanings".
String dikiMoreMeanings(String lang, String s) {
  final m = RegExp(r'^\+(\d+)\s+(\S+)$').firstMatch(s.trim());
  if (m == null) return s;
  final n = int.parse(m[1]!);
  return switch (lang) {
    'en' => '$n more ${n == 1 ? 'meaning' : 'meanings'}',
    'ru' => 'ещё $n ${_ruPlural(n, 'значение', 'значения', 'значений')}',
    _ => 'jeszcze $n ${m[2]}',
  };
}

String _ruPlural(int n, String one, String few, String many) {
  final t = n % 100, u = n % 10;
  if (t >= 11 && t <= 14) return many;
  if (u == 1) return one;
  if (u >= 2 && u <= 4) return few;
  return many;
}

const Map<String, Map<String, String>> _strength = {
  'Bardzo luźna kolokacja': {
    'en': 'Very loose collocation',
    'ru': 'Очень слабое сочетание',
  },
  'Luźna kolokacja': {'en': 'Loose collocation', 'ru': 'Слабое сочетание'},
  'Zwykła kolokacja': {'en': 'Ordinary collocation', 'ru': 'Обычное сочетание'},
  'Silna kolokacja': {'en': 'Strong collocation', 'ru': 'Сильное сочетание'},
  'Bardzo silna kolokacja': {
    'en': 'Very strong collocation',
    'ru': 'Очень сильное сочетание',
  },
};

final _strengthLine = RegExp(
    r'^(.*?)\s*\|\s*Siła kolokacji:\s*(\d+)%\s*\|\s*Wystąpień w różnych zdaniach:\s*(\d+)$');

/// "Luźna kolokacja | Siła kolokacji: 13% | Wystąpień w różnych zdaniach: 119"
String dikiStrength(String lang, String s) {
  final m = _strengthLine.firstMatch(s.trim());
  if (m == null) return s;
  final kind = _pick(_strength, lang, m[1]!);
  return switch (lang) {
    'en' =>
      '$kind · strength ${m[2]}% · found in ${m[3]} different sentences',
    'ru' =>
      '$kind · сила ${m[2]}% · встречается в ${m[3]} разных предложениях',
    _ => '$kind · siła kolokacji ${m[2]}% · wystąpień w różnych zdaniach: ${m[3]}',
  };
}

bool dikiStrengthKnown(String s) {
  final m = _strengthLine.firstMatch(s.trim());
  return m != null && _has(_strength, m[1]!);
}

/// Which closed list a key's values come from, for the test.
bool dikiKnown(String key, String value) => switch (key) {
      'pos' => _has(_pos, value),
      'register' => _has(_register, value),
      'variety' => _has(_variety, value),
      'type' => _has(_formsType, value) || _has(_refType, value),
      'label' => dikiFormLabelKnown(value),
      'code' => dikiGrammarKnown(value),
      'categories' => _has(_category, value),
      'direction' => _has(_direction, value),
      'moreMeanings' => RegExp(r'^\+\d+\s+\S+$').hasMatch(value.trim()),
      'strength' => dikiStrengthKnown(value),
      _ => true,
    };
