#!/usr/bin/env python3
"""
Remove the glosses that say nothing once the lesson is in English.

The course is written for a Russian speaker, so its examples are bilingual:
the English, then the Russian for it in a blue span.

    Come (приходить) - I came (Я приходил).

Translating those spans into English leaves an echo - the same words twice,
a few characters apart:

    Come (to come) - I came (I came).

For a Russian reader the parenthetical carries the meaning; for an English one
it carries nothing. This drops it from the English pages only. The Russian
pages keep theirs, and so do the Polish, where the gloss is translated into
Polish and is just as useful as the Russian was.

    python3 content_pipeline/drop_english_echoes.py

A parenthetical is removed only when it repeats the words immediately before
it. The course also uses these spans for real notes - "He is reading a book.
(now, at this moment)" - and those are kept.
"""
import json
import re
from pathlib import Path

CONTENT = Path(__file__).parent.parent / "app" / "assets" / "content.json"
PAIRS = (("htmlEnLight", "htmlEnDark"),)

# The colour the course paints its translations in - and the one the dark
# pages use for it, since they are built from the light markup with the
# palette swapped. Missing the dark variant would have left every echo in
# place for anyone reading in dark mode.
SPAN = re.compile(r'<span style="color: (?:#005BD8|#D8B500)">(.*?)</span>',
                  re.I | re.S)
FILLER = re.compile(r"\b(to|the|a|an)\b")


def _key(html):
    """The comparable form of a phrase: letters only, lower case.

    Whitespace has to go because the course splits an ending into its own tag
    - "We answer<b>ed</b>" reads as "We answer ed" once the tags are stripped,
    which would not match the gloss "(We answered)" word for word.
    """
    text = re.sub(r"<[^>]+>", " ", html)
    text = re.sub(r"[()\[\].,;:!?\"'-]", " ", text).lower()
    return re.sub(r"[^a-z]", "", FILLER.sub(" ", text))


def strip_echoes(part):
    """Drop each blue parenthetical that only repeats what precedes it."""
    out, pos = [], 0
    for m in SPAN.finditer(part):
        inner = m.group(1)
        if "(" not in inner:
            continue
        gloss = _key(inner)
        before = _key(part[:m.start()])
        # an echo repeats what stands just before it, so the tail of the
        # preceding text is exactly the gloss
        if gloss and before.endswith(gloss):
            out.append(part[pos:m.start()])
            pos = m.end()
    out.append(part[pos:])
    return "".join(out)


def main():
    data = json.loads(CONTENT.read_text())
    lessons = changed = removed = 0
    for lesson in data["lessons"]:
        touched = False
        for light, dark in PAIRS:
            for key in (light, dark):
                parts = lesson.get(key)
                if not parts:
                    continue
                new = [strip_echoes(p) for p in parts]
                if new != parts:
                    removed += sum(
                        len(SPAN.findall(a)) - len(SPAN.findall(b))
                        for a, b in zip(parts, new))
                    lesson[key] = new
                    touched = True
        lessons += 1
        if touched:
            changed += 1
    CONTENT.write_text(json.dumps(data, ensure_ascii=False))
    print(f"lessons scanned: {lessons} | changed: {changed}")
    print(f"echo glosses removed: {removed}")


if __name__ == "__main__":
    main()
