/// Minimal offline UI localization (English / Russian). Look up a key with
/// `tr(lang, 'key')`. Falls back to English, then the key itself.
///
/// Polish is not held here: it comes from the removable pack in `assets/pl/`,
/// so the language disappears cleanly if that folder is deleted.
library;

import 'polish_pack.dart';

const Map<String, Map<String, String>> _s = {
  // navigation
  'nav_lessons': {'en': 'Lessons', 'ru': 'Уроки'},
  'nav_vocab': {'en': 'Vocabulary', 'ru': 'Слова'},
  'nav_guides': {'en': 'Guides', 'ru': 'Справочник'},
  'read_lesson': {'en': 'Read the lesson', 'ru': 'Читать урок'},
  'read_lesson_sub': {
    'en': 'The grammar explanation with examples',
    'ru': 'Объяснение грамматики с примерами'
  },
  'course_lessons': {'en': 'lessons', 'ru': 'уроков'},
  'course_exercises': {'en': 'exercises', 'ru': 'упражнений'},
  'nav_settings': {'en': 'Settings', 'ru': 'Настройки'},

  // lessons list
  'lessons': {'en': 'Lessons', 'ru': 'Уроки'},
  'practice_completed': {'en': 'Practice completed', 'ru': 'Практика пройдена'},
  'practice_unlocked': {'en': 'Practice unlocked', 'ru': 'Практика открыта'},
  'grammar_readable_locked': {
    'en': 'Grammar readable · practice locked',
    'ru': 'Грамматику можно читать · практика закрыта'
  },
  'lesson': {'en': 'Lesson', 'ru': 'Урок'},
  'guide': {'en': 'Guide', 'ru': 'Раздел'},
  'chapter': {'en': 'Chapter', 'ru': 'Глава'},

  // practices
  'practice': {'en': 'Practice', 'ru': 'Практика'},
  'p_word_order': {'en': 'Build the sentence', 'ru': 'Соберите предложение'},
  'p_sentence': {'en': 'Build the phrase', 'ru': 'Соберите фразу'},
  'p_sentence_sub': {
    'en': 'A sentence in Russian: build it in English, choosing one word from '
        'each row in turn.',
    'ru':
        'Предложение на русском: соберите его по-английски, выбирая по одному '
            'слову из каждого ряда по порядку.'
  },
  // The course exercise the other way round. An English reader builds the
  // Russian, since that is the language the course prompts in.
  'p_reverse': {
    'en': 'Build the phrase in reverse',
    'ru': 'Соберите фразу наоборот'
  },
  'p_reverse_sub': {
    'en': 'A sentence in English: build it in Russian, choosing one word from '
        'each row in turn.',
    'ru': 'Предложение на английском: соберите его перевод на русский, выбирая '
        'по одному слову из каждого ряда по порядку.'
  },
  'p_gap_fill': {'en': 'Fill the gap', 'ru': 'Заполните пропуск'},
  'p_word_type': {'en': 'Word types', 'ru': 'Части речи'},
  'p_multiple_choice': {'en': 'Multiple choice', 'ru': 'Выбор ответа'},
  'p_multiple_choice_sub': {
    'en': 'Choose the right answer from the options',
    'ru': 'Выберите правильный вариант из списка'
  },
  'p_multi_select': {'en': 'Multi-select', 'ru': 'Множественный выбор'},
  'p_multi_select_sub': {
    'en': 'Select all correct answers',
    'ru': 'Выберите все правильные варианты'
  },
  'select_all_correct': {
    'en': 'Select all correct answers',
    'ru': 'Выберите все правильные ответы'
  },
  'select_all_of_type': {
    'en': 'Select all words of type:',
    'ru': 'Выберите все слова части речи:'
  },
  'p_word_order_sub': {
    'en': 'Arrange the word tiles into the correct sentence',
    'ru': 'Составьте предложение из слов'
  },
  'p_gap_fill_sub': {
    'en': 'Choose the correct grammar word for the gap',
    'ru': 'Выберите правильное слово для пропуска'
  },
  'p_word_type_sub': {
    'en': 'Pick the word of the right type (noun, verb, …)',
    'ru': 'Выберите слово нужной части речи'
  },
  'in_progress': {'en': 'In progress', 'ru': 'В процессе'},
  'start_practice': {'en': 'Start practice', 'ru': 'Начать практику'},
  'locked': {'en': 'Locked', 'ru': 'Закрыто'},
  'finish_previous': {
    'en': 'Finish a practice in the previous lesson to unlock.',
    'ru': 'Пройдите практику в предыдущем уроке, чтобы открыть.'
  },

  // practice engine
  'put_words_order': {
    'en': 'Put the words in the correct order',
    'ru': 'Расставьте слова в правильном порядке'
  },
  'fill_in_gap': {'en': 'Fill in the gap', 'ru': 'Заполните пропуск'},
  'select_the': {'en': 'Select the', 'ru': 'Выберите'},
  'which_is_a': {'en': 'Which of these is a', 'ru': 'Какое из этих слов —'},
  'check': {'en': 'Check', 'ru': 'Проверить'},
  'next': {'en': 'Next', 'ru': 'Далее'},
  'done': {'en': 'Done', 'ru': 'Готово'},
  'correct': {'en': 'Correct', 'ru': 'Верно'},
  'incorrect': {'en': 'Incorrect', 'ru': 'Неверно'},
  'question': {'en': 'Question', 'ru': 'Вопрос'},
  'your_answer': {'en': 'Your answer', 'ru': 'Ваш ответ'},
  'correct_answer': {'en': 'Correct answer', 'ru': 'Правильный ответ'},
  'practice_complete': {'en': 'Practice complete', 'ru': 'Практика пройдена'},
  'correct_answers': {'en': 'correct answers', 'ru': 'правильных ответов'},

  // settings
  'reset_grammar': {'en': 'Reset grammar progress', 'ru': 'Сбросить прогресс'},
  'reset_grammar_sub': {
    'en': 'Clear completed lessons and locks',
    'ru': 'Очистить пройденные уроки и замки'
  },
  'reset_words': {
    'en': 'Reset learned words',
    'ru': 'Сбросить выученные слова'
  },
  'reset_words_sub': {
    'en': 'Clear all words marked as known',
    'ru': 'Очистить все выученные слова'
  },
  'grammar_reset_done': {
    'en': 'Grammar progress reset.',
    'ru': 'Прогресс сброшен.'
  },
  'words_reset_done': {'en': 'Learned words reset.', 'ru': 'Слова сброшены.'},
  'confirm_reset_grammar': {
    'en':
        'Reset all grammar progress? Finished practices and unlocked lessons will be cleared. This cannot be undone.',
    'ru':
        'Сбросить весь прогресс по грамматике? Пройденные практики и открытые уроки будут очищены. Это нельзя отменить.'
  },
  'confirm_reset_words': {
    'en':
        'Reset all learned words? Every word marked as known will be cleared. This cannot be undone.',
    'ru':
        'Сбросить все выученные слова? Все слова, отмеченные как выученные, будут очищены. Это нельзя отменить.'
  },
  'yes': {'en': 'Yes', 'ru': 'Да'},
  'no': {'en': 'No', 'ru': 'Нет'},
  'language': {'en': 'Language', 'ru': 'Язык'},
  'theme': {'en': 'Theme', 'ru': 'Тема'},
  'theme_system': {'en': 'System', 'ru': 'Системная'},
  'theme_light': {'en': 'Light', 'ru': 'Светлая'},
  'theme_dark': {'en': 'Dark', 'ru': 'Тёмная'},

  // vocabulary
  'search_words': {'en': 'Search words', 'ru': 'Поиск слов'},
  'hide_known': {'en': 'Hide known words', 'ru': 'Скрыть выученные'},
  'show_known': {'en': 'Show known words', 'ru': 'Показать выученные'},
  'filter_learn': {'en': 'To learn', 'ru': 'Учить'},
  'filter_known': {'en': 'Known', 'ru': 'Выучено'},
  'filter_all': {'en': 'All', 'ru': 'Все'},
  'related_words': {'en': 'Related words', 'ru': 'Связанные слова'},
  'rel_syn': {'en': 'Same meaning', 'ru': 'То же значение'},
  'rel_opp': {'en': 'Opposite', 'ru': 'Противоположное'},
  'rel_fam': {'en': 'Word family', 'ru': 'Однокоренные'},
  'rel_topic': {'en': 'Same topic', 'ru': 'Та же тема'},
  'rel_with': {'en': 'Goes with', 'ru': 'Сочетается с'},
  'sort_best': {'en': 'Best match', 'ru': 'Лучшие сначала'},
  'sort_az': {'en': 'A–Z', 'ru': 'А–Я (A–Z)'},
  'sort_za': {'en': 'Z–A', 'ru': 'Я–А (Z–A)'},
  'sort_common': {'en': 'Common first', 'ru': 'Частые сначала'},
  'sort_level': {'en': 'Easy first', 'ru': 'Лёгкие сначала'},
  'sort_recent': {'en': 'Recently learned', 'ru': 'Недавно выученные'},
  'all_pos': {'en': 'Part of speech', 'ru': 'Часть речи'},
  'all_levels': {'en': 'Level', 'ru': 'Уровень'},
  'any': {'en': 'Any', 'ru': 'Любая'},
  'words_lc': {'en': 'words', 'ru': 'слов'},
  'irregular_verb': {'en': 'Irregular verb', 'ru': 'Неправильный глагол'},
  'nav_book': {'en': 'Book', 'ru': 'Книга'},
  'chapters_lc': {'en': 'chapters', 'ru': 'глав'},
  'prev_chapter': {'en': 'Previous', 'ru': 'Назад'},
  'next_chapter': {'en': 'Next', 'ru': 'Далее'},
  'search_book': {'en': 'Search the book', 'ru': 'Поиск по книге'},
  'loading_book': {'en': 'Loading the book…', 'ru': 'Загрузка книги…'},
  'loading_chapter': {'en': 'Loading the chapter…', 'ru': 'Загрузка главы…'},
  'loading_language': {'en': 'Loading the language…', 'ru': 'Загрузка языка…'},
  // the app's start (AppLoader)
  'loading_content': {
    'en': 'Loading the lessons, the book and the guides…',
    'ru': 'Загрузка уроков, книги и пособий…'
  },
  'loading_vocab': {'en': 'Loading the vocabulary…', 'ru': 'Загрузка словаря…'},
  'loading_progress': {
    'en': 'Loading your progress…',
    'ru': 'Загрузка вашего прогресса…'
  },
  'loading_done': {'en': 'Opening…', 'ru': 'Открываем…'},
  'loading_failed': {
    'en': 'The app could not load its content.',
    'ru': 'Не удалось загрузить содержимое приложения.'
  },
  'nav_docs': {'en': 'Docs', 'ru': 'Пособия'},
  'search_docs': {'en': 'Search the docs', 'ru': 'Поиск по пособиям'},
  'loading_docs': {'en': 'Loading the docs…', 'ru': 'Загрузка пособий…'},
  'doc_part': {'en': 'Part', 'ru': 'Часть'},
  'doc_appendix': {'en': 'Appendix', 'ru': 'Приложение'},
  'reading_options': {'en': 'Reading options', 'ru': 'Настройки чтения'},
  'doc_view': {'en': 'View', 'ru': 'Вид'},
  'doc_view_page': {'en': 'Page', 'ru': 'Страница'},
  'doc_view_plain': {'en': 'Plain text', 'ru': 'Простой текст'},
  'random_word': {'en': 'Random word', 'ru': 'Случайное слово'},
  // the CEFR levels' names (levelLabel)
  'cefr_beginner': {'en': 'Beginner', 'ru': 'Начальный'},
  'cefr_elementary': {'en': 'Elementary', 'ru': 'Элементарный'},
  'cefr_intermediate': {'en': 'Intermediate', 'ru': 'Средний'},
  'cefr_upper_intermediate': {
    'en': 'Upper-Intermediate',
    'ru': 'Выше среднего'
  },
  'cefr_advanced': {'en': 'Advanced', 'ru': 'Продвинутый'},
  'cefr_proficiency': {'en': 'Proficiency', 'ru': 'Профессиональный'},
  'all_words': {'en': 'All words', 'ru': 'Все слова'},
  'top3000': {'en': 'Essential words', 'ru': 'Основные слова'},
  'top3000_sub': {
    'en': 'Most common + the 3000 essential lists',
    'ru': 'Самые частые + списки 3000 essential'
  },
  'text_size': {'en': 'Text size', 'ru': 'Размер текста'},
  'speech_volume': {'en': 'Speech volume', 'ru': 'Громкость озвучки'},
  'listen_in_menu': {
    'en': 'Listen next to Copy',
    'ru': '«Прослушать» рядом с «Копировать»'
  },
  'listen_in_menu_sub': {
    'en': 'Selected text can be read aloud',
    'ru': 'Выделенный текст можно прослушать'
  },
  'list_header_stays': {
    'en': 'Search and filters stay on top',
    'ru': 'Поиск и фильтры закреплены сверху'
  },
  'list_header_stays_sub': {
    'en': 'In word lists. Off: they scroll away with the list',
    'ru': 'В списках слов. Выключено: прокручиваются вместе со списком'
  },
  'next_word': {'en': 'Next word', 'ru': 'Следующее'},
  'mark_known': {'en': 'Mark as known', 'ru': 'Отметить выученным'},
  'known': {'en': 'Known', 'ru': 'Выучено'},
  'learned': {'en': 'learned', 'ru': 'выучено'},
  'in_simple_words': {'en': 'In simple words', 'ru': 'Простыми словами'},
  'dictionary_meanings': {
    'en': 'Dictionary meanings',
    'ru': 'Значения из словаря'
  },
  'dictionary': {'en': 'Dictionary', 'ru': 'Словарь'},
  'src_wordnet': {'en': 'WordNet', 'ru': 'WordNet'},
  'src_freedict': {'en': 'FreeDict', 'ru': 'FreeDict'},
  'src_cambridge': {'en': 'Cambridge', 'ru': 'Cambridge'},
  'cam_more_examples': {'en': 'More examples', 'ru': 'Ещё примеры'},
  'form_plural': {'en': 'plural', 'ru': 'множественное число'},
  'form_past': {'en': 'past tense', 'ru': 'прошедшее время'},
  'form_past_participle': {
    'en': 'past participle',
    'ru': 'причастие прошедшего времени'
  },
  'form_third_person': {
    'en': 'third person singular',
    'ru': 'третье лицо единственного числа'
  },
  'form_ing': {'en': '-ing form', 'ru': 'форма на -ing'},
  'form_comparative': {'en': 'comparative', 'ru': 'сравнительная степень'},
  'form_superlative': {'en': 'superlative', 'ru': 'превосходная степень'},
  'cam_derived': {'en': 'Word family', 'ru': 'Однокоренные слова'},
  'cam_collocation': {
    'en': 'Words it is used with',
    'ru': 'Слова, с которыми оно сочетается'
  },
  'cam_forms': {'en': 'Forms', 'ru': 'Формы'},
  'cam_weak_form': {'en': 'weak form', 'ru': 'слабая форма'},
  'cam_weak_forms': {'en': 'weak forms', 'ru': 'слабые формы'},
  'src_diki': {'en': 'Diki', 'ru': 'Diki'},
  'diki_collocations': {'en': 'Collocations', 'ru': 'Словосочетания'},
  'diki_related': {'en': 'Related phrases', 'ru': 'Связанные выражения'},
  'diki_similar': {'en': 'Similar words', 'ru': 'Похожие слова'},
  'diki_see_also': {'en': 'See also', 'ru': 'Смотрите также'},
  'diki_more_examples': {
    'en': 'More example sentences',
    'ru': 'Ещё примеры предложений'
  },
  'diki_sentences': {'en': 'Example sentences', 'ru': 'Примеры предложений'},
  'diki_similar_collocations': {
    'en': 'Similar collocations',
    'ru': 'Похожие словосочетания'
  },
  'diki_more_popular': {
    'en': 'More popular variant',
    'ru': 'Более частый вариант'
  },
  'diki_conjugation': {'en': 'Conjugation', 'ru': 'Спряжение'},
  'diki_source': {'en': 'Source', 'ru': 'Источник'},
  'diki_also': {'en': 'also:', 'ru': 'также:'},
  'diki_popularity': {
    'en': 'popularity {n} of 5',
    'ru': 'популярность {n} из 5'
  },
  'diki_not_for_children': {'en': 'not for children', 'ru': 'не для детей'},
  'diki_auto_generated': {
    'en': 'generated automatically',
    'ru': 'создано автоматически'
  },
  'diki_auto_translation': {
    'en': 'Translated automatically',
    'ru': 'Автоматический перевод'
  },
  'src_wooordhunt': {'en': 'WooordHunt', 'ru': 'WooordHunt'},
  'src_yadictionary': {'en': 'YaDictionary', 'ru': 'YaDictionary'},
  'wh_frequency': {
    'en': 'frequency rank {n}',
    'ru': 'частотность: {n}-е место'
  },
  'wh_ai_translation': {'en': 'AI translation', 'ru': 'Перевод ИИ'},
  'wh_word_forms': {'en': 'Word forms', 'ru': 'Формы слова'},
  'wh_other_forms': {'en': 'Other spellings', 'ru': 'Другие написания'},
  'wh_phrasal_verbs': {'en': 'Phrasal verbs', 'ru': 'Фразовые глаголы'},
  'wh_idioms': {'en': 'Idioms', 'ru': 'Идиомы'},
  'wh_phrases': {'en': 'Phrases', 'ru': 'Словосочетания'},
  'wh_examples': {'en': 'Example sentences', 'ru': 'Примеры предложений'},
  'wh_untranslated': {
    'en': 'Examples without translation',
    'ru': 'Примеры без перевода'
  },
  'wh_related': {'en': 'Related words', 'ru': 'Однокоренные слова'},
  'wh_word_by_word': {'en': 'Word by word', 'ru': 'Пословный перевод'},
  'wh_songs': {'en': 'In songs', 'ru': 'В песнях'},
  'wh_english': {'en': 'In English', 'ru': 'На английском'},
  'ya_synonyms': {'en': 'synonyms', 'ru': 'синонимы'},
  'ya_machine': {'en': 'Machine translation', 'ru': 'Машинный перевод'},
  'etymology': {'en': 'Etymology', 'ru': 'Этимология'},
  'synonyms': {'en': 'Synonyms', 'ru': 'Синонимы'},
  'word_forms': {'en': 'Word forms', 'ru': 'Формы слова'},
  'common_pairings': {'en': 'Common pairings', 'ru': 'Частые сочетания'},
  'all_meanings': {'en': 'All meanings', 'ru': 'Все значения'},
  'not_in_dictionary': {
    'en': '{name} has no entry for this word.',
    'ru': 'В словаре {name} нет этого слова.'
  },
  'dictionary_failed': {
    'en': 'This dictionary could not be loaded.',
    'ru': 'Не удалось загрузить этот словарь.'
  },
  'retry': {'en': 'Try again', 'ru': 'Повторить'},
  // a selected text read out (widgets/copyable.dart)
  'listen': {'en': 'Listen', 'ru': 'Прослушать'},
  'no_definition': {
    'en': 'No offline definition available for this word yet.',
    'ru': 'Для этого слова пока нет офлайн-определения.'
  },
  'no_words': {'en': 'No words to show.', 'ru': 'Нет слов для показа.'},
};

