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

2. Some and any in a yes/no question: "Did anybody understand you?" also
   takes "somebody", which is English too and which the Polish "ktoś" names
   (some_or_any below). Negatives and statements stay strict.

3. The per-sentence corrections in practice_fixes.json, each with its reason:

   {"lesson": 7,                     one lesson, a list of them, or left out
    "prompt": "Мы никому не читаем.", the Russian prompt, as the course has it
    "answer_has": "read",            only the items whose English contains it
                                      (for a prompt the course asks twice)
    "new_prompt": "...",             a corrected Russian prompt
    "pl": "...",                     a corrected Polish prompt
    "tiles": {"make": "do"},         one accepted tile for another
    "decoys": {"makes": "does"},     and the wrong ones offered beside it
    "insert": [{"after": "read", "tile": "to", "row": ["to", "at", "for"]}],
                                      a position the sentence is missing
    "also": {"made": ["did"]},       more words right in that position; each
                                      joins the row if it is not offered yet
    "drop": ["decided"],             an accepted tile that is wrong; it stays
                                      in its row as a decoy
    "remove": ["ones"],              a word the sentence should not have: the
                                      position holding it goes, with its row
    "rebuild": {"slots": [...], "rows": [...], "answer": "..."},
                                      a sentence that has to be put together
                                      again: its positions and rows whole
    "answer": "...",                 the answer as shown, when the automatic
                                      edit of it is not enough
    "why": "..."}

   "the@2" names the second position holding "the"; the answer as shown is
   then given with "answer". A tile is changed in its position and in the row that position is chosen
   from, not in every row that happens to hold the same word. A changed
   Russian prompt re-keys its Polish translation in course_pl/prompts.json.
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


def rows_of(it):
    """The row each position is chosen from (None when none holds it).

    Rows and positions run in the same order, but a lesson adds rows no
    position uses - "do / did / will" before an affirmative verb - so a
    position's row is the next one holding all of its words."""
    out, r = [], 0
    for slot in it["slots"]:
        words = [o for o in slot if o]
        found = None
        for k in range(r, len(it["rows"])):
            if all(w in it["rows"][k] for w in words):
                found = k
                break
        out.append(found)
        if found is not None:
            r = found + 1
    return out


def _word(w):
    return r"(?<![\w'])" + re.escape(w) + r"(?![\w'])"


def _nth(key):
    """"the@2" is the second position holding "the"; "the" is every one."""
    word, _, n = key.rpartition("@")
    return (word, int(n)) if word and n.isdigit() else (key, None)


def accept_also(it, key, extra, answer):
    """Adds [extra] to the words accepted where [key] stands, offers them in
    that position's row, and shows them in the answer: "made" -> "made / did".
    Returns the answer."""
    old, n = _nth(key)
    rows = rows_of(it)
    seen = 0
    for i, slot in enumerate(it["slots"]):
        if old not in slot:
            continue
        seen += 1
        if n is not None and seen != n:
            continue
        new = [w for w in extra if w not in slot]
        if not new:
            continue
        it["slots"][i] = slot + new
        if rows[i] is not None:
            it["rows"][rows[i]] += [w for w in new if w not in it["rows"][rows[i]]]
        if n is None:
            answer = re.sub(_word(old) + r"(?!\s*/)", old + "".join(f" / {w}" for w in new),
                            answer, count=1)
    return answer


# Some and any in a yes/no question. The lessons teach that questions mostly
# take "any", and the course accepts only that - but "Did somebody understand
# you?" is English too, and neither the Russian "кто-нибудь" nor the Polish
# "ktoś" says which one is meant ("ktoś" is the lesson's own word for
# "somebody"). Negatives and statements stay as they are: there the two say
# different things.
QUESTION = re.compile(r"^(do|does|did|will|would|can|could|should|shall|may|must|"
                      r"have|has|had|is|are|was|were|am)\b", re.I)
