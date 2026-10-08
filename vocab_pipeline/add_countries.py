#!/usr/bin/env python3
"""
Add every country and continent the vocabulary does not have yet.

    vocab_pipeline/.venv/bin/python vocab_pipeline/add_countries.py          # report
    vocab_pipeline/.venv/bin/python vocab_pipeline/add_countries.py --write

The list is the 193 members of the United Nations, Vatican City and Palestine,
and the seven continents and Oceania, under the names an English learner
meets them by ("Ivory Coast", "Czech Republic", "East Timor"). A name of two
words is still one name - removed_words.json takes phrases such as "law
school" out, not "New Zealand".

Each country is built the way add_dictionary_words.py builds a word, from the
same sources:

  senses   WordNet's synsets whose lemma is the name with its capital -
           "Turkey" the country, not "turkey" the bird - else Wiktionary's
  level    A2, for every one: "countries" is an A2 topic, and the sources the
           other words are graded by do not grade names - they put nearly
           all of them at C2, and "Turkey" at A1 for the bird. The countries
           already there move to A2 with them (Poland and Spain were C2)
  ru       Wiktionary's Russian translations, FreeDict eng-rus, MUSE
  pl       Wiktionary's Polish translations (course_pl/words.json)
  full     word_full.json and ipa.json from Wiktionary

The Wiktionary entries come from the full kaikki.org dump - the cut-down
kaikki_app.jsonl only has the app's words - read once into a small cache.
A second run adds nothing.
"""
import gzip
import json
import re
import sys
from pathlib import Path

from nltk.corpus import wordnet as wn

sys.path.insert(0, str(Path(__file__).resolve().parent))
from add_dictionary_words import (ASSETS, LEVEL_NAMES, add_unique,  # noqa: E402
                                  entries_for, full_entry, load_freedict_rus,
                                  load_muse, russian_of)

HERE = Path(__file__).resolve().parent
POLISH = HERE.parent / "content_pipeline" / "course_pl" / "words.json"
DUMP = Path.home() / "tools" / "dicts" / "kaikki-English.jsonl.gz"
FREEDICT_RUS = Path.home() / "tools" / "dicts" / "eng-rus" / "eng-rus.tei"
CACHE = Path("/tmp") / "claude-1000" / "countries_kaikki.jsonl"

COUNTRIES = [
    "Afghanistan", "Albania", "Algeria", "Andorra", "Angola", "Antigua and Barbuda",
    "Argentina", "Armenia", "Australia", "Austria", "Azerbaijan", "Bahamas", "Bahrain",
    "Bangladesh", "Barbados", "Belarus", "Belgium", "Belize", "Benin", "Bhutan",
    "Bolivia", "Bosnia and Herzegovina", "Botswana", "Brazil", "Brunei", "Bulgaria",
    "Burkina Faso", "Burundi", "Cambodia", "Cameroon", "Canada", "Cape Verde",
    "Central African Republic", "Chad", "Chile", "China", "Colombia", "Comoros",
    "Republic of the Congo", "Costa Rica", "Ivory Coast", "Croatia", "Cuba", "Cyprus",
    "Czech Republic", "Democratic Republic of the Congo", "Denmark", "Djibouti",
    "Dominica", "Dominican Republic", "East Timor", "Ecuador", "Egypt", "El Salvador",
    "Equatorial Guinea", "Eritrea", "Estonia", "Eswatini", "Ethiopia", "Fiji",
    "Finland", "France", "Gabon", "Gambia", "Georgia", "Germany", "Ghana", "Greece",
    "Grenada", "Guatemala", "Guinea", "Guinea-Bissau", "Guyana", "Haiti", "Honduras",
    "Hungary", "Iceland", "India", "Indonesia", "Iran", "Iraq", "Ireland", "Israel",
    "Italy", "Jamaica", "Japan", "Jordan", "Kazakhstan", "Kenya", "Kiribati", "Kuwait",
    "Kyrgyzstan", "Laos", "Latvia", "Lebanon", "Lesotho", "Liberia", "Libya",
    "Liechtenstein", "Lithuania", "Luxembourg", "Madagascar", "Malawi", "Malaysia",
    "Maldives", "Mali", "Malta", "Marshall Islands", "Mauritania", "Mauritius",
    "Mexico", "Micronesia", "Moldova", "Monaco", "Mongolia", "Montenegro", "Morocco",
    "Mozambique", "Myanmar", "Namibia", "Nauru", "Nepal", "Netherlands", "New Zealand",
    "Nicaragua", "Niger", "Nigeria", "North Korea", "North Macedonia", "Norway", "Oman",
    "Pakistan", "Palau", "Panama", "Papua New Guinea", "Paraguay", "Peru",
    "Philippines", "Poland", "Portugal", "Qatar", "Romania", "Russia", "Rwanda",
    "Saint Kitts and Nevis", "Saint Lucia", "Saint Vincent and the Grenadines", "Samoa",
    "San Marino", "São Tomé and Príncipe", "Saudi Arabia", "Senegal", "Serbia",
    "Seychelles", "Sierra Leone", "Singapore", "Slovakia", "Slovenia",
    "Solomon Islands", "Somalia", "South Africa", "South Korea", "South Sudan", "Spain",
    "Sri Lanka", "Sudan", "Suriname", "Sweden", "Switzerland", "Syria", "Tajikistan",
    "Tanzania", "Thailand", "Togo", "Tonga", "Trinidad and Tobago", "Tunisia", "Turkey",
    "Turkmenistan", "Tuvalu", "Uganda", "Ukraine", "United Arab Emirates",
    "United Kingdom", "United States", "Uruguay", "Uzbekistan", "Vanuatu", "Venezuela",
    "Vietnam", "Yemen", "Zambia", "Zimbabwe",
    # the two observer states of the UN
    "Vatican City", "Palestine",
]
CONTINENTS = ["Africa", "Antarctica", "Asia", "Australia", "Europe",
              "North America", "South America", "Oceania"]



