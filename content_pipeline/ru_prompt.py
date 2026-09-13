"""
Tidy a Russian practice prompt as the course typed it.

The course's database carries typing slips a learner sees on screen:

  * Latin letters in Russian text: the preposition "c" in "c 8 до 10", "Cиднее",
    "cвою", "наc", and "He" for "Не". They look right but a screen reader and a
    search read them as English. "CD" and the numeral "XIX" are real Latin.
  * a space before the final stop ("подожди здесь ."), doubled spaces
  * a sentence starting in lower case ("десять работников уже были уволены")
  * two misspellings, kept in TYPOS

import_course.py runs every prompt through clean(); the Polish table
(course_pl/prompts.json) is keyed by the cleaned text.
"""
import re

CYR = re.compile("[А-Яа-яЁё]")
LAT = re.compile("[A-Za-z]")
LOOKALIKE = str.maketrans("aceopxyACEHKMOPTXB", "асеорхуАСЕНКМОРТХВ")
# whole words the slip produced in Latin letters only
LATIN_WORDS = {"c": "с", "C": "С", "He": "Не"}

TYPOS = {
    "ветренно": "ветрено",
    # the answer is "how will he study?" - учиться, not учить (to teach)
    "Как он будет учить?": "Как он будет учиться?",
}


def clean(ru):
    s = (ru or "").strip()
    if CYR.search(s):
        def word(m):
            w = m.group(0)
            if w in LATIN_WORDS:
                return LATIN_WORDS[w]
            if CYR.search(w) and LAT.search(w):
                # per hyphen part, so the "CD" of "CD-плейер" stays
                return "-".join(p.translate(LOOKALIKE) if CYR.search(p) else p
                                for p in w.split("-"))
            return w
        s = re.sub(r"[^\s.,!?;:«»]+", word, s)
    s = re.sub(r"\s{2,}", " ", s)
    s = re.sub(r"\s+([.,!?;:])", r"\1", s)
    for a, b in TYPOS.items():
        s = s.replace(a, b)
    if s and s[0].islower():
        s = s[0].upper() + s[1:]
    return s