ANY = {f"any{e}": f"some{e}" for e in ("body", "one", "thing", "where")}


def some_or_any(it):
    """Returns whether the question now takes both."""
    answer = it["answer"].strip()
    if not answer.endswith("?") or not QUESTION.match(answer):
        return False
    if re.search(r"n't\b|\bnot\b|\bnever\b", answer):
        return False
    before = json.dumps(it, ensure_ascii=False)
    for w, other in ANY.items():
        if any(w in s for s in it["slots"]):
            it["answer"] = accept_also(it, w, [other], it["answer"])
    return json.dumps(it, ensure_ascii=False) != before


def apply_fix(it, f):
    """Applies one fix to one item; returns whether anything changed."""
    before = json.dumps(it, ensure_ascii=False)
    if "answer" in f and it["answer"] == f["answer"]:
        return False  # applied already: "the@1" would now find the next "the"
    if f.get("new_prompt"):
        it["prompt"] = f["new_prompt"]
    answer = it["answer"]
    if "rebuild" in f:
        # the sentence says something else in English: its positions and rows
        # are given whole
        it["slots"] = [list(s) for s in f["rebuild"]["slots"]]
        it["rows"] = [list(r) for r in f["rebuild"]["rows"]]
    for key, new in f.get("tiles", {}).items():
        old, n = _nth(key)
        rows = rows_of(it)
        seen = 0
        for i, slot in enumerate(it["slots"]):
            if old not in slot:
                continue
            seen += 1
            if n is not None and seen != n:
                continue
            it["slots"][i] = [new if o == old else o for o in slot]
            if rows[i] is not None:
                row = it["rows"][rows[i]]
                swap = {old: new}
                if new in row:
                    swap[new] = old  # the new word was a decoy: the old one takes its place
                swap.update(f.get("decoys", {}))
                row = [swap.get(o, o) for o in row]
                # a position that may be left out has no tile for leaving it out
                it["rows"][rows[i]] = [o for k, o in enumerate(row) if o and o not in row[:k]]
            if n is None:
                answer = re.sub(_word(old), new, answer, count=1)
    for key, extra in f.get("also", {}).items():
        answer = accept_also(it, key, extra, answer)
    for key in f.get("drop", []):
        old, n = _nth(key)
        seen = 0
        for i, slot in enumerate(it["slots"]):
            if old not in slot or len([o for o in slot if o]) < 2:
                continue
            seen += 1
            if n is not None and seen != n:
                continue
            it["slots"][i] = [o for o in slot if o != old]
            if n is None:
                # "an / the" loses " / the"; "the / an" loses "the / "
                answer, done = re.subn(r"\s*/\s*" + re.escape(old) + r"(?![\w'])", "", answer, count=1)
                if not done:
                    answer = re.sub(_word(old) + r"\s*/\s*", "", answer, count=1)
    for key in f.get("remove", []):
        old, n = _nth(key)
        rows = rows_of(it)
        hits = [i for i, slot in enumerate(it["slots"]) if old in slot]
        if not hits or (n is not None and len(hits) < n):
            continue
        i = hits[(n or 1) - 1]
        if rows[i] is not None:
            del it["rows"][rows[i]]
        del it["slots"][i]
        if n is None:
            answer = re.sub(r"\s+\(?" + re.escape(old) + r"\)?(?![\w'])", "", answer, count=1)
    for ins in f.get("insert", []):
        after, n = _nth(ins["after"])
        rows = rows_of(it)
        hits = [k for k, slot in enumerate(it["slots"]) if after in slot]
        if not hits or (n is not None and len(hits) < n):
            continue
        i = hits[(n or 1) - 1]
        if i + 1 < len(it["slots"]) and it["slots"][i + 1] == [ins["tile"]]:
            continue
        it["slots"].insert(i + 1, [ins["tile"]])
        at = rows[i] + 1 if rows[i] is not None else len(it["rows"])
        it["rows"].insert(at, list(ins["row"]))
        if n is None:
            answer = re.sub(_word(after), after + " " + ins["tile"], answer, count=1)
    # the tiles of the sentence as shown: each position's first word, and
    # nothing for a position that is left out unless chosen
    it["tokens"] = [s[0] for s in it["slots"] if s and s[0]]
    it["answer"] = f.get("answer", f.get("rebuild", {}).get("answer", answer))
    return json.dumps(it, ensure_ascii=False) != before