def kaikki_entries(wanted):
    """The dump's entries for these names, read from the cache once it exists."""
    if not CACHE.exists():
        CACHE.parent.mkdir(parents=True, exist_ok=True)
        with gzip.open(DUMP, "rt", encoding="utf-8") as f, \
                open(CACHE, "w", encoding="utf-8") as out:
            # the dump is millions of lines: parse only those that mention a
            # wanted name as a "word" somewhere, then keep the ones whose own
            # headword it is (a translation's "word" comes first in many)
            mention = re.compile('"word": "(?:%s)"' % "|".join(
                re.escape(n) for n in sorted(wanted, key=len, reverse=True)))
            for line in f:
                if mention.search(line) and json.loads(line).get("word") in wanted:
                    out.write(line)
    by = {}
    with open(CACHE, encoding="utf-8") as f:
        for line in f:
            o = json.loads(line)
            by.setdefault(o["word"], []).append(o)
    return by


PLACE = re.compile(r"\b(country|continent|city-state|nation|kingdom|republic|"
                   r"state|monarchy|archipelago)\b", re.I)
NOT_A_PLACE = re.compile(r"given name|surname|ellipsis|abbreviation|initialism", re.I)
STRESS = re.compile("[\u0300\u0301]")
# "Афган" for Afghanistan, "Сакартвело" for Georgia: names a learner should
# not be given as the translation
OFF_REGISTER = {"colloquial", "informal", "slang", "dated", "archaic", "obsolete",
                "historical", "rare", "native", "endonym", "alternative"}


def place_senses(entries):
    """The senses that are the place - a country, a continent, a city-state,
    a state - with the most translated first: Wiktionary hangs its
    translation tables on a word's main senses. Georgia keeps the US state
    beside the country; Libya does not keep "Africa, in antiquity"."""
    found = []
    for e in entries:
        if e.get("pos") not in ("name", "noun"):
            continue
        for sense in e.get("senses", []):
            gloss = gloss_of(sense)
            if gloss and PLACE.search(gloss) and not NOT_A_PLACE.search(gloss):
                found.append(sense)
    # the country itself before its main island or the kingdom it once was:
    # a gloss whose head is "country" - "A landlocked country", "An island
    # and country" - not "The main island of the country of Mauritius", nor
    # United Kingdom's "The Kingdom of Great Britain (1707-1801)"
    head = re.compile(r"^(?:An?|The)\s+(?:[\w-]+\s+){0,3}?"
                      r"(?:country|continent|city-state)\b", re.I)
    found.sort(key=lambda x: (not head.search(gloss_of(x)),
                              -len(x.get("translations", []))))
    return found[:2]


