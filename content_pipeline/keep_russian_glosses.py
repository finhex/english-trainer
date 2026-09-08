#!/usr/bin/env python3
"""
Leave the course's glosses in Russian on the English pages.

The course is written for a Russian speaker, so its examples are bilingual:
the English, then the Russian for it, marked up as a translation.

    Come (приходить) - I came (Я приходил).
    Who saw her? - Кто видел её?
    Good morning | – Доброе утро (до 12:00)

Translating the whole page turned that second half into English as well, so
every example printed twice - "Who saw her? - Who saw her?", "Good morning -
Good morning". The gloss is not deleted; it is left as the course wrote it.

    python3 content_pipeline/keep_russian_glosses.py

The course marks a translation four different ways, and all of them have to be
covered or the fix looks done while most of the book is still doubled:

    <ru style="color: #005BD8">      a custom element, 182 of them
    class="rus"                      on a <span> or a table <td>, 219
    style="color: #005BD8"           the inline colour, with or without the #
    style="color: gray"              inside its tables

The Russian and English copies are the same document, so the nth marked
element of one answers to the nth of the other, and the swap is only trusted
when the whole document lines up. The English dark pages are rebuilt from the
light ones afterwards, so both themes agree.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from colorize import to_dark  # noqa: E402

CONTENT = Path(__file__).parent.parent / "app" / "assets" / "content.json"

OPEN = re.compile(r"<(ru|span|div|td)\b([^>]*)>", re.I)
MARKER = re.compile(r'class="rus"|color:\s*(?:#?005BD8|gray)', re.I)
# A few glosses carry no marking at all beyond sitting in a bare <span> after
# the example - "<span> - Oni beda uchitsya na vrachey.</span>". A bare span
# is only taken as one when it opens with a dash, which is how the course
# writes a translation and not how it writes anything else.
DASH = re.compile(r"^\s*[-–—]")


def _spans(html):
    """(start, end of open tag, start of close tag, end) for each gloss.

    Found by scanning rather than with one regex, because the elements nest -
    a <td class="rus"> holds <span>s of its own - and the closing tag has to
    be matched by depth, not by the next one that happens to appear.
    """
    out = []
    for m in OPEN.finditer(html):
        tag, attrs = m.group(1).lower(), m.group(2)
        bare = tag == "span" and not attrs.strip()
        if tag != "ru" and not bare and not MARKER.search(attrs):
            continue
        if any(a <= m.start() < d for a, b, c2, d in out):
            continue                     # already inside a gloss
        depth, pos = 1, m.end()
        close = re.compile(rf"<(/?){tag}\b[^>]*>", re.I)
        while depth and pos < len(html):
            n = close.search(html, pos)
            if not n:
                break
            depth += -1 if n.group(1) else 1
            pos = n.end()
            if not depth:
                if bare and not DASH.match(html[m.end():n.start()]):
                    break
                out.append((m.start(), m.end(), n.start(), n.end()))
    return out


# A gloss the course did not mark at all: "<b>money</b> (деньги)". Position
# cannot find these, because the translation dropped some of them outright and
# the two documents no longer hold the same number. The word in front is the
# anchor instead - it is English in both copies - so the Russian parenthetical
# that follows "<b>money</b>" there is the one that belongs here.
ECHO = re.compile(r"(<b>([^<>]{2,40})</b>\s*)\((?:to\s+)?([^()<>]*)\)")


# The last shape is a bolded word and its gloss in italics, straight in the
# prose: "<b>one</b> - <i>odin</i>". Anchored on the bolded word, which both
# copies share because it is English in each.
ITALIC = re.compile(r"(<b>([^<>]{1,30})</b>\s*[-–]\s*)<i>([^<>]*)</i>")


def restore_italic(russian, english):
    """Bring back a gloss written as italics after a bolded word."""
    russian_for = {}
    for m in ITALIC.finditer(russian):
        if re.search(r"[А-Яа-яЁё]", m.group(3)):
            russian_for.setdefault(m.group(2).strip().lower(), m.group(3))
    changed = [0]

    def swap(m):
        word, gloss = m.group(2).strip().lower(), m.group(3).strip().lower()
        if gloss != word:
            return m.group(0)
        ru = russian_for.get(word)
        if not ru:
            return m.group(0)
        changed[0] += 1
        return f"{m.group(1)}<i>{ru}</i>"

    return ITALIC.sub(swap, english), changed[0]


# And one where the gloss is plain text after the bolded word, with no wrapper
# of any kind: "<b>any</b> - lyuboy". Only touched when what follows the dash
# repeats the bolded word exactly, which prose never does.
PLAIN = re.compile(r"(<b>([^<>]{1,24})</b>\s*[-–]\s*)([^<>,.;]{1,40}?)(?=\s*[,.;<])")


def restore_plain(russian, english):
    """Bring back a gloss written as bare text after a bolded word."""
    russian_for = {}
    for m in PLAIN.finditer(russian):
        if re.search(r"[А-Яа-яЁё]", m.group(3)):
            russian_for.setdefault(m.group(2).strip().lower(), m.group(3).strip())
    changed = [0]

    def swap(m):
        word, gloss = m.group(2).strip().lower(), m.group(3).strip().lower()
        if gloss != word:
            return m.group(0)
        ru = russian_for.get(word)
        if not ru:
            return m.group(0)
        changed[0] += 1
        return f"{m.group(1)}{ru}"

    return PLAIN.sub(swap, english), changed[0]


def restore_bare(russian, english):
    """Bring back an unmarked parenthetical that now only echoes its word."""
    russian_for = {}
    for m in ECHO.finditer(russian):
        russian_for.setdefault(m.group(2).strip().lower(), m.group(3))

    changed = [0]

    def swap(m):
        word, inner = m.group(2).strip().lower(), m.group(3).strip().lower()
        # only when the parenthetical says nothing the word did not
        if inner != word:
            return m.group(0)
        gloss = russian_for.get(word)
        if not gloss or not re.search(r"[А-Яа-яЁё]", gloss):
            return m.group(0)
        changed[0] += 1
        return f"{m.group(1)}({gloss})"

    return ECHO.sub(swap, english), changed[0]


def _one_page(russian, english):
    """One page of the English document, with its glosses put back."""
    ru_spans, en_spans = _spans(russian), _spans(english)
    if len(ru_spans) != len(en_spans):
        return english, 0
    changed = 0
    out, pos = [], 0
    for (_, rb, rc, _), (_, eb, ec, _) in zip(ru_spans, en_spans):
        out.append(english[pos:eb])
        out.append(russian[rb:rc])
        if russian[rb:rc] != english[eb:ec]:
            changed += 1
        pos = ec
    out.append(english[pos:])
    joined = "".join(out)
    joined, bare = restore_bare(russian, joined)
    joined, italic = restore_italic(russian, joined)
    joined, plain = restore_plain(russian, joined)
    return joined, changed + bare + italic + plain


def restore(russian_parts, english_parts):
    """Put the Russian gloss text back into the English pages.

    Page by page, so the document keeps the pieces it was split into - the
    course separates its pages itself and the app stacks them back.
    """
    if len(russian_parts) != len(english_parts):
        return english_parts, 0
    out, changed = [], 0
    for ru, en in zip(russian_parts, english_parts):
        page, n = _one_page(ru, en)
        out.append(page)
        changed += n
    return out, changed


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
            lesson["htmlEnDark"] = [to_dark(p) for p in fixed]
            lessons += 1
            total += n
    CONTENT.write_text(json.dumps(data, ensure_ascii=False))
    print(f"lessons changed: {lessons} | glosses returned to Russian: {total}")


if __name__ == "__main__":
    main()
