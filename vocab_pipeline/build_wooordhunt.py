#!/usr/bin/env python3
"""
Put the WooordHunt English-Russian dictionary data (wordh.ready.json) into
the app.

    python3 vocab_pipeline/build_wooordhunt.py

Everything in the file goes in as it is - transcriptions, frequency rank,
"form of" notes, the Russian meanings by part of speech with their examples,
phrases, examples, idioms, phrasal verbs, related words, word forms, song
lines, and the English (WordNet/Wiktionary) meanings - so the word page can
show all of it. Nothing is picked, trimmed or renamed.

It is split into app/assets/wooordhunt/00.json ... ff.json by a hash of the
word (shard_name.py, dictionary_files.py): the file is 66 MB, and a word page
loads only the few hundred KB its word is in.

The data was taken from wooordhunt.ru: keep it, and builds made with it, to
yourself.
"""
import json
import sys
from pathlib import Path

import dictionary_files

HERE = Path(__file__).parent
SRC = HERE / "wordh.ready.json"
KEYS = {"word", "transcriptions", "frequencyRank", "formOf", "russian", "english"}


def main():
    data = json.loads(SRC.read_text(encoding="utf-8"))
    if set(data) != {"words"}:
        sys.exit(f"unexpected top-level keys {sorted(data)}")
    entries = {}
    for w in data["words"]:
        if not set(w) <= KEYS:
            sys.exit(f"{w.get('word')}: unexpected keys {sorted(set(w) - KEYS)}")
        if w["word"] in entries:
            sys.exit(f"two entries for {w['word']!r}")
        entries[w["word"]] = [{k: v for k, v in w.items() if k != "word"}]
    dictionary_files.write("wooordhunt", entries)


if __name__ == "__main__":
    main()