def main():
    write = "--write" in sys.argv
    data = json.loads(CONTENT.read_text(encoding="utf-8"))
    course = {l["courseNo"]: l for l in data["lessons"] if l.get("section") == "course"}
    counts = {"contracted sentences": 0, "fixed sentences": 0, "Polish prompts": 0}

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

    counts["some/any questions"] = 0
    for lesson in course.values():
        for it in lesson["practices"]["sentence"]["items"]:
            counts["some/any questions"] += some_or_any(it)

    fixes = json.loads(FIXES.read_text(encoding="utf-8")) if FIXES.exists() else []
    pl = json.loads(PROMPTS_PL.read_text(encoding="utf-8"))
    missing = []
    # A prompt a fix renamed may be renamed again by a later one - «Ты брал?»
    # became «Ты взял?», which became «Ты взял это?». The earlier fix still
    # finds its sentence at the end of that chain, but leaves the prompt and
    # its Polish to the fix that renamed it last.
    renamed = {f["prompt"]: f["new_prompt"] for f in fixes
               if f.get("new_prompt") and f["new_prompt"] != f["prompt"]}

    def latest(p):
        seen = set()
        while p in renamed and p not in seen:
            seen.add(p)
            p = renamed[p]
        return p

    for f in fixes:
        lessons = f.get("lesson", sorted(course))
        lessons = lessons if isinstance(lessons, list) else [lessons]
        own = {f["prompt"], f.get("new_prompt") or f["prompt"]}
        prompts = own | {latest(f.get("new_prompt") or f["prompt"])}
        asked = [it for no in lessons for it in course[no]["practices"]["sentence"]["items"]
                 if it["prompt"] in prompts]
        items = [it for it in asked
                 if not f.get("answer_has") or re.search(_word(f["answer_has"]), it["answer"])]
        if not asked:
            missing.append(f)
            continue
        # a prompt the course asks twice, told apart by a word the fix itself
        # replaces, has nothing left to match once it is applied
        for it in items:
            if it["prompt"] in own:
                counts["fixed sentences"] += apply_fix(it, f)
            else:
                later = {k: v for k, v in f.items() if k not in ("new_prompt", "pl")}
                counts["fixed sentences"] += apply_fix(it, later)
        if latest(f.get("new_prompt") or f["prompt"]) not in own:
            continue  # a later fix owns the prompt and its Polish
        new_key = f.get("new_prompt") or f["prompt"]
        text = f.get("pl") or pl.get(new_key) or pl.get(f["prompt"])
        if text and pl.get(new_key) != text:
            pl[new_key] = text
            counts["Polish prompts"] += 1
        if new_key != f["prompt"] and f["prompt"] in pl:
            # the old prompt keeps its Polish while another lesson still asks it
            if not any(it["prompt"] == f["prompt"] for l in course.values()
                       for it in l["practices"]["sentence"]["items"]):
                del pl[f["prompt"]]

    for k, v in counts.items():
        print(f"{k}: {v}")
    if missing:
        for f in missing[:10]:
            print("  no match:", json.dumps(f, ensure_ascii=False))
        sys.exit(f"{len(missing)} fixes match no sentence")
    if write:
        CONTENT.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        PROMPTS_PL.write_text(json.dumps(pl, ensure_ascii=False, indent=1) + "\n",
                              encoding="utf-8")
        print("written")


if __name__ == "__main__":
    main()
