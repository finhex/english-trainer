#!/usr/bin/env python3
"""
Bring the book chapters in the app up to date with the book.

    python3 content_pipeline/refresh_book.py [--dry-run]

extract.py builds the whole bundle from scratch - practices, ordering, the
lot - and the bundle has been worked on since (book practices dropped, the
course imported and fixed). Re-running it would undo all of that. This takes
only what the book owns: each chapter's title and text, in both editions,
and the Russian names of the Parts.
Chapters the book has gained are added at the end of their section; nothing
else in content.json is touched.
"""
import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from extract import (chapter_num, clean_example_line, inline_examples,  # noqa: E402
                     parse_ru, split_chapters)

BOOK = Path("/run/media/konako/Data Disk/Docs/Obsidian/Project Write"
            "/English Sentences Structure")
EN = BOOK / "english_grammar_phonetics_book_v6.md"
RU = BOOK / "english_grammar_phonetics_book_v6_RU.md"
CONTENT = Path(__file__).parent.parent / "app" / "assets" / "content.json"
PARTS_RU = CONTENT.with_name("parts_ru.json")
BOOK_SECTIONS = ("grammar", "other")

# A book chapter's id is its number, appendices 900 + letter - but the course
# was imported as 912-943 when the book ended at Appendix K, and progress is
# saved under those ids, so they cannot move. An appendix added since takes
# the next free id instead. Keep this map: without it a re-run would add the
# appendix again.
APP_ID = {
    912: 944,  # Appendix L. Glossary of Terms
    913: 945,  # Appendix M. Words With Many Meanings, One by One
    914: 946,  # Appendix N. Everyday Phrases and How to Answer Them
    915: 947,  # Appendix O. Word Patterns A-Z
}


def examples(body):
    """How many distinct example sentences a chapter has, counted as
    extract.py counts them."""
    seen = set()
    for raw in body.splitlines():
        res = clean_example_line(raw)
        if res:
            seen.add(res[0])
        for sent, _ in inline_examples(raw):
            seen.add(sent)
    return len(seen)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    book = {}
    for part, title, body in split_chapters(EN.read_text(encoding="utf-8")):
        cn = chapter_num(title)
        if cn is not None:
            book[APP_ID.get(cn, cn)] = (part, title, body)
    ru = {APP_ID.get(cn, cn): v for cn, v in parse_ru(str(RU)).items()}
    missing_ru = sorted(set(book) - set(ru))
    if missing_ru:
        sys.exit(f"the Russian edition lacks chapters {missing_ru}; not refreshing")

    data = json.loads(CONTENT.read_text(encoding="utf-8"))
    lessons = data["lessons"]
    have = {l["id"]: l for l in lessons if l.get("section") in BOOK_SECTIONS}

    changed = []
    for cn, lesson in have.items():
        if cn not in book:
            print(f"  ! chapter {cn} is in the app but no longer in the book - left as is")
            continue
        part, title, body = book[cn]
        title_ru, body_ru = ru[cn]
        fields = {"title": title, "titleRu": title_ru,
                  "grammarMd": body, "grammarMdRu": body_ru}
        # A chapter can change Part: the book made room for Part XXXVII, so
        # 310 stopped being the Afterword and became "Get". Without this the
        # Book tab would file it under the Part it used to be in. A reference
        # chapter shows its Part as its level name, so that follows too; a
        # practice chapter's level name is its CEFR level and stays.
        if cn < 900 and lesson.get("part") != part:
            fields["part"] = part
            if lesson.get("level") == 0 and lesson.get("levelName") == lesson.get("part"):
                fields["levelName"] = part
        diff = [k for k, v in fields.items() if lesson.get(k) != v]
        if diff:
            changed.append((cn, diff, len(lesson.get("grammarMd", "")), len(body)))
            lesson.update(fields)

    added = []
    for cn in sorted(set(book) - set(have)):
        part, title, body = book[cn]
        taken = next((l for l in lessons if l["id"] == cn), None)
        if taken:
            sys.exit(f"chapter {cn} ({title}) would take the id of "
                     f"{taken['title']!r}; give it a free one in APP_ID")
        title_ru, body_ru = ru[cn]
        others = [l for l in lessons if l.get("section") == "other"]
        # A chapter joins the book as a reference chapter of its own Part, the
        # way the Parts that carry no practice already sit there (XXXV, XXXVI).
        # The Book tab orders by id and groups by Part, so that is all it
        # needs; "level" places a chapter in the beginner-to-advanced PRACTICE
        # list, and a chapter the book gained has no practice to place.
        where = "APPENDICES" if cn >= 900 else part
        entry = {
            "id": cn, "ord": max(l["ord"] for l in others) + 1,
            "part": where, "title": title, "titleRu": title_ru,
            "grammarMd": body, "grammarMdRu": body_ru,
            "uniqueSentences": examples(body),
            "level": 0, "levelName": where,
            "section": "other", "practices": {},
        }
        # next to the chapter it follows in the book, so the file reads in
        # book order even though the app sorts for itself
        before = [l for l in lessons if l.get("section") in BOOK_SECTIONS
                  and l["id"] < cn]
        after = max(before, key=lambda l: l["id"]) if before else others[-1]
        lessons.insert(lessons.index(after) + 1, entry)
        added.append((cn, title))

    # The Part names on the Russian screen, taken from the Russian edition's
    # own headings: the earlier ones were machine-translated and had MOOD as
    # "НАСТРОЕНИЕ" and INTERJECTIONS as "ВСТАВНЫЕ СЛОВА". The book writes
    # "PART IV — СУЩЕСТВИТЕЛЬНЫЕ"; the app shows "ЧАСТЬ IV — …" on purpose.
    heads = lambda f: [ln[2:].strip() for ln in f.read_text(encoding="utf-8").splitlines()
                       if ln.startswith("# PART ")]
    en_parts, ru_parts = heads(EN), heads(RU)
    if len(en_parts) != len(ru_parts):
        sys.exit(f"the editions have {len(en_parts)} and {len(ru_parts)} Parts")
    parts_ru = json.loads(PARTS_RU.read_text(encoding="utf-8"))
    parts_new = {e: re.sub(r"^PART\b", "ЧАСТЬ", r) for e, r in zip(en_parts, ru_parts)}
    parts_new["APPENDICES"] = parts_ru.get("APPENDICES", "ПРИЛОЖЕНИЯ")
    renamed = [(parts_ru.get(k), v) for k, v in parts_new.items() if parts_ru.get(k) != v]

    for cn, diff, old, new in changed:
        print(f"  {cn:>4}  {', '.join(diff):<40} {old:>7} -> {new:>7} chars")
    for cn, title in added:
        print(f"  +{cn}  {title}")
    for old, new in renamed:
        print(f"  Part  {old}  ->  {new}")
    print(f"{len(changed)} chapters updated, {len(added)} added, "
          f"{len(renamed)} Russian Part names changed")
    if not args.dry_run:
        CONTENT.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        PARTS_RU.write_text(json.dumps(parts_new, ensure_ascii=False, indent=0) + "\n",
                            encoding="utf-8")


if __name__ == "__main__":
    main()
