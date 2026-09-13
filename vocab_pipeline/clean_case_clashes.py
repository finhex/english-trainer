#!/usr/bin/env python3
"""Drop the WordNet senses that belong to a different word spelled the same.

    cd vocab_pipeline && .venv/bin/python clean_case_clashes.py [--write]

WordNet looks a word up without regard to capitals, so a common word collects
the senses of the abbreviation, name or genus spelled like it:

    it      "the branch of engineering that deals with computers"   (IT)
    who     "a United Nations agency ..."                            (WHO)
    be      "a light strong brittle grey toxic bivalent metal"      (Be)
    add     "a condition (mostly in boys) characterized by ..."     (ADD)
    polish  "of or relating to Poland"                               (Polish)
    lens    "genus of small erect or climbing herbs"                 (Lens)
    adam    "street names for methylenedioxymethamphetamine"         (Adam)

A sense is dropped when the WordNet lemma it came from is spelled with
capitals the headword does not have, and it is

  * a taxonomic genus, a drug's street name, or an astrology sign's person
  * one of the pairs in OTHER_WORD, each read: the capitalised sense is an
    abbreviation, a people, a dynasty or a brand that shares only the letters
    with a common word ("tho" is not the Tho language)

Everything else spelled with a capital stays. The vocabulary files one entry
for "french" and "French", "november" and "November", "atm" and "ATM", so the
language, the month and the cash machine are the word's own meanings.

The senses feed only the WordNet tab, which is hidden for a word left with
none; the Cambridge, diki and FreeDict entries are untouched. A word whose
part of speech came only from dropped senses takes Cambridge's (or diki's).

The same goes for the placeholders an early build wrote by hand for function
words - "a function word: what", filed as a preposition - which were never
WordNet's: they are cleared, and "what", "how", "when" take their parts of
speech from Cambridge.
"""
import glob
import json
import re
import sys
from pathlib import Path

from nltk.corpus import wordnet as wn

A = Path(__file__).resolve().parent.parent / "app" / "assets"
write = "--write" in sys.argv

DIKI_POS = {"rzeczownik": "noun", "czasownik": "verb", "przymiotnik": "adjective",
            "przysłówek": "adverb", "zaimek": "pronoun", "przyimek": "preposition",
            "spójnik": "conjunction", "wykrzyknik": "exclamation", "liczebnik": "number",
            "partykuła": "particle", "przedimek": "article"}


def load(name):
    return json.loads((A / name).read_text(encoding="utf-8"))


cambridge, diki = {}, {}
for f in glob.glob(str(A / "cambridge" / "*.json")):
    cambridge.update(json.loads(Path(f).read_text(encoding="utf-8")))
for f in glob.glob(str(A / "diki" / "*.json")):
    diki.update(json.loads(Path(f).read_text(encoding="utf-8")))


def learner_pos(word):
    """Parts of speech of learner-dictionary entries headed by the word as
    spelled, lower case included; an abbreviation entry does not count."""
    out = []
    for d in cambridge.get(word, []):
        for e in d.get("entries", []):
            if e.get("headword") != word:
                continue
            names = e.get("pos") if isinstance(e.get("pos"), list) else [e.get("pos")]
            for n in names:
                for part in (n or "").split(", "):
                    if part and part != "abbreviation" and part not in out:
                        out.append(part)
    if not out:
        for s in diki.get(word, []):
            if s.get("direction") != "en-pl":
                continue
            for e in s.get("entries", []):
                if word not in [h.get("headword") for h in e.get("headwords", [])]:
                    continue
                for p in e.get("partsOfSpeech", []):
                    name = DIKI_POS.get(p.get("pos"))
                    if name and name not in out:
                        out.append(name)
    return out


def source_lemma(word, definition):
    key = word.replace(" ", "_")
    for ss in wn.synsets(key):
        if ss.definition() != definition:
            continue
        same = [l.name() for l in ss.lemmas() if l.name().lower() == key.lower()]
        return same[0] if same and key not in [l.name() for l in ss.lemmas()] else None
    return None


