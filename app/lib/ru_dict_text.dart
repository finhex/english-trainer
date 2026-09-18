/// The labels of the WooordHunt and Yandex Dictionary data in the app's
/// language, written out in full.
///
/// Both dictionaries are English-Russian and label things in Russian, often
/// abbreviated ("сущ", "мн. ч.(plural)", "брит."). Each label set is small and
/// closed, so each is translated here: a Polish or English reader gets the
/// label in their language, a Russian reader gets it unabbreviated. The
/// translations, meanings and examples themselves are shown as the
/// dictionaries wrote them. A label not in a table is shown as it is.
library;

String _pick(Map<String, List<String>> table, String lang, String key) {
  final row = table[key];
  if (row == null) return key;
  return switch (lang) { 'ru' => row[1], 'pl' => row[2], _ => row[0] };
}

// en, ru, pl
const _pos = {
  // the English part-of-speech names and codes the data uses
  'noun': ['noun', 'существительное', 'rzeczownik'],
  'verb': ['verb', 'глагол', 'czasownik'],
  'adjective': ['adjective', 'прилагательное', 'przymiotnik'],
  'adverb': ['adverb', 'наречие', 'przysłówek'],
  'pronoun': ['pronoun', 'местоимение', 'zaimek'],
  'preposition': ['preposition', 'предлог', 'przyimek'],
  'conjunction': ['conjunction', 'союз', 'spójnik'],
  'interjection': ['interjection', 'междометие', 'wykrzyknik'],
  'article': ['article', 'артикль', 'przedimek'],
  'abbreviation': ['abbreviation', 'аббревиатура', 'skrót'],
  'prefix': ['prefix', 'префикс', 'przedrostek'],
  'suffix': ['suffix', 'суффикс', 'przyrostek'],
  'auxiliary_verb': ['auxiliary verb', 'вспомогательный глагол', 'czasownik posiłkowy'],
  'participle': ['participle', 'причастие', 'imiesłów'],
  'numeral': ['numeral', 'числительное', 'liczebnik'],
  'particle': ['particle', 'частица', 'partykuła'],
  'undefined': ['other', 'прочее', 'inne'],
  // WooordHunt's Russian names
  'существительное': ['noun', 'существительное', 'rzeczownik'],
  'прилагательное': ['adjective', 'прилагательное', 'przymiotnik'],
  'глагол': ['verb', 'глагол', 'czasownik'],
  'наречие': ['adverb', 'наречие', 'przysłówek'],
  'предлог': ['preposition', 'предлог', 'przyimek'],
  'междометие': ['interjection', 'междометие', 'wykrzyknik'],
  'местоимение': ['pronoun', 'местоимение', 'zaimek'],
  'союз': ['conjunction', 'союз', 'spójnik'],
  'прочее': ['other', 'прочее', 'inne'],
  'неправильный глагол': ['irregular verb', 'неправильный глагол', 'czasownik nieregularny'],
  'причастие': ['participle', 'причастие', 'imiesłów'],
  'префикс': ['prefix', 'префикс', 'przedrostek'],
  'вспомогательный глагол': ['auxiliary verb', 'вспомогательный глагол', 'czasownik posiłkowy'],
  'артикль': ['article', 'артикль', 'przedimek'],
  'сокращение': ['short form', 'сокращение', 'forma skrócona'],
  'аббревиатура': ['abbreviation', 'аббревиатура', 'skrót'],
  'числительное': ['numeral', 'числительное', 'liczebnik'],
  'частица': ['particle', 'частица', 'partykuła'],
  // Yandex Dictionary's abbreviations
  'сущ': ['noun', 'существительное', 'rzeczownik'],
  'прил': ['adjective', 'прилагательное', 'przymiotnik'],
  'гл': ['verb', 'глагол', 'czasownik'],
  'прич': ['participle', 'причастие', 'imiesłów'],
  'нареч': ['adverb', 'наречие', 'przysłówek'],
  'мест': ['pronoun', 'местоимение', 'zaimek'],
  'предл': ['preposition', 'предлог', 'przyimek'],
  'числ': ['numeral', 'числительное', 'liczebnik'],
  'част': ['particle', 'частица', 'partykuła'],
  'иностр': ['foreign word', 'иностранное слово', 'wyraz obcy'],
  'предик': ['predicative', 'предикатив', 'predykatyw'],
  'межд': ['interjection', 'междометие', 'wykrzyknik'],
  'вводн': ['parenthetical', 'вводное слово', 'wtrącenie'],
  'неизм': ['invariable', 'неизменяемое слово', 'wyraz nieodmienny'],
  'дееприч': ['adverbial participle', 'деепричастие', 'imiesłów przysłówkowy'],
  'арт/дет': ['article, determiner', 'артикль, определитель', 'przedimek, określnik'],
};

/// A part of speech, from either dictionary, written out.
String ruDictPos(String lang, String s) => _pick(_pos, lang, s);

const _region = {
  'uk': ['UK', 'британское', 'brytyjska'],
  'us': ['US', 'американское', 'amerykańska'],
  'strong': ['stressed', 'ударная форма', 'forma akcentowana'],
  'weak': ['unstressed', 'безударная форма', 'forma nieakcentowana'],
};

/// A transcription's region ("uk", "us") or variant ("strong", "weak").
String ruDictRegion(String lang, String s) => _pick(_region, lang, s);

