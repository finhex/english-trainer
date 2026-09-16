#!/usr/bin/env python3
"""
Corrections to the course's practice sentences, applied to content.json.

    python3 content_pipeline/course_practice.py            # report
    python3 content_pipeline/course_practice.py --write    # apply

Run after import_course.py (which would bring the course's own versions
back). Re-running it is safe: what is already corrected is left alone.

1. Contractions. Lesson 1 teaches "will not = won't" and lessons 1, 2, 9, 10
   and 12 use the short forms, but lessons 3-8 - the lessons on "to be" - give
   the negative as one full-form tile: "will not be", "is not", "were not". A
   learner reads that as the course dropping "won't". Those tiles, and their
   decoys, take the short form the rest of the course uses. "am not" has none.
   Where later lessons split "will" and "not" into two tiles, to show the
   auxiliary, they stay as they are. The app treats the two forms as the same
   answer either way (sentence_exercise.dart).

2. The per-sentence corrections in practice_fixes.json: a Russian prompt, its
   English answer, or both, each with the reason. A changed Russian prompt
   also re-keys its Polish translation in course_pl/prompts.json, and the
   Polish is replaced when the entry gives one.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
CONTENT = HERE.parent / "app" / "assets" / "content.json"
FIXES = HERE / "practice_fixes.json"
PROMPTS_PL = HERE / "course_pl" / "prompts.json"

CONTRACT_LESSONS = range(3, 9)
SHORT = {
    "will not be": "won't be",
    "will not": "won't",
    "is not": "isn't",
    "are not": "aren't",
    "was not": "wasn't",
    "were not": "weren't",
}
_SHORT = re.compile(r"\b(" + "|".join(map(re.escape, SHORT)) + r")\b")


def contract(text):
    return _SHORT.sub(lambda m: SHORT[m.group(1)], text)


def main():
    write = "--write" in sys.argv
    data = json.loads(CONTENT.read_text(encoding="utf-8"))
    course = {l["courseNo"]: l for l in data["lessons"] if l.get("section") == "course"}
    counts = {"contracted sentences": 0, "fixed sentences": 0, "Polish re-keyed": 0}

    for no in CONTRACT_LESSONS:
        for it in course[no]["practices"]["sentence"]["items"]:
            # only a whole tile in full form is shortened: "will" + "not" as
            # two tiles is the lesson showing the auxiliary
            whole = any(o in SHORT for s in it["slots"] for o in s)
            if not whole:
                continue
            before = json.dumps(it, ensure_ascii=False)
            it["slots"] = [[SHORT.get(o, o) for o in s] for s in it["slots"]]
            it["rows"] = [[SHORT.get(o, o) for o in r] for r in it["rows"]]
            it["tokens"] = [SHORT.get(t, t) for t in it["tokens"]]
            it["answer"] = contract(it["answer"])
            if json.dumps(it, ensure_ascii=False) != before:
                counts["contracted sentences"] += 1

    fixes = json.loads(FIXES.read_text(encoding="utf-8")) if FIXES.exists() else []
    pl = json.loads(PROMPTS_PL.read_text(encoding="utf-8"))
    missing = []
    for f in fixes:
        items = [it for it in course[f["lesson"]]["practices"]["sentence"]["items"]
                 if it["prompt"] in (f["prompt"], f.get("new_prompt"))]
        if not items:
            missing.append(f)
            continue
        for it in items:
            changed = False
            if f.get("new_prompt") and it["prompt"] != f["new_prompt"]:
                it["prompt"] = f["new_prompt"]
                changed = True
            for old, new in f.get("answer", {}).items():
                # one tile for another, in the answer, its slot and its row
                if old in it["answer"] or any(old in s for s in it["slots"]):
                    it["answer"] = it["answer"].replace(old, new)
                    it["slots"] = [[new if o == old else o for o in s] for s in it["slots"]]
                    it["rows"] = [[new if o == old else o for o in r] for r in it["rows"]]
                    it["tokens"] = [new if t == old else t for t in it["tokens"]]
                    changed = True
            counts["fixed sentences"] += changed
        if f.get("new_prompt") and f["prompt"] in pl:
            pl[f["new_prompt"]] = f.get("pl") or pl.pop(f["prompt"])
            pl.pop(f["prompt"], None)
            counts["Polish re-keyed"] += 1
        elif f.get("pl"):
            pl[f.get("new_prompt") or f["prompt"]] = f["pl"]

    for k, v in counts.items():
        print(f"{k}: {v}")
    if missing:
        sys.exit(f"{len(missing)} fixes match no sentence, first: {missing[0]}")
    if write:
        CONTENT.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        PROMPTS_PL.write_text(json.dumps(pl, ensure_ascii=False, indent=1) + "\n",
                              encoding="utf-8")
        print("written")


if __name__ == "__main__":
    main()
