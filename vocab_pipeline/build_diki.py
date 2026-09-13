#!/usr/bin/env python3
"""
Put the diki.pl English-Polish dictionary data (wordsp.ready.json) into the
app.

    python3 vocab_pipeline/build_diki.py

Everything in the file goes in as it is - both directions, every entry,
meaning, translation, example, form, collocation, related phrase and "see
also" - so the word page can show all of it. Nothing is picked, trimmed or
renamed.

It is split into app/assets/diki/00.json ... ff.json, by a hash of the
word (shard_name.py), because the whole file is 61 MB: a word page loads only
the few hundred KB its word is in, at once, instead of the app parsing every
dictionary at start-up or waiting on a whole letter.

The data was taken from diki.pl, whose terms do not allow that or any reuse:
keep it, and builds made with it, to yourself. The audio and transcription
image links in wordsp.json are not used - the app is offline and must not
fetch from diki's servers.
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

from shard_name import shard

HERE = Path(__file__).parent
SRC = HERE / "wordsp.ready.json"
OUT = HERE.parent / "app" / "assets" / "diki"
WORDS = HERE.parent / "app" / "assets" / "words.json"


def key(word):
    return word.replace("_", "'")




def main():
    data = json.loads(SRC.read_text(encoding="utf-8"))
    if set(data) != {"words"}:
        sys.exit(f"unexpected top-level keys {sorted(data)}")
    for w in data["words"]:
        if set(w) != {"word", "sections"}:
            sys.exit(f"{w.get('word')}: unexpected keys {sorted(w)}")

    shards = defaultdict(dict)
    for w in data["words"]:
        k = key(w["word"])
        if k in shards[shard(k)]:
            sys.exit(f"two entries for {k!r}")
        shards[shard(k)][k] = w["sections"]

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
        if back.get(key(w["word"])) != w["sections"]:
            sys.exit(f"{w['word']} did not come back the same")
    if len(back) != len(data["words"]):
        sys.exit(f"{len(back)} words written, {len(data['words'])} in the file")

    app = {x["word"] for x in json.loads(WORDS.read_text(encoding="utf-8"))["words"]}
    orphans = sorted(set(back) - app)
    total = sum(f.stat().st_size for f in OUT.glob("*.json"))
    print(f"{len(back)} words in {len(shards)} files, {total / 1e6:.1f} MB; "
          f"identical to the source")
    print(f"app words with diki data: {len(app & set(back))} of {len(app)}")
    if orphans:
        print(f"  not in the app's word list, so not reachable: {orphans}")


if __name__ == "__main__":
    main()
