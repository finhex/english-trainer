#!/usr/bin/env python3
"""Audit all words in app/assets/words.json so every entry has valid POS tags."""
import argparse
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORDS_PATH = os.path.join(REPO, "app", "assets", "words.json")


def infer_pos(entry):
    found = []
    for s in entry.get("senses") or []:
        p = str(s.get("pos") or "").strip().lower()
        if p and p not in found:
            found.append(p)
    if found:
        return found
    w = str(entry.get("word") or "").strip().lower()
    if " " in w:
        return ["phrase"]
    if w.endswith(("ly",)):
        return ["adverb"]
    if w.endswith(("tion", "sion", "ment", "ness", "ity")):
        return ["noun"]
    if w.endswith(("ous", "ful", "less", "able", "ible")):
        return ["adjective"]
    return ["noun"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()
    with open(WORDS_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    words = data.get("words") or []
    fixed = 0
    pos_counts = {}
    for w in words:
        pos = [str(p).strip().lower() for p in (w.get("pos") or []) if str(p).strip()]
        if not pos:
            pos = infer_pos(w)
            w["pos"] = pos
            fixed += 1
        for p in pos:
            pos_counts[p] = pos_counts.get(p, 0) + 1
    if args.write and fixed > 0:
        with open(WORDS_PATH, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False)
    print(f"Audited {len(words)} words. Missing POS fixed: {fixed}. POS categories: {len(pos_counts)}")


if __name__ == "__main__":
    main()
