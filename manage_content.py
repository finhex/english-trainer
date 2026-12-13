#!/usr/bin/env python3
"""Human-friendly CLI for managing custom books, docs, lessons, practices, vocab & dictionaries."""
import argparse
import json
import os
import re
import subprocess
import sys

REPO = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(REPO, "app", "assets")
LEVEL_NAMES = {
    1: "A1 · Beginner",
    2: "A2 · Elementary",
    3: "B1 · Intermediate",
    4: "B2 · Upper-Intermediate",
    5: "C1 · Advanced",
    6: "C2 · Proficiency",
}


def slugify(text):
    s = re.sub(r"[^a-z0-9]+", "_", text.strip().lower()).strip("_")
    return s or "item"


def load_json(name, default):
    p = os.path.join(ASSETS, name)
    if not os.path.exists(p):
        return default
    with open(p, "r", encoding="utf-8") as f:
        return json.load(f)


def save_json(name, data):
    p = os.path.join(ASSETS, name)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def next_id(items, base):
    m = base
    for x in items:
        try:
            m = max(m, int(x.get("id", 0)))
        except Exception:
            pass
    return m + 1


def split_vals(s):
    return [x.strip() for x in re.split(r"[\|\n,]+", s or "") if x.strip()]


def main():
    p = argparse.ArgumentParser(prog="manage_content.py")
    sub = p.add_subparsers(dest="entity", required=True)

    # book
    pb = sub.add_parser("book")
    sb = pb.add_subparsers(dest="action", required=True)
    c = sb.add_parser("create")
    c.add_argument("--id", default="")
    c.add_argument("--title", required=True)
    c.add_argument("--title-ru", default="")
    c.add_argument("--subtitle", default="")
    u = sb.add_parser("update")
    u.add_argument("--id", required=True)
    u.add_argument("--title", default=None)
    u.add_argument("--title-ru", default=None)
    u.add_argument("--subtitle", default=None)
    d = sb.add_parser("delete")
    d.add_argument("--id", required=True)

    # chapter
    pc = sub.add_parser("chapter")
    sc = pc.add_subparsers(dest="action", required=True)
    c = sc.add_parser("create")
    c.add_argument("--book", required=True)
    c.add_argument("--part", default="Part I")
    c.add_argument("--title", required=True)
    c.add_argument("--body", default="")
    c.add_argument("--level", type=int, default=3)
    u = sc.add_parser("update")
    u.add_argument("--book", required=True)
    u.add_argument("--chapter", type=int, required=True)
    u.add_argument("--part", default=None)
    u.add_argument("--title", default=None)
    u.add_argument("--body", default=None)
    u.add_argument("--level", type=int, default=None)
    s = sc.add_parser("add-sub")
    s.add_argument("--book", required=True)
    s.add_argument("--chapter", type=int, required=True)
    s.add_argument("--num", default="1.1")
    s.add_argument("--title", required=True)
    s.add_argument("--body", default="")
    d = sc.add_parser("delete")
    d.add_argument("--book", required=True)
    d.add_argument("--chapter", type=int, required=True)

    # doc
    pd = sub.add_parser("doc")
    sd = pd.add_subparsers(dest="action", required=True)
    c = sd.add_parser("create")
    c.add_argument("--part", default="Custom Guides")
    c.add_argument("--num", default="1")
    c.add_argument("--title", required=True)
    c.add_argument("--body", default="")
    u = sd.add_parser("update")
    u.add_argument("--id", type=int, required=True)
    u.add_argument("--part", default=None)
    u.add_argument("--num", default=None)
    u.add_argument("--title", default=None)
    u.add_argument("--body", default=None)
    d = sd.add_parser("delete")
    d.add_argument("--id", type=int, required=True)

    # lesson-group
    plg = sub.add_parser("lesson-group")
    slg = plg.add_subparsers(dest="action", required=True)
    c = slg.add_parser("create")
    c.add_argument("--id", default="")
    c.add_argument("--title", required=True)
    c.add_argument("--title-ru", default="")
    c.add_argument("--description", default="")
    u = slg.add_parser("update")
    u.add_argument("--id", required=True)
    u.add_argument("--title", default=None)
    u.add_argument("--title-ru", default=None)
    u.add_argument("--description", default=None)
    d = slg.add_parser("delete")
    d.add_argument("--id", required=True)

    # lesson
    pl = sub.add_parser("lesson")
    sl = pl.add_subparsers(dest="action", required=True)
    c = sl.add_parser("create")
    c.add_argument("--group", required=True)
    c.add_argument("--title", required=True)
    c.add_argument("--body", default="")
    c.add_argument("--level", type=int, default=2)
    u = sl.add_parser("update")
    u.add_argument("--group", required=True)
    u.add_argument("--lesson", type=int, required=True)
    u.add_argument("--title", default=None)
    u.add_argument("--body", default=None)
    u.add_argument("--level", type=int, default=None)
    d = sl.add_parser("delete")
    d.add_argument("--group", required=True)
    d.add_argument("--lesson", type=int, required=True)

    # practice
    pp = sub.add_parser("practice")
    sp = pp.add_subparsers(dest="action", required=True)
    for act in ("add-mcq", "add-gap", "add-order"):
        a = sp.add_parser(act)
        a.add_argument("--group", required=True)
        a.add_argument("--lesson", type=int, required=True)
        a.add_argument("--prompt", required=True)
        a.add_argument("--answer", required=True)
        a.add_argument("--options", default="")
        a.add_argument("--distractors", default="")
        a.add_argument("--explanation", default="")
    d = sp.add_parser("delete")
    d.add_argument("--group", required=True)
    d.add_argument("--lesson", type=int, required=True)
    d.add_argument("--type", required=True)
    d.add_argument("--index", type=int, required=True)

    # vocab-group
    pvg = sub.add_parser("vocab-group")
    svg = pvg.add_subparsers(dest="action", required=True)
    c = svg.add_parser("create")
    c.add_argument("--id", default="")
    c.add_argument("--title", required=True)
    c.add_argument("--title-ru", default="")
    c.add_argument("--description", default="")
    c.add_argument("--words", default="")
    u = svg.add_parser("update")
    u.add_argument("--id", required=True)
    u.add_argument("--title", default=None)
    u.add_argument("--title-ru", default=None)
    u.add_argument("--description", default=None)
    u.add_argument("--words", default=None)
    d = svg.add_parser("delete")
    d.add_argument("--id", required=True)

    # word
    pw = sub.add_parser("word")
    sw = pw.add_subparsers(dest="action", required=True)
    c = sw.add_parser("create")
    c.add_argument("--word", required=True)
    c.add_argument("--pos", default="noun")
    c.add_argument("--level", type=int, default=3)
    c.add_argument("--ru", default="")
    c.add_argument("--definition", default="")
    c.add_argument("--example", default="")
    d = sw.add_parser("delete")
    d.add_argument("--word", required=True)
    a = sw.add_parser("audit-pos")
    a.add_argument("--write", action="store_true")

    args = p.parse_args()

    if args.entity == "book":
        data = load_json("custom_books.json", {"books": [], "extraDocs": []})
        if args.action == "create":
            bid = args.id.strip() or slugify(args.title)
            data["books"] = [b for b in data["books"] if b["id"] != bid]
            data["books"].append({
                "id": bid, "title": args.title.strip(),
                "titleRu": args.title_ru.strip(), "subtitle": args.subtitle.strip(),
                "isDocs": False, "chapters": []
            })
            save_json("custom_books.json", data)
            print(f"Created book {bid}")
        elif args.action == "update":
            for b in data["books"]:
                if b["id"] == args.id:
                    if args.title is not None: b["title"] = args.title
                    if args.title_ru is not None: b["titleRu"] = args.title_ru
                    if args.subtitle is not None: b["subtitle"] = args.subtitle
            save_json("custom_books.json", data)
            print(f"Updated book {args.id}")
        elif args.action == "delete":
            data["books"] = [b for b in data["books"] if b["id"] != args.id]
            save_json("custom_books.json", data)
            print(f"Deleted book {args.id}")

    elif args.entity == "chapter":
        data = load_json("custom_books.json", {"books": [], "extraDocs": []})
        book = next((b for b in data["books"] if b["id"] == args.book), None)
        if not book:
            sys.exit(f"Book {args.book} not found")
        if args.action == "create":
            all_ch = [c for b in data["books"] for c in b.get("chapters", [])]
            cid = next_id(all_ch, 20000)
            ord_no = len(book["chapters"]) + 1
            lv = max(1, min(6, args.level))
            book["chapters"].append({
                "id": cid, "ord": ord_no, "num": str(ord_no),
                "part": args.part, "title": args.title, "titleRu": "",
                "grammarMd": args.body, "grammarMdRu": "", "uniqueSentences": 0,
                "level": lv, "levelName": LEVEL_NAMES[lv], "section": "grammar", "practices": {}
            })
            save_json("custom_books.json", data)
            print(f"Added chapter #{ord_no} to {args.book}")
        elif args.action == "update":
            for ch in book["chapters"]:
                if int(ch.get("ord", 0)) == args.chapter:
                    if args.part is not None: ch["part"] = args.part
                    if args.title is not None: ch["title"] = args.title
                    if args.body is not None: ch["grammarMd"] = args.body
                    if args.level is not None:
                        lv = max(1, min(6, args.level))
                        ch["level"] = lv
                        ch["levelName"] = LEVEL_NAMES[lv]
            save_json("custom_books.json", data)
            print(f"Updated chapter #{args.chapter}")
        elif args.action == "add-sub":
            for ch in book["chapters"]:
                if int(ch.get("ord", 0)) == args.chapter:
                    ch["grammarMd"] = (ch.get("grammarMd", "").rstrip() + f"\n\n### {args.num} {args.title}\n\n{args.body}\n").lstrip()
            save_json("custom_books.json", data)
            print(f"Appended subchapter {args.num} to {args.book}#{args.chapter}")
        elif args.action == "delete":
            book["chapters"] = [c for c in book["chapters"] if int(c.get("ord", 0)) != args.chapter]
            save_json("custom_books.json", data)
            print(f"Deleted chapter #{args.chapter}")

    elif args.entity == "doc":
        data = load_json("custom_books.json", {"books": [], "extraDocs": []})
        if args.action == "create":
            did = next_id(data["extraDocs"], 30000)
            ord_no = len(data["extraDocs"]) + 1
            data["extraDocs"].append({
                "id": did, "ord": ord_no, "num": args.num,
                "part": args.part, "title": args.title, "titleRu": "",
                "grammarMd": args.body, "grammarMdRu": "", "uniqueSentences": 0,
                "level": 3, "levelName": "B1", "section": "doc", "practices": {}
            })
            save_json("custom_books.json", data)
            print(f"Created custom doc #{did}")
        elif args.action == "update":
            for doc in data["extraDocs"]:
                if int(doc.get("id", 0)) == args.id:
                    if args.part is not None: doc["part"] = args.part
                    if args.num is not None: doc["num"] = args.num
                    if args.title is not None: doc["title"] = args.title
                    if args.body is not None: doc["grammarMd"] = args.body
            save_json("custom_books.json", data)
            print(f"Updated doc #{args.id}")
        elif args.action == "delete":
            data["extraDocs"] = [d for d in data["extraDocs"] if int(d.get("id", 0)) != args.id]
            save_json("custom_books.json", data)
            print(f"Deleted doc #{args.id}")

    elif args.entity == "lesson-group":
        data = load_json("custom_lessons.json", {"groups": []})
        if args.action == "create":
            gid = args.id.strip() or slugify(args.title)
            data["groups"] = [g for g in data["groups"] if g["id"] != gid]
            data["groups"].append({
                "id": gid, "title": args.title, "titleRu": args.title_ru,
                "description": args.description, "lessons": []
            })
            save_json("custom_lessons.json", data)
            print(f"Created lesson group {gid}")
        elif args.action == "update":
            for g in data["groups"]:
                if g["id"] == args.id:
                    if args.title is not None: g["title"] = args.title
                    if args.title_ru is not None: g["titleRu"] = args.title_ru
                    if args.description is not None: g["description"] = args.description
            save_json("custom_lessons.json", data)
            print(f"Updated lesson group {args.id}")
        elif args.action == "delete":
            data["groups"] = [g for g in data["groups"] if g["id"] != args.id]
            save_json("custom_lessons.json", data)
            print(f"Deleted lesson group {args.id}")

    elif args.entity == "lesson":
        data = load_json("custom_lessons.json", {"groups": []})
        grp = next((g for g in data["groups"] if g["id"] == args.group), None)
        if not grp:
            sys.exit(f"Lesson group {args.group} not found")
        if args.action == "create":
            all_ls = [l for g in data["groups"] for l in g.get("lessons", [])]
            lid = next_id(all_ls, 40000)
            ord_no = len(grp["lessons"]) + 1
            lv = max(1, min(6, args.level))
            grp["lessons"].append({
                "id": lid, "ord": ord_no, "courseNo": ord_no, "part": grp["title"],
                "title": args.title, "titleRu": "", "grammarMd": args.body,
                "grammarMdRu": "", "uniqueSentences": 0, "level": lv,
                "levelName": LEVEL_NAMES[lv], "section": "course", "practices": {}
            })
            save_json("custom_lessons.json", data)
            print(f"Created lesson #{ord_no} in {args.group}")
        elif args.action == "update":
            for l in grp["lessons"]:
                if int(l.get("ord", 0)) == args.lesson:
                    if args.title is not None: l["title"] = args.title
                    if args.body is not None: l["grammarMd"] = args.body
                    if args.level is not None:
                        lv = max(1, min(6, args.level))
                        l["level"] = lv
                        l["levelName"] = LEVEL_NAMES[lv]
            save_json("custom_lessons.json", data)
            print(f"Updated lesson #{args.lesson}")
        elif args.action == "delete":
            grp["lessons"] = [l for l in grp["lessons"] if int(l.get("ord", 0)) != args.lesson]
            save_json("custom_lessons.json", data)
            print(f"Deleted lesson #{args.lesson}")

    elif args.entity == "practice":
        data = load_json("custom_lessons.json", {"groups": []})
        grp = next((g for g in data["groups"] if g["id"] == args.group), None)
        if not grp:
            sys.exit(f"Lesson group {args.group} not found")
        ls = next((l for l in grp["lessons"] if int(l.get("ord", 0)) == args.lesson), None)
        if not ls:
            sys.exit(f"Lesson #{args.lesson} not found")
        ls.setdefault("practices", {})
        if args.action == "delete":
            items = ls["practices"].get(args.type, {}).get("items", [])
            if 0 <= args.index < len(items):
                items.pop(args.index)
            save_json("custom_lessons.json", data)
            print(f"Deleted practice item {args.type}[{args.index}]")
        else:
            ptype = {"add-mcq": "multiple_choice", "add-gap": "gap_fill", "add-order": "word_order"}[args.action]
            ls["practices"].setdefault(ptype, {"goal": 10, "pos": "", "items": []})
            ans = args.answer.strip()
            if ptype == "multiple_choice":
                opts = split_vals(args.options)
                if ans not in opts:
                    opts.insert(0, ans)
                item = {
                    "prompt": args.prompt.strip(), "answer": ans, "tokens": [],
                    "distractors": [o for o in opts if o != ans],
                    "options": opts, "explanation": args.explanation.strip()
                }
            elif ptype == "gap_fill":
                item = {
                    "prompt": args.prompt.strip(), "answer": ans, "tokens": [],
                    "distractors": split_vals(args.distractors),
                    "options": [], "explanation": args.explanation.strip()
                }
            else:
                tokens = [t for t in re.sub(r"[.?!]+$", "", ans).split() if t]
                item = {
                    "prompt": args.prompt.strip(), "answer": ans, "tokens": tokens,
                    "distractors": split_vals(args.distractors),
                    "options": [], "explanation": args.explanation.strip()
                }
            ls["practices"][ptype]["items"].append(item)
            save_json("custom_lessons.json", data)
            print(f"Added {ptype} item to {args.group}#{args.lesson}")

    elif args.entity == "vocab-group":
        data = load_json("custom_vocab_groups.json", {"groups": []})
        if args.action == "create":
            gid = args.id.strip() or slugify(args.title)
            data["groups"] = [g for g in data["groups"] if g["id"] != gid]
            data["groups"].append({
                "id": gid, "title": args.title, "titleRu": args.title_ru,
                "description": args.description, "words": split_vals(args.words)
            })
            save_json("custom_vocab_groups.json", data)
            print(f"Created vocab group {gid}")
        elif args.action == "update":
            for g in data["groups"]:
                if g["id"] == args.id:
                    if args.title is not None: g["title"] = args.title
                    if args.title_ru is not None: g["titleRu"] = args.title_ru
                    if args.description is not None: g["description"] = args.description
                    if args.words is not None: g["words"] = split_vals(args.words)
            save_json("custom_vocab_groups.json", data)
            print(f"Updated vocab group {args.id}")
        elif args.action == "delete":
            data["groups"] = [g for g in data["groups"] if g["id"] != args.id]
            save_json("custom_vocab_groups.json", data)
            print(f"Deleted vocab group {args.id}")

    elif args.entity == "word":
        if args.action == "audit-pos":
            cmd = [sys.executable, os.path.join(REPO, "vocab_pipeline", "audit_pos.py")]
            if args.write:
                cmd.append("--write")
            out = subprocess.check_output(cmd, text=True)
            print(out.strip())
            return
        data = load_json("custom_words.json", {"words": []})
        if args.action == "create":
            w = args.word.strip()
            pos = split_vals(args.pos) or ["noun"]
            ru = split_vals(args.ru)
            lv = max(1, min(6, args.level))
            entry = {
                "word": w, "level": lv, "levelName": LEVEL_NAMES[lv],
                "pos": pos, "ru": ru, "simple": args.definition.strip(),
                "myExamples": [args.example.strip()] if args.example.strip() else [],
                "senses": [{
                    "pos": pos[0], "definition": args.definition.strip() or w,
                    "example": args.example.strip(), "ru": ru
                }]
            }
            data["words"] = [x for x in data["words"] if x.get("word", "").lower() != w.lower()]
            data["words"].append(entry)
            save_json("custom_words.json", data)
            print(f"Saved word {w}")
        elif args.action == "delete":
            w = args.word.strip().lower()
            data["words"] = [x for x in data["words"] if x.get("word", "").lower() != w]
            save_json("custom_words.json", data)
            print(f"Deleted custom word {w}")


if __name__ == "__main__":
    main()