def gloss_of(sense):
    """A sense's gloss. Wiktionary nests narrower glosses under a broader
    one ("A country in North Africa..." > "The People's Democratic Republic
    of Algeria, since 1962."), so the first is the one - unless it is only a
    heading, as Jordan's "A placename:" is."""
    glosses = sense.get("glosses") or [""]
    if glosses[0].rstrip().endswith(":") and len(glosses) > 1:
        return glosses[-1]
    return glosses[0]


def senses_of(name, entries):
    """Wiktionary's gloss first - current and plain: "A country in North
    Africa. Capital: Tripoli." WordNet's are from 2006 and show it ("a
    military dictatorship in northern Africa" for Libya), so it is only the
    fallback, with the name's capital matched ("Turkey", not "turkey")."""
    senses = [{"pos": "noun", "definition": gloss_of(x), "example": "", "ru": []}
              for x in place_senses(entries)]
    if senses:
        return senses
    lemma = name.replace(" ", "_")
    for ss in wn.synsets(lemma, pos=wn.NOUN):
        if any(l.name() == lemma for l in ss.lemmas()):
            senses.append({"pos": "noun", "definition": ss.definition(),
                           "example": next(iter(ss.examples()), ""), "ru": []})
    return senses[:2]


def translations_of(entries, code):
    """The place's own translations, two at most, stress marks taken off."""
    out = []
    for sense in place_senses(entries):
        for t in sense.get("translations", []):
            if (t.get("code") == code and t.get("word")
                    and not set(t.get("tags", [])) & OFF_REGISTER):
                out.append(STRESS.sub("", t["word"]))
    return add_unique([], out, cap=2)


def polish_of(entries):
    """Any Polish translation of the entry, when its place senses have none."""
    out = []
    for e in entries:
        for t in e.get("translations", []) + [
                t for s in e.get("senses", []) for t in s.get("translations", [])]:
            if t.get("code") == "pl" and t.get("word"):
                out.append(t["word"])
    return add_unique([], out, cap=2)


def without_repeats(fe):
    """Wiktionary often has a country twice, as a name and as a noun, with the
    same gloss under each; word_full keeps each sense once."""
    seen, senses = set(), []
    for sense in fe.get("senses", []):
        k = (sense.get("pos"), sense.get("def"))
        if k not in seen:
            seen.add(k)
            senses.append(sense)
    fe["senses"] = senses
    return fe


def ipa_fallback(entries):
    """ipa_of reads UK- and US-tagged pronunciations; many names have one
    untagged, or tagged by region only - that one serves for both."""
    for e in entries:
        for snd in e.get("sounds", []):
            ipa = (snd.get("ipa") or "").strip("/[] ")
            if ipa and not ipa.startswith("-"):
                return {"uk": ipa, "us": ipa}
    return None


LEVEL = 2  # A2

# what Wiktionary files elsewhere: Ivory Coast's translations are under
# "Côte d'Ivoire", and it has no Polish for Eswatini
# and what it gives that a learner should not be given: an old name
# (Кампучия, Сиам), a colloquial one (Саудия), a rare spelling (Казакстан),
# an adjective (лихтенштейнский); and the United States is США to a Russian
HAND_RU = {"Ivory Coast": ["Кот-д’Ивуар", "Берег Слоновой Кости"],
           "Cambodia": ["Камбоджа"], "Thailand": ["Таиланд"],
           "Saudi Arabia": ["Саудовская Аравия"], "Kazakhstan": ["Казахстан"],
           "Montenegro": ["Черногория"], "Liechtenstein": ["Лихтенштейн"],
           "United States": ["США", "Соединённые Штаты Америки"]}
HAND_PL = {"Ivory Coast": ["Wybrzeże Kości Słoniowej"], "Eswatini": ["Eswatini", "Suazi"],
           "Liechtenstein": ["Liechtenstein"], "United States": ["Stany Zjednoczone", "USA"]}
ALSO_PLACES = {"Britain", "England", "Scotland", "Wales", "Holland", "USA"}


