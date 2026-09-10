#!/usr/bin/env python3
"""
Build the Polish word translations from the FreeDict eng-pol dictionary.

FreeDict is the same project the app already draws on for its English and its
Russian definitions - freedict.json and freedict_ru.json - so this is that
source's Polish edition rather than a new dependency. The content is under the
GNU FDL, which allows reuse as long as the source is credited; the README does
that already for the other two editions.

    # once, to get the dictionary (about 700 KB):
    curl -sSL -o eng-pol.src.tar.xz \\
      https://download.freedict.org/dictionaries/eng-pol/0.2.1/freedict-eng-pol-0.2.1.src.tar.xz
    tar -xJf eng-pol.src.tar.xz

    python3 vocab_pipeline/pl/build_pl.py --src <path to the eng-pol folder>

Writes content_pipeline/course_pl/words.json, which course_pl/build.py turns
into app/assets/pl/words_pl.json. Only words that are actually in the app's
vocabulary are kept, so the file stays small.
"""
import argparse
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ASSETS = ROOT / "app" / "assets"
OUT = ROOT / "content_pipeline" / "course_pl" / "words.json"

TEI = "{http://www.tei-c.org/ns/1.0}"
# a translation that is really an editorial note rather than a word
NOTE = re.compile(r"^[\(\[]|^(see|patrz|zob)\b", re.I)
# The source records the preposition an English verb governs - "absolve from",
# "accede to" - in the same element as a translation, so they arrive looking
# like Polish words. They are not, and a learner reading "of" in a list of
# Polish is being told something false.
ENGLISH_ONLY = {
    "for", "of", "to", "with", "in", "on", "at", "from", "by", "about", "up",
    "out", "off", "over", "into", "after", "down", "the", "a", "an", "and",
    "or", "as", "that", "it", "oneself", "somebody", "something", "sb", "sth",
}


def translations(entry):
    """The Polish words an entry offers, in order, without repeats.

    Cross-references are skipped: an <xr> points at another headword, in
    English, and taking its text would file an English word among the Polish.
    """
    skip = {id(q) for xr in entry.iter(f"{TEI}xr")
            for q in xr.iter(f"{TEI}quote")}
    out = []
    for cit in entry.iter(f"{TEI}cit"):
        if cit.get("type") != "trans":
            continue
        for quote in cit.iter(f"{TEI}quote"):
            if id(quote) in skip:
                continue
            text = "".join(quote.itertext()).strip()
            # the source marks a few entries with a bare gender or label
            if not text or NOTE.match(text) or len(text) > 40:
                continue
            if text.lower() in ENGLISH_ONLY:
                continue
            if text not in out:
                out.append(text)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True,
                    help="the unpacked eng-pol folder")
    ap.add_argument("--max", type=int, default=8,
                    help="how many translations to keep per word")
    args = ap.parse_args()

    wanted = {e["word"].lower(): e["word"] for e in
              json.loads((ASSETS / "words.json").read_text())["words"]}
    found, entries = {}, 0

    letters = sorted((Path(args.src) / "letters").glob("*.xml"))
    if not letters:
        raise SystemExit(f"no letters/*.xml under {args.src}")

    for path in letters:
        # Each letter file is a fragment carrying its own XML declaration, so
        # the declaration is dropped before the fragment is wrapped in a root
        # element - a declaration is only legal at the very start of a document.
        text = path.read_text(encoding="utf-8", errors="replace")
        text = re.sub(r"^\s*<\?xml[^>]*\?>", "", text)
        root = ET.fromstring(
            f'<body xmlns="http://www.tei-c.org/ns/1.0">{text}</body>')
        for entry in root.iter(f"{TEI}entry"):
            entries += 1
            orth = entry.find(f"{TEI}form/{TEI}orth")
            if orth is None:
                continue
            word = "".join(orth.itertext()).strip()
            key = word.lower()
            if key not in wanted:
                continue
            tr = translations(entry)
            if not tr:
                continue
            # an entry can appear once per part of speech; merge them
            have = found.setdefault(wanted[key], [])
            for t in tr:
                if t not in have and len(have) < args.max:
                    have.append(t)

    found = {w: v for w, v in found.items() if v}
    OUT.write_text(json.dumps(found, ensure_ascii=False, indent=1,
                              sort_keys=True))
    print(f"entries read      : {entries:,}")
    print(f"vocabulary words  : {len(wanted):,}")
    print(f"with a Polish word: {len(found):,} "
          f"({len(found) * 100 // len(wanted)}%)")
    print(f"written to {OUT.relative_to(ROOT)}")
    print("now run: python3 content_pipeline/course_pl/build.py")


if __name__ == "__main__":
    main()
