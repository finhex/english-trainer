#!/usr/bin/env python3
"""
Put the Cambridge dictionary data (wordso.ready.json) into the app.

    python3 vocab_pipeline/build_cambridge.py

Everything in the file goes in as it is - every dictionary, entry, sense,
phrase, derived form, example and cross-reference - so the word page can show
all of it. Nothing is picked, trimmed or renamed; the only change is the key,
where the file writes "ma_am" and "o_clock" for the app's "ma'am" and
"o'clock".

It is split into app/assets/cambridge/00.json ... ff.json, by a hash of the
word (shard_name.py), because the whole file is 29 MB: a word page loads only
the few hundred KB its word is in, at once, instead of the app parsing every
dictionary at start-up or waiting on a whole letter.

The repo is private and the data is Cambridge's: keep it, and builds made
with it, to yourself.
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

from shard_name import shard

HERE = Path(__file__).parent
SRC = HERE / "wordso.ready.json"
OUT = HERE.parent / "app" / "assets" / "cambridge"
WORDS = HERE.parent / "app" / "assets" / "words.json"


def key(word):
    return word.replace("_", "'")




def main():
    data = json.loads(SRC.read_text(encoding="utf-8"))
    if set(data) != {"words"}:
        sys.exit(f"unexpected top-level keys {sorted(data)}")
    for w in data["words"]:
        if set(w) != {"word", "dictionaries"}:
            sys.exit(f"{w.get('word')}: unexpected keys {sorted(w)}")

    shards = defaultdict(dict)
    for w in data["words"]:
        k = key(w["word"])
        if k in shards[shard(k)]:
            sys.exit(f"two entries for {k!r}")
        shards[shard(k)][k] = w["dictionaries"]

    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.json"):
        old.unlink()
    for name, words in sorted(shards.items()):
        (OUT / f"{name}.json").write_text(
            json.dumps(words, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8")

    # read it all back and compare with the source, word by word
    back = {}
    for f in OUT.glob("*.json"):
        back.update(json.loads(f.read_text(encoding="utf-8")))
    for w in data["words"]:
        if back.get(key(w["word"])) != w["dictionaries"]:
            sys.exit(f"{w['word']} did not come back the same")
    if len(back) != len(data["words"]):
        sys.exit(f"{len(back)} words written, {len(data['words'])} in the file")

    app = {x["word"] for x in json.loads(WORDS.read_text(encoding="utf-8"))["words"]}
    orphans = sorted(set(back) - app)
    total = sum(f.stat().st_size for f in OUT.glob("*.json"))
    print(f"{len(back)} words in {len(shards)} files, {total / 1e6:.1f} MB; "
          f"identical to the source")
    print(f"app words with Cambridge data: {len(app & set(back))} of {len(app)}")
    if orphans:
        print(f"  not in the app's word list, so not reachable: {orphans}")


if __name__ == "__main__":
    main()
