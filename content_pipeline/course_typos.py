"""
Typing slips in the course's lesson pages, fixed at import.

Most look right and read wrong: a letter from the other alphabet inside a word.
A Russian word with a Latin letter ("cловам", "Cколько") and an English example
with Cyrillic ones ("Hе will have read", "few саmе", "Сlosing the window")
break a screen reader, a search and the translation tables alike. One is a
plain misspelling ("Исчиляемые").

fix() works on whole words, so the same word inside a longer one is left alone.
import_course.py runs the Russian HTML through it; the English and Polish
string tables are keyed by the fixed text.
"""
import re

WORDS = {
    "cловам": "словам",
    "Напримеp": "Например",
    "Cколько": "Сколько",
    "Исчиляемые": "Исчисляемые",
    "саmе": "came",
    "саn": "can",
    "Hе": "He",
    "Сlosing": "Closing",
}

_WORD = re.compile(r"(?<![\wА-яЁё])(" + "|".join(map(re.escape, WORDS)) + r")(?![\wА-яЁё])")


def fix(text):
    return _WORD.sub(lambda m: WORDS[m.group(1)], text) if text else text
