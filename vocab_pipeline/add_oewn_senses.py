#!/usr/bin/env python3
"""
Give WordNet meanings to the words the NLTK copy of WordNet does not have.

    ./vocab_pipeline/.venv/bin/python vocab_pipeline/add_oewn_senses.py \\
        --oewn vocab_pipeline/sources/oewn

NLTK ships Princeton WordNet 3.0, from 2006. Open English WordNet is its
maintained successor (CC BY 4.0) and knows words 3.0 never did; its 2025
edition fills the WordNet tab for the words that had none - most of them the
ones add_dictionary_words.py brought in from Cambridge and diki.

    https://github.com/globalwordnet/english-wordnet/releases/download/2025-edition/english-wordnet-2025-json.zip

Senses are taken the way add_graded.py takes WordNet's: the word's own
lemma, in OEWN's order, at most six, each with its definition and an example
that really shows the word (example_match.pick_example). Words that already
have senses are not touched.
"""
import argparse
import glob
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from example_match import pick_example  # noqa: E402

ASSETS = HERE.parent / "app" / "assets"
POS = {"n": "noun", "v": "verb", "a": "adjective", "s": "adjective", "r": "adverb"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--oewn", required=True)
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()

    entries, synsets = {}, {}
    for f in glob.glob(os.path.join(args.oewn, "*.json")):
        data = json.load(open(f, encoding="utf-8"))
        name = os.path.basename(f)
        if name == "frames.json":
            continue
        (entries if name.startswith("entries") else synsets).update(data)
    lower = {}
    for lemma in entries:
        lower.setdefault(lemma.lower(), lemma)

    doc = json.loads((ASSETS / "words.json").read_text(encoding="utf-8"))
    filled = missing = 0
    for w in doc["words"]:
        if w["senses"]:
            continue
        lemma = entries.get(w["word"]) and w["word"] or lower.get(w["word"].lower())
        senses, seen = [], set()
        for pos, entry in (entries.get(lemma) or {}).items():
            for sense in entry.get("sense", []):
                syn = synsets.get(sense.get("synset"), {})
                definition = (syn.get("definition") or [""])[0]
                if not definition or definition in seen:
                    continue
                seen.add(definition)
                senses.append({"pos": POS.get(pos, "noun"), "definition": definition,
                               # an example is a string, or {text, source}
                               "example": pick_example(w["word"].lower(), [
                                   x if isinstance(x, str) else x.get("text", "")
                                   for x in syn.get("example", [])]),
                               "ru": []})
        senses = senses[:6]
        if not senses:
            missing += 1
            continue
        w["senses"] = senses
        if not w["pos"]:
            w["pos"] = list(dict.fromkeys(s["pos"] for s in senses))
        filled += 1
    print(f"words given WordNet senses: {filled}; still none anywhere: {missing}")
    if args.write:
        (ASSETS / "words.json").write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
        print("written")


if __name__ == "__main__":
    main()
