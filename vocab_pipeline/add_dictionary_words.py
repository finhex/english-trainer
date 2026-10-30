#!/usr/bin/env python3
"""
Add the words the Cambridge and diki exports have and the vocabulary does not,
and mend the FreeDict etymologies while the Wiktionary data is open.

    ./vocab_pipeline/.venv/bin/python vocab_pipeline/add_dictionary_words.py \\
        --kaikki vocab_pipeline/sources/kaikki_app.jsonl \\
        --freedict-rus vocab_pipeline/sources/eng-rus/eng-rus.tei

The second export of wordso.ready.json and wordsp.ready.json added 1,725 words
the app's list never had - "bloodshed", "cocky", "restroom", "attorney
general", "Africa", "CIA". Each becomes a full word, built the way add_graded.py
built the last batch, from the same kinds of source:

  level     Cambridge's CEFR level for the word (its easiest meaning), else
            CEFR-J / EFLLex, else its BNC/COCA frequency band as add_bnc.py
            set it, else diki's popularity, else C2
  senses    WordNet, the word's own lemma only (vocab_pipeline/add_graded.py)
  pos       those senses' parts of speech, else Wiktionary's
  ru        Wiktionary's Russian translations, then FreeDict eng-rus, then
            MUSE - dictionary words, no machine translation
  FreeDict  word_full.json: Wiktionary senses with examples, synonyms, forms,
            IPA and etymology, and FreeDict's Russian where its definition is
            the same sense
  also      freedict_ru.json (every FreeDict eng-rus translation) and ipa.json

Sources, downloaded once (open licences: Wiktionary CC BY-SA via kaikki.org,
FreeDict GNU GPL/FDL):

  https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz
  https://download.freedict.org/dictionaries/eng-rus/2025.11.23/freedict-eng-rus-2025.11.23.src.tar.xz

kaikki_app.jsonl is that dump cut down to the app's words (see the filter in
the commit that added this script); the full file is 3 GB.

Etymology: the old FreeDict build kept the first line of Wiktionary's text,
which for 3,885 words is only the heading of its tree diagram - "Etymology
tree.", "PIE word." - and not the etymology. Those are rewritten with the
prose that follows the diagram.
"""
import argparse
import csv
import json
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from add_graded import own_senses  # noqa: E402

ASSETS = HERE.parent / "app" / "assets"
WL = HERE / "wordlists"
READY = [HERE / "wordso.ready.json", HERE / "wordsp.ready.json"]

LEVEL_NAMES = {1: "A1 · Beginner", 2: "A2 · Elementary", 3: "B1 · Intermediate",
               4: "B2 · Upper-Intermediate", 5: "C1 · Advanced",
               6: "C2 · Proficiency"}
CEFR = {"A1": 1, "A2": 2, "B1": 3, "B2": 4, "C1": 5, "C2": 6}
# diki's popularity, 5 the most used, for a word no graded list has
POPULARITY_LEVEL = {5: 3, 4: 4, 3: 5, 2: 6, 1: 6}
APP_POS = {"noun": "noun", "name": "noun", "verb": "verb", "adj": "adjective",
           "adv": "adverb", "prep": "preposition", "conj": "conjunction",
           "det": "determiner", "pron": "pronoun"}
STRESS = re.compile("[̀́]")
TEI = "{http://www.tei-c.org/ns/1.0}"


def key(word):
    return word.replace("_", "'")


def clean_ru(text):
    text = STRESS.sub("", text)
    text = re.sub(r"\[\[([^\]|]*\|)?([^\]]*)\]\]", r"\2", text)
    return re.sub(r"\s+", " ", text).strip()


def add_unique(out, items, cap=None):
    for t in items:
        t = clean_ru(t)
        if t and t not in out and (cap is None or len(out) < cap):
            out.append(t)
    return out


# ---- sources ----------------------------------------------------------------

def load_kaikki(path):
    by_word = defaultdict(list)
    with open(path, encoding="utf-8") as f:
        for line in f:
            o = json.loads(line)
            by_word[o["word"]].append(o)
    return by_word


def entries_for(kaikki, word):
    """The word's own entries, exact spelling first ("China" is not "china")."""
    got = kaikki.get(word)
    if got:
        return got
    return [e for w, es in kaikki.items() if w.lower() == word.lower() for e in es]


