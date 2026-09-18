#!/usr/bin/env python3
"""
Put the Yandex Dictionary English-Russian data (wordy.ready.json) into the
app.

    python3 vocab_pipeline/build_yadictionary.py

Everything the word page can show goes in as it is - the entries (headword,
transcription, part of speech, translations with their English synonyms),
the machine translation, the example sentences with their sources, the
synonyms, antonyms and related words, and the conjugation and declension
tables.

One field stays out: "exampleTranslations". It is the row of filter buttons
the site shows above its examples - the entry's translations again, plus
"прочие переводы" ("other translations") - and says nothing the entry does
not.

It is split into app/assets/yadictionary/00.json ... ff.json by a hash of the
word (shard_name.py, dictionary_files.py): the file is 65 MB, and a word page
loads only the few hundred KB its word is in.

The data was taken from Yandex Dictionary: keep it, and builds made with it,
to yourself.
"""
import json
import sys
from pathlib import Path

import dictionary_files

HERE = Path(__file__).parent
SRC = HERE / "wordy.ready.json"
KEYS = {"word", "entries", "machineTranslation", "examples", "exampleTranslations",
        "related", "forms"}
LEFT_OUT = {"word", "exampleTranslations"}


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
        entries[w["word"]] = [{k: v for k, v in w.items() if k not in LEFT_OUT}]
    dictionary_files.write("yadictionary", entries)


if __name__ == "__main__":
    main()