const Map<String, Map<String, String>> _pos = {
  'noun': {'en': 'noun', 'ru': 'существительное'},
  'verb': {'en': 'verb', 'ru': 'глагол'},
  'adjective': {'en': 'adjective', 'ru': 'прилагательное'},
  'adverb': {'en': 'adverb', 'ru': 'наречие'},
  'preposition': {'en': 'preposition', 'ru': 'предлог'},
  'conjunction': {'en': 'conjunction', 'ru': 'союз'},
  'pronoun': {'en': 'pronoun', 'ru': 'местоимение'},
  'determiner': {'en': 'determiner', 'ru': 'определитель'},
  'predeterminer': {'en': 'predeterminer', 'ru': 'предопределитель'},
  'interjection': {'en': 'interjection', 'ru': 'междометие'},
  'exclamation': {'en': 'exclamation', 'ru': 'восклицание'},
  'numeral': {'en': 'numeral', 'ru': 'числительное'},
  'number': {'en': 'number', 'ru': 'число'},
  'ordinal number': {'en': 'ordinal number', 'ru': 'порядковое числительное'},
  'article': {'en': 'article', 'ru': 'артикль'},
  'particle': {'en': 'particle', 'ru': 'частица'},
  'proper noun': {'en': 'proper noun', 'ru': 'имя собственное'},
  'plural noun': {
    'en': 'plural noun',
    'ru': 'существительное во множественном числе'
  },
  'phrasal verb': {'en': 'phrasal verb', 'ru': 'фразовый глагол'},
  'auxiliary verb': {'en': 'auxiliary verb', 'ru': 'вспомогательный глагол'},
  'modal verb': {'en': 'modal verb', 'ru': 'модальный глагол'},
  'phrase': {'en': 'phrase', 'ru': 'фраза'},
  'prepositional phrase': {
    'en': 'prepositional phrase',
    'ru': 'предложная фраза'
  },
  'idiom': {'en': 'idiom', 'ru': 'идиома'},
  'collocation': {'en': 'collocation', 'ru': 'словосочетание'},
  'prefix': {'en': 'prefix', 'ru': 'приставка'},
  'suffix': {'en': 'suffix', 'ru': 'суффикс'},
  'combining form': {
    'en': 'combining form',
    'ru': 'словообразовательный элемент'
  },
  'abbreviation': {'en': 'abbreviation', 'ru': 'сокращение'},
  'contraction': {'en': 'contraction', 'ru': 'стяжённая форма'},
  'symbol': {'en': 'symbol', 'ru': 'символ'},
  'character': {'en': 'character', 'ru': 'знак'},
  'postposition': {'en': 'postposition', 'ru': 'послелог'},
  'modifier': {'en': 'modifier', 'ru': 'определение'},
  'trademark': {'en': 'trademark', 'ru': 'торговая марка'},
};