def load_freedict_rus(path):
    """headword -> [(pos, definition, [translations])] in dictionary order."""
    out = defaultdict(list)
    for _, entry in ET.iterparse(path, events=("end",)):
        if entry.tag != f"{TEI}entry":
            continue
        orth = entry.find(f"{TEI}form/{TEI}orth")
        if orth is None or not orth.text:
            entry.clear()
            continue
        pos = entry.findtext(f"{TEI}gramGrp/{TEI}pos") or ""
        for sense in entry.findall(f"{TEI}sense"):
            trans = [q.text or "" for c in sense.findall(f"{TEI}cit")
                     if c.get("type") == "trans" for q in c.findall(f"{TEI}quote")]
            defs = [d.text or "" for d in sense.iter(f"{TEI}def")]
            out[orth.text.strip()].append((pos, defs[0] if defs else "", trans))
        entry.clear()
    return out


def load_muse(path):
    out = defaultdict(list)
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                out[parts[0]].append(parts[1])
    return out


def graded_levels():
    cj, ef = {}, {}
    for r in csv.DictReader(open(WL / "cefrj-main.csv", encoding="utf-8", errors="ignore")):
        w = (r.get("headword") or "").strip().lower()
        if w and w not in cj and r.get("CEFR") in CEFR:
            cj[w] = CEFR[r["CEFR"]]
    with open(WL / "efllex.tsv", encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            w = row["word"].strip().lower()
            if w in ef:
                continue
            for i, band in enumerate(["a1", "a2", "b1", "b2", "c1"], 1):
                try:
                    if float(row.get(f"level_freq@{band}", 0)) > 0:
                        ef[w] = i
                        break
                except ValueError:
                    pass
    return lambda w: cj.get(w.lower()) or ef.get(w.lower())


def frequency_levels():
    """BNC/COCA thousand-word group -> level, the banding add_bnc.py used."""
    grp = {}
    for r in csv.DictReader(open(WL / "bnc_coca.csv", encoding="utf-8-sig")):
        try:
            grp.setdefault(r["word"].strip().lower(), int(r["group"]))
        except ValueError:
            pass

    def level(w):
        g = grp.get(w.lower())
        if g is None:
            return None
        return 2 if g <= 2 else 3 if g <= 4 else 4 if g <= 6 else 5
    return level


# ---- one word ---------------------------------------------------------------

# set phrases neither dictionary marks with a part of speech
HAND_POS = {"dismissal with prejudice": ["noun"], "dog-collar": ["noun"],
            "per curiam": ["adjective"], "proof of claim": ["noun"],
            "text-message": ["verb"], "one-party state": ["noun"]}

DIKI_POS = {"rzeczownik": "noun", "nazwa własna": "noun", "czasownik": "verb",
            "phrasal verb": "verb", "przymiotnik": "adjective", "przysłówek": "adverb",
            "idiom": "idiom", "przyimek": "preposition", "spójnik": "conjunction",
            "zaimek": "pronoun", "określnik": "determiner", "wykrzyknik": "exclamation"}


def dictionary_pos(dicts, sections, word):
    """Parts of speech Cambridge, then diki, give the word - for a set phrase
    ("bankruptcy court", "behind bars") no WordNet or Wiktionary entry has."""
    out = []
    for d in dicts:
        for e in d.get("entries", []):
            if e.get("headword", "").lower() != word.lower():
                continue
            names = e.get("pos") if isinstance(e.get("pos"), list) else [e.get("pos")]
            for n in names:
                for part in (n or "").split(", "):
                    part = "verb" if part == "phrasal verb" else part
                    if part and part not in out:
                        out.append(part)
    if not out:
        for s in sections:
            if s.get("direction") != "en-pl":
                continue
            for e in s.get("entries", []):
                if word.lower() in [h.get("headword", "").lower() for h in e.get("headwords", [])]:
                    for part in e.get("partsOfSpeech", []):
                        p = DIKI_POS.get(part.get("pos"))
                        if p and p not in out:
                            out.append(p)
    return out


def cambridge_level(dicts, word):
    levels = [CEFR[d["cefr"]]
              for dic in dicts if dic.get("source") in ("cald4", "cald4-us", "cacd")
              for e in dic.get("entries", []) if e.get("headword", "").lower() == word.lower()
              for se in e.get("senses", []) for d in se.get("definitions", [])
              if d.get("cefr") in CEFR]
    return min(levels) if levels else None


def diki_popularity(sections, word):
    pops = [h["popularity"] for s in sections if s.get("direction") == "en-pl"
            for e in s.get("entries", []) for h in e.get("headwords", [])
            if h.get("headword", "").lower() == word.lower() and isinstance(h.get("popularity"), int)]
    return max(pops) if pops else None


def ipa_of(entries):
    uk = us = plain = ""
    for e in entries:
        for s in e.get("sounds", []):
            ipa = (s.get("ipa") or "").strip().strip("/[]")
            if not ipa:
                continue
            tags = set(s.get("tags", []))
            if not uk and tags & {"UK", "Received-Pronunciation"}:
                uk = ipa
            if not us and tags & {"US", "General-American"}:
                us = ipa
            if not plain and not tags:
                plain = ipa
    return {k: v for k, v in (("uk", uk or plain), ("us", us or plain)) if v}


FORM_TAGS = [("plural", {"plural"}), ("past", {"past"}),
             ("present_3s", {"present", "singular", "third-person"}),
             ("comparative", {"comparative"}), ("superlative", {"superlative"})]
NOT_A_FORM = {"alternative", "obsolete", "archaic", "dialectal", "nonstandard",
              "misspelling", "rare", "romanization", "table-tags", "inflection-template"}


def forms_of(entries):
    forms = {}
    for e in entries:
        for f in e.get("forms", []):
            tags = set(f.get("tags", []))
            form = (f.get("form") or "").strip()
            if not form or tags & NOT_A_FORM or form in ("-", "no-comparative"):
                continue
            for name, need in FORM_TAGS:
                if name not in forms and need <= tags and not (name == "past" and "participle" in tags):
                    forms[name] = form
    return forms


def clean_etymology(text, word):
    """Wiktionary's etymology, without the tree diagram that heads some."""
    lines = [l.strip() for l in (text or "").split("\n") if l.strip()]
    if lines and lines[0] in ("Etymology tree", "PIE word"):
        end = [i for i, l in enumerate(lines) if l.lower() == f"english {word.lower()}"]
        if end:
            lines = lines[end[-1] + 1:]
        else:
            lines = [l for l in lines[1:] if len(l) > 40 and " " in l]
    return " ".join(lines).strip()


def etymology_of(entries, word):
    for e in entries:
        t = clean_etymology(e.get("etymology_text", ""), word)
        if t:
            return t
    return ""


_TAG_PREFIX = re.compile(r"^\((?:[^()]|\([^()]*\))*\)\s*")
_ATTESTED = re.compile(r"\s*\[[^\]]*\]\s*")


def same_sense(a, b):
    def norm(s):
        s = _TAG_PREFIX.sub("", s or "")
        s = _ATTESTED.sub(" ", s)
        return re.sub(r"[^a-z]+", " ", s.lower()).strip()
    return bool(norm(a)) and norm(a) == norm(b)


def full_entry(word, entries, freedict):
    senses = []
    fd = freedict.get(word) or freedict.get(word.lower()) or []
    for e in entries:
        for s in e.get("senses", []):
            gloss = (s.get("glosses") or [""])[0].strip()
            if not gloss:
                continue
            ru = []
            for _, d, trans in fd:
                if same_sense(d, gloss):
                    add_unique(ru, trans)
            senses.append({
                "pos": e.get("pos", ""),
                "def": gloss,
                "examples": [x["text"] for x in s.get("examples", []) if x.get("text")],
                "synonyms": [x["word"] for x in s.get("synonyms", []) if x.get("word")],
                "ru": ru,
            })
    if not senses:
        return None
    out = {"senses": senses}
    ipa = ipa_of(entries)
    if ipa:
        out["ipa"] = ipa
    forms = forms_of(entries)
    if forms:
        out["forms"] = forms
    ety = etymology_of(entries, word)
    if ety:
        out["etymology"] = ety
    return out


def russian_of(word, entries, freedict, muse):
    ru = []
    for e in entries:
        add_unique(ru, [t.get("word", "") for s in e.get("senses", [])
                        for t in s.get("translations", []) if t.get("lang_code") == "ru"])
        add_unique(ru, [t.get("word", "") for t in e.get("translations", [])
                        if t.get("lang_code") == "ru"])
    fd = freedict.get(word) or freedict.get(word.lower()) or []
    add_unique(ru, [t for _, _, trans in fd for t in trans])
    if not ru:
        add_unique(ru, muse.get(word.lower(), []))
    return ru


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kaikki", required=True)
    ap.add_argument("--freedict-rus", required=True)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    words_doc = json.loads((ASSETS / "words.json").read_text(encoding="utf-8"))
    have = {w["word"] for w in words_doc["words"]}
    cam = {key(w["word"]): w["dictionaries"] for w in json.loads(READY[0].read_text())["words"]}
    diki = {key(w["word"]): w["sections"] for w in json.loads(READY[1].read_text())["words"]}
    new = sorted((set(cam) | set(diki)) - have)
    print(f"new words: {len(new)}")

    kaikki = load_kaikki(args.kaikki)
    freedict = load_freedict_rus(args.freedict_rus)
    muse = load_muse(HERE / "ru" / "muse_en_ru.txt")
    graded = graded_levels()
    by_frequency = frequency_levels()

    full = json.loads((ASSETS / "word_full.json").read_text(encoding="utf-8"))
    word_ru = json.loads((ASSETS / "word_ru.json").read_text(encoding="utf-8"))
    fd_ru = json.loads((ASSETS / "freedict_ru.json").read_text(encoding="utf-8"))
    ipa_doc = json.loads((ASSETS / "ipa.json").read_text(encoding="utf-8"))

    stats = defaultdict(int)
    added = []
    for word in new:
        entries = entries_for(kaikki, word)
        wn_word = word.replace(" ", "_").lower()
        senses = own_senses(wn_word) if wn_word.replace("_", "").replace("-", "").replace("'", "").isalpha() else []
        for s in senses:
            s["ru"] = []
        pos = []
        for s in senses:
            if s["pos"] not in pos:
                pos.append(s["pos"])
        if not pos:
            for e in entries:
                p = APP_POS.get(e.get("pos", ""))
                if p and p not in pos:
                    pos.append(p)
        if not pos:
            pos = dictionary_pos(cam.get(word, []), diki.get(word, []), word)
        pos = [p for p in (HAND_POS.get(word) or pos) if p != "collocation"] or ["noun"]
        level = (cambridge_level(cam.get(word, []), word) or graded(word)
                 or by_frequency(word)
                 or POPULARITY_LEVEL.get(diki_popularity(diki.get(word, []), word)) or 6)
        ru = russian_of(word, entries, freedict, muse)
        added.append({"word": word, "level": level, "levelName": LEVEL_NAMES[level],
                      "pos": pos, "senses": senses, "simple": "", "myExamples": [],
                      "ru": ru[:8]})
        if ru:
            word_ru[word] = ru
            stats["with Russian"] += 1
        fe = full_entry(word, entries, freedict)
        if fe:
            full[word] = fe
            stats["with a FreeDict entry"] += 1
            if fe.get("ipa"):
                ipa_doc.setdefault(word, fe["ipa"])
        fd = freedict.get(word) or freedict.get(word.lower())
        if fd:
            fd_ru[word] = add_unique([], [t for _, _, trans in fd for t in trans])
        stats["with WordNet senses"] += bool(senses)
        stats[f"level {LEVEL_NAMES[level]}"] += 1

    # the broken etymologies of the words already there
    mended = 0
    for word, entry in full.items():
        if entry.get("etymology", "") in ("Etymology tree.", "PIE word.", ""):
            ety = etymology_of(entries_for(kaikki, word), word)
            if ety and ety != entry.get("etymology"):
                entry["etymology"] = ety
                mended += 1

    for k, v in sorted(stats.items()):
        print(f"  {k}: {v}")
    print(f"etymologies mended: {mended}")
    if args.dry_run:
        for a in added[:: max(1, len(added) // 12)]:
            print(json.dumps(a, ensure_ascii=False)[:300])
        return

    words_doc["words"].extend(added)
    (ASSETS / "words.json").write_text(json.dumps(words_doc, ensure_ascii=False), encoding="utf-8")
    for name, doc in (("word_full.json", full), ("word_ru.json", word_ru),
                      ("freedict_ru.json", fd_ru), ("ipa.json", ipa_doc)):
        (ASSETS / name).write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
    print(f"words now: {len(words_doc['words'])}")


if __name__ == "__main__":
    main()
