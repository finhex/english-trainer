"""ContentDataStore — reads, edits, reorders, and atomically writes app/assets/*.json."""

from __future__ import annotations

import copy
import json
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .constants import DEFAULT_LEVEL_NAMES, DEFAULT_POS_LIST
from .helpers import (
    _resolve_insert_index,
    atomic_write_json,
    extract_subchapters,
    insert_subchapter_into_md,
    read_json,
    slugify,
)

class ContentDataStore:
    """Complete 3-language (EN/RU/PL) CRUD & ordering manager for all English Trainer JSON assets."""

    def __init__(self, assets_dir: Path) -> None:
        self.assets_dir = assets_dir
        self.content: Dict[str, Any] = {"lessons": []}
        self.docs: Dict[str, Any] = {"lessons": [], "partsRu": {}}
        self.words_data: Dict[str, Any] = {"words": []}
        self.words_pl: Dict[str, List[str]] = {}
        self.practice_pl: Dict[str, str] = {}
        self.parts_ru: Dict[str, str] = {}
        self.parts_pl: Dict[str, str] = {}
        self.custom_books: Dict[str, Any] = {"books": [], "extraDocs": []}
        self.custom_lessons: Dict[str, Any] = {"groups": []}
        self.custom_vocab_groups: Dict[str, Any] = {"groups": []}
        self.custom_words: Dict[str, Any] = {"words": []}
        self.custom_dicts: Dict[str, Any] = {"dictionaries": {}}
        self.studio_prefs: Dict[str, Any] = {
            "editorEnabled": True,
            "disabledLessonIds": [],
            "builtInMeta": {},
            "levelNames": {},
            "history": [],
            "alwaysOnTop": False,
        }
        self.reload()

    def reload(self) -> None:
        a = self.assets_dir
        self.content = read_json(a / "content.json", {"lessons": []})
        if "lessons" not in self.content or not isinstance(self.content["lessons"], list):
            self.content["lessons"] = []

        self.docs = read_json(a / "docs.json", {"lessons": [], "partsRu": {}, "partsPl": {}})
        if "lessons" not in self.docs or not isinstance(self.docs["lessons"], list):
            self.docs["lessons"] = []
        if not isinstance(self.docs.get("partsRu"), dict):
            self.docs["partsRu"] = {}
        if not isinstance(self.docs.get("partsPl"), dict):
            self.docs["partsPl"] = {}

        raw_pru = read_json(a / "parts_ru.json", {})
        self.parts_ru = {str(k): str(v) for k, v in raw_pru.items()} if isinstance(raw_pru, dict) else {}

        raw_ppl_map = read_json(a / "pl" / "parts_pl.json", {})
        self.parts_pl = {str(k): str(v) for k, v in raw_ppl_map.items()} if isinstance(raw_ppl_map, dict) else {}

        self.words_data = read_json(a / "words.json", {"words": []})
        if "words" not in self.words_data or not isinstance(self.words_data["words"], list):
            self.words_data["words"] = []

        raw_wpl = read_json(a / "pl" / "words_pl.json", {})
        self.words_pl = raw_wpl if isinstance(raw_wpl, dict) else {}

        raw_ppl = read_json(a / "pl" / "practice_pl.json", {})
        self.practice_pl = raw_ppl if isinstance(raw_ppl, dict) else {}

        self.custom_books = read_json(a / "custom_books.json", {"books": [], "extraDocs": []})
        self.custom_books.setdefault("books", [])
        self.custom_books.setdefault("extraDocs", [])

        self.custom_lessons = read_json(a / "custom_lessons.json", {"groups": []})
        self.custom_lessons.setdefault("groups", [])

        self.custom_vocab_groups = read_json(a / "custom_vocab_groups.json", {"groups": []})
        self.custom_vocab_groups.setdefault("groups", [])

        self.custom_words = read_json(a / "custom_words.json", {"words": []})
        self.custom_words.setdefault("words", [])

        self.custom_dicts = read_json(a / "custom_dictionaries.json", {"dictionaries": {}})
        if "dictionaries" not in self.custom_dicts:
            if "languages" in self.custom_dicts and isinstance(self.custom_dicts["languages"], dict):
                self.custom_dicts["dictionaries"] = self.custom_dicts.pop("languages")
            else:
                self.custom_dicts["dictionaries"] = {}

        prefs = read_json(a / "studio_prefs.json", {})
        if not isinstance(prefs, dict):
            prefs = {}
        prefs.setdefault("disabledLessonIds", [])
        prefs.setdefault("builtInMeta", {})
        prefs.setdefault("levelNames", {})
        prefs.setdefault("history", [])
        prefs.setdefault("alwaysOnTop", False)
        self.studio_prefs = prefs

    # -- Save helpers ---------------------------------------------------------

    def save_content(self) -> None:
        atomic_write_json(self.assets_dir / "content.json", self.content, indent=None)

    def save_docs(self) -> None:
        atomic_write_json(self.assets_dir / "docs.json", self.docs, indent=None)

    def save_words(self) -> None:
        atomic_write_json(self.assets_dir / "words.json", self.words_data, indent=None)

    def save_words_pl(self) -> None:
        atomic_write_json(self.assets_dir / "pl" / "words_pl.json", self.words_pl, indent=None)

    def save_practice_pl(self) -> None:
        atomic_write_json(self.assets_dir / "pl" / "practice_pl.json", self.practice_pl, indent=None)

    def save_custom_books(self) -> None:
        atomic_write_json(self.assets_dir / "custom_books.json", self.custom_books, indent=2)

    def save_custom_lessons(self) -> None:
        atomic_write_json(self.assets_dir / "custom_lessons.json", self.custom_lessons, indent=2)

    def save_custom_vocab_groups(self) -> None:
        atomic_write_json(self.assets_dir / "custom_vocab_groups.json", self.custom_vocab_groups, indent=2)

    def save_custom_words(self) -> None:
        atomic_write_json(self.assets_dir / "custom_words.json", self.custom_words, indent=2)

    def save_custom_dicts(self) -> None:
        atomic_write_json(self.assets_dir / "custom_dictionaries.json", self.custom_dicts, indent=2)

    def save_prefs(self) -> None:
        atomic_write_json(self.assets_dir / "studio_prefs.json", self.studio_prefs, indent=2)

    def save_parts_ru(self) -> None:
        atomic_write_json(self.assets_dir / "parts_ru.json", self.parts_ru, indent=2)

    def save_parts_pl(self) -> None:
        atomic_write_json(self.assets_dir / "pl" / "parts_pl.json", self.parts_pl, indent=2)

    # -- Part / Section Localization (EN / RU / PL) ---------------------------

    def part_display(self, part_en: str, lang: str, is_doc: bool = False) -> str:
        key = (part_en or "").strip()
        if not key or lang == "en":
            return key
        if lang == "ru":
            if is_doc and self.docs.get("partsRu", {}).get(key):
                return str(self.docs["partsRu"][key])
            return self.parts_ru.get(key) or self.docs.get("partsRu", {}).get(key) or key
        if lang == "pl":
            if is_doc and self.docs.get("partsPl", {}).get(key):
                return str(self.docs["partsPl"][key])
            return self.parts_pl.get(key) or self.docs.get("partsPl", {}).get(key) or key
        return key

    def part_label(self, part_en: str, lang: str, is_doc: bool = False) -> str:
        return self.part_display(part_en, lang, is_doc=is_doc)

    def part_translation_raw(self, part_en: str, lang: str, is_doc: bool = False) -> str:
        key = (part_en or "").strip()
        if not key or lang == "en":
            return key
        if lang == "ru":
            if is_doc:
                return str(self.docs.get("partsRu", {}).get(key) or self.parts_ru.get(key) or "")
            return str(self.parts_ru.get(key) or "")
        if lang == "pl":
            if is_doc:
                return str(self.docs.get("partsPl", {}).get(key) or self.parts_pl.get(key) or "")
            return str(self.parts_pl.get(key) or "")
        return ""

    def set_part_translation(
        self, part_en: str, lang: str, value: str, is_doc: bool = False
    ) -> None:
        key = (part_en or "").strip()
        val = (value or "").strip()
        if not key or lang == "en":
            return
        if lang == "ru":
            if is_doc:
                if val:
                    self.docs.setdefault("partsRu", {})[key] = val
                else:
                    self.docs.setdefault("partsRu", {}).pop(key, None)
                self.save_docs()
            else:
                if val:
                    self.parts_ru[key] = val
                else:
                    self.parts_ru.pop(key, None)
                self.save_parts_ru()
        elif lang == "pl":
            if is_doc:
                if val:
                    self.docs.setdefault("partsPl", {})[key] = val
                else:
                    self.docs.setdefault("partsPl", {}).pop(key, None)
                self.save_docs()
            else:
                if val:
                    self.parts_pl[key] = val
                else:
                    self.parts_pl.pop(key, None)
                self.save_parts_pl()

    def rename_part(
        self,
        old_en: str,
        new_en: str,
        ru_val: Optional[str] = None,
        pl_val: Optional[str] = None,
        is_doc: bool = False,
    ) -> int:
        """Rename a Part/Category across all items and update RU & PL translations."""
        old_k = (old_en or "").strip()
        new_k = (new_en or "").strip()
        if not new_k:
            raise ValueError("Part name (EN) cannot be empty.")
        changed = 0
        items = self.docs["lessons"] if is_doc else self.main_book_chapters()
        if old_k and old_k != new_k:
            for it in items:
                if str(it.get("part", "")).strip() == old_k:
                    it["part"] = new_k
                    changed += 1
            if is_doc:
                pru = self.docs.setdefault("partsRu", {})
                ppl = self.docs.setdefault("partsPl", {})
                if old_k in pru and new_k not in pru:
                    pru[new_k] = pru.pop(old_k)
                if old_k in ppl and new_k not in ppl:
                    ppl[new_k] = ppl.pop(old_k)
            else:
                if old_k in self.parts_ru and new_k not in self.parts_ru:
                    self.parts_ru[new_k] = self.parts_ru.pop(old_k)
                if old_k in self.parts_pl and new_k not in self.parts_pl:
                    self.parts_pl[new_k] = self.parts_pl.pop(old_k)
        if ru_val is not None:
            if is_doc:
                if ru_val.strip():
                    self.docs.setdefault("partsRu", {})[new_k] = ru_val.strip()
                else:
                    self.docs.setdefault("partsRu", {}).pop(new_k, None)
            else:
                if ru_val.strip():
                    self.parts_ru[new_k] = ru_val.strip()
                else:
                    self.parts_ru.pop(new_k, None)
        if pl_val is not None:
            if is_doc:
                if pl_val.strip():
                    self.docs.setdefault("partsPl", {})[new_k] = pl_val.strip()
                else:
                    self.docs.setdefault("partsPl", {}).pop(new_k, None)
            else:
                if pl_val.strip():
                    self.parts_pl[new_k] = pl_val.strip()
                else:
                    self.parts_pl.pop(new_k, None)
        if is_doc:
            self.save_docs()
        else:
            if changed:
                self.save_content()
            self.save_parts_ru()
            self.save_parts_pl()
        return changed

    def all_parts_with_translations(
        self, is_doc: bool = False
    ) -> List[Tuple[str, str, str, int]]:
        items = self.docs["lessons"] if is_doc else self.main_book_chapters()
        counts: Dict[str, int] = {}
        order: List[str] = []
        for it in items:
            p = str(it.get("part", "")).strip()
            if not p:
                continue
            if p not in counts:
                counts[p] = 0
                order.append(p)
            counts[p] += 1
        extra_keys = list((self.docs.get("partsRu") or {}).keys()) + list((self.docs.get("partsPl") or {}).keys()) if is_doc else list(self.parts_ru.keys()) + list(self.parts_pl.keys())
        for k in extra_keys:
            if k not in counts:
                counts[k] = 0
                order.append(k)
        return [
            (
                k,
                self.part_translation_raw(k, "ru", is_doc=is_doc),
                self.part_translation_raw(k, "pl", is_doc=is_doc),
                counts[k],
            )
            for k in order
        ]

    # -- Stats & ID helpers ---------------------------------------------------

    def stats(self) -> Dict[str, int]:
        return {
            "main_book": len(self.main_book_chapters()),
            "docs": len(self.docs["lessons"]),
            "custom_books": len(self.custom_books["books"]),
            "main_lessons": len(self.main_lessons()),
            "custom_lesson_groups": len(self.custom_lessons["groups"]),
            "main_words": len(self.words_data["words"]),
            "custom_words": len(self.custom_words["words"]),
            "vocab_groups": len(self.custom_vocab_groups["groups"]),
            "dicts": len(self.custom_dicts["dictionaries"]),
            "pl_words": len(self.words_pl),
        }

    def next_int_id(self, collections: List[List[Dict[str, Any]]], start: int = 1) -> int:
        mx = start - 1
        for col in collections:
            for item in col:
                try:
                    val = int(item.get("id", 0))
                    if val > mx:
                        mx = val
                except (TypeError, ValueError):
                    pass
        return mx + 1

    def level_label(self, level: int) -> str:
        ln = self.studio_prefs.get("levelNames", {})
        return str(ln.get(str(level), DEFAULT_LEVEL_NAMES.get(level, f"L{level}")))

    def word_pl_translations(self, word_obj: Dict[str, Any]) -> List[str]:
        direct = word_obj.get("pl")
        if isinstance(direct, list) and direct:
            return [str(x).strip() for x in direct if str(x).strip()]
        w = str(word_obj.get("word", "")).strip()
        vals = self.words_pl.get(w) or self.words_pl.get(w.lower()) or []
        if isinstance(vals, list):
            return [str(x).strip() for x in vals if str(x).strip()]
        return []

    # -- Main Book (content.json, section != 'course') ------------------------

    @staticmethod
    def _book_sort_key(ch: Dict[str, Any]) -> Tuple[float, int]:
        cid = int(ch.get("id", 0))
        try:
            bord = float(ch.get("bookOrd", cid))
        except (TypeError, ValueError):
            bord = float(cid)
        return (bord, cid)

    def main_book_chapters(self) -> List[Dict[str, Any]]:
        chs = [x for x in self.content["lessons"] if x.get("section") != "course"]
        chs.sort(key=self._book_sort_key)
        return chs

    def main_book_parts(self) -> List[str]:
        parts: List[str] = []
        seen = set()
        for ch in self.main_book_chapters():
            p = str(ch.get("part", "")).strip()
            if p and p not in seen:
                parts.append(p)
                seen.add(p)
        return parts

    @staticmethod
    def _is_appendix_chapter(ch: Dict[str, Any]) -> bool:
        return bool(re.match(r"^Appendix\s+[A-Z]\.", str(ch.get("title") or "")))

    @staticmethod
    def _rewrite_item_number(
        item: Dict[str, Any],
        old_num: str,
        new_num: str,
        prefix_kind: str = "chapter",
    ) -> None:
        """Update leading title prefix (if present) and ### old.sub Markdown headings when an item's number changes."""
        old_s = str(old_num or "").strip()
        new_s = str(new_num or "").strip()
        if not old_s or not new_s or old_s == new_s:
            return
        esc_old = re.escape(old_s)
        if prefix_kind == "chapter":
            title_pat = re.compile(rf"^(Chapter|Глава|Rozdział)\s+{esc_old}\.(\s*)")
            for tk in ("title", "titleRu", "titlePl"):
                val = str(item.get(tk) or "")
                if val and title_pat.match(val):
                    item[tk] = title_pat.sub(rf"\g<1> {new_s}.\2", val, count=1)
        elif prefix_kind == "lesson":
            title_pat = re.compile(rf"^(Lesson|Урок|Lekcja)\s+{esc_old}\.(\s*)")
            for tk in ("title", "titleRu", "titlePl"):
                val = str(item.get(tk) or "")
                if val and title_pat.match(val):
                    item[tk] = title_pat.sub(rf"\g<1> {new_s}.\2", val, count=1)

        # Update Markdown subchapter headings like "### 324.1 ..." -> "### 325.1 ..."
        sub_pat = re.compile(rf"^(#{{2,5}}\s+){esc_old}\.(\d+)", re.MULTILINE)
        for mk in ("grammarMd", "grammarMdRu", "grammarMdPl"):
            md = str(item.get(mk) or "")
            if md and sub_pat.search(md):
                item[mk] = sub_pat.sub(rf"\g<1>{new_s}.\2", md)

    def _renumber_main_book_chapters(self, ordered_chapters: List[Dict[str, Any]]) -> None:
        """
        Keep Main Book chapters strictly sequential (1..N) and Appendices sequential (A..Z)
        after any insert, reposition, move Up/Down, Pos #, or delete.
        """
        regular = [c for c in ordered_chapters if not self._is_appendix_chapter(c)]
        appendices = [c for c in ordered_chapters if self._is_appendix_chapter(c)]

        for idx, ch in enumerate(regular, 1):
            old_num = self.chapter_display_num(ch)
            new_num = str(idx)
            ch["bookOrd"] = float(idx)
            ch["num"] = new_num
            if old_num != new_num:
                self._rewrite_item_number(ch, old_num, new_num, prefix_kind="chapter")

        base = len(regular)
        for j, app in enumerate(appendices, 1):
            app["bookOrd"] = float(base + j)
            if j <= 26:
                new_letter = chr(ord("A") + j - 1)
                m = re.match(r"^Appendix\s+([A-Z])\.", str(app.get("title") or ""))
                if m and m.group(1) != new_letter:
                    old_letter = m.group(1)
                    for tk in ("title", "titleRu", "titlePl"):
                        val = str(app.get(tk) or "")
                        if val:
                            app[tk] = re.sub(
                                rf"^(Appendix|Приложение|Dodatek)\s+{re.escape(old_letter)}\.",
                                rf"\g<1> {new_letter}.",
                                val,
                                count=1,
                            )

    def _apply_book_order_list(self, ordered_chapters: List[Dict[str, Any]]) -> None:
        """Assign clean monotonic bookOrd and sequential chapter numbers across ordered_chapters."""
        self._renumber_main_book_chapters(ordered_chapters)

    def _compute_book_ord(
        self, ordered_without_self: List[Dict[str, Any]], position: str
    ) -> Tuple[float, bool]:
        """Compute a bookOrd for insertion; returns (bookOrd, needs_rebalance)."""
        if not ordered_without_self:
            return 1.0, False
        idx = _resolve_insert_index(ordered_without_self, position, id_key="id")
        if idx <= 0:
            first_ord = self._book_sort_key(ordered_without_self[0])[0]
            return first_ord - 1.0, False
        if idx >= len(ordered_without_self):
            last_ord = self._book_sort_key(ordered_without_self[-1])[0]
            return last_ord + 1.0, False
        prev_ord = self._book_sort_key(ordered_without_self[idx - 1])[0]
        next_ord = self._book_sort_key(ordered_without_self[idx])[0]
        if next_ord - prev_ord > 1e-4:
            return round((prev_ord + next_ord) / 2.0, 4), False
        return prev_ord, True

    def chapter_display_num(self, ch: Dict[str, Any]) -> str:
        title = str(ch.get("title") or "")
        m = re.match(r"^Appendix\s+([A-Z])\.", title)
        if m:
            return f"App {m.group(1)}"
        n = str(ch.get("num") or "").strip()
        if n:
            return n
        cm = re.match(r"^(?:Chapter|Глава|Rozdział)\s+(\d+)\.", title)
        if cm:
            return cm.group(1)
        return str(ch.get("id", ""))

    def next_main_book_num(self) -> str:
        regular = [c for c in self.main_book_chapters() if not self._is_appendix_chapter(c)]
        return str(len(regular) + 1)

    def preview_main_book_num(
        self,
        chapter_id: Optional[int],
        insert_position: str = "keep",
        title: str = "",
    ) -> str:
        """Compute the exact sequential chapter number (or App letter) a chapter will receive on save."""
        ordered = list(self.main_book_chapters())
        is_app = bool(re.match(r"^Appendix\s+[A-Z]\.", title.strip()))
        if chapter_id is not None:
            existing = next((c for c in ordered if c.get("id") == chapter_id), None)
            if existing is not None:
                if not title.strip():
                    is_app = self._is_appendix_chapter(existing)
                if insert_position and insert_position != "keep":
                    others = [c for c in ordered if c.get("id") != chapter_id]
                    idx = _resolve_insert_index(others, insert_position, id_key="id")
                    others.insert(idx, existing)
                    ordered = others
                if is_app:
                    apps = [c for c in ordered if self._is_appendix_chapter(c) or c.get("id") == chapter_id]
                    pos_j = next((j for j, c in enumerate(apps, 1) if c.get("id") == chapter_id), len(apps))
                    return f"App {chr(ord('A') + pos_j - 1)}" if pos_j <= 26 else f"App {pos_j}"
                regs = [c for c in ordered if not self._is_appendix_chapter(c) or c.get("id") == chapter_id]
                pos_i = next((i for i, c in enumerate(regs, 1) if c.get("id") == chapter_id), len(regs))
                return str(pos_i)

        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(ordered, pos, id_key="id")
        if pos == "end" and not is_app:
            idx = next((i for i, c in enumerate(ordered) if self._is_appendix_chapter(c)), len(ordered))
        sentinel: Dict[str, Any] = {"id": -999999, "title": title.strip()}
        ordered.insert(idx, sentinel)
        if is_app:
            apps = [c for c in ordered if self._is_appendix_chapter(c) or c is sentinel]
            pos_j = next((j for j, c in enumerate(apps, 1) if c is sentinel), len(apps))
            return f"App {chr(ord('A') + pos_j - 1)}" if pos_j <= 26 else f"App {pos_j}"
        regs = [c for c in ordered if not self._is_appendix_chapter(c) or c is sentinel]
        pos_i = next((i for i, c in enumerate(regs, 1) if c is sentinel), len(regs))
        return str(pos_i)

    def upsert_main_book_chapter(
        self,
        chapter_id: Optional[int],
        part: str,
        title: str,
        title_ru: str,
        grammar_md: str,
        grammar_md_ru: str,
        level: int = 1,
        title_pl: str = "",
        grammar_md_pl: str = "",
        insert_position: str = "keep",
        num: str = "",
    ) -> Dict[str, Any]:
        if chapter_id is not None:
            for item in self.content["lessons"]:
                if item.get("id") == chapter_id and item.get("section") != "course":
                    item["part"] = part.strip() or "Custom Section"
                    item["title"] = title.strip()
                    item["titleRu"] = title_ru.strip()
                    item["titlePl"] = title_pl.strip()
                    item["grammarMd"] = grammar_md
                    item["grammarMdRu"] = grammar_md_ru
                    item["grammarMdPl"] = grammar_md_pl
                    item["level"] = int(level)
                    item["levelName"] = self.level_label(int(level))
                    item.pop("htmlLight", None)
                    item.pop("htmlDark", None)
                    item.pop("htmlEnLight", None)
                    item.pop("htmlEnDark", None)
                    ordered = self.main_book_chapters()
                    if insert_position and insert_position != "keep":
                        others = [c for c in ordered if c.get("id") != chapter_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, item)
                        ordered = others
                    self._renumber_main_book_chapters(ordered)
                    self.save_content()
                    return item

        existing_book = self.main_book_chapters()
        new_id = self.next_int_id([self.content["lessons"]], start=1000)
        new_ord = max([int(x.get("ord", 0)) for x in existing_book] or [0]) + 1
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(existing_book, pos, id_key="id")
        # If adding at end of Main Book (non-appendix), insert before Appendices unless user explicitly chose after an Appendix
        if pos == "end" and not re.match(r"^Appendix\s+[A-Z]\.", title.strip()):
            first_app = next((i for i, c in enumerate(existing_book) if self._is_appendix_chapter(c)), len(existing_book))
            idx = first_app
        has_title_prefix = bool(re.match(r"^(?:Chapter|Глава|Rozdział)\s+\d+\.", title.strip()))
        # If the user's title already carries "Chapter N.", leave num blank so renumber aligns it to the target slot;
        # otherwise seed num to the target slot so unrelated numbers in new markdown aren't touched.
        reg_before = sum(1 for c in existing_book[:idx] if not self._is_appendix_chapter(c))
        init_num = "" if has_title_prefix else str(reg_before + 1)
        entry: Dict[str, Any] = {
            "id": new_id,
            "num": init_num,
            "ord": new_ord,
            "bookOrd": float(reg_before + 1),
            "part": part.strip() or "Custom Chapters",
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "grammarMd": grammar_md,
            "grammarMdRu": grammar_md_ru,
            "grammarMdPl": grammar_md_pl,
            "uniqueSentences": 0,
            "level": int(level),
            "levelName": self.level_label(int(level)),
            "section": "other",
            "practices": {},
        }
        self.content["lessons"].append(entry)
        existing_book.insert(idx, entry)
        self._renumber_main_book_chapters(existing_book)
        self.save_content()
        return entry

    def move_main_book_chapter(self, chapter_id: int, delta: int) -> bool:
        ordered = self.main_book_chapters()
        idx = next((i for i, c in enumerate(ordered) if int(c.get("id", -1)) == chapter_id), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(ordered):
            return False
        ordered[idx], ordered[new_idx] = ordered[new_idx], ordered[idx]
        self._renumber_main_book_chapters(ordered)
        self.save_content()
        return True

    def set_main_book_chapter_position(self, chapter_id: int, pos_1based: int) -> bool:
        ordered = self.main_book_chapters()
        idx = next((i for i, c in enumerate(ordered) if int(c.get("id", -1)) == chapter_id), -1)
        if idx < 0:
            return False
        target = max(0, min(len(ordered) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = ordered.pop(idx)
        ordered.insert(target, item)
        self._renumber_main_book_chapters(ordered)
        self.save_content()
        return True

    def delete_main_book_chapter(self, chapter_id: int) -> bool:
        before = len(self.content["lessons"])
        self.content["lessons"] = [
            x for x in self.content["lessons"]
            if not (x.get("id") == chapter_id and x.get("section") != "course")
        ]
        if len(self.content["lessons"]) != before:
            self._renumber_main_book_chapters(self.main_book_chapters())
            self.save_content()
            return True
        return False

    # -- Docs & Guides (docs.json) --------------------------------------------

    def doc_parts(self) -> List[str]:
        parts: List[str] = []
        seen = set()
        for d in self.docs["lessons"]:
            p = str(d.get("part", "")).strip()
            if p and p not in seen:
                parts.append(p)
                seen.add(p)
        return parts

    def _renumber_docs(self) -> None:
        """
        Keep global doc ord monotonic (1..N) AND renumber each Guide (part) sequentially:
          - Numeric docs in a Guide: 0..K if the Guide uses a 0 intro, else 1..K
          - Letter-prefixed appendix docs in a Guide (e.g. A1..A20): A1..AM
          - Updates ### {old}.{sub} Markdown headings whenever a doc's number changes.
        """
        by_part: Dict[str, List[Dict[str, Any]]] = {}
        for i, d in enumerate(self.docs["lessons"], 1):
            d["ord"] = i
            p = str(d.get("part") or "").strip()
            by_part.setdefault(p, []).append(d)

        for _part, group in by_part.items():
            numeric_docs: List[Dict[str, Any]] = []
            alpha_groups: Dict[str, List[Dict[str, Any]]] = {}
            for d in group:
                raw_n = str(d.get("num") or "").strip()
                m_alpha = re.match(r"^([A-Za-z]+)(\d*)$", raw_n)
                if m_alpha:
                    prefix = m_alpha.group(1).upper()
                    alpha_groups.setdefault(prefix, []).append(d)
                else:
                    numeric_docs.append(d)

            has_zero = any(str(d.get("num") or "").strip() == "0" for d in numeric_docs)
            start_at = 0 if has_zero else 1
            for offset, d in enumerate(numeric_docs):
                old_num = str(d.get("num") or "").strip()
                new_num = str(start_at + offset)
                d["num"] = new_num
                if old_num and old_num != new_num:
                    self._rewrite_item_number(d, old_num, new_num, prefix_kind="doc")

            for prefix, a_docs in alpha_groups.items():
                for idx, d in enumerate(a_docs, 1):
                    old_num = str(d.get("num") or "").strip()
                    new_num = f"{prefix}{idx}"
                    d["num"] = new_num
                    if old_num and old_num != new_num:
                        self._rewrite_item_number(d, old_num, new_num, prefix_kind="doc")

    def preview_doc_num(
        self,
        doc_id: Optional[int],
        part: str,
        insert_position: str = "keep",
        raw_num: str = "",
    ) -> str:
        """Compute the exact sequential Doc number (e.g. 4 or A3) within its Guide on save."""
        clean_part = part.strip() or ("Guides" if doc_id is not None else "Custom Guides")
        docs = [dict(d) for d in self.docs["lessons"]]
        raw_s = raw_num.strip()
        is_alpha = bool(re.match(r"^([A-Za-z]+)(\d*)$", raw_s))
        alpha_prefix = re.match(r"^([A-Za-z]+)", raw_s).group(1).upper() if is_alpha else ""

        target: Dict[str, Any]
        if doc_id is not None:
            existing = next((d for d in docs if d.get("id") == doc_id), None)
            if existing is not None:
                existing["part"] = clean_part
                existing["num"] = f"{alpha_prefix}1" if is_alpha else ""
                if insert_position and insert_position != "keep":
                    others = [d for d in docs if d.get("id") != doc_id]
                    idx = _resolve_insert_index(others, insert_position, id_key="id")
                    others.insert(idx, existing)
                    docs = others
                target = existing
            else:
                target = {"id": -999999, "part": clean_part, "num": f"{alpha_prefix}1" if is_alpha else ""}
                docs.append(target)
        else:
            target = {"id": -999999, "part": clean_part, "num": f"{alpha_prefix}1" if is_alpha else ""}
            pos = "end" if (not insert_position or insert_position == "keep") else insert_position
            idx = _resolve_insert_index(docs, pos, id_key="id")
            docs.insert(idx, target)

        group = [d for d in docs if str(d.get("part") or "").strip() == clean_part]
        if is_alpha:
            a_docs = [
                d for d in group
                if re.match(rf"^{re.escape(alpha_prefix)}\d*$", str(d.get("num") or "").strip(), re.I)
            ]
            pos_i = next((i for i, d in enumerate(a_docs, 1) if d is target), len(a_docs))
            return f"{alpha_prefix}{pos_i}"
        numeric_docs = [
            d for d in group
            if not re.match(r"^[A-Za-z]+\d*$", str(d.get("num") or "").strip())
        ]
        has_zero = any(str(d.get("num") or "").strip() == "0" for d in numeric_docs)
        start_at = 0 if has_zero else 1
        pos_i = next((offset for offset, d in enumerate(numeric_docs) if d is target), len(numeric_docs) - 1)
        return str(start_at + pos_i)

    def upsert_doc(
        self,
        doc_id: Optional[int],
        part: str,
        num: str,
        title: str,
        title_ru: str,
        grammar_md: str,
        grammar_md_ru: str,
        level: int = 1,
        title_pl: str = "",
        grammar_md_pl: str = "",
        insert_position: str = "keep",
    ) -> Dict[str, Any]:
        raw_num = num.strip()
        want_alpha = bool(re.match(r"^[A-Za-z]+\d*$", raw_num))
        if doc_id is not None:
            for i, item in enumerate(self.docs["lessons"]):
                if item.get("id") == doc_id:
                    item["part"] = part.strip() or "Guides"
                    old_is_alpha = bool(re.match(r"^[A-Za-z]+\d*$", str(item.get("num") or "").strip()))
                    # Only switch num kind when toggling between alpha appendix (A1..) and numeric;
                    # otherwise keep old num so _renumber_docs can rewrite ### old.sub headings cleanly!
                    if want_alpha:
                        if not old_is_alpha or raw_num[0].upper() != str(item.get("num") or "")[:1].upper():
                            item["num"] = raw_num.upper()
                    elif old_is_alpha:
                        item["num"] = ""
                    item["title"] = title.strip()
                    item["titleRu"] = title_ru.strip()
                    item["titlePl"] = title_pl.strip()
                    item["grammarMd"] = grammar_md
                    item["grammarMdRu"] = grammar_md_ru
                    item["grammarMdPl"] = grammar_md_pl
                    item["level"] = int(level)
                    item["levelName"] = self.level_label(int(level))
                    item.pop("htmlLight", None)
                    item.pop("htmlDark", None)
                    item.pop("htmlEnLight", None)
                    item.pop("htmlEnDark", None)
                    if insert_position and insert_position != "keep":
                        others = [x for x in self.docs["lessons"] if x.get("id") != doc_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, item)
                        self.docs["lessons"] = others
                    self._renumber_docs()
                    self.save_docs()
                    return item

        new_id = self.next_int_id([self.docs["lessons"]], start=10000)
        new_ord = len(self.docs["lessons"]) + 1
        entry: Dict[str, Any] = {
            "id": new_id,
            "ord": new_ord,
            "part": part.strip() or "Custom Guides",
            "num": raw_num.upper() if want_alpha else "",
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "grammarMd": grammar_md,
            "grammarMdRu": grammar_md_ru,
            "grammarMdPl": grammar_md_pl,
            "uniqueSentences": 0,
            "level": int(level),
            "levelName": self.level_label(int(level)),
            "section": "doc",
        }
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(self.docs["lessons"], pos, id_key="id")
        self.docs["lessons"].insert(idx, entry)
        self._renumber_docs()
        self.save_docs()
        return entry

    def move_doc(self, doc_id: int, delta: int) -> bool:
        docs = self.docs["lessons"]
        idx = next((i for i, d in enumerate(docs) if int(d.get("id", -1)) == doc_id), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(docs):
            return False
        docs[idx], docs[new_idx] = docs[new_idx], docs[idx]
        self._renumber_docs()
        self.save_docs()
        return True

    def set_doc_position(self, doc_id: int, pos_1based: int) -> bool:
        docs = self.docs["lessons"]
        idx = next((i for i, d in enumerate(docs) if int(d.get("id", -1)) == doc_id), -1)
        if idx < 0:
            return False
        target = max(0, min(len(docs) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = docs.pop(idx)
        docs.insert(target, item)
        self._renumber_docs()
        self.save_docs()
        return True

    def delete_doc(self, doc_id: int) -> bool:
        before = len(self.docs["lessons"])
        self.docs["lessons"] = [x for x in self.docs["lessons"] if x.get("id") != doc_id]
        if len(self.docs["lessons"]) != before:
            self._renumber_docs()
            self.save_docs()
            return True
        return False

    # -- Custom Books (custom_books.json) -------------------------------------

    def upsert_custom_book(
        self,
        book_id: Optional[str],
        title: str,
        title_ru: str,
        subtitle: str,
        title_pl: str = "",
        subtitle_ru: str = "",
        subtitle_pl: str = "",
    ) -> Dict[str, Any]:
        if book_id:
            for b in self.custom_books["books"]:
                if b.get("id") == book_id:
                    b["title"] = title.strip()
                    b["titleRu"] = title_ru.strip()
                    b["titlePl"] = title_pl.strip()
                    b["subtitle"] = subtitle.strip()
                    b["subtitleRu"] = subtitle_ru.strip()
                    b["subtitlePl"] = subtitle_pl.strip()
                    self.save_custom_books()
                    return b
        existing_ids = {b.get("id") for b in self.custom_books["books"]}
        base = slugify(title or title_ru or title_pl, "book")
        new_id = base
        idx = 2
        while new_id in existing_ids:
            new_id = f"{base}_{idx}"
            idx += 1
        book: Dict[str, Any] = {
            "id": new_id,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "subtitle": subtitle.strip(),
            "subtitleRu": subtitle_ru.strip(),
            "subtitlePl": subtitle_pl.strip(),
            "isDocs": False,
            "chapters": [],
        }
        self.custom_books["books"].append(book)
        self.save_custom_books()
        return book

    def delete_custom_book(self, book_id: str) -> bool:
        before = len(self.custom_books["books"])
        self.custom_books["books"] = [b for b in self.custom_books["books"] if b.get("id") != book_id]
        if len(self.custom_books["books"]) != before:
            cur_ord = [k for k in self.studio_prefs.get("bookOrder", []) if k != book_id]
            if cur_ord:
                self.studio_prefs["bookOrder"] = cur_ord
                self.save_prefs()
            self.save_custom_books()
            return True
        return False

    @staticmethod
    def _ui_key_to_book_id(key: str) -> str:
        if key == "__main_book__":
            return "main_book"
        if key == "__docs__":
            return "docs_book"
        return str(key)

    @staticmethod
    def _book_id_to_ui_key(bid: str) -> str:
        if bid == "main_book":
            return "__main_book__"
        if bid == "docs_book":
            return "__docs__"
        return str(bid)

    def ordered_book_keys(self) -> List[str]:
        """Return UI keys ('__main_book__', '__docs__', and custom book IDs) in saved display order."""
        natural = ["main_book", "docs_book"] + [str(b["id"]) for b in self.custom_books["books"]]
        saved = [str(x) for x in self.studio_prefs.get("bookOrder", []) if str(x) in natural]
        ordered = list(saved)
        for bid in natural:
            if bid not in ordered:
                ordered.append(bid)
        return [self._book_id_to_ui_key(bid) for bid in ordered]

    def _save_book_order_keys(self, ui_keys: List[str]) -> None:
        book_ids = [self._ui_key_to_book_id(k) for k in ui_keys]
        self.studio_prefs["bookOrder"] = book_ids
        self.save_prefs()
        by_id = {str(b["id"]): b for b in self.custom_books["books"]}
        new_custom = [by_id[bid] for bid in book_ids if bid in by_id]
        for b in self.custom_books["books"]:
            if b not in new_custom:
                new_custom.append(b)
        self.custom_books["books"] = new_custom
        self.save_custom_books()

    def move_book_in_order(self, ui_key: str, delta: int) -> bool:
        keys = self.ordered_book_keys()
        if ui_key not in keys:
            return False
        idx = keys.index(ui_key)
        new_idx = idx + delta
        if new_idx < 0 or new_idx >= len(keys):
            return False
        keys[idx], keys[new_idx] = keys[new_idx], keys[idx]
        self._save_book_order_keys(keys)
        return True

    def set_book_position(self, ui_key: str, pos_1based: int) -> bool:
        keys = self.ordered_book_keys()
        if ui_key not in keys:
            return False
        idx = keys.index(ui_key)
        target = max(0, min(len(keys) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = keys.pop(idx)
        keys.insert(target, item)
        self._save_book_order_keys(keys)
        return True

    def item_part_label(self, item: Dict[str, Any], lang: str = "en") -> str:
        raw = str(item.get("part", "")).strip()
        if lang == "ru":
            ru = str(item.get("partRu", "")).strip()
            if ru:
                return ru
        elif lang == "pl":
            pl = str(item.get("partPl", "")).strip()
            if pl:
                return pl
        return self.part_label(raw, lang)

    def upsert_custom_book_chapter(
        self,
        book_id: str,
        chapter_id: Optional[int],
        part: str,
        title: str,
        title_ru: str,
        grammar_md: str,
        grammar_md_ru: str,
        title_pl: str = "",
        grammar_md_pl: str = "",
        level: int = 1,
        insert_position: str = "keep",
        part_ru: str = "",
        part_pl: str = "",
    ) -> Dict[str, Any]:
        book = next((b for b in self.custom_books["books"] if b.get("id") == book_id), None)
        if book is None:
            raise ValueError(f"Book not found: {book_id}")
        chapters: List[Dict[str, Any]] = book.setdefault("chapters", [])
        clean_part = part.strip() or "Chapter"
        clean_part_ru = part_ru.strip()
        clean_part_pl = part_pl.strip()
        if clean_part and clean_part_ru and self.parts_ru.get(clean_part) != clean_part_ru:
            self.parts_ru[clean_part] = clean_part_ru
            self.save_parts_ru()
        if clean_part and clean_part_pl and self.parts_pl.get(clean_part) != clean_part_pl:
            self.parts_pl[clean_part] = clean_part_pl
            self.save_parts_pl()
        if chapter_id is not None:
            for ch in chapters:
                if ch.get("id") == chapter_id:
                    ch["part"] = clean_part
                    if clean_part_ru:
                        ch["partRu"] = clean_part_ru
                    if clean_part_pl:
                        ch["partPl"] = clean_part_pl
                    ch["title"] = title.strip()
                    ch["titleRu"] = title_ru.strip()
                    ch["titlePl"] = title_pl.strip()
                    ch["grammarMd"] = grammar_md
                    ch["grammarMdRu"] = grammar_md_ru
                    ch["grammarMdPl"] = grammar_md_pl
                    ch["level"] = int(level)
                    ch["levelName"] = self.level_label(int(level))
                    if insert_position and insert_position != "keep":
                        others = [c for c in chapters if c.get("id") != chapter_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, ch)
                        book["chapters"] = others
                    self._renumber_custom_book_chapters(book["chapters"])
                    self.save_custom_books()
                    return ch
        all_ch_lists = [b.get("chapters", []) for b in self.custom_books["books"]]
        new_id = self.next_int_id(all_ch_lists, start=50000)
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(chapters, pos, id_key="id")
        ch = {
            "id": new_id,
            "ord": idx + 1,
            "bookOrd": float(idx + 1),
            "num": str(idx + 1),
            "part": clean_part,
            "partRu": clean_part_ru,
            "partPl": clean_part_pl,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "grammarMd": grammar_md,
            "grammarMdRu": grammar_md_ru,
            "grammarMdPl": grammar_md_pl,
            "uniqueSentences": 0,
            "level": int(level),
            "levelName": self.level_label(int(level)),
            "section": "custom_book",
            "practices": {},
        }
        chapters.insert(idx, ch)
        self._renumber_custom_book_chapters(chapters)
        self.save_custom_books()
        return ch

    def _renumber_custom_book_chapters(self, chapters: List[Dict[str, Any]]) -> None:
        for i, c in enumerate(chapters, 1):
            old_num = str(c.get("num") or c.get("ord") or "").strip()
            new_num = str(i)
            c["ord"] = i
            c["bookOrd"] = float(i)
            c["num"] = new_num
            if old_num and old_num != new_num:
                self._rewrite_item_number(c, old_num, new_num, prefix_kind="chapter")

    def move_custom_book_chapter(self, book_id: str, chapter_id: int, delta: int) -> bool:
        book = next((b for b in self.custom_books["books"] if b.get("id") == book_id), None)
        if not book:
            return False
        chapters = book.get("chapters", [])
        idx = next((i for i, c in enumerate(chapters) if int(c.get("id", -1)) == chapter_id), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(chapters):
            return False
        chapters[idx], chapters[new_idx] = chapters[new_idx], chapters[idx]
        self._renumber_custom_book_chapters(chapters)
        self.save_custom_books()
        return True

    def set_custom_book_chapter_position(self, book_id: str, chapter_id: int, pos_1based: int) -> bool:
        book = next((b for b in self.custom_books["books"] if b.get("id") == book_id), None)
        if not book:
            return False
        chapters = book.get("chapters", [])
        idx = next((i for i, c in enumerate(chapters) if int(c.get("id", -1)) == chapter_id), -1)
        if idx < 0:
            return False
        target = max(0, min(len(chapters) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = chapters.pop(idx)
        chapters.insert(target, item)
        self._renumber_custom_book_chapters(chapters)
        self.save_custom_books()
        return True

    def delete_custom_book_chapter(self, book_id: str, chapter_id: int) -> bool:
        book = next((b for b in self.custom_books["books"] if b.get("id") == book_id), None)
        if not book:
            return False
        before = len(book.get("chapters", []))
        book["chapters"] = [c for c in book.get("chapters", []) if c.get("id") != chapter_id]
        if len(book["chapters"]) != before:
            self._renumber_custom_book_chapters(book["chapters"])
            self.save_custom_books()
            return True
        return False

    # -- Main Lessons (content.json, section == 'course') ---------------------

    def main_lessons(self) -> List[Dict[str, Any]]:
        ls = [x for x in self.content["lessons"] if x.get("section") == "course"]
        ls.sort(key=lambda x: (int(x.get("courseNo") or x.get("ord") or 0), int(x.get("id", 0))))
        return ls

    def _renumber_main_lessons(self, ordered_course: List[Dict[str, Any]]) -> None:
        for i, l in enumerate(ordered_course, 1):
            old_num = str(l.get("courseNo") or l.get("num") or l.get("ord") or "").strip()
            new_num = str(i)
            l["courseNo"] = i
            l["ord"] = i
            l["num"] = new_num
            if old_num and old_num != new_num:
                self._rewrite_item_number(l, old_num, new_num, prefix_kind="lesson")

    def is_lesson_disabled(self, lesson_id: int) -> bool:
        disabled = self.studio_prefs.get("disabledLessonIds", [])
        return int(lesson_id) in [int(x) for x in disabled if str(x).isdigit()]

    def set_lesson_disabled(self, lesson_id: int, disabled: bool) -> None:
        cur = {int(x) for x in self.studio_prefs.get("disabledLessonIds", []) if str(x).isdigit()}
        if disabled:
            cur.add(int(lesson_id))
        else:
            cur.discard(int(lesson_id))
        self.studio_prefs["disabledLessonIds"] = sorted(cur)
        self.save_prefs()

    def flatten_practices(self, practices_obj: Any) -> List[Dict[str, Any]]:
        """Convert Lesson.practices dict {type: {goal, pos, items}} into flat editable list."""
        out: List[Dict[str, Any]] = []
        if isinstance(practices_obj, dict):
            for ptype, block in practices_obj.items():
                block_pos = str(block.get("pos", "")).strip() if isinstance(block, dict) else ""
                items = block.get("items", []) if isinstance(block, dict) else (block if isinstance(block, list) else [])
                for it in items:
                    if isinstance(it, dict):
                        cp = copy.deepcopy(it)
                        cp.setdefault("type", ptype)
                        if block_pos and not cp.get("pos"):
                            cp["pos"] = block_pos
                        if not cp.get("promptPl") and cp.get("prompt") in self.practice_pl:
                            cp["promptPl"] = self.practice_pl[cp["prompt"]]
                        out.append(cp)
        elif isinstance(practices_obj, list):
            for it in practices_obj:
                if isinstance(it, dict):
                    cp = copy.deepcopy(it)
                    if not cp.get("promptPl") and cp.get("prompt") in self.practice_pl:
                        cp["promptPl"] = self.practice_pl[cp["prompt"]]
                    out.append(cp)
        return out

    def pack_practices(self, flat_items: List[Dict[str, Any]]) -> Dict[str, Any]:
        """Pack flat list of practice items back into Flutter's {type: {goal, pos, items}} schema."""
        grouped: Dict[str, List[Dict[str, Any]]] = {}
        block_pos: Dict[str, str] = {}
        pl_dirty = False
        for it in flat_items:
            ptype = str(it.get("type") or "multiple_choice").strip()
            clean = copy.deepcopy(it)
            item_pos = str(clean.pop("pos", "") or "").strip()
            if ptype == "word_type" and item_pos and ptype not in block_pos:
                block_pos[ptype] = item_pos
            clean["type"] = ptype
            clean["prompt"] = str(clean.get("prompt") or "")
            clean["promptRu"] = str(clean.get("promptRu") or "").strip()
            clean["promptPl"] = str(clean.get("promptPl") or "").strip()
            clean["answer"] = str(clean.get("answer") or "")
            raw_answers = [str(x).strip() for x in (clean.get("answers") or []) if str(x).strip()]
            clean["tokens"] = [str(x) for x in (clean.get("tokens") or []) if str(x).strip()]
            clean["distractors"] = [str(x) for x in (clean.get("distractors") or []) if str(x).strip()]
            clean["options"] = [str(x) for x in (clean.get("options") or []) if str(x).strip()]
            clean["explanation"] = str(clean.get("explanation") or "")
            clean["explanationRu"] = str(clean.get("explanationRu") or "").strip()
            clean["explanationPl"] = str(clean.get("explanationPl") or "").strip()
            if raw_answers:
                # Deduplicate preserving order
                dedup_a: List[str] = []
                for a in raw_answers:
                    if a not in dedup_a:
                        dedup_a.append(a)
                clean["answers"] = dedup_a
                if not clean["answer"] or ptype == "multi_select":
                    clean["answer"] = ", ".join(dedup_a)
            else:
                clean.pop("answers", None)
            if clean["prompt"] and clean["promptPl"]:
                if self.practice_pl.get(clean["prompt"]) != clean["promptPl"]:
                    self.practice_pl[clean["prompt"]] = clean["promptPl"]
                    pl_dirty = True
            if ptype == "word_order" and not clean["tokens"] and clean["answer"]:
                clean["tokens"] = clean["answer"].split()
            if ptype == "sentence":
                slots = clean.get("slots")
                rows = clean.get("rows")
                if not isinstance(slots, list) or not slots:
                    toks = clean["tokens"] or clean["answer"].split()
                    slots = [[t] for t in toks]
                    clean["slots"] = slots
                    clean["tokens"] = toks
                if not isinstance(rows, list) or not rows:
                    dists = list(clean["distractors"])
                    built_rows: List[List[str]] = []
                    for i_s, sl in enumerate(slots):
                        row_opts = list(sl)
                        if i_s < len(dists) and dists[i_s] not in row_opts:
                            row_opts.append(dists[i_s])
                        built_rows.append(row_opts)
                    clean["rows"] = built_rows
                if not clean["tokens"] and slots:
                    clean["tokens"] = [str(s[0]) for s in slots if isinstance(s, list) and s]
            if ptype == "multiple_choice":
                opts = [o for o in clean["options"] if o.strip()]
                if clean["answer"] and clean["answer"] not in opts:
                    opts.insert(0, clean["answer"])
                clean["options"] = opts
                if not clean["distractors"]:
                    clean["distractors"] = [o for o in opts if o != clean["answer"]]
            if ptype == "multi_select":
                ans_list = clean.get("answers") or ([clean["answer"]] if clean["answer"] else [])
                clean["answers"] = ans_list
                clean["answer"] = ", ".join(ans_list)
                opts = [o for o in clean["options"] if o.strip()]
                for a in ans_list:
                    if a not in opts:
                        opts.append(a)
                clean["options"] = opts
                clean["distractors"] = [o for o in opts if o not in ans_list]
            grouped.setdefault(ptype, []).append(clean)
        if pl_dirty:
            self.save_practice_pl()
        result: Dict[str, Any] = {}
        for ptype, items in grouped.items():
            if not items:
                continue
            blk: Dict[str, Any] = {
                "goal": max(1, min(len(items), 15)),
                "items": items,
            }
            if ptype == "word_type":
                blk["pos"] = block_pos.get(ptype, "noun")
            result[ptype] = blk
        return result

    @staticmethod
    def _apply_html_updates(target: Dict[str, Any], html_updates: Optional[Dict[str, List[str]]]) -> None:
        if not html_updates:
            return
        for k in ("htmlLight", "htmlDark", "htmlEnLight", "htmlEnDark", "htmlPlLight", "htmlPlDark"):
            if k in html_updates:
                vals = [s for s in (html_updates[k] or []) if str(s).strip()]
                if vals:
                    target[k] = vals
                else:
                    target.pop(k, None)

    def upsert_main_lesson(
        self,
        lesson_id: Optional[int],
        part: str,
        title: str,
        title_ru: str,
        grammar_md: str,
        grammar_md_ru: str,
        level: int,
        flat_practices: List[Dict[str, Any]],
        title_pl: str = "",
        grammar_md_pl: str = "",
        insert_position: str = "keep",
        html_updates: Optional[Dict[str, List[str]]] = None,
        part_ru: str = "",
        part_pl: str = "",
    ) -> Dict[str, Any]:
        packed = self.pack_practices(flat_practices)
        clean_part = part.strip() or "Course"
        clean_part_ru = part_ru.strip()
        clean_part_pl = part_pl.strip()
        if lesson_id is not None:
            for item in self.content["lessons"]:
                if item.get("id") == lesson_id and item.get("section") == "course":
                    item["part"] = clean_part
                    if clean_part_ru:
                        item["partRu"] = clean_part_ru
                    if clean_part_pl:
                        item["partPl"] = clean_part_pl
                    item["title"] = title.strip()
                    item["titleRu"] = title_ru.strip()
                    item["titlePl"] = title_pl.strip()
                    item["grammarMd"] = grammar_md
                    item["grammarMdRu"] = grammar_md_ru
                    item["grammarMdPl"] = grammar_md_pl
                    item["level"] = int(level)
                    item["levelName"] = self.level_label(int(level))
                    item["practices"] = packed
                    item["uniqueSentences"] = len(flat_practices)
                    self._apply_html_updates(item, html_updates)
                    if insert_position and insert_position != "keep":
                        others = [l for l in self.main_lessons() if l.get("id") != lesson_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, item)
                        self._renumber_main_lessons(others)
                    self.save_content()
                    return item

        existing_course = self.main_lessons()
        new_id = self.next_int_id([self.content["lessons"]], start=1000)
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(existing_course, pos, id_key="id")
        entry: Dict[str, Any] = {
            "id": new_id,
            "ord": idx + 1,
            "courseNo": idx + 1,
            "num": str(idx + 1),
            "part": clean_part,
            "partRu": clean_part_ru,
            "partPl": clean_part_pl,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "grammarMd": grammar_md,
            "grammarMdRu": grammar_md_ru,
            "grammarMdPl": grammar_md_pl,
            "uniqueSentences": len(flat_practices),
            "level": int(level),
            "levelName": self.level_label(int(level)),
            "section": "course",
            "practices": packed,
        }
        self._apply_html_updates(entry, html_updates)
        self.content["lessons"].append(entry)
        existing_course.insert(idx, entry)
        self._renumber_main_lessons(existing_course)
        self.save_content()
        return entry

    def move_main_lesson(self, lesson_id: int, delta: int) -> bool:
        ordered = self.main_lessons()
        idx = next((i for i, l in enumerate(ordered) if int(l.get("id", -1)) == lesson_id), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(ordered):
            return False
        ordered[idx], ordered[new_idx] = ordered[new_idx], ordered[idx]
        self._renumber_main_lessons(ordered)
        self.save_content()
        return True

    def set_main_lesson_position(self, lesson_id: int, pos_1based: int) -> bool:
        ordered = self.main_lessons()
        idx = next((i for i, l in enumerate(ordered) if int(l.get("id", -1)) == lesson_id), -1)
        if idx < 0:
            return False
        target = max(0, min(len(ordered) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = ordered.pop(idx)
        ordered.insert(target, item)
        self._renumber_main_lessons(ordered)
        self.save_content()
        return True

    def delete_main_lesson(self, lesson_id: int) -> bool:
        before = len(self.content["lessons"])
        self.content["lessons"] = [
            x for x in self.content["lessons"]
            if not (x.get("id") == lesson_id and x.get("section") == "course")
        ]
        if len(self.content["lessons"]) != before:
            self.set_lesson_disabled(lesson_id, False)
            self._renumber_main_lessons(self.main_lessons())
            self.save_content()
            return True
        return False

    # -- Custom Lesson Groups (custom_lessons.json) ---------------------------

    def upsert_custom_lesson_group(
        self,
        group_id: Optional[str],
        title: str,
        title_ru: str,
        description: str,
        title_pl: str = "",
        description_ru: str = "",
        description_pl: str = "",
    ) -> Dict[str, Any]:
        if group_id:
            for g in self.custom_lessons["groups"]:
                if g.get("id") == group_id:
                    g["title"] = title.strip()
                    g["titleRu"] = title_ru.strip()
                    g["titlePl"] = title_pl.strip()
                    g["description"] = description.strip()
                    g["descriptionRu"] = description_ru.strip()
                    g["descriptionPl"] = description_pl.strip()
                    self.save_custom_lessons()
                    return g
        existing = {g.get("id") for g in self.custom_lessons["groups"]}
        base = slugify(title or title_ru or title_pl, "lesson_group")
        new_id = base
        idx = 2
        while new_id in existing:
            new_id = f"{base}_{idx}"
            idx += 1
        grp = {
            "id": new_id,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "description": description.strip(),
            "descriptionRu": description_ru.strip(),
            "descriptionPl": description_pl.strip(),
            "lessons": [],
        }
        self.custom_lessons["groups"].append(grp)
        self.save_custom_lessons()
        return grp

    def delete_custom_lesson_group(self, group_id: str) -> bool:
        before = len(self.custom_lessons["groups"])
        self.custom_lessons["groups"] = [
            g for g in self.custom_lessons["groups"] if g.get("id") != group_id
        ]
        if len(self.custom_lessons["groups"]) != before:
            cur_ord = [k for k in self.studio_prefs.get("lessonGroupOrder", []) if k != group_id]
            if cur_ord:
                self.studio_prefs["lessonGroupOrder"] = cur_ord
                self.save_prefs()
            self.save_custom_lessons()
            return True
        return False

    @staticmethod
    def _ui_key_to_group_id(key: str) -> str:
        return "main_lessons" if key == "__main_lessons__" else str(key)

    @staticmethod
    def _group_id_to_ui_key(gid: str) -> str:
        return "__main_lessons__" if gid == "main_lessons" else str(gid)

    def ordered_lesson_group_keys(self) -> List[str]:
        natural = ["main_lessons"] + [str(g["id"]) for g in self.custom_lessons["groups"]]
        saved = [str(x) for x in self.studio_prefs.get("lessonGroupOrder", []) if str(x) in natural]
        ordered = list(saved)
        for gid in natural:
            if gid not in ordered:
                ordered.append(gid)
        return [self._group_id_to_ui_key(gid) for gid in ordered]

    def _save_lesson_group_order_keys(self, ui_keys: List[str]) -> None:
        gids = [self._ui_key_to_group_id(k) for k in ui_keys]
        self.studio_prefs["lessonGroupOrder"] = gids
        self.save_prefs()
        by_id = {str(g["id"]): g for g in self.custom_lessons["groups"]}
        new_groups = [by_id[gid] for gid in gids if gid in by_id]
        for g in self.custom_lessons["groups"]:
            if g not in new_groups:
                new_groups.append(g)
        self.custom_lessons["groups"] = new_groups
        self.save_custom_lessons()

    def move_lesson_group_in_order(self, ui_key: str, delta: int) -> bool:
        keys = self.ordered_lesson_group_keys()
        if ui_key not in keys:
            return False
        idx = keys.index(ui_key)
        new_idx = idx + delta
        if new_idx < 0 or new_idx >= len(keys):
            return False
        keys[idx], keys[new_idx] = keys[new_idx], keys[idx]
        self._save_lesson_group_order_keys(keys)
        return True

    def set_lesson_group_position(self, ui_key: str, pos_1based: int) -> bool:
        keys = self.ordered_lesson_group_keys()
        if ui_key not in keys:
            return False
        idx = keys.index(ui_key)
        target = max(0, min(len(keys) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = keys.pop(idx)
        keys.insert(target, item)
        self._save_lesson_group_order_keys(keys)
        return True

    def upsert_custom_lesson(
        self,
        group_id: str,
        lesson_id: Optional[int],
        part: str,
        title: str,
        title_ru: str,
        grammar_md: str,
        grammar_md_ru: str,
        level: int,
        flat_practices: List[Dict[str, Any]],
        title_pl: str = "",
        grammar_md_pl: str = "",
        insert_position: str = "keep",
        html_updates: Optional[Dict[str, List[str]]] = None,
        part_ru: str = "",
        part_pl: str = "",
    ) -> Dict[str, Any]:
        grp = next((g for g in self.custom_lessons["groups"] if g.get("id") == group_id), None)
        if grp is None:
            raise ValueError(f"Lesson group not found: {group_id}")
        lessons = grp.setdefault("lessons", [])
        packed = self.pack_practices(flat_practices)
        clean_part = part.strip() or grp.get("title", "Custom")
        clean_part_ru = part_ru.strip()
        clean_part_pl = part_pl.strip()
        if lesson_id is not None:
            for item in lessons:
                if item.get("id") == lesson_id:
                    item["part"] = clean_part
                    if clean_part_ru:
                        item["partRu"] = clean_part_ru
                    if clean_part_pl:
                        item["partPl"] = clean_part_pl
                    item["title"] = title.strip()
                    item["titleRu"] = title_ru.strip()
                    item["titlePl"] = title_pl.strip()
                    item["grammarMd"] = grammar_md
                    item["grammarMdRu"] = grammar_md_ru
                    item["grammarMdPl"] = grammar_md_pl
                    item["level"] = int(level)
                    item["levelName"] = self.level_label(int(level))
                    item["practices"] = packed
                    item["uniqueSentences"] = len(flat_practices)
                    self._apply_html_updates(item, html_updates)
                    if insert_position and insert_position != "keep":
                        others = [l for l in lessons if l.get("id") != lesson_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, item)
                        grp["lessons"] = others
                    self._renumber_custom_lessons(grp["lessons"])
                    self.save_custom_lessons()
                    return item
        all_lists = [g.get("lessons", []) for g in self.custom_lessons["groups"]]
        new_id = self.next_int_id(all_lists, start=70000)
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        idx = _resolve_insert_index(lessons, pos, id_key="id")
        entry = {
            "id": new_id,
            "ord": idx + 1,
            "courseNo": idx + 1,
            "num": str(idx + 1),
            "part": clean_part,
            "partRu": clean_part_ru,
            "partPl": clean_part_pl,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "grammarMd": grammar_md,
            "grammarMdRu": grammar_md_ru,
            "grammarMdPl": grammar_md_pl,
            "uniqueSentences": len(flat_practices),
            "level": int(level),
            "levelName": self.level_label(int(level)),
            "section": "course",
            "practices": packed,
        }
        self._apply_html_updates(entry, html_updates)
        lessons.insert(idx, entry)
        self._renumber_custom_lessons(lessons)
        self.save_custom_lessons()
        return entry

    def _renumber_custom_lessons(self, lessons: List[Dict[str, Any]]) -> None:
        for i, l in enumerate(lessons, 1):
            old_num = str(l.get("courseNo") or l.get("num") or l.get("ord") or "").strip()
            new_num = str(i)
            l["ord"] = i
            l["courseNo"] = i
            l["num"] = new_num
            if old_num and old_num != new_num:
                self._rewrite_item_number(l, old_num, new_num, prefix_kind="lesson")

    def move_custom_lesson(self, group_id: str, lesson_id: int, delta: int) -> bool:
        grp = next((g for g in self.custom_lessons["groups"] if g.get("id") == group_id), None)
        if not grp:
            return False
        lessons = grp.get("lessons", [])
        idx = next((i for i, l in enumerate(lessons) if int(l.get("id", -1)) == lesson_id), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(lessons):
            return False
        lessons[idx], lessons[new_idx] = lessons[new_idx], lessons[idx]
        self._renumber_custom_lessons(lessons)
        self.save_custom_lessons()
        return True

    def set_custom_lesson_position(self, group_id: str, lesson_id: int, pos_1based: int) -> bool:
        grp = next((g for g in self.custom_lessons["groups"] if g.get("id") == group_id), None)
        if not grp:
            return False
        lessons = grp.get("lessons", [])
        idx = next((i for i, l in enumerate(lessons) if int(l.get("id", -1)) == lesson_id), -1)
        if idx < 0:
            return False
        target = max(0, min(len(lessons) - 1, int(pos_1based) - 1))
        if target == idx:
            return False
        item = lessons.pop(idx)
        lessons.insert(target, item)
        self._renumber_custom_lessons(lessons)
        self.save_custom_lessons()
        return True

    def delete_custom_lesson(self, group_id: str, lesson_id: int) -> bool:
        grp = next((g for g in self.custom_lessons["groups"] if g.get("id") == group_id), None)
        if not grp:
            return False
        before = len(grp.get("lessons", []))
        grp["lessons"] = [l for l in grp.get("lessons", []) if l.get("id") != lesson_id]
        if len(grp["lessons"]) != before:
            self._renumber_custom_lessons(grp["lessons"])
            self.save_custom_lessons()
            return True
        return False

    # -- Vocabulary (words.json + custom_words.json + pl/words_pl.json) -------

    def all_words_tagged(self) -> List[Tuple[str, Dict[str, Any]]]:
        """Return list of (source, word_dict) where source is 'main' or 'custom'."""
        out: List[Tuple[str, Dict[str, Any]]] = []
        custom_map: Dict[str, Dict[str, Any]] = {}
        for w in self.custom_words["words"]:
            k = str(w.get("word", "")).strip().lower()
            if k:
                custom_map[k] = w
        seen = set()
        for w in self.words_data["words"]:
            k = str(w.get("word", "")).strip().lower()
            if k in custom_map:
                out.append(("custom", custom_map[k]))
                seen.add(k)
            else:
                out.append(("main", w))
                seen.add(k)
        for w in self.custom_words["words"]:
            k = str(w.get("word", "")).strip().lower()
            if k and k not in seen:
                out.append(("custom", w))
                seen.add(k)
        return out

    def upsert_word(
        self,
        original_word: Optional[str],
        target: str,  # 'main' | 'custom'
        word: str,
        level: int,
        pos_list: List[str],
        ru_list: List[str],
        simple: str,
        examples: List[str],
        definition: str = "",
        pl_list: Optional[List[str]] = None,
    ) -> Dict[str, Any]:
        word_clean = word.strip()
        if not word_clean:
            raise ValueError("Word cannot be empty.")
        pos_clean = [p.strip().lower() for p in pos_list if p.strip()] or ["noun"]
        ru_clean = [r.strip() for r in ru_list if r.strip()]
        pl_clean = [p.strip() for p in (pl_list or []) if p.strip()]
        ex_clean = [e.strip() for e in examples if e.strip()]
        lname = self.level_label(int(level))

        bucket = self.words_data["words"] if target == "main" else self.custom_words["words"]
        match_key = (original_word or word_clean).strip().lower()

        existing = next(
            (w for w in bucket if str(w.get("word", "")).strip().lower() == match_key),
            None,
        )
        if existing is not None:
            existing["word"] = word_clean
            existing["level"] = int(level)
            existing["levelName"] = lname
            existing["pos"] = pos_clean
            existing["ru"] = ru_clean
            existing["pl"] = pl_clean
            existing["simple"] = simple.strip()
            existing["myExamples"] = ex_clean
            if definition.strip():
                senses = existing.get("senses")
                if isinstance(senses, list) and senses:
                    senses[0]["definition"] = definition.strip()
                    senses[0]["pos"] = pos_clean[0]
                    if ex_clean and not senses[0].get("example"):
                        senses[0]["example"] = ex_clean[0]
                    if ru_clean:
                        senses[0]["ru"] = ru_clean
                else:
                    existing["senses"] = [
                        {
                            "pos": pos_clean[0],
                            "definition": definition.strip(),
                            "example": ex_clean[0] if ex_clean else "",
                            "ru": ru_clean,
                        }
                    ]
            entry = existing
        else:
            senses = []
            if definition.strip() or simple.strip():
                senses.append(
                    {
                        "pos": pos_clean[0],
                        "definition": definition.strip() or simple.strip(),
                        "example": ex_clean[0] if ex_clean else "",
                        "ru": ru_clean,
                    }
                )
            entry = {
                "word": word_clean,
                "level": int(level),
                "levelName": lname,
                "pos": pos_clean,
                "senses": senses,
                "simple": simple.strip(),
                "myExamples": ex_clean,
                "ru": ru_clean,
                "pl": pl_clean,
            }
            bucket.append(entry)

        if target == "main":
            self.save_words()
        else:
            self.save_custom_words()

        # Sync Polish translations into assets/pl/words_pl.json as well
        if pl_list is not None:
            if pl_clean:
                self.words_pl[word_clean.lower()] = pl_clean
                self.save_words_pl()
            elif word_clean.lower() in self.words_pl:
                del self.words_pl[word_clean.lower()]
                self.save_words_pl()
        return entry

    def delete_word(self, word_text: str) -> bool:
        k = word_text.strip().lower()
        changed = False
        b1 = len(self.words_data["words"])
        self.words_data["words"] = [
            w for w in self.words_data["words"] if str(w.get("word", "")).strip().lower() != k
        ]
        if len(self.words_data["words"]) != b1:
            self.save_words()
            changed = True
        b2 = len(self.custom_words["words"])
        self.custom_words["words"] = [
            w for w in self.custom_words["words"] if str(w.get("word", "")).strip().lower() != k
        ]
        if len(self.custom_words["words"]) != b2:
            self.save_custom_words()
            changed = True
        return changed

    # -- Custom Vocab Groups (custom_vocab_groups.json) -----------------------

    def upsert_vocab_group(
        self,
        group_id: Optional[str],
        title: str,
        title_ru: str,
        description: str,
        words: List[str],
        title_pl: str = "",
        insert_position: str = "keep",
    ) -> Dict[str, Any]:
        clean_words = []
        seen = set()
        for w in words:
            ww = w.strip()
            if ww and ww.lower() not in seen:
                clean_words.append(ww)
                seen.add(ww.lower())
        if group_id:
            for g in self.custom_vocab_groups["groups"]:
                if g.get("id") == group_id:
                    g["title"] = title.strip()
                    g["titleRu"] = title_ru.strip()
                    g["titlePl"] = title_pl.strip()
                    g["description"] = description.strip()
                    g["words"] = clean_words
                    if insert_position and insert_position != "keep":
                        others = [x for x in self.custom_vocab_groups["groups"] if x.get("id") != group_id]
                        idx = _resolve_insert_index(others, insert_position, id_key="id")
                        others.insert(idx, g)
                        self.custom_vocab_groups["groups"] = others
                    self.save_custom_vocab_groups()
                    return g
        existing = {g.get("id") for g in self.custom_vocab_groups["groups"]}
        base = slugify(title, "vocab_group")
        new_id = base
        idx = 2
        while new_id in existing:
            new_id = f"{base}_{idx}"
            idx += 1
        grp = {
            "id": new_id,
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
            "description": description.strip(),
            "words": clean_words,
        }
        pos = "end" if (not insert_position or insert_position == "keep") else insert_position
        ins_idx = _resolve_insert_index(self.custom_vocab_groups["groups"], pos, id_key="id")
        self.custom_vocab_groups["groups"].insert(ins_idx, grp)
        self.save_custom_vocab_groups()
        return grp

    def move_vocab_group(self, group_id: str, delta: int) -> bool:
        groups = self.custom_vocab_groups["groups"]
        idx = next((i for i, g in enumerate(groups) if str(g.get("id")) == str(group_id)), -1)
        new_idx = idx + delta
        if idx < 0 or new_idx < 0 or new_idx >= len(groups):
            return False
        groups[idx], groups[new_idx] = groups[new_idx], groups[idx]
        self.save_custom_vocab_groups()
        return True

    def set_vocab_group_position(self, group_id: str, position_1based: int) -> bool:
        groups = self.custom_vocab_groups["groups"]
        idx = next((i for i, g in enumerate(groups) if str(g.get("id")) == str(group_id)), -1)
        if idx < 0 or len(groups) < 2:
            return False
        target = max(0, min(len(groups) - 1, int(position_1based) - 1))
        if target == idx:
            return False
        item = groups.pop(idx)
        groups.insert(target, item)
        self.save_custom_vocab_groups()
        return True

    def delete_vocab_group(self, group_id: str) -> bool:
        before = len(self.custom_vocab_groups["groups"])
        self.custom_vocab_groups["groups"] = [
            g for g in self.custom_vocab_groups["groups"] if g.get("id") != group_id
        ]
        if len(self.custom_vocab_groups["groups"]) != before:
            self.save_custom_vocab_groups()
            return True
        return False

    # -- Custom Dictionaries (custom_dictionaries.json) -----------------------

    @staticmethod
    def normalize_dict_entry(raw: Any) -> Dict[str, Any]:
        """Normalize legacy List[str] or rich Dict entry into a uniform shape."""
        if isinstance(raw, list):
            trs = [str(x).strip() for x in raw if str(x).strip()]
            return {"translations": trs, "pos": "", "definition": "", "examples": [], "notes": ""}
        if isinstance(raw, dict):
            raw_trs = raw.get("translations")
            if isinstance(raw_trs, list):
                trs = [str(x).strip() for x in raw_trs if str(x).strip()]
            elif isinstance(raw_trs, str) and raw_trs.strip():
                trs = [x.strip() for x in re.split(r"[,;]", raw_trs) if x.strip()]
            else:
                trs = []
            raw_ex = raw.get("examples")
            if isinstance(raw_ex, list):
                exs = [str(x).strip() for x in raw_ex if str(x).strip()]
            elif isinstance(raw_ex, str) and raw_ex.strip():
                exs = [x.strip() for x in raw_ex.splitlines() if x.strip()]
            else:
                exs = []
            return {
                "translations": trs,
                "pos": str(raw.get("pos") or "").strip(),
                "definition": str(raw.get("definition") or "").strip(),
                "examples": exs,
                "notes": str(raw.get("notes") or "").strip(),
            }
        if isinstance(raw, str) and raw.strip():
            trs = [x.strip() for x in re.split(r"[,;]", raw) if x.strip()]
            return {"translations": trs, "pos": "", "definition": "", "examples": [], "notes": ""}
        return {"translations": [], "pos": "", "definition": "", "examples": [], "notes": ""}

    def upsert_dictionary_lang(self, code: str, name: str, description: str = "") -> Dict[str, Any]:
        c = slugify(code, "dict")[:32]
        dicts = self.custom_dicts["dictionaries"]
        if c not in dicts:
            dicts[c] = {
                "name": name.strip() or c.upper(),
                "description": description.strip(),
                "words": {},
            }
        else:
            dicts[c]["name"] = name.strip() or dicts[c].get("name", c.upper())
            if description is not None:
                dicts[c]["description"] = description.strip()
            dicts[c].setdefault("words", {})
        self.save_custom_dicts()
        return dicts[c]

    def delete_dictionary_lang(self, code: str) -> bool:
        if code in self.custom_dicts["dictionaries"]:
            del self.custom_dicts["dictionaries"][code]
            self.save_custom_dicts()
            return True
        return False

    def move_dictionary(self, code: str, delta: int) -> bool:
        dicts = self.custom_dicts["dictionaries"]
        keys = list(dicts.keys())
        if code not in keys:
            return False
        idx = keys.index(code)
        new_idx = idx + delta
        if new_idx < 0 or new_idx >= len(keys):
            return False
        keys[idx], keys[new_idx] = keys[new_idx], keys[idx]
        self.custom_dicts["dictionaries"] = {k: dicts[k] for k in keys}
        self.save_custom_dicts()
        return True

    def set_dictionary_position(self, code: str, position_1based: int) -> bool:
        dicts = self.custom_dicts["dictionaries"]
        keys = list(dicts.keys())
        if code not in keys or len(keys) < 2:
            return False
        idx = keys.index(code)
        target = max(0, min(len(keys) - 1, int(position_1based) - 1))
        if target == idx:
            return False
        keys.pop(idx)
        keys.insert(target, code)
        self.custom_dicts["dictionaries"] = {k: dicts[k] for k in keys}
        self.save_custom_dicts()
        return True

    def get_dictionary_entry(self, code: str, word: str) -> Optional[Dict[str, Any]]:
        w = (word or "").strip().lower()
        if not w:
            return None
        words_map = self.custom_dicts["dictionaries"].get(code, {}).get("words", {})
        if w not in words_map:
            return None
        return self.normalize_dict_entry(words_map[w])

    def get_word_dictionary_entries(self, word: str) -> Dict[str, Dict[str, Any]]:
        w = (word or "").strip().lower()
        out: Dict[str, Dict[str, Any]] = {}
        if not w:
            return out
        for code, d in self.custom_dicts["dictionaries"].items():
            words_map = d.get("words", {})
            if w in words_map:
                out[code] = self.normalize_dict_entry(words_map[w])
        return out

    def upsert_dictionary_entry(
        self,
        code: str,
        word: str,
        translations: Optional[List[str]] = None,
        pos: str = "",
        definition: str = "",
        examples: Optional[List[str]] = None,
        notes: str = "",
    ) -> None:
        if code not in self.custom_dicts["dictionaries"]:
            raise ValueError(f"Unknown dictionary code: {code}")
        w = word.strip().lower()
        if not w:
            raise ValueError("Word cannot be empty.")
        tr_clean = [t.strip() for t in (translations or []) if t.strip()]
        pos_c = (pos or "").strip()
        def_c = (definition or "").strip()
        ex_clean = [e.strip() for e in (examples or []) if e.strip()]
        notes_c = (notes or "").strip()
        if not (tr_clean or def_c or ex_clean or notes_c):
            raise ValueError("Provide at least a translation, definition, example, or note.")
        words_map = self.custom_dicts["dictionaries"][code].setdefault("words", {})
        if not pos_c and not def_c and not ex_clean and not notes_c:
            words_map[w] = tr_clean
        else:
            entry: Dict[str, Any] = {}
            if tr_clean:
                entry["translations"] = tr_clean
            if pos_c:
                entry["pos"] = pos_c
            if def_c:
                entry["definition"] = def_c
            if ex_clean:
                entry["examples"] = ex_clean
            if notes_c:
                entry["notes"] = notes_c
            words_map[w] = entry
        self.save_custom_dicts()

    def rename_word_in_dictionaries(self, old_word: str, new_word: str) -> None:
        ow = (old_word or "").strip().lower()
        nw = (new_word or "").strip().lower()
        if not ow or not nw or ow == nw:
            return
        changed = False
        for d in self.custom_dicts["dictionaries"].values():
            wm = d.get("words", {})
            if ow in wm:
                val = wm.pop(ow)
                if nw not in wm:
                    wm[nw] = val
                changed = True
        if changed:
            self.save_custom_dicts()

    def delete_dictionary_entry(self, code: str, word: str) -> bool:
        w = (word or "").strip().lower()
        words_map = self.custom_dicts["dictionaries"].get(code, {}).get("words", {})
        if w in words_map:
            del words_map[w]
            self.save_custom_dicts()
            return True
        if word in words_map:
            del words_map[word]
            self.save_custom_dicts()
            return True
        return False

    def bulk_import_dictionary(self, code: str, raw_text: str) -> int:
        if code not in self.custom_dicts["dictionaries"]:
            raise ValueError(f"Unknown dictionary code: {code}")
        words_map = self.custom_dicts["dictionaries"][code].setdefault("words", {})
        txt = raw_text.strip()
        count = 0
        if txt.startswith("{"):
            parsed = json.loads(txt)
            if not isinstance(parsed, dict):
                raise ValueError("JSON must be an object mapping word -> list, string, or entry object.")
            for k, v in parsed.items():
                wk = str(k).strip().lower()
                if not wk:
                    continue
                if isinstance(v, dict):
                    norm = self.normalize_dict_entry(v)
                    if norm["translations"] or norm["definition"] or norm["examples"] or norm["notes"]:
                        words_map[wk] = v
                        count += 1
                else:
                    vals = [str(x).strip() for x in v if str(x).strip()] if isinstance(v, list) else [
                        x.strip() for x in re.split(r"[,;]", str(v)) if x.strip()
                    ]
                    if vals:
                        words_map[wk] = vals
                        count += 1
        else:
            for line in txt.splitlines():
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                sep = "=" if "=" in line else ("\t" if "\t" in line else (":" if ":" in line else None))
                if not sep:
                    continue
                left, right = line.split(sep, 1)
                wk = left.strip().lower()
                vals = [x.strip() for x in re.split(r"[,;]", right) if x.strip()]
                if wk and vals:
                    words_map[wk] = vals
                    count += 1
        if count > 0:
            self.save_custom_dicts()
        return count

    # -- Built-in Titles (EN / RU / PL) & CEFR Level Names --------------------

    def builtin_title(self, key: str, default: str, lang: str = "en") -> str:
        meta = self.studio_prefs.get("builtInMeta", {}).get(key, {})
        if not isinstance(meta, dict):
            return default
        if lang == "ru":
            return str(meta.get("titleRu") or meta.get("title") or default).strip() or default
        if lang == "pl":
            return str(meta.get("titlePl") or meta.get("title") or default).strip() or default
        return str(meta.get("title") or default).strip() or default

    def set_builtin_title(
        self, key: str, title: str, title_ru: str = "", title_pl: str = ""
    ) -> None:
        meta = self.studio_prefs.setdefault("builtInMeta", {})
        meta[key] = {
            "title": title.strip(),
            "titleRu": title_ru.strip(),
            "titlePl": title_pl.strip(),
        }
        self.save_prefs()

    def set_level_names(self, mapping: Dict[int, str]) -> None:
        self.studio_prefs["levelNames"] = {str(k): v.strip() for k, v in mapping.items() if v.strip()}
        self.save_prefs()

    # -- Export All Words List (.json) ----------------------------------------

    def export_all_words_json(
        self,
        dest_path: Path,
        lang: str = "en",
        items: Optional[List[Tuple[str, Dict[str, Any]]]] = None,
    ) -> Tuple[Path, int]:
        """Export all (or filtered) vocabulary words to a clean UTF-8 .json file."""
        tagged = items if items is not None else self.all_words_tagged()
        sorted_items = sorted(tagged, key=lambda pair: str(pair[1].get("word", "")).lower())

        titles = {
            "en": "English Trainer — All Words",
            "ru": "English Trainer — Все слова",
            "pl": "English Trainer — Wszystkie słowa",
        }
        custom_dicts = self.custom_dicts.get("dictionaries", {})
        exported_words: List[Dict[str, Any]] = []
        for src, w in sorted_items:
            word = str(w.get("word", "")).strip()
            if not word:
                continue
            lvl_num = int(w.get("level", 1))
            lvl = self.level_label(lvl_num)
            pos_list = [str(p).strip() for p in (w.get("pos") or []) if str(p).strip()]
            ru_list = [str(x).strip() for x in (w.get("ru") or []) if str(x).strip()]
            pl_list = self.word_pl_translations(w)

            primary_trs = ru_list if lang == "ru" else (pl_list if lang == "pl" else [])
            extra_trs: Dict[str, List[str]] = {}
            w_low = word.lower()
            for code, dmeta in custom_dicts.items():
                wmap = dmeta.get("words") or {}
                raw_val = wmap.get(w_low) or wmap.get(word)
                if raw_val:
                    norm = self.normalize_dict_entry(raw_val)
                    d_trs = [str(x).strip() for x in (norm.get("translations") or []) if str(x).strip()]
                    if d_trs:
                        dname = str(dmeta.get("name") or code)
                        extra_trs[dname] = d_trs

            entry: Dict[str, Any] = {
                "word": word,
                "source": src,
                "level": lvl_num,
                "levelName": lvl,
                "pos": pos_list,
                "translations": primary_trs,
                "ru": ru_list,
                "pl": pl_list,
            }
            if extra_trs:
                entry["extraTranslations"] = extra_trs
            definition = str(w.get("definition") or "").strip()
            if definition:
                entry["definition"] = definition
            simple = str(w.get("simple") or "").strip()
            if simple:
                entry["simple"] = simple
            examples = [str(x).strip() for x in (w.get("myExamples") or []) if str(x).strip()]
            if examples:
                entry["examples"] = examples
            exported_words.append(entry)

        payload: Dict[str, Any] = {
            "title": titles.get(lang, titles["en"]),
            "language": lang,
            "exportedAt": datetime.now(timezone.utc).isoformat(),
            "totalWords": len(exported_words),
            "words": exported_words,
        }
        dest_path.parent.mkdir(parents=True, exist_ok=True)
        atomic_write_json(dest_path, payload)
        return dest_path, len(exported_words)