# word -> the capitalised lemmas whose senses are another word's
OTHER_WORD = {
    # abbreviations and symbols
    "a": {"A"}, "an": {"AN"}, "he": {"He"}, "be": {"Be"}, "do": {"DO"},
    "it": {"IT"}, "who": {"WHO"}, "me": {"ME"}, "oh": {"OH"}, "hi": {"HI"},
    "us": {"US"}, "add": {"ADD"}, "era": {"ERA"}, "basic": {"BASIC"},
    "med": {"MEd"}, "pie": {"PIE"}, "led": {"LED"}, "lisp": {"LISP"},
    "ram": {"RAM"}, "wan": {"WAN"}, "elf": {"ELF"}, "amp": {"AMP"},
    "ace": {"ACE"}, "mat": {"MAT"}, "bin": {"BIN"}, "cod": {"COD"},
    "sob": {"SOB"}, "wimp": {"WIMP"}, "wasp": {"WASP"}, "cad": {"CAD"},
    "ha": {"HA"}, "wed": {"Wed"},
    # peoples and languages
    "same": {"Same"}, "crow": {"Crow"}, "fox": {"Fox"}, "creek": {"Creek"},
    "riff": {"Riff"}, "kola": {"Kola"}, "fang": {"Fang"}, "tho": {"Tho"},
    "chin": {"Chin"}, "ewe": {"Ewe"},
    # dynasties, residents of a state, people, places
    "song": {"Song"}, "sung": {"Sung"}, "tang": {"Tang"}, "yuan": {"Yuan"},
    "volunteer": {"Volunteer"}, "beaver": {"Beaver"}, "badger": {"Badger"},
    "town": {"Town"}, "dean": {"Dean"}, "garland": {"Garland"},
    "haggard": {"Haggard"}, "laurel": {"Laurel"}, "midland": {"Midland"},
    "nightingale": {"Nightingale"}, "seaman": {"Seaman"}, "stoker": {"Stoker"},
    "smith": {"Smith"}, "howe": {"Howe"}, "wilder": {"Wilder"},
    "downing": {"Downing"}, "eight": {"Eight"}, "weird": {"Weird"},
    "writings": {"Writings"},
    # brands and varieties
    "empire": {"Empire"}, "delicious": {"Delicious"},
    "caterpillar": {"Caterpillar"}, "colt": {"Colt"},
    "scrabble": {"Scrabble"}, "monopoly": {"Monopoly"},
}

# every WordNet sense of these is another word's: "us" also collects uracil
# (U), uranium (U) and the letter U, "he" the Hebrew letter
CLEAR = {"us", "he"}

# the Russian given for the wrong sense
RU = {
    "wilder": ["сбивать с толку (устар.)", "более дикий"],
    "downing": ["быстрое проглатывание"],
    "howe": ["впадина, лощина (диал.)"],
}

# learner-dictionary part-of-speech names the app has no label for
POS_NAME = {"indefinite article": "article", "definite article": "article"}

data = load("words.json")
dropped, cleared, repos = [], [], []
for x in data["words"]:
    w = x["word"]
    if not w[:1].islower():
        continue
    placeholder = [s for s in x["senses"] if s["definition"] == f"a function word: {w}"]
    keep = []
    for s in x["senses"]:
        if s in placeholder:
            continue
        lemma = source_lemma(w, s["definition"])
        why = None
        if w in CLEAR:
            why = "not this word"
        elif lemma:
            d = s["definition"]
            if "genus" in d or d in ("seahorses", "beets"):
                why = "genus"
            elif d.startswith("street name"):
                why = "street name"
            elif d.startswith("(astrology) a person who is born") and len(x["senses"]) > 1:
                why = "astrology"
            elif lemma in OTHER_WORD.get(w, ()):
                why = f"{lemma} is another word"
        if why:
            dropped.append((w, why, s["definition"]))
        else:
            keep.append(s)
    if len(keep) == len(x["senses"]):
        continue
    if placeholder:
        cleared.append(w)
    old_pos = x["pos"]
    x["senses"] = keep
    new_pos = []
    for s in keep:
        if s["pos"] not in new_pos:
            new_pos.append(s["pos"])
    if not new_pos or w == "a":
        # "a" keeps only the letter, a noun; it is first the article
        new_pos = [POS_NAME.get(p, p) for p in learner_pos(w)] + new_pos or old_pos
        new_pos = list(dict.fromkeys(new_pos))
    if new_pos != old_pos:
        repos.append((w, old_pos, new_pos))
    x["pos"] = new_pos
    if w in RU:
        x["ru"] = RU[w]

for w, why, d in dropped:
    print(f"  {w:14} [{why}] {d[:70]}")
print(f"senses dropped: {len(dropped)} from {len({w for w, _, _ in dropped})} words")
print(f"placeholders cleared: {cleared}")
left = [x["word"] for x in data["words"] if x["word"] in {w for w, _, _ in dropped} | set(cleared) and not x["senses"]]
print(f"left without WordNet senses: {len(left)} {left}")
for w, a, b in repos:
    print(f"  pos {w}: {a} -> {b}")

if write:
    (A / "words.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    word_ru = load("word_ru.json")
    word_ru.update(RU)
    (A / "word_ru.json").write_text(json.dumps(word_ru, ensure_ascii=False), encoding="utf-8")
    print("written")
else:
    print("(report only; pass --write)")
