"""
Writing a dictionary export into the app as 256 files, and checking it.

build_wooordhunt.py and build_yadictionary.py hand over, for each word, the
list of objects the word page draws; this writes them to
app/assets/<folder>/00.json ... ff.json by shard_name.py's hash, reads every
file back and compares it with what it was given, word by word, and says
which of the app's words the dictionary has.
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

from shard_name import shard

ASSETS = Path(__file__).parent.parent / "app" / "assets"
WORDS = ASSETS / "words.json"


def write(folder, entries):
    """entries: {word: [object, ...]}, as the app will read them."""
    out = ASSETS / folder
    shards = defaultdict(dict)
    for word, value in entries.items():
        shards[shard(word)][word] = value

    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("*.json"):
        old.unlink()
    for name, words in sorted(shards.items()):
        (out / f"{name}.json").write_text(
            json.dumps(words, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8")

    back = {}
    for f in out.glob("*.json"):
        back.update(json.loads(f.read_text(encoding="utf-8")))
    for word, value in entries.items():
        if back.get(word) != value:
            sys.exit(f"{word} did not come back the same")
    if len(back) != len(entries):
        sys.exit(f"{len(back)} words written, {len(entries)} given")

    app = {x["word"] for x in json.loads(WORDS.read_text(encoding="utf-8"))["words"]}
    total = sum(f.stat().st_size for f in out.glob("*.json"))
    print(f"{len(back)} words in {len(shards)} files, {total / 1e6:.1f} MB; "
          f"identical to what was given")
    print(f"app words it has: {len(app & set(back))} of {len(app)}")
    orphans = sorted(set(back) - app)
    if orphans:
        print(f"  not in the app's word list, so not reachable: {len(orphans)}, "
              f"e.g. {orphans[:10]}")
