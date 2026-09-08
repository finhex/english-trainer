#!/usr/bin/env python3
"""
Leave the course's glosses in Russian on the English pages.

The course is written for a Russian speaker, so its examples are bilingual:
the English, then the Russian for it in a coloured span.

    Come (приходить) - I came (Я приходил).
    Who saw her? - Кто видел её?

Translating the whole page turned that second half into English as well, which
printed every example twice:

    Come (to come) - I came (I came).
    Who saw her? - Who saw her?

The gloss is not deleted - a reader may well want the original - it is simply
left as the course wrote it. Only the lesson's own prose and its English
examples are in English; the glosses stay Russian.

    python3 content_pipeline/keep_russian_glosses.py

The Russian and English copies hold the same spans in the same order, so each
English gloss is replaced by the Russian one standing in its place. The dark
pages are rebuilt from the light ones afterwards, the way fix_dark_tables.py
does it, so both themes agree.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from colorize import to_dark  # noqa: E402

CONTENT = Path(__file__).parent.parent / "app" / "assets" / "content.json"
SPAN = re.compile(r'(<span style="color: #005BD8">)(.*?)(</span>)', re.I | re.S)


def restore(russian_parts, english_parts):
    """Put the Russian gloss text back into the English pages.

    The two copies are the same document, so the nth span of one answers to
    the nth span of the other; the pages are walked as a whole rather than
    piece by piece, because a page break can fall between two spans.
    """
    russian = "".join(russian_parts)
    glosses = [m.group(2) for m in SPAN.finditer(russian)]
    if not glosses:
        return english_parts, 0

    used = [0]
    changed = [0]

    def swap(m):
        i = used[0]
        used[0] += 1
        if i >= len(glosses):
            return m.group(0)
        if m.group(2) != glosses[i]:
            changed[0] += 1
        return m.group(1) + glosses[i] + m.group(3)

    out = [SPAN.sub(swap, part) for part in english_parts]
    # only trust the result when the two documents really did line up
    if used[0] != len(glosses):
        return english_parts, 0
    return out, changed[0]


def main():
    data = json.loads(CONTENT.read_text())
    lessons = total = 0
    for lesson in data["lessons"]:
        ru, en = lesson.get("htmlLight"), lesson.get("htmlEnLight")
        if not ru or not en:
            continue
        fixed, n = restore(ru, en)
        if n:
            lesson["htmlEnLight"] = fixed
            # the dark page is the light one recoloured
            lesson["htmlEnDark"] = [to_dark(p) for p in fixed]
            lessons += 1
            total += n
    CONTENT.write_text(json.dumps(data, ensure_ascii=False))
    print(f"lessons changed: {lessons} | glosses returned to Russian: {total}")


if __name__ == "__main__":
    main()