const _formLabel = {
  'мн. ч.(plural)': ['plural', 'множественное число', 'liczba mnoga'],
  'ед. ч.(singular)': ['singular', 'единственное число', 'liczba pojedyncza'],
  '2-я ф. (past tense)': ['past tense (2nd form)', 'прошедшее время (2-я форма)', 'czas przeszły (2. forma)'],
  '3-я ф. (past participle)': ['past participle (3rd form)', 'причастие прошедшего времени (3-я форма)', 'imiesłów bierny (3. forma)'],
  'ing ф. (present participle)': ['-ing form (present participle)', 'форма на -ing (причастие настоящего времени)', 'forma -ing (imiesłów czynny)'],
  'прев. степ. (superlative)': ['superlative', 'превосходная степень', 'stopień najwyższy'],
  'срав. степ. (comparative)': ['comparative', 'сравнительная степень', 'stopień wyższy'],
  'отрицательные формы': ['negative forms', 'отрицательные формы', 'formy przeczące'],
  'adjective': ['adjective', 'прилагательное', 'przymiotnik'],
  // Yandex Dictionary's tables
  'Singular': ['singular', 'единственное число', 'liczba pojedyncza'],
  'Plural': ['plural', 'множественное число', 'liczba mnoga'],
  'singular': ['singular', 'единственное число', 'liczba pojedyncza'],
  'plural': ['plural', 'множественное число', 'liczba mnoga'],
  'Common Case': ['common case', 'общий падеж', 'przypadek ogólny'],
  'Possessive Case': ['possessive case', 'притяжательный падеж', 'dopełniacz saksoński'],
  'Subjective case': ['subject case', 'именительный падеж', 'przypadek podmiotowy'],
  'Objective case': ['object case', 'объектный падеж', 'przypadek dopełnieniowy'],
  'Attributive function': ['before a noun', 'перед существительным', 'przed rzeczownikiem'],
  'Nominal function': ['on its own', 'самостоятельно', 'samodzielnie'],
};

/// A word-form label ("мн. ч.(plural)", "Singular", "Common Case").
/// Pronoun rows ("he/she/it") and tense names ("Past Simple") are English
/// grammar and are shown as they are.
String ruDictFormLabel(String lang, String s) => _pick(_formLabel, lang, s);

const _formOf = {
  'является 2-й формой глагола': ['is the 2nd form of the verb', 'является 2-й формой глагола', 'jest 2. formą czasownika'],
  'является 3-й формой глагола': ['is the 3rd form of the verb', 'является 3-й формой глагола', 'jest 3. formą czasownika'],
  'является 2-й формой неправильного глагола': ['is the 2nd form of the irregular verb', 'является 2-й формой неправильного глагола', 'jest 2. formą czasownika nieregularnego'],
  'является 3-й формой неправильного глагола': ['is the 3rd form of the irregular verb', 'является 3-й формой неправильного глагола', 'jest 3. formą czasownika nieregularnego'],
  'используется как ing форма глагола': ['is the -ing form of the verb', 'используется как форма на -ing глагола', 'jest formą -ing czasownika'],
  'используется как мн.ч. для существительного': ['is the plural of the noun', 'используется как множественное число существительного', 'jest liczbą mnogą rzeczownika'],
  'используется как present tense(he/she/it) для глагола': ['is the present tense (he/she/it) of the verb', 'используется как настоящее время (he/she/it) глагола', 'jest czasem teraźniejszym (he/she/it) czasownika'],
  'используется как срав. степ.(comparative) для прилагательного': ['is the comparative of the adjective', 'используется как сравнительная степень прилагательного', 'jest stopniem wyższym przymiotnika'],
  'используется как прев. степ.(superlative) для прилагательного': ['is the superlative of the adjective', 'используется как превосходная степень прилагательного', 'jest stopniem najwyższym przymiotnika'],
  'irregular verb: p.t.': ['irregular verb, past tense', 'неправильный глагол, прошедшее время', 'czasownik nieregularny, czas przeszły'],
  'p.p.': ['past participle', 'причастие прошедшего времени', 'imiesłów bierny'],
};

/// A "form of" note: what the word is a form of.
String ruDictFormOf(String lang, String s) => _pick(_formOf, lang, s);

const _related = {
  'Синонимы': ['Synonyms', 'Синонимы', 'Synonimy'],
  'Антонимы': ['Antonyms', 'Антонимы', 'Antonimy'],
  'Родственные слова': ['Related words', 'Родственные слова', 'Wyrazy pokrewne'],
};

/// A Yandex Dictionary word list's heading.
String ruDictRelated(String lang, String s) => _pick(_related, lang, s);

const _table = {
  'Спряжение глагола': ['Conjugation', 'Спряжение глагола', 'Odmiana czasownika'],
  'Склонение существительного': ['Declension', 'Склонение существительного', 'Odmiana rzeczownika'],
  'Степени сравнения прилагательного': ['Degrees of comparison', 'Степени сравнения прилагательного', 'Stopniowanie przymiotnika'],
  'Местоимение': ['Pronoun forms', 'Формы местоимения', 'Formy zaimka'],
  'прошедшее': ['past', 'прошедшее время', 'czas przeszły'],
  'настоящее': ['present', 'настоящее время', 'czas teraźniejszy'],
  'будущее': ['future', 'будущее время', 'czas przyszły'],
};

/// A Yandex Dictionary table's title or tense.
String ruDictTable(String lang, String s) => _pick(_table, lang, s);

/// A tense row's note: "используется с yesterday, last year, ago" is "used
/// with ..." - the English words stay as they are.
String ruDictUsedWith(String lang, String s) {
  const ru = 'используется с ';
  if (!s.startsWith(ru)) return s;
  final rest = s.substring(ru.length);
  return switch (lang) {
    'ru' => s,
    'pl' => 'używany z: $rest',
    _ => 'used with: $rest',
  };
}
