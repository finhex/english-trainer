#!/usr/bin/env python3
"""
Fetch Polish translations for the vocabulary from English Wiktionary.

Wiktionary publishes its content under CC BY-SA and offers this API for
programmatic use, so the data can be shipped inside the app as long as the
source is credited - which is why the Russian layer could be built the same
way. The API is asked politely: one word at a time, a real contact address in
the User-Agent, and a pause between calls.

    python3 vocab_pipeline/pl/fetch_wiktionary.py            # top 300, a test
    python3 vocab_pipeline/pl/fetch_wiktionary.py --all      # every word
    python3 vocab_pipeline/pl/fetch_wiktionary.py --limit 2000

Results are cached in pl/wiktionary_cache.json, so stopping and starting again
costs nothing. Writes course_pl/words.json, which build.py turns into
app/assets/pl/words_pl.json.
"""
import argparse
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ASSETS = ROOT / "app" / "assets"
CACHE = HERE / "wiktionary_cache.json"
OUT = ROOT / "content_pipeline" / "course_pl" / "words.json"

API = "https://en.wiktionary.org/w/api.php"
# Wiktionary asks that automated clients identify themselves and give a way to
# be contacted, so a request that misbehaves can be reported rather than just
# blocked. Anything pretending to be a browser is doing the opposite.
UA = ("EnglishTrainer/1.0 (offline learning app; "
      "https://github.com/finhex/english-trainer)")
PAUSE = 1.0          # seconds between calls, well under what the API allows

# The Polish translations sit in the wikitext as {{t|pl|word}} / {{t+|pl|word}}
TEMPLATE = re.compile(r"\{\{t\+?\|pl\|([^}|]+)")


def wikitext(word):
    """The raw wikitext of a Wiktionary entry, or '' when there is none."""
    q = urllib.parse.urlencode({
        "action": "query", "format": "json", "prop": "revisions",
        "rvprop": "content", "rvslots": "main", "titles": word,
        "formatversion": "2",
    })
    req = urllib.request.Request(f"{API}?{q}", headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=20) as fh:
        data = json.load(fh)
    for page in data.get("query", {}).get("pages", []):
        for rev in page.get("revisions", []):
            return rev.get("slots", {}).get("main", {}).get("content", "")
    return ""


def polish(text):
    """The Polish translations in an entry, in order, without duplicates."""
    out = []
    for m in TEMPLATE.finditer(text or ""):
        w = m.group(1).strip()
        if w and w not in out:
            out.append(w)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--limit", type=int, default=300)
    args = ap.parse_args()

    words = [e["word"] for e in
             json.loads((ASSETS / "words.json").read_text())["words"]]
    top = json.loads((ASSETS / "top3000.json").read_text())
    top = top if isinstance(top, list) else top.get("words") or list(top)
    top = [t if isinstance(t, str) else t.get("word") for t in top]
    order = [w for w in top if w in set(words)]
    order += [w for w in words if w not in set(order)]
    if not args.all:
        order = order[:args.limit]

    cache = json.loads(CACHE.read_text()) if CACHE.exists() else {}
    todo = [w for w in order if w not in cache]
    print(f"words to ask for: {len(todo)}  (cached already: {len(cache)})")

    try:
        for i, word in enumerate(todo, 1):
            try:
                cache[word] = polish(wikitext(word))
            except Exception as exc:                       # keep what we have
                print(f"  {word}: {exc}", file=sys.stderr)
                break
            if i % 25 == 0:
                hit = sum(1 for v in cache.values() if v)
                print(f"  {i}/{len(todo)}  with a translation: {hit}")
                CACHE.write_text(json.dumps(cache, ensure_ascii=False))
            time.sleep(PAUSE)
    except KeyboardInterrupt:
        print("\nstopped - what was fetched is kept")

    CACHE.write_text(json.dumps(cache, ensure_ascii=False))
    found = {w: v for w, v in cache.items() if v}
    OUT.write_text(json.dumps(found, ensure_ascii=False, indent=1,
                              sort_keys=True))
    print(f"\nasked about {len(cache)} words, {len(found)} had a Polish "
          f"translation ({len(found) * 100 // max(1, len(cache))}%)")
    print(f"written to {OUT.relative_to(ROOT)}")
    print("now run: python3 content_pipeline/course_pl/build.py")


if __name__ == "__main__":
    main()
