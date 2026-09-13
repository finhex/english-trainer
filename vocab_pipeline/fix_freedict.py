#!/usr/bin/env python3
"""
Mend what the FreeDict tab's data (app/assets/word_full.json) carries over
broken from its sources.

    python3 vocab_pipeline/fix_freedict.py            # report
    python3 vocab_pipeline/fix_freedict.py --write    # apply

An audit of every entry found:

  repeated synonyms    1,155 senses list a synonym twice ("lone" under "only")
  repeated senses      568 identical senses, one after another; merged, their
                       examples, synonyms and Russian kept
  empty examples       blank strings in an example list
  IPA markup           173 pronunciations still wrapped in Wiktionary's
                       template text: "fə(r)sʈ/<a:non-rhotic,also>"
  empty etymologies    words where Wiktionary gives only its tree diagram,
                       left as "Etymology tree." - dropped
  look-alike letters   Latin letters inside Russian words, "cкрывать" and
                       "oфорт", which a search or a screen reader gets wrong
  wiki markup          "{{|en|to be without fellow}}", "[[a|b]]" left in text

The long, "[…]"-cut quotations Wiktionary uses as examples are not a fault and
are left as they are.

Word forms are checked by audit_forms.py, and word_forms_test.dart keeps them.
"""
import argparse
import json
import re
from collections import Counter
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "app" / "assets"
FULL = ASSETS / "word_full.json"
RU_FILES = [ASSETS / "word_ru.json", ASSETS / "freedict_ru.json"]

# Latin letters that look like Cyrillic ones
LOOKALIKE = str.maketrans("aceopxyACEHKMOPTXB", "асеорхуАСЕНКМОРТХВ")
CYR = re.compile("[А-Яа-яЁё]")
LAT = re.compile("[A-Za-z]")


def unique(items):
    seen, out = set(), []
    for x in items:
        if x not in seen:
            seen.add(x)
            out.append(x)
    return out


def fix_russian(text):
    """Only a word part mixing both alphabets is mended: "GPS" and the "PIN" of
    "PIN-код" stay Latin. A stress-accented Latin vowel ("бoтáн") loses its
    accent with the swap."""
    text = text.replace("á", "a").replace("é", "e").replace("ó", "o")
    return re.sub(r"[^\s\-]+", lambda m: m[0].translate(LOOKALIKE)
                  if CYR.search(m[0]) and LAT.search(m[0]) else m[0], text)


def strip_markup(text):
    text = re.sub(r"\{\{([^{}]*)\}\}", lambda m: m[1].split("|")[-1], text)
    text = re.sub(r"\[\[(?:[^\[\]|]*\|)?([^\[\]]*)\]\]", r"\1", text)
    return text


HAND = {  # malformed beyond a rule
    "unsteady, [[nonsteady|non-]-steady-state]].": "unsteady, non-steady-state.",
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()
    full = json.loads(FULL.read_text(encoding="utf-8"))
    count = Counter()

    for word, entry in full.items():
        merged = []
        index = {}
        for s in entry.get("senses", []):
            s["def"] = HAND.get(s.get("def", ""), s.get("def", ""))
            if "{{" in s["def"] or "[[" in s["def"]:
                s["def"] = strip_markup(s["def"])
                count["wiki markup"] += 1
            examples = [x for x in s.get("examples", []) if x.strip()]
            if len(examples) != len(s.get("examples", [])):
                count["empty examples"] += 1
            fixed = []
            for x in examples:
                y = strip_markup(x) if re.search(r"\{\{|\[\[", x) else x
                count["wiki markup"] += y != x
                fixed.append(y)
            syn = unique(s.get("synonyms", []))
            count["repeated synonyms"] += len(syn) != len(s.get("synonyms", []))
            ru = unique(fix_russian(r) for r in s.get("ru", []))
            count["look-alike letters"] += ru != s.get("ru", [])
            s.update(examples=unique(fixed), synonyms=syn, ru=ru)
            k = (s.get("pos"), s["def"])
            if k in index:
                m = index[k]
                m["examples"] = unique(m["examples"] + s["examples"])
                m["synonyms"] = unique(m["synonyms"] + s["synonyms"])
                m["ru"] = unique(m["ru"] + s["ru"])
                count["repeated senses"] += 1
            else:
                index[k] = s
                merged.append(s)
        entry["senses"] = merged

        for region, value in list((entry.get("ipa") or {}).items()):
            clean = re.sub(r"/?<[^>]*>", "", value)
            # a broad transcription run into a narrow one: "twɛlf/ [tʰw̥ɛɫʷf]"
            clean = re.sub(r"/\s*\[.*$", "", clean)
            # template leftovers after a ">": "ˈbeɪ.sɪs>>", "ˈpɹɪnɪŋ> in fast speech>"
            clean = re.split(r"[<>]", clean)[0].strip("/ ")
            if clean != value:
                count["IPA markup"] += 1
                entry["ipa"][region] = clean

        if entry.get("etymology") in ("Etymology tree.", "PIE word.", ""):
            entry.pop("etymology", None)
            count["empty etymologies"] += 1

    ru_docs = {}
    for f in RU_FILES:
        doc = json.loads(f.read_text(encoding="utf-8"))
        for w, items in doc.items():
            fixed = unique(fix_russian(r) for r in items)
            if fixed != items:
                count[f"look-alike letters in {f.name}"] += 1
                doc[w] = fixed
        ru_docs[f] = doc

    for k, v in sorted(count.items()):
        print(f"  {k}: {v}")
    if args.write:
        FULL.write_text(json.dumps(full, ensure_ascii=False), encoding="utf-8")
        for f, doc in ru_docs.items():
            f.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
        print("written")


if __name__ == "__main__":
    main()
