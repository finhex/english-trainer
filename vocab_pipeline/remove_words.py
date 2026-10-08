#!/usr/bin/env python3
"""
Take the words in removed_words.json out of the vocabulary, and out of every
file keyed by a word.

    python3 vocab_pipeline/remove_words.py            # report
    python3 vocab_pipeline/remove_words.py --write

The list is explicit, each word with its reason, rather than a rule such as
"every entry with a space": the countries added by add_countries.py include
"New Zealand" and "United Kingdom", and a rule would take them straight back
out on the next run. A second run changes nothing.

A word goes from words.json and from word_ru, word_full, ipa, freedict,
freedict_ru and pairings; a Russian definition or example goes only when no
word that stays uses it; the Polish list (course_pl/words.json, built into
app/assets/pl/ by course_pl/build.py) loses it too.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent / "app" / "assets"
POLISH = HERE.parent / "content_pipeline" / "course_pl" / "words.json"


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def save(path, doc, indent=None):
    path.write_text(json.dumps(doc, ensure_ascii=False, indent=indent),
                    encoding="utf-8")


def main():
    write = "--write" in sys.argv
    gone = set(load(HERE / "removed_words.json")["words"])
    words = load(ASSETS / "words.json")
    leaving = [w for w in words["words"] if w["word"] in gone]
    words["words"] = [w for w in words["words"] if w["word"] not in gone]
    print(f"words leaving the vocabulary: {len(leaving)}  (now {len(words['words'])})")

    keyed = {n: load(ASSETS / n) for n in ("word_ru.json", "word_full.json", "ipa.json",
                                           "freedict.json", "freedict_ru.json",
                                           "pairings.json")}
    for name, doc in keyed.items():
        n = sum(doc.pop(w, None) is not None for w in gone)
        print(f"  {name:18} {n}")

    # a Russian definition or example only goes when nothing left uses it
    still = {(s["definition"], s.get("example", ""))
             for w in words["words"] for s in w["senses"]}
    used_defs = {d for d, _ in still}
    used_examples = {e for _, e in still}
    defs, examples = load(ASSETS / "definitions_ru.json"), load(ASSETS / "examples_ru.json")
    nd = ne = 0
    for w in leaving:
        for s in w["senses"]:
            if s["definition"] not in used_defs and defs.pop(s["definition"], None) is not None:
                nd += 1
            ex = s.get("example")
            if ex and ex not in used_examples and examples.pop(ex, None) is not None:
                ne += 1
    print(f"  definitions_ru.json {nd}\n  examples_ru.json   {ne}")

    polish = load(POLISH)
    np_ = sum(polish.pop(w, None) is not None for w in gone)
    print(f"  course_pl/words    {np_}")

    if write:
        save(ASSETS / "words.json", words)
        for name, doc in keyed.items():
            save(ASSETS / name, doc)
        save(ASSETS / "definitions_ru.json", defs)
        save(ASSETS / "examples_ru.json", examples)
        save(POLISH, polish, indent=1)
        print("written - now run content_pipeline/course_pl/build.py")
    else:
        print("(report only; pass --write)")


if __name__ == "__main__":
    main()
