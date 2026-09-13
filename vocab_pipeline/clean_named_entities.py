#!/usr/bin/env python3
"""Remove WordNet named-entity senses (instance_hypernyms) from words.json.

    cd vocab_pipeline && .venv/bin/python clean_named_entities.py [--write]

WordNet mixes proper-noun *instances* into common words: `nut` carries "Egyptian
goddess of the sky" (the deity Nut), `world` carries "the 3rd planet from the
sun" (Earth). These are named entities — useless and confusing for a learner.
A synset that is an *instance* (ss.instance_hypernyms() non-empty) is a named
entity; a class adjective like `american` = "relating to the USA" is NOT an
instance, so it stays. A word is never dropped to zero senses by that rule.

What the rule leaves, handled after it:

  NOT_WORDS   every sense is a named entity and no learner dictionary
              (Cambridge, diki) has the word: surnames WordNet lists in lower
              case - "neumann" is von Neumann, "orr" Bobby Orr, "keats",
              "yeats", "engels". They are taken out of the vocabulary and every
              file keyed by the word. "sur" goes with them: its only sense is a
              Lebanese port and Cambridge has only the prefix "sur-".

A common word whose every sense is someone else's - "smith" as statesmen,
"me" as Maine - is clean_case_clashes.py's to fix; run it after this.

Places, planets and eras keep their senses ("London", "Saturn", "Miocene"):
the named entity is the meaning.
"""
import glob
import json
import sys
from pathlib import Path

from nltk.corpus import wordnet as wn

A = Path(__file__).resolve().parent.parent / "app" / "assets"
write = "--write" in sys.argv


def load(name):
    return json.loads((A / name).read_text(encoding="utf-8"))


def save(name, doc):
    (A / name).write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")


data = load("words.json")


def is_named(word, definition):
    for ss in wn.synsets(word.replace(" ", "_")):
        if ss.definition() != definition:
            continue
        if not any(l.name().lower() == word.lower() for l in ss.lemmas()):
            return False
        return bool(ss.instance_hypernyms())
    return False


# A capitalised headword names the entity itself - "Asia" is the continent,
# "Rome" the city - so only lower-case words, and the state abbreviations
# "ID" (Idaho) and "OK" (Oklahoma), lose their named-entity senses here.
ABBREVIATIONS = {"ID", "OK"}

removed = 0; samples = []
for x in data["words"]:
    if not (x["word"][:1].islower() or x["word"] in ABBREVIATIONS):
        continue
    keep = []
    for s in x.get("senses", []):
        if is_named(x["word"], s["definition"]):
            samples.append((x["word"], s["definition"]))
        else:
            keep.append(s)
    if not keep:
        samples = [t for t in samples if t[0] != x["word"]]
    if keep and len(keep) < len(x["senses"]):
        removed += len(x["senses"]) - len(keep)
        x["senses"] = keep
        x["pos"] = []  # rebuild pos order from surviving senses
        for s in keep:
            if s["pos"] not in x["pos"]:
                x["pos"].append(s["pos"])
print(f"named-entity senses removed: {removed}")
for w, d in samples:
    print(f"  {w:14} {d[:55]}")

# --- whole words and wrong-meaning words ------------------------------------
cambridge, diki = {}, {}
for f in glob.glob(str(A / "cambridge" / "*.json")):
    cambridge.update(json.loads(Path(f).read_text(encoding="utf-8")))
for f in glob.glob(str(A / "diki" / "*.json")):
    diki.update(json.loads(Path(f).read_text(encoding="utf-8")))


def in_learner_dictionary(word):
    return any(word in d or word.lower() in d for d in (cambridge, diki))


NOT_WORDS = {"sur"}
for x in data["words"]:
    s = x.get("senses", [])
    if s and all(is_named(x["word"], t["definition"]) for t in s) \
            and not in_learner_dictionary(x["word"]):
        NOT_WORDS.add(x["word"])

print(f"not words, taken out: {len(NOT_WORDS)} {sorted(NOT_WORDS)}")
gone_senses = [s for x in data["words"] if x["word"] in NOT_WORDS for s in x["senses"]]
data["words"] = [x for x in data["words"] if x["word"] not in NOT_WORDS]

word_ru = load("word_ru.json")

# the Russian overlays for a sense no remaining word uses
still = {(s["definition"], s.get("example", "")) for x in data["words"] for s in x["senses"]}
definitions_ru, examples_ru = load("definitions_ru.json"), load("examples_ru.json")
used_defs = {d for d, _ in still}
used_examples = {e for _, e in still}
for s in gone_senses:
    if s["definition"] not in used_defs:
        definitions_ru.pop(s["definition"], None)
    if s.get("example") and s["example"] not in used_examples:
        examples_ru.pop(s["example"], None)

docs = {"word_ru.json": word_ru, "definitions_ru.json": definitions_ru,
        "examples_ru.json": examples_ru}
for name in ("word_full.json", "ipa.json", "freedict.json", "freedict_ru.json", "pairings.json"):
    docs[name] = load(name)
for name, doc in docs.items():
    for w in NOT_WORDS:
        doc.pop(w, None)

if write:
    save("words.json", data)
    for name, doc in docs.items():
        save(name, doc)
    print("written")
else:
    print("(report only; pass --write)")
