#!/usr/bin/env python3
"""
Check the Polish practice prompts in app/assets/pl/practice_pl.json.

Reading ten thousand sentences finds the mistake you are looking for and misses
the one you are not, so the rules a machine can hold are checked here instead:

    text        no Cyrillic left, no doubled word or space, and the Russian's
                question or exclamation mark kept
    prompts     two Russian sentences with different answers must not end up
                as one Polish prompt, or a learner cannot tell which tense the
                tiles want
    agreement   a past-tense verb agrees with its subject in gender and number
    negation    after "nie" a direct object takes the genitive
    cases       a preposition governs the case it governs
    aspect      an English continuous answer wants an imperfective verb

Morfeusz2 does the Polish morphology, so run it with the pipeline's venv:

    vocab_pipeline/.venv/bin/python content_pipeline/course_pl/check.py

It changes nothing and prints what it found; "nothing to report" is a pass.
A handful of things look wrong to a parser and are right in the sentence -
accusative of duration ("cały tydzień"), a numeral phrase after "przez", a
name Morfeusz does not know - so each check leaves those out rather than
printing findings nobody will read twice.
"""
import json
import re
import sys
from pathlib import Path

import morfeusz2

ROOT = Path(__file__).resolve().parent.parent.parent
PROMPTS = ROOT / "app" / "assets" / "pl" / "practice_pl.json"
CONTENT = ROOT / "app" / "assets" / "content.json"

morf = morfeusz2.Morfeusz(generate=False)
WORD = re.compile(r"[A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]+(?:['’][A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]+)?")
CASE = ("nom", "gen", "dat", "acc", "inst", "loc", "voc")
VERB = {"fin", "praet", "bedzie", "inf", "impt", "pred", "winien", "imps",
        "aglt", "ppas", "pcon", "pant", "ger"}


def tags(word):
    return [t for _, _, (_o, _l, t, *_r) in morf.analyse(word)]


def kinds(word):
    return {t.split(":")[0] for t in tags(word)}


def cases(word, only=None):
    out = set()
    for t in tags(word):
        if only and t.split(":")[0] not in only:
            continue
        for field in t.split(":"):
            out |= {c for c in field.split(".") if c in CASE}
    return out


def report(title, findings):
    print(f"{title:12} {len(findings)}")
    for line in findings:
        print(f"  {line}")
    return len(findings)


def check_text(prompts):
    out = []
    for ru, pl in prompts.items():
        why = []
        if re.search(r"[А-Яа-яЁё]", pl):
            why.append("Russian left")
        if "  " in pl or pl != pl.strip():
            why.append("spacing")
        if pl[:1].islower():
            why.append("starts lowercase")
        if re.search(r"\s[,.?!]", pl):
            why.append("space before punctuation")
        if re.search(r"\b(\w+) \1\b", pl, re.I):
            why.append("word twice")
        for mark in "?!":
            if ru.rstrip().endswith(mark) != pl.rstrip().endswith(mark):
                why.append(f"{mark} differs")
        if why:
            out.append(f"{', '.join(why)}: {pl}   <=   {ru}")
    return out


def check_prompts(prompts, items):
    merged = {}
    for ru, (_no, answer) in items.items():
        pl = prompts.get(ru)
        if pl:
            merged.setdefault(pl, (set(), set()))
            merged[pl][0].add(ru)
            merged[pl][1].add(answer)
    return [f"one prompt, {len(answers)} answers: {pl}   <=   {' / '.join(sorted(rus))}"
            for pl, (rus, answers) in merged.items()
            if len(answers) > 1 and len(rus) > 1]


# The subject is spelled out in these sentences; what a praet form may be after
# each one. A verb in a clause of its own ("kiedy przyszedłem") has another
# subject, so the check stops at the conjunction that opens it.
SUBJECT = {"ja": ("sg", {"m1", "m2", "m3", "f"}), "ty": ("sg", {"m1", "m2", "m3", "f"}),
           "on": ("sg", {"m1", "m2", "m3"}), "ona": ("sg", {"f"}), "ono": ("sg", {"n"}),
           "my": ("pl", {"m1", "m2", "m3", "f", "n"}),
           "wy": ("pl", {"m1", "m2", "m3", "f", "n"}),
           "oni": ("pl", {"m1"}), "one": ("pl", {"m2", "m3", "f", "n"})}
