#!/usr/bin/env python3
"""
Mend the Russian word translations where their sources broke them.

    python3 vocab_pipeline/fix_russian_words.py            # report
    python3 vocab_pipeline/fix_russian_words.py --write    # apply

Every Russian translation list is covered - a word's, each WordNet sense's
(words.json), the word_ru.json overlay, the FreeDict lists (freedict_ru.json)
and the FreeDict senses (word_full.json). A recheck found three faults:

  split notes      a translation cut at the comma inside its bracketed note,
                   so "элитарный (о фильмах, театральных постановках)" arrived
                   as two items, "элитарный (о фильмах" and "театральных
                   постановках)". The pieces are joined again; a note the
                   source cut off outright ("Бейсик (язык программирования")
                   gets its closing bracket.

  surname notes    "английская фамилия" - "an English surname" - given as a
                   translation of "new", "little", "free", "early"...: the
                   Wiktionary entry for the surname, not the word.

  English copies   the English word itself standing as its translation -
                   "sure" for "sure", "false" for "false" - and two English
                   example fragments under "would". Latin names Russian writes
                   the same way stay: CD, GPS, Android, MIT, Twitter; so do
                   the symbols "№" and the quotation marks under "quote".
"""
import argparse
import json
import re
from collections import Counter
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "app" / "assets"
CYR = re.compile("[А-Яа-яЁё]")
SURNAME = re.compile(r"^(?:[^:]+:\s*)?английская фамилия$")


def mend(items, count):
    out, i = [], 0
    while i < len(items):
        t = items[i]
        # rejoin a note the comma split - but only up to the piece that
        # closes it, a few items on at most; a note nothing closes was cut
        # off by the source and is closed where it stops
        if t.count("(") > t.count(")"):
            for j in range(i + 1, min(i + 4, len(items))):
                piece = items[j]
                if piece.count("(") > piece.count(")"):
                    break  # a note of its own opens first
                if piece.count(")") > piece.count("("):
                    t = ", ".join(items[i:j + 1])
                    count["split notes joined"] += j - i
                    i = j
                    break
        if t.count("(") > t.count(")"):
            t += ")" * (t.count("(") - t.count(")"))
            count["unclosed notes closed"] += 1
        i += 1
        if SURNAME.match(t):
            count["surname notes dropped"] += 1
            continue
        if not CYR.search(t) and not re.search(r"[A-Z№«»]", t):
            count["English copies dropped"] += 1
            continue
        if re.match(r"^[A-Z][a-z]+ .* [a-z]+", t) and not CYR.search(t):
            count["English copies dropped"] += 1
            continue
        if t not in out:
            out.append(t)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()
    count = Counter()

    words = json.loads((ASSETS / "words.json").read_text(encoding="utf-8"))
    for w in words["words"]:
        w["ru"] = mend(w["ru"], count)
        for s in w["senses"]:
            s["ru"] = mend(s["ru"], count)
    overlays = {}
    for name in ("word_ru.json", "freedict_ru.json"):
        doc = json.loads((ASSETS / name).read_text(encoding="utf-8"))
        overlays[name] = {k: mend(v, count) for k, v in doc.items()}
    full = json.loads((ASSETS / "word_full.json").read_text(encoding="utf-8"))
    for e in full.values():
        for s in e.get("senses", []):
            s["ru"] = mend(s.get("ru", []), count)

    for k, v in sorted(count.items()):
        print(f"  {k}: {v}")
    if args.write:
        (ASSETS / "words.json").write_text(json.dumps(words, ensure_ascii=False), encoding="utf-8")
        for name, doc in overlays.items():
            (ASSETS / name).write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
        (ASSETS / "word_full.json").write_text(json.dumps(full, ensure_ascii=False), encoding="utf-8")
        print("written")


if __name__ == "__main__":
    main()
