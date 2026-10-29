#!/usr/bin/env python3
"""Each vocabulary word's related words from the Datamuse API, once, for
build_related.py - with Datamuse's permission (asked 2026-10-29), and
credited in the app's licences.

    python3 -I vocab_pipeline/harvest_datamuse.py            # resumes
    python3 -I vocab_pipeline/harvest_datamuse.py --report   # what is done

Per word, at most 40 of each:
  - rel_trg   words met with it in the same text ("cow": milking)
  - ml        words that mean much the same, with their parts of speech
  - rel_jjb   for a noun: adjectives said of it ("decision": final, unanimous)
  - rel_jja   for an adjective: nouns it is said of ("gradual": increase)

About 55,000 requests: under the 100,000 a day the API allows without a key
(a key is needed from 2027). They go at most ten a second, and each answer
is written to ~/tools/dicts/datamuse/datamuse.jsonl as it comes - a second
run asks only for what is missing.
"""
import json
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORDS = HERE.parent / "app" / "assets" / "words.json"
OUT = Path.home() / "tools" / "dicts" / "datamuse" / "datamuse.jsonl"
API = "https://api.datamuse.com/words"
AGENT = "EnglishTrainer-personal (private offline learner app; harvest once, with permission)"
PER_SECOND = 10


def wanted(words):
    for w in words:
        pos = w.get("pos") or []
        yield w["word"], "rel_trg", {"rel_trg": w["word"]}
        yield w["word"], "ml", {"ml": w["word"], "md": "p"}
        if "noun" in pos:
            yield w["word"], "rel_jjb", {"rel_jjb": w["word"]}
        if "adjective" in pos:
            yield w["word"], "rel_jja", {"rel_jja": w["word"]}


def main():
    words = json.loads(WORDS.read_text(encoding="utf-8"))["words"]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    done = set()
    if OUT.exists():
        for line in OUT.read_text(encoding="utf-8").splitlines():
            d = json.loads(line)
            done.add((d["word"], d["rel"]))
    todo = [(w, rel, q) for w, rel, q in wanted(words) if (w, rel) not in done]
    print(f"done {len(done)}, to ask {len(todo)}", flush=True)
    if "--report" in sys.argv or not todo:
        return

    lock = threading.Lock()
    pace = {"next": time.monotonic()}
    stop = threading.Event()
    out = OUT.open("a", encoding="utf-8")
    count = {"n": 0, "failed": 0}

    def ask(job):
        word, rel, query = job
        if stop.is_set():
            return
        with lock:  # at most PER_SECOND requests a second, all threads
            wait = pace["next"] - time.monotonic()
            pace["next"] = max(pace["next"], time.monotonic()) + 1 / PER_SECOND
        if wait > 0:
            time.sleep(wait)
        url = API + "?" + urllib.parse.urlencode({**query, "max": 40})
        for attempt in range(5):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": AGENT})
                with urllib.request.urlopen(req, timeout=30) as r:
                    found = json.loads(r.read().decode("utf-8"))
                break
            except urllib.error.HTTPError as e:
                if e.code == 429:  # the day's limit: stop, resume tomorrow
                    stop.set()
                    return
                time.sleep(2 ** attempt)
            except (urllib.error.URLError, TimeoutError, OSError):
                time.sleep(2 ** attempt)
        else:
            with lock:
                count["failed"] += 1
            return
        with lock:
            out.write(json.dumps({"word": word, "rel": rel, "found": found},
                                 ensure_ascii=False) + "\n")
            count["n"] += 1
            if count["n"] % 1000 == 0:
                out.flush()
                print(f"  {count['n']} of {len(todo)}", flush=True)

    with ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(ask, todo))
    out.close()
    print(f"asked {count['n']}, failed {count['failed']}"
          + (" - stopped at the day's limit" if stop.is_set() else ""))


if __name__ == "__main__":
    main()