CLAUSE = {"kiedy", "zanim", "aż", "gdy", "gdyby", "jeśli", "jeżeli", "że", "żeby", "bo",
          "ponieważ", "który", "która", "które", "których", "dopóki", "odkąd", "póki",
          "czy", "ale", "a", "i", "lub", "albo", "więc", "dlatego", "podczas", "jak"}


def check_agreement(prompts):
    out = []
    for ru, pl in prompts.items():
        words = WORD.findall(pl)
        if not words:
            continue
        number, genders = SUBJECT.get(words[0].lower(), (None, None))
        if not number:
            continue
        for word in words[1:]:
            if word.lower() in CLAUSE:
                break
            praet = [t for t in tags(word) if t.startswith("praet")]
            if not praet:
                continue
            if not any(t.split(":")[1] == number
                       and set(t.split(":")[2].split(".")) & genders
                       for t in praet if len(t.split(":")) > 3):
                out.append(f"{words[0]} … {word}: {pl}   <=   {ru}")
            break
    return out


# "cały tydzień", "całe rano": a length of time is accusative whether the verb
# is negated or not, and Morfeusz reads the adverbs "jutro" and "rano" as nouns
# too, so neither is a finding.
DURATION = {"dzień", "tydzień", "miesiąc", "rok", "godzina", "minuta", "sekunda",
            "chwila", "wieczór", "ranek", "rano", "noc", "poranek", "popołudnie",
            "lato", "zima", "wiosna", "jesień", "weekend", "czas"}


def check_negation(prompts):
    """A noun after a negated verb that can be accusative but not genitive.

    Instrumental and locative forms are left out ("nie była moją dentystką"),
    and so is the predicate after "to nie jest", which is nominative.
    """
    out = []
    for ru, pl in prompts.items():
        words = WORD.findall(pl)
        lower = [w.lower() for w in words]
        if "nie" not in lower:
            continue
        if re.match(r"to nie (jest|był|była|było|są|będzie|będą)\b", pl, re.I):
            continue
        after_verb = prep = False
        for word, low in zip(words[lower.index("nie") + 1:], lower[lower.index("nie") + 1:]):
            if low in CLAUSE:
                break
            k = kinds(word)
            if k & VERB and "subst" not in k:
                after_verb = True
                continue
            if "prep" in k:
                prep = True
                continue
            if not after_verb or k & {"adj", "num", "adv"}:
                continue
            if not k & {"subst", "ger"}:
                continue
            if {l.split(":")[0] for _, _, (_o, l, *_r) in morf.analyse(word)} & DURATION:
                continue
            if prep:
                prep = False
                continue
            c = cases(word, only=("subst", "ger"))
            if "acc" in c and not c & {"gen", "inst", "loc"}:
                out.append(f"{word}: {pl}   <=   {ru}")
            break
    return out


GOVERNS = {"do": {"gen"}, "od": {"gen"}, "dla": {"gen"}, "bez": {"gen"}, "u": {"gen"},
           "obok": {"gen"}, "koło": {"gen"}, "wokół": {"gen"}, "zamiast": {"gen"},
           "według": {"gen"}, "oprócz": {"gen"}, "wśród": {"gen"}, "ku": {"dat"},
           "dzięki": {"dat"}, "wbrew": {"dat"}, "przeciwko": {"dat"}, "przy": {"loc"},
           "o": {"acc", "loc"}, "w": {"acc", "loc"}, "we": {"acc", "loc"},
           "na": {"acc", "loc"}, "po": {"acc", "loc", "dat"}, "nad": {"acc", "inst"},
           "pod": {"acc", "inst"}, "przed": {"acc", "inst"}, "za": {"acc", "inst", "gen"},
           "między": {"acc", "inst"}, "z": {"gen", "inst"}, "ze": {"gen", "inst"},
           "przez": {"acc", "gen"}, "ponad": {"acc", "inst", "gen"}}


NOUNISH = {"subst", "ger", "ppron3", "ppron12"}