String tr(String lang, String key) {
  if (lang == 'pl') {
    final pl = PolishPack.ui(key);
    if (pl != null) return pl;
  }
  return _s[key]?[lang] ?? _s[key]?['en'] ?? key;
}

/// Localized part-of-speech name.
String posName(String lang, String pos) {
  if (lang == 'pl') {
    final pl = PolishPack.ui('pos_$pos');
    if (pl != null) return pl;
  }
  return _pos[pos]?[lang] ?? pos;
}

/// A CEFR level as the vocabulary names it - "A1 · Beginner" - in the UI's
/// language: "A1 · Начальный", "A1 · Początkujący".
String levelLabel(String lang, String name) => name.replaceAllMapped(
    RegExp(r'Upper-Intermediate|Beginner|Elementary|Intermediate|Advanced'
        r'|Proficiency'),
    (m) => tr(lang, 'cefr_${m[0]!.toLowerCase().replaceAll('-', '_')}'));

/// Practice label/subtitle by type, localized.
String practiceLabel(String lang, String type) => tr(lang, 'p_$type');
String practiceSub(String lang, String type) => tr(lang, 'p_${type}_sub');

/// Localized string across all three supported languages (EN / RU / PL).
String tr3(String lang, String en, String ru, String pl) {
  if (lang == 'ru') return ru;
  if (lang == 'pl') return pl;
  return en;
}