def main():
    write = "--write" in sys.argv
    wanted = COUNTRIES + [c for c in CONTINENTS if c not in COUNTRIES]
    assert len(COUNTRIES) == 195, f"{len(COUNTRIES)} countries in the list"

    words_doc = json.loads((ASSETS / "words.json").read_text(encoding="utf-8"))
    have = {w["word"] for w in words_doc["words"]}
    new = [n for n in wanted if n not in have]
    print(f"countries listed: {len(COUNTRIES)}, continents: {len(CONTINENTS)}; "
          f"already in the vocabulary: {len(wanted) - len(new)}; to add: {len(new)}")

    kaikki = kaikki_entries(set(new))
    freedict = load_freedict_rus(FREEDICT_RUS)
    muse = load_muse(HERE / "ru" / "muse_en_ru.txt")

    full = json.loads((ASSETS / "word_full.json").read_text(encoding="utf-8"))
    word_ru = json.loads((ASSETS / "word_ru.json").read_text(encoding="utf-8"))
    fd_ru = json.loads((ASSETS / "freedict_ru.json").read_text(encoding="utf-8"))
    ipa_doc = json.loads((ASSETS / "ipa.json").read_text(encoding="utf-8"))
    polish = json.loads(POLISH.read_text(encoding="utf-8"))

    added, missing = [], {"senses": [], "ru": [], "pl": [], "ipa": []}
    for name in new:
        entries = entries_for(kaikki, name)
        senses = senses_of(name, entries)
        level = LEVEL
        ru = (HAND_RU.get(name) or translations_of(entries, "ru")
              or russian_of(name, entries, freedict, muse))
        added.append({"word": name, "level": level, "levelName": LEVEL_NAMES[level],
                      "pos": ["noun"], "senses": senses, "simple": "",
                      "myExamples": [], "ru": ru[:8]})
        if ru:
            word_ru[name] = ru
        fe = full_entry(name, entries, freedict)
        if fe:
            full[name] = without_repeats(fe)
            if fe.get("ipa"):
                ipa_doc.setdefault(name, fe["ipa"])
        if name not in ipa_doc and ipa_fallback(entries):
            ipa_doc[name] = ipa_fallback(entries)
        fd = freedict.get(name)
        if fd:
            fd_ru[name] = add_unique([], [t for _, _, trans in fd for t in trans])
        pl = HAND_PL.get(name) or translations_of(entries, "pl") or polish_of(entries)
        if pl:
            polish[name] = pl
        for what, ok in (("senses", senses), ("ru", ru), ("pl", pl),
                         ("ipa", name in ipa_doc)):
            if not ok:
                missing[what].append(name)

    mended = 0
    for name in wanted:
        if name in full:
            before = len(full[name].get("senses", []))
            mended += before != len(without_repeats(full[name])["senses"])
    print(f"  full entries with a repeated sense, mended: {mended}")
    moved = []
    for w in words_doc["words"]:
        if (w["word"] in set(wanted) | ALSO_PLACES) and w["level"] != LEVEL:
            moved.append(f"{w['word']} {w['levelName'][:2]}")
            w["level"], w["levelName"] = LEVEL, LEVEL_NAMES[LEVEL]
    print(f"  already there, moved to A2: {len(moved)} {moved}")
    for what, names_ in missing.items():
        print(f"  without {what}: {len(names_)} {names_[:12]}")
    for a in added:
        print("  ", json.dumps({k: a[k] for k in ("word", "levelName", "ru")},
                               ensure_ascii=False),
              "|", (a["senses"] or [{}])[0].get("definition", "")[:70],
              "|", polish.get(a["word"]))
    if not write:
        print("(report only; pass --write)")
        return
    words_doc["words"].extend(added)
    (ASSETS / "words.json").write_text(json.dumps(words_doc, ensure_ascii=False),
                                       encoding="utf-8")
    for name, doc in (("word_full.json", full), ("word_ru.json", word_ru),
                      ("freedict_ru.json", fd_ru), ("ipa.json", ipa_doc)):
        (ASSETS / name).write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
    POLISH.write_text(json.dumps(polish, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"written: {len(added)} added, words now {len(words_doc['words'])} - "
          f"now run content_pipeline/course_pl/build.py")


if __name__ == "__main__":
    main()