def check_cases(prompts):
    """The first word after a preposition that carries a case of its own.

    "do piątej" ends at the numeral, "w moim domu" at the noun, and a comma
    ends the phrase outright: what follows it belongs to the next clause.
    """
    out = []
    for ru, pl in prompts.items():
        for clause in re.split(r"[,;:–—]", pl):
            words = WORD.findall(clause)
            for i, word in enumerate(words[:-1]):
                wants = GOVERNS.get(word.lower())
                if not wants:
                    continue
                for nxt in words[i + 1:i + 4]:
                    k = kinds(nxt)
                    if not k or nxt[:1].isupper():
                        break              # a name Morfeusz only half knows
                    c = cases(nxt)
                    if not c:              # a verb or an adverb: no phrase here
                        break
                    if c & wants:
                        break              # the case fits, whichever word it is
                    if k & NOUNISH and not k & {"adj", "num", "pron", "numcol"}:
                        out.append(f"{word} + {nxt} ({'/'.join(sorted(c))}, wants "
                                   f"{'/'.join(sorted(wants))}): {pl}   <=   {ru}")
                        break
    return out


CONTINUOUS = re.compile(r"\b(am|is|are|was|were|be|been|being)\b\s+\w+ing\b")


def check_aspect(prompts, items):
    out = []
    for ru, (no, answer) in items.items():
        pl = prompts.get(ru)
        if not pl or not CONTINUOUS.search(answer):
            continue
        perfective = imperfective = False
        for word in WORD.findall(pl):
            for t in tags(word):
                if t.split(":")[0] not in VERB:
                    continue
                if ":perf" in t and ":imperf" not in t:
                    perfective = True
                if ":imperf" in t and ":perf" not in t:
                    imperfective = True
        if perfective and not imperfective:
            out.append(f"lesson {no}, \"{answer}\": {pl}   <=   {ru}")
    return out


# A check that says nothing may have found nothing or may be broken - the
# case check was silent for a while because it raised before it could look.
# Each one is given a sentence with its mistake in it and has to catch it.
BROKEN = [
    ("text", lambda: check_text({"Он спит?": "On śpi."})),
    ("text", lambda: check_text({"Он спит.": "On  śpi śpi."})),
    ("prompts", lambda: check_prompts(
        {"Что он сделал?": "Co on zrobił?", "Что он наделал?": "Co on zrobił?"},
        {"Что он сделал?": (14, "what did he do?"),
         "Что он наделал?": (14, "what has he done?")})),
    ("agreement", lambda: check_agreement({"Она сделала это.": "Ona zrobił to."})),
    ("agreement", lambda: check_agreement({"Они пришли.": "Oni przyszła."})),
    ("negation", lambda: check_negation({"Я не читал книгу.": "Nie czytałem książkę."})),
    ("cases", lambda: check_cases({"Я иду в школу.": "Idę do szkole."})),
    ("cases", lambda: check_cases({"Он у стола.": "On jest przy stołem."})),
    ("aspect", lambda: check_aspect(
        {"Самолёт будет взлетать.": "Samolot wystartuje."},
        {"Самолёт будет взлетать.": (16, "the plane will be taking off.")})),
]


def self_test():
    missed = 0
    for name, run in BROKEN:
        found = run()
        missed += not found
        print(f"  {'catches' if found else 'MISSES '}  {name}")
    if missed:
        print(f"\n{missed} check(s) no longer catch their own example")
    return 1 if missed else 0


def main():
    if "--self-test" in sys.argv:
        return self_test()
    prompts = json.loads(PROMPTS.read_text())
    content = json.loads(CONTENT.read_text())
    items = {}
    for lesson in content["lessons"]:
        for it in lesson.get("practices", {}).get("sentence", {}).get("items", []):
            items.setdefault(it["prompt"], (lesson.get("courseNo"), it["answer"]))

    print(f"{len(prompts)} Polish prompts, {len(items)} practice sentences\n")
    found = 0
    found += report("text", check_text(prompts))
    found += report("prompts", check_prompts(prompts, items))
    found += report("agreement", check_agreement(prompts))
    found += report("negation", check_negation(prompts))
    found += report("cases", check_cases(prompts))
    found += report("aspect", check_aspect(prompts, items))
    print("\nnothing to report" if not found else f"\n{found} to look at")
    return 0


if __name__ == "__main__":
    sys.exit(main())
