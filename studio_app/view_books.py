"""Books section: Main Book chapters, Docs & Guides, and Custom Books + reordering."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk

from .constants import PAGE_SIZE


class BooksMixin:
    # =====================================================================
    # SECTION 1: UNIFIED BOOKS (Main Book + Docs & Guides + All Custom Books)
    # =====================================================================

    def _view_books(self) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        c = self.c

        split = ttk.Frame(self.workspace)
        split.pack(fill="both", expand=True)

        # Left pane: All Books selector (Main Book, Docs & Guides, and all Custom Books together!)
        left = ttk.Frame(split, width=275)
        left.pack(side="left", fill="y", padx=(0, 10))
        left.pack_propagate(False)

        lhdr = ttk.Frame(left)
        lhdr.pack(fill="x", pady=(0, 4))
        ttk.Label(lhdr, text="All Books", font=self.font_bold).pack(side="left")
        ttk.Button(
            lhdr, text="+ New Book", style="Accent.TButton", command=lambda: self._edit_custom_book_dialog(None)
        ).pack(side="right")

        books_list = tk.Listbox(
            left,
            bg=c["input_bg"],
            fg=c["fg"],
            selectbackground=c["select_bg"],
            selectforeground=c["select_fg"],
            font=self.font_ui,
            relief="solid",
            bd=1,
            activestyle="none",
            exportselection=False,
        )
        books_list.pack(fill="both", expand=True, pady=(2, 6))

        lbtns = ttk.Frame(left)
        lbtns.pack(fill="x", pady=(0, 4))
        lmove = ttk.Frame(left)
        lmove.pack(fill="x")

        right = ttk.Frame(split)
        right.pack(side="left", fill="both", expand=True)

        book_keys: List[str] = []

        def build_book_list() -> None:
            book_keys.clear()
            books_list.delete(0, "end")
            mb_title = self.store.builtin_title("mainBook", "Main Book", lang)
            docs_title = self.store.builtin_title("docs", "Docs & Guides", lang)
            by_id = {str(b["id"]): b for b in self.store.custom_books["books"]}
            for pos_i, key in enumerate(self.store.ordered_book_keys(), 1):
                book_keys.append(key)
                if key == "__main_book__":
                    books_list.insert("end", f"{pos_i}. ★ {mb_title} ({len(self.store.main_book_chapters())})")
                elif key == "__docs__":
                    books_list.insert("end", f"{pos_i}. ★ {docs_title} ({len(self.store.docs['lessons'])})")
                elif key in by_id:
                    b = by_id[key]
                    books_list.insert("end", f"{pos_i}. {self._item_title(b, lang)} ({len(b.get('chapters', []))})")

            if self._selected_book_key not in book_keys:
                self._selected_book_key = book_keys[0] if book_keys else "__main_book__"
            sel_idx = book_keys.index(self._selected_book_key)
            books_list.selection_clear(0, "end")
            books_list.selection_set(sel_idx)
            books_list.activate(sel_idx)
            books_list.see(sel_idx)

        def current_custom_book() -> Optional[Dict[str, Any]]:
            if self._selected_book_key in ("__main_book__", "__docs__"):
                return None
            return next((b for b in self.store.custom_books["books"] if str(b.get("id")) == self._selected_book_key), None)

        def render_right() -> None:
            self._search_entry = None
            for w in right.winfo_children():
                w.destroy()
            key = self._selected_book_key
            if key == "__main_book__":
                self._render_main_book_pane(right)
            elif key == "__docs__":
                self._render_docs_pane(right)
            else:
                b = current_custom_book()
                if b is None:
                    self._selected_book_key = "__main_book__"
                    self._render_main_book_pane(right)
                else:
                    self._render_custom_book_pane(right, b)

        def on_pick_book(_e: Any = None) -> None:
            sel = books_list.curselection()
            if not sel:
                return
            idx = sel[0]
            if 0 <= idx < len(book_keys):
                self._selected_book_key = book_keys[idx]
                render_right()

        def on_move_book(delta: int) -> None:
            if self.store.move_book_in_order(self._selected_book_key, delta):
                self._set_status("Updated book position.")
                build_book_list()

        def on_set_book_pos() -> None:
            if not book_keys or self._selected_book_key not in book_keys:
                return
            cur_pos = book_keys.index(self._selected_book_key) + 1
            new_pos = simpledialog.askinteger(
                "Move Book to Position",
                f"Enter new position (1 – {len(book_keys)}):",
                initialvalue=cur_pos,
                minvalue=1,
                maxvalue=len(book_keys),
                parent=self.root,
            )
            if new_pos is not None and self.store.set_book_position(self._selected_book_key, new_pos):
                self._set_status(f"Moved book to position #{new_pos}.")
                build_book_list()

        def on_edit_book_meta() -> None:
            if self._selected_book_key == "__main_book__":
                self._rename_builtin_dialog("mainBook", "Main Book")
            elif self._selected_book_key == "__docs__":
                self._rename_builtin_dialog("docs", "Docs & Guides")
            else:
                b = current_custom_book()
                if b:
                    self._edit_custom_book_dialog(b)

        def on_delete_book() -> None:
            b = current_custom_book()
            if not b:
                messagebox.showinfo("Built-in Book", "Main Book and Docs & Guides cannot be deleted (you can rename or edit their chapters).")
                return
            if messagebox.askyesno("Confirm Delete", f"Delete custom book '{self._item_title(b, lang)}' and all its chapters?"):
                self.store.delete_custom_book(str(b["id"]))
                self._selected_book_key = "__main_book__"
                self._set_status(f"Deleted custom book: {b.get('title')}")
                self.render_section()

        ttk.Button(lbtns, text="Edit / Rename", command=on_edit_book_meta).pack(side="left", padx=(0, 4))
        ttk.Button(lbtns, text="Delete", style="Danger.TButton", command=on_delete_book).pack(side="left")
        ttk.Button(lmove, text="▲ Up", command=lambda: on_move_book(-1)).pack(side="left", padx=(0, 3))
        ttk.Button(lmove, text="▼ Down", command=lambda: on_move_book(1)).pack(side="left", padx=(0, 3))
        ttk.Button(lmove, text="Pos #", command=on_set_book_pos).pack(side="left")

        books_list.bind("<<ListboxSelect>>", on_pick_book)
        books_list.bind("<Double-1>", lambda _e: on_edit_book_meta())

        build_book_list()
        render_right()

    def _render_main_book_pane(self, parent: ttk.Frame) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        mb_title = self.store.builtin_title("mainBook", "Main Book", lang)
        self._make_section_header(
            parent,
            f"{mb_title} — {self._lang_name(lang)}",
            [
                ("+ Add Chapter", lambda: self._edit_main_book_dialog(None), "Accent.TButton"),
                ("Manage Parts", lambda: self._manage_parts_dialog(is_doc=False), ""),
                ("Rename Book", lambda: self._rename_builtin_dialog("mainBook", "Main Book"), ""),
            ],
        )

        filt = ttk.Frame(parent)
        filt.pack(fill="x", pady=(4, 0))
        q_var = tk.StringVar()
        part_var = tk.StringVar(value="All Parts")
        page_state = {"page": 0, "items": []}

        sbar = self._make_search_bar(filt, q_var, lambda: refresh(reset_page=True))
        sbar.pack(side="left", fill="x", expand=True, padx=(0, 8))

        raw_parts = self.store.main_book_parts()
        part_label_to_key: Dict[str, str] = {"All Parts": ""}
        part_values = ["All Parts"]
        for p in raw_parts:
            lbl = self.store.part_label(p, lang)
            if lbl in part_label_to_key:
                lbl = f"{lbl} ({p})"
            part_label_to_key[lbl] = p
            part_values.append(lbl)

        part_box = ttk.Combobox(filt, textvariable=part_var, values=part_values, state="readonly", width=26)
        part_box.pack(side="left")
        part_box.bind("<<ComboboxSelected>>", lambda _e: refresh(reset_page=True))

        tree = self._make_treeview(
            parent,
            [
                ("id", "ID", 52),
                ("part", f"Part ({lang_tag})", 185),
                ("title", f"Chapter Title ({lang_tag})", 300),
                ("langs", "Versions", 88),
                ("lvl", "Lvl", 52),
            ],
        )

        def step_page(delta: int) -> None:
            total_pages = max(1, (len(page_state["items"]) + PAGE_SIZE - 1) // PAGE_SIZE)
            page_state["page"] = max(0, min(total_pages - 1, page_state["page"] + delta))
            render_page()

        def jump_page(target: int) -> None:
            total_pages = max(1, (len(page_state["items"]) + PAGE_SIZE - 1) // PAGE_SIZE)
            page_state["page"] = (total_pages - 1) if target < 0 else max(0, min(total_pages - 1, target))
            render_page()

        _, update_pager = self._make_pagination_bar(parent, step_page, jump_page)

        footer = ttk.Frame(parent)
        footer.pack(fill="x")

        def selected_chapter() -> Optional[Dict[str, Any]]:
            sid = self._tree_selected_id(tree)
            if not sid:
                return None
            return next((c for c in self.store.main_book_chapters() if str(c["id"]) == sid), None)

        def on_edit() -> None:
            ch = selected_chapter()
            if not ch:
                messagebox.showinfo("Select Chapter", "Please select a chapter to edit.")
                return
            self._edit_main_book_dialog(ch)

        def on_insert_rel(kind: str) -> None:
            ch = selected_chapter()
            pos = f"{kind}:{ch['id']}" if ch else "end"
            self._edit_main_book_dialog(None, default_position=pos)

        def on_move(delta: int) -> None:
            ch = selected_chapter()
            if not ch:
                return
            cid = int(ch["id"])
            if self.store.move_main_book_chapter(cid, delta):
                self._set_status(f"Moved chapter #{cid}")
                refresh(reset_page=False, select_id=str(cid))

        def on_delete() -> None:
            ch = selected_chapter()
            if not ch:
                messagebox.showinfo("Select Chapter", "Select a chapter to delete first.")
                return
            if messagebox.askyesno("Confirm Delete", f"Delete chapter '{self._item_title(ch, lang)}' from Main Book?"):
                self.store.delete_main_book_chapter(int(ch["id"]))
                self._set_status(f"Deleted chapter #{ch['id']}")
                refresh(reset_page=False)

        def on_set_pos() -> None:
            ch = selected_chapter()
            if not ch:
                return
            ordered = self.store.main_book_chapters()
            cid = int(ch["id"])
            cur = next((i + 1 for i, x in enumerate(ordered) if int(x.get("id", -1)) == cid), 1)
            pos = simpledialog.askinteger(
                "Move Chapter to Position",
                f"Enter new position (1 – {len(ordered)}):",
                initialvalue=cur,
                minvalue=1,
                maxvalue=len(ordered),
                parent=self.root,
            )
            if pos is not None and self.store.set_main_book_chapter_position(cid, pos):
                self._set_status(f"Moved chapter #{cid} to position {pos}")
                refresh(reset_page=False, select_id=str(cid))

        def on_preview_md() -> None:
            ch = selected_chapter()
            if not ch:
                messagebox.showinfo("Select Chapter", "Please select a chapter to view.")
                return
            md = ch.get("grammarMdRu", "") if lang == "ru" else (ch.get("grammarMdPl", "") if lang == "pl" else ch.get("grammarMd", ""))
            self._open_markdown_preview_dialog(f"{self._item_title(ch, lang)} ({lang.upper()})", str(md or ch.get("grammarMd", "") or ""))

        ttk.Button(footer, text="▲ Up", command=lambda: on_move(-1)).pack(side="left", padx=(0, 3))
        ttk.Button(footer, text="▼ Down", command=lambda: on_move(1)).pack(side="left", padx=2)
        ttk.Button(footer, text="Pos #", command=on_set_pos).pack(side="left", padx=2)
        ttk.Button(footer, text="+ Before", command=lambda: on_insert_rel("before")).pack(side="left", padx=2)
        ttk.Button(footer, text="+ After", command=lambda: on_insert_rel("after")).pack(side="left", padx=2)
        ttk.Button(footer, text="Edit Chapter", style="Accent.TButton", command=on_edit).pack(side="right", padx=(4, 0))
        ttk.Button(footer, text="View MD", command=on_preview_md).pack(side="right", padx=2)
        ttk.Button(footer, text="Delete", style="Danger.TButton", command=on_delete).pack(side="right", padx=2)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(reset_page: bool = False, select_id: Optional[str] = None) -> None:
            q = q_var.get().strip().lower()
            pf_key = part_label_to_key.get(part_var.get(), "")
            items: List[Dict[str, Any]] = []
            for ch in self.store.main_book_chapters():
                if pf_key and str(ch.get("part", "")) != pf_key:
                    continue
                if q:
                    hay = " ".join([
                        str(ch.get("id", "")),
                        self.store.chapter_display_num(ch),
                        str(ch.get("part", "")),
                        self.store.part_label(str(ch.get("part", "")), lang),
                        str(ch.get("title", "")),
                        str(ch.get("titleRu", "")),
                        str(ch.get("titlePl", "")),
                    ]).lower()
                    if q not in hay:
                        continue
                items.append(ch)
            page_state["items"] = items
            if reset_page:
                page_state["page"] = 0
            if select_id:
                idx = next((i for i, c in enumerate(items) if str(c["id"]) == select_id), -1)
                if idx >= 0:
                    page_state["page"] = idx // PAGE_SIZE
            render_page(select_id=select_id)

        def render_page(select_id: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            items = page_state["items"]
            total = len(items)
            total_pages = max(1, (total + PAGE_SIZE - 1) // PAGE_SIZE)
            p = min(page_state["page"], total_pages - 1)
            page_state["page"] = p
            start = p * PAGE_SIZE
            chunk = items[start : start + PAGE_SIZE]
            for ch in chunk:
                tree.insert(
                    "",
                    "end",
                    iid=str(ch["id"]),
                    values=(
                        self.store.chapter_display_num(ch),
                        self.store.part_label(str(ch.get("part", "")), lang),
                        self._item_title(ch, lang),
                        self._lang_badge(ch),
                        self.store.level_label(int(ch.get("level", 1))),
                    ),
                )
            if select_id and tree.exists(select_id):
                tree.selection_set(select_id)
                tree.focus(select_id)
                tree.see(select_id)
            update_pager(start, len(chunk), total, p, total_pages, "chapters")

        refresh(reset_page=True)

    def _render_docs_pane(self, parent: ttk.Frame) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        docs_title = self.store.builtin_title("docs", "Docs & Guides", lang)
        self._make_section_header(
            parent,
            f"{docs_title} — {self._lang_name(lang)}",
            [
                ("+ Add Doc", lambda: self._edit_doc_dialog(None), "Accent.TButton"),
                ("Manage Categories", lambda: self._manage_parts_dialog(is_doc=True), ""),
                ("Rename Book", lambda: self._rename_builtin_dialog("docs", "Docs & Guides"), ""),
            ],
        )

        q_var = tk.StringVar()
        self._make_search_bar(parent, q_var, lambda: refresh()).pack(fill="x", pady=(4, 0))

        tree = self._make_treeview(
            parent,
            [
                ("num", "#", 45),
                ("part", f"Category ({lang_tag})", 180),
                ("title", f"Doc Title ({lang_tag})", 310),
                ("langs", "Versions", 88),
                ("lvl", "Lvl", 52),
            ],
        )

        footer = ttk.Frame(parent)
        footer.pack(fill="x")
        cnt_lbl = ttk.Label(footer, text="", style="Muted.TLabel")
        cnt_lbl.pack(side="left")

        def selected_doc() -> Optional[Dict[str, Any]]:
            sid = self._tree_selected_id(tree)
            if not sid:
                return None
            return next((d for d in self.store.docs["lessons"] if str(d["id"]) == sid), None)

        def on_edit() -> None:
            d = selected_doc()
            if not d:
                messagebox.showinfo("Select Doc", "Select a document first.")
                return
            self._edit_doc_dialog(d)

        def on_insert_rel(kind: str) -> None:
            d = selected_doc()
            pos = f"{kind}:{d['id']}" if d else "end"
            self._edit_doc_dialog(None, default_position=pos)

        def on_move(delta: int) -> None:
            d = selected_doc()
            if not d:
                return
            did = int(d["id"])
            if self.store.move_doc(did, delta):
                refresh(select_id=str(did))

        def on_delete() -> None:
            d = selected_doc()
            if not d:
                return
            if messagebox.askyesno("Confirm Delete", f"Delete doc '{self._item_title(d, lang)}'?"):
                self.store.delete_doc(int(d["id"]))
                self._set_status(f"Deleted doc #{d['id']}")
                refresh()

        def on_set_pos() -> None:
            d = selected_doc()
            if not d:
                return
            docs = self.store.docs["lessons"]
            did = int(d["id"])
            cur = next((i + 1 for i, x in enumerate(docs) if int(x.get("id", -1)) == did), 1)
            pos = simpledialog.askinteger(
                "Move Doc to Position",
                f"Enter new position (1 – {len(docs)}):",
                initialvalue=cur,
                minvalue=1,
                maxvalue=len(docs),
                parent=self.root,
            )
            if pos is not None and self.store.set_doc_position(did, pos):
                self._set_status(f"Moved doc #{did} to position {pos}")
                refresh(select_id=str(did))

        def on_preview_md() -> None:
            d = selected_doc()
            if not d:
                messagebox.showinfo("Select Doc", "Select a document first.")
                return
            md = d.get("grammarMdRu", "") if lang == "ru" else (d.get("grammarMdPl", "") if lang == "pl" else d.get("grammarMd", ""))
            self._open_markdown_preview_dialog(f"{self._item_title(d, lang)} ({lang.upper()})", str(md or d.get("grammarMd", "") or ""))

        ttk.Button(footer, text="▲ Up", command=lambda: on_move(-1)).pack(side="left", padx=(8, 2))
        ttk.Button(footer, text="▼ Down", command=lambda: on_move(1)).pack(side="left", padx=2)
        ttk.Button(footer, text="Pos #", command=on_set_pos).pack(side="left", padx=2)
        ttk.Button(footer, text="+ Before", command=lambda: on_insert_rel("before")).pack(side="left", padx=2)
        ttk.Button(footer, text="+ After", command=lambda: on_insert_rel("after")).pack(side="left", padx=2)
        ttk.Button(footer, text="Edit Doc", style="Accent.TButton", command=on_edit).pack(side="right", padx=(4, 0))
        ttk.Button(footer, text="View MD", command=on_preview_md).pack(side="right", padx=2)
        ttk.Button(footer, text="Delete", style="Danger.TButton", command=on_delete).pack(side="right", padx=2)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(select_id: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            q = q_var.get().strip().lower()
            shown = 0
            for d in self.store.docs["lessons"]:
                if q:
                    hay = " ".join([
                        str(d.get("part", "")),
                        self.store.part_label(str(d.get("part", "")), lang),
                        str(d.get("title", "")),
                        str(d.get("titleRu", "")),
                        str(d.get("titlePl", "")),
                    ]).lower()
                    if q not in hay:
                        continue
                shown += 1
                tree.insert(
                    "",
                    "end",
                    iid=str(d["id"]),
                    values=(
                        d.get("num", d.get("ord", "")),
                        self.store.part_label(str(d.get("part", "")), lang),
                        self._item_title(d, lang),
                        self._lang_badge(d),
                        self.store.level_label(int(d.get("level", 1))),
                    ),
                )
            if select_id and tree.exists(select_id):
                tree.selection_set(select_id)
                tree.focus(select_id)
                tree.see(select_id)
            cnt_lbl.configure(text=f"{shown} documents")

        refresh()

    def _render_custom_book_pane(self, parent: ttk.Frame, book: Dict[str, Any]) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        b_title = self._item_title(book, lang)
        self._make_section_header(
            parent,
            f"{b_title} — {self._lang_name(lang)}",
            [
                ("+ Add Chapter", lambda: self._edit_custom_book_chapter_dialog(book, None), "Accent.TButton"),
                ("Edit Book Info", lambda: self._edit_custom_book_dialog(book), ""),
            ],
        )

        q_var = tk.StringVar()
        self._make_search_bar(parent, q_var, lambda: refresh()).pack(fill="x", pady=(4, 0))

        tree = self._make_treeview(
            parent,
            [
                ("ord", "#", 45),
                ("part", f"Section / Part ({lang_tag})", 185),
                ("title", f"Chapter Title ({lang_tag})", 300),
                ("langs", "Versions", 88),
                ("lvl", "Lvl", 52),
            ],
        )

        footer = ttk.Frame(parent)
        footer.pack(fill="x")
        cnt_lbl = ttk.Label(footer, text="", style="Muted.TLabel")
        cnt_lbl.pack(side="left")

        def selected_ch() -> Optional[Dict[str, Any]]:
            sid = self._tree_selected_id(tree)
            if not sid:
                return None
            return next((c for c in book.get("chapters", []) if str(c["id"]) == sid), None)

        def on_edit() -> None:
            ch = selected_ch()
            if not ch:
                messagebox.showinfo("Select Chapter", "Select a chapter to edit first.")
                return
            self._edit_custom_book_chapter_dialog(book, ch)

        def on_insert_rel(kind: str) -> None:
            ch = selected_ch()
            pos = f"{kind}:{ch['id']}" if ch else "end"
            self._edit_custom_book_chapter_dialog(book, None, default_position=pos)

        def on_move(delta: int) -> None:
            ch = selected_ch()
            if not ch:
                return
            cid = int(ch["id"])
            if self.store.move_custom_book_chapter(str(book["id"]), cid, delta):
                refresh(select_id=str(cid))

        def on_delete() -> None:
            ch = selected_ch()
            if not ch:
                return
            if messagebox.askyesno("Confirm Delete", f"Delete chapter '{self._item_title(ch, lang)}'?"):
                self.store.delete_custom_book_chapter(str(book["id"]), int(ch["id"]))
                self._set_status(f"Deleted chapter #{ch['id']}")
                refresh()

        def on_set_pos() -> None:
            ch = selected_ch()
            if not ch:
                return
            chs = book.get("chapters", [])
            cid = int(ch["id"])
            cur = next((i + 1 for i, x in enumerate(chs) if int(x.get("id", -1)) == cid), 1)
            pos = simpledialog.askinteger(
                "Move Chapter to Position",
                f"Enter new position (1 – {len(chs)}):",
                initialvalue=cur,
                minvalue=1,
                maxvalue=len(chs),
                parent=self.root,
            )
            if pos is not None and self.store.set_custom_book_chapter_position(str(book["id"]), cid, pos):
                self._set_status(f"Moved chapter #{cid} to position {pos}")
                refresh(select_id=str(cid))

        def on_preview_md() -> None:
            ch = selected_ch()
            if not ch:
                messagebox.showinfo("Select Chapter", "Please select a chapter to view.")
                return
            md = ch.get("grammarMdRu", "") if lang == "ru" else (ch.get("grammarMdPl", "") if lang == "pl" else ch.get("grammarMd", ""))
            self._open_markdown_preview_dialog(f"{self._item_title(ch, lang)} ({lang.upper()})", str(md or ch.get("grammarMd", "") or ""))

        ttk.Button(footer, text="▲ Up", command=lambda: on_move(-1)).pack(side="left", padx=(8, 2))
        ttk.Button(footer, text="▼ Down", command=lambda: on_move(1)).pack(side="left", padx=2)
        ttk.Button(footer, text="Pos #", command=on_set_pos).pack(side="left", padx=2)
        ttk.Button(footer, text="+ Before", command=lambda: on_insert_rel("before")).pack(side="left", padx=2)
        ttk.Button(footer, text="+ After", command=lambda: on_insert_rel("after")).pack(side="left", padx=2)
        ttk.Button(footer, text="Edit Chapter", style="Accent.TButton", command=on_edit).pack(side="right", padx=(4, 0))
        ttk.Button(footer, text="View MD", command=on_preview_md).pack(side="right", padx=2)
        ttk.Button(footer, text="Delete", style="Danger.TButton", command=on_delete).pack(side="right", padx=2)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(select_id: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            q = q_var.get().strip().lower()
            shown = 0
            for idx, ch in enumerate(book.get("chapters", []), 1):
                part_disp = self.store.item_part_label(ch, lang)
                if q:
                    hay = " ".join([
                        str(ch.get("part", "")),
                        str(ch.get("partRu", "")),
                        str(ch.get("partPl", "")),
                        part_disp,
                        str(ch.get("title", "")),
                        str(ch.get("titleRu", "")),
                        str(ch.get("titlePl", "")),
                    ]).lower()
                    if q not in hay:
                        continue
                shown += 1
                tree.insert(
                    "",
                    "end",
                    iid=str(ch["id"]),
                    values=(
                        ch.get("num", idx),
                        part_disp,
                        self._item_title(ch, lang),
                        self._lang_badge(ch),
                        self.store.level_label(int(ch.get("level", 1))),
                    ),
                )
            if select_id and tree.exists(select_id):
                tree.selection_set(select_id)
                tree.focus(select_id)
                tree.see(select_id)
            cnt_lbl.configure(text=f"{shown} chapters")

        refresh()

    # -- Single-Language Book & Doc Editor Dialogs ------------------------

    def _edit_main_book_dialog(
        self, chapter: Optional[Dict[str, Any]], default_position: str = "end"
    ) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(
            f"{'Edit' if chapter else 'Add'} Main Book Chapter ({lang_tag})", 960, 720
        )
        self._make_single_lang_banner(f)

        default_part = "Custom Chapters"
        if not chapter and ":" in default_position:
            anchor_id = default_position.split(":", 1)[1]
            anchor_ch = next((c for c in self.store.main_book_chapters() if str(c.get("id")) == anchor_id), None)
            if anchor_ch and str(anchor_ch.get("part") or "").strip():
                default_part = str(anchor_ch["part"])
        part_var = tk.StringVar(value=chapter.get("part", default_part) if chapter else default_part)
        lvl_var = tk.StringVar(value=self._level_choice_for(int(chapter.get("level", 2)) if chapter else 2))

        pos_labels, pos_map = self._build_position_options(
            self.store.main_book_chapters(),
            editing_id=chapter["id"] if chapter else None,
            label_fn=lambda i, x: f"#{self.store.chapter_display_num(x)} {self._item_title(x, lang)[:42]}",
        )
        init_tok = "keep" if chapter else default_position
        init_lbl = next((k for k, v in pos_map.items() if v == init_tok), pos_labels[0])
        pos_var = tk.StringVar(value=init_lbl)
        auto_num_var = tk.StringVar()

        top = ttk.Frame(f)
        top.pack(fill="x", pady=(0, 6))
        ttk.Label(top, text="Auto Ch #:").pack(side="left")
        ttk.Label(top, textvariable=auto_num_var, font=self.font_bold, width=9).pack(side="left", padx=(4, 10))
        ttk.Label(top, text="Part / Section:").pack(side="left")
        ttk.Combobox(top, textvariable=part_var, values=self.store.main_book_parts(), width=30).pack(
            side="left", fill="x", expand=True, padx=(6, 12)
        )
        ttk.Label(top, text="CEFR Level:").pack(side="left")
        ttk.Combobox(top, textvariable=lvl_var, values=self._level_choices(), state="readonly", width=11).pack(
            side="left", padx=(6, 0)
        )

        pos_row = ttk.Frame(f)
        pos_row.pack(fill="x", pady=(0, 6))
        ttk.Label(pos_row, text="Position:").pack(side="left")
        pos_combo = ttk.Combobox(pos_row, textvariable=pos_var, values=pos_labels, state="readonly")
        pos_combo.pack(side="left", fill="x", expand=True, padx=(6, 8))
        ttk.Label(pos_row, text="(auto-renumbers all chapters)", style="Muted.TLabel").pack(side="left")

        init_title = (
            (chapter.get("titleRu", "") if lang == "ru" else (chapter.get("titlePl", "") if lang == "pl" else chapter.get("title", "")))
            if chapter else ""
        )
        init_md = (
            (chapter.get("grammarMdRu", "") if lang == "ru" else (chapter.get("grammarMdPl", "") if lang == "pl" else chapter.get("grammarMd", "")))
            if chapter else ""
        )

        title_var = tk.StringVar(value=str(init_title or ""))
        trow = ttk.Frame(f)
        trow.pack(fill="x", pady=(0, 6))
        ttk.Label(trow, text=f"Chapter Title ({lang_tag}):", width=20).pack(side="left")
        ttk.Entry(trow, textvariable=title_var).pack(side="left", fill="x", expand=True)

        def refresh_auto_num(*_a: Any) -> None:
            tok = pos_map.get(pos_var.get(), "keep")
            preview_title = title_var.get() if lang == "en" else str(chapter.get("title", "") if chapter else title_var.get())
            auto_num_var.set(
                self.store.preview_main_book_num(
                    chapter["id"] if chapter else None,
                    insert_position=tok,
                    title=preview_title,
                )
            )

        pos_combo.bind("<<ComboboxSelected>>", refresh_auto_num)
        title_var.trace_add("write", refresh_auto_num)
        refresh_auto_num()

        md_txt = self._make_markdown_editor(f, dlg, str(init_md or ""), lang_tag, height=18)

        def save(_e: Any = None) -> None:
            entered_title = title_var.get().strip()
            entered_md = md_txt.get("1.0", "end-1c")
            if not entered_title:
                messagebox.showwarning("Missing Title", f"Please enter a Chapter Title ({lang_tag}).", parent=dlg)
                return

            t_en = str(chapter.get("title", "") if chapter else "")
            t_ru = str(chapter.get("titleRu", "") if chapter else "")
            t_pl = str(chapter.get("titlePl", "") if chapter else "")
            m_en = str(chapter.get("grammarMd", "") if chapter else "")
            m_ru = str(chapter.get("grammarMdRu", "") if chapter else "")
            m_pl = str(chapter.get("grammarMdPl", "") if chapter else "")

            if lang == "en":
                t_en, m_en = entered_title, entered_md
            elif lang == "ru":
                t_ru, m_ru = entered_title, entered_md
                if not t_en.strip():
                    t_en = entered_title
            else:
                t_pl, m_pl = entered_title, entered_md
                if not t_en.strip():
                    t_en = entered_title

            ins_tok = pos_map.get(pos_var.get(), "keep")
            target_num = self.store.preview_main_book_num(
                chapter["id"] if chapter else None,
                insert_position=ins_tok,
                title=t_en,
            )
            target_file = (self.store.assets_dir / "content.json").resolve()
            action_lbl = "Update" if chapter else "Add"
            if not messagebox.askyesno(
                "Confirm Save Chapter",
                f"{action_lbl} Main Book chapter #{target_num} ({lang_tag})?\n"
                "All chapter numbers & subchapter headings update sequentially.\n\n"
                f"Title: {entered_title}\n"
                f"File: {target_file}\n\n"
                "Click Yes to save or No to cancel.",
                parent=dlg,
            ):
                return

            saved = self.store.upsert_main_book_chapter(
                chapter_id=chapter["id"] if chapter else None,
                part=part_var.get(),
                title=t_en,
                title_ru=t_ru,
                grammar_md=m_en,
                grammar_md_ru=m_ru,
                level=self._parse_level_choice(lvl_var.get()),
                title_pl=t_pl,
                grammar_md_pl=m_pl,
                insert_position=ins_tok,
                num=target_num,
            )
            self._set_status(f"Saved Main Book chapter #{self.store.chapter_display_num(saved)} ({lang_tag}): {entered_title}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Chapter (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 960, 720)

    def _edit_doc_dialog(self, doc: Optional[Dict[str, Any]], default_position: str = "end") -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(f"{'Edit' if doc else 'Add'} Doc ({lang_tag})", 960, 720)
        self._make_single_lang_banner(f)

        default_doc_part = "Guides"
        if not doc and ":" in default_position:
            anchor_id = default_position.split(":", 1)[1]
            anchor_d = next((d for d in self.store.docs["lessons"] if str(d.get("id")) == anchor_id), None)
            if anchor_d and str(anchor_d.get("part") or "").strip():
                default_doc_part = str(anchor_d["part"])
        part_var = tk.StringVar(value=doc.get("part", default_doc_part) if doc else default_doc_part)
        init_is_app = bool(doc and re.match(r"^[A-Za-z]+\d*$", str(doc.get("num") or "").strip()))
        app_var = tk.BooleanVar(value=init_is_app)
        lvl_var = tk.StringVar(value=self._level_choice_for(int(doc.get("level", 2)) if doc else 2))

        pos_labels, pos_map = self._build_position_options(
            self.store.docs["lessons"],
            editing_id=doc["id"] if doc else None,
            label_fn=lambda i, x: f"#{x.get('num', i)} {self._item_title(x, lang)[:42]}",
        )
        init_tok = "keep" if doc else default_position
        init_lbl = next((k for k, v in pos_map.items() if v == init_tok), pos_labels[0])
        pos_var = tk.StringVar(value=init_lbl)
        auto_doc_num_var = tk.StringVar()

        top = ttk.Frame(f)
        top.pack(fill="x", pady=(0, 6))
        ttk.Label(top, text="Category:").pack(side="left")
        part_combo = ttk.Combobox(top, textvariable=part_var, values=self.store.doc_parts(), width=26)
        part_combo.pack(side="left", fill="x", expand=True, padx=(6, 10))
        ttk.Label(top, text="Auto #:").pack(side="left")
        ttk.Label(top, textvariable=auto_doc_num_var, font=self.font_bold, width=6).pack(side="left", padx=(4, 6))
        ttk.Checkbutton(top, text="Appendix (A#)", variable=app_var).pack(side="left", padx=(0, 10))
        ttk.Label(top, text="Level:").pack(side="left")
        ttk.Combobox(top, textvariable=lvl_var, values=self._level_choices(), state="readonly", width=11).pack(
            side="left", padx=(4, 0)
        )

        pos_row = ttk.Frame(f)
        pos_row.pack(fill="x", pady=(0, 6))
        ttk.Label(pos_row, text="Position:").pack(side="left")
        pos_combo = ttk.Combobox(pos_row, textvariable=pos_var, values=pos_labels, state="readonly")
        pos_combo.pack(side="left", fill="x", expand=True, padx=(6, 8))
        ttk.Label(pos_row, text="(auto-renumbers guide)", style="Muted.TLabel").pack(side="left")

        def refresh_doc_num(*_a: Any) -> None:
            tok = pos_map.get(pos_var.get(), "keep")
            raw_n = "A1" if app_var.get() else ""
            auto_doc_num_var.set(
                self.store.preview_doc_num(
                    doc["id"] if doc else None,
                    part=part_var.get(),
                    insert_position=tok,
                    raw_num=raw_n,
                )
            )

        pos_combo.bind("<<ComboboxSelected>>", refresh_doc_num)
        part_combo.bind("<<ComboboxSelected>>", refresh_doc_num)
        part_var.trace_add("write", refresh_doc_num)
        app_var.trace_add("write", refresh_doc_num)
        refresh_doc_num()

        init_title = (
            (doc.get("titleRu", "") if lang == "ru" else (doc.get("titlePl", "") if lang == "pl" else doc.get("title", "")))
            if doc else ""
        )
        init_md = (
            (doc.get("grammarMdRu", "") if lang == "ru" else (doc.get("grammarMdPl", "") if lang == "pl" else doc.get("grammarMd", "")))
            if doc else ""
        )

        title_var = tk.StringVar(value=str(init_title or ""))
        trow = ttk.Frame(f)
        trow.pack(fill="x", pady=(0, 6))
        ttk.Label(trow, text=f"Doc Title ({lang_tag}):", width=20).pack(side="left")
        ttk.Entry(trow, textvariable=title_var).pack(side="left", fill="x", expand=True)

        md_txt = self._make_markdown_editor(f, dlg, str(init_md or ""), lang_tag, height=18)

        def save(_e: Any = None) -> None:
            entered_title = title_var.get().strip()
            entered_md = md_txt.get("1.0", "end-1c")
            if not entered_title:
                messagebox.showwarning("Missing Title", f"Please enter a Doc Title ({lang_tag}).", parent=dlg)
                return

            t_en = str(doc.get("title", "") if doc else "")
            t_ru = str(doc.get("titleRu", "") if doc else "")
            t_pl = str(doc.get("titlePl", "") if doc else "")
            m_en = str(doc.get("grammarMd", "") if doc else "")
            m_ru = str(doc.get("grammarMdRu", "") if doc else "")
            m_pl = str(doc.get("grammarMdPl", "") if doc else "")

            if lang == "en":
                t_en, m_en = entered_title, entered_md
            elif lang == "ru":
                t_ru, m_ru = entered_title, entered_md
                if not t_en.strip():
                    t_en = entered_title
            else:
                t_pl, m_pl = entered_title, entered_md
                if not t_en.strip():
                    t_en = entered_title

            ins_tok = pos_map.get(pos_var.get(), "keep")
            raw_n = "A1" if app_var.get() else ""
            target_num = self.store.preview_doc_num(
                doc["id"] if doc else None,
                part=part_var.get(),
                insert_position=ins_tok,
                raw_num=raw_n,
            )
            target_file = (self.store.assets_dir / "docs.json").resolve()
            action_lbl = "Update" if doc else "Add"
            if not messagebox.askyesno(
                "Confirm Save Doc",
                f"{action_lbl} Doc #{target_num} ({lang_tag})?\n"
                "All doc numbers in this guide update sequentially.\n\n"
                f"Title: {entered_title}\n"
                f"File: {target_file}\n\n"
                "Click Yes to save or No to cancel.",
                parent=dlg,
            ):
                return

            saved = self.store.upsert_doc(
                doc_id=doc["id"] if doc else None,
                part=part_var.get(),
                num=raw_n,
                title=t_en,
                title_ru=t_ru,
                grammar_md=m_en,
                grammar_md_ru=m_ru,
                level=self._parse_level_choice(lvl_var.get()),
                title_pl=t_pl,
                grammar_md_pl=m_pl,
                insert_position=ins_tok,
            )
            self._set_status(f"Saved doc #{saved.get('num', saved['id'])} ({lang_tag}): {entered_title}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Doc (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 960, 720)

    def _edit_custom_book_dialog(self, book: Optional[Dict[str, Any]]) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(f"{'Edit' if book else 'New'} Custom Book ({lang_tag})", 620, 310)
        self._make_single_lang_banner(f)

        init_t = (
            (book.get("titleRu", "") if lang == "ru" else (book.get("titlePl", "") if lang == "pl" else book.get("title", "")))
            if book else ""
        )
        init_s = (
            (book.get("subtitleRu", "") if lang == "ru" else (book.get("subtitlePl", "") if lang == "pl" else book.get("subtitle", "")))
            if book else ""
        )
        t_var = tk.StringVar(value=str(init_t or ""))
        s_var = tk.StringVar(value=str(init_s or ""))

        ttk.Label(f, text=f"Book Title ({lang_tag}):").pack(anchor="w")
        ttk.Entry(f, textvariable=t_var).pack(fill="x", pady=(2, 8))
        ttk.Label(f, text=f"Subtitle ({lang_tag}, optional):").pack(anchor="w")
        ttk.Entry(f, textvariable=s_var).pack(fill="x", pady=(2, 8))

        def save(_e: Any = None) -> None:
            entered_t = t_var.get().strip()
            entered_s = s_var.get().strip()
            if not entered_t:
                messagebox.showwarning("Missing Title", f"Please enter a Book Title ({lang_tag}).", parent=dlg)
                return

            t_en = str(book.get("title", "") if book else "")
            t_ru = str(book.get("titleRu", "") if book else "")
            t_pl = str(book.get("titlePl", "") if book else "")
            s_en = str(book.get("subtitle", "") if book else "")
            s_ru = str(book.get("subtitleRu", "") if book else "")
            s_pl = str(book.get("subtitlePl", "") if book else "")

            if lang == "en":
                t_en, s_en = entered_t, entered_s
            elif lang == "ru":
                t_ru, s_ru = entered_t, entered_s
                if not t_en.strip():
                    t_en = entered_t
            else:
                t_pl, s_pl = entered_t, entered_s
                if not t_en.strip():
                    t_en = entered_t

            saved = self.store.upsert_custom_book(
                book.get("id") if book else None,
                title=t_en,
                title_ru=t_ru,
                subtitle=s_en,
                title_pl=t_pl,
                subtitle_ru=s_ru,
                subtitle_pl=s_pl,
            )
            self._selected_book_key = str(saved["id"])
            self._set_status(f"Saved custom book ({lang_tag}): {entered_t}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Book (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 620, 310)

    def _edit_custom_book_chapter_dialog(
        self,
        book: Dict[str, Any],
        chapter: Optional[Dict[str, Any]],
        default_position: str = "end",
    ) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(
            f"{'Edit' if chapter else 'Add'} Chapter — {self._item_title(book, lang)} ({lang_tag})", 960, 720
        )
        self._make_single_lang_banner(f)

        init_part = (
            self.store.item_part_label(chapter, lang)
            if chapter
            else ("Часть 1" if lang == "ru" else ("Część 1" if lang == "pl" else "Part 1"))
        )
        part_var = tk.StringVar(value=init_part)
        lvl_var = tk.StringVar(value=self._level_choice_for(int(chapter.get("level", 2)) if chapter else 2))

        pos_labels, pos_map = self._build_position_options(
            book.get("chapters", []),
            editing_id=chapter["id"] if chapter else None,
            label_fn=lambda i, x: f"#{i} {self._item_title(x, lang)[:42]}",
        )
        init_tok = "keep" if chapter else default_position
        init_lbl = next((k for k, v in pos_map.items() if v == init_tok), pos_labels[0])
        pos_var = tk.StringVar(value=init_lbl)

        top = ttk.Frame(f)
        top.pack(fill="x", pady=(0, 6))
        ttk.Label(top, text=f"Section / Part ({lang_tag}):").pack(side="left")
        ttk.Entry(top, textvariable=part_var).pack(side="left", fill="x", expand=True, padx=(6, 12))
        ttk.Label(top, text="CEFR Level:").pack(side="left")
        ttk.Combobox(top, textvariable=lvl_var, values=self._level_choices(), state="readonly", width=11).pack(
            side="left", padx=(6, 0)
        )

        pos_row = ttk.Frame(f)
        pos_row.pack(fill="x", pady=(0, 6))
        ttk.Label(pos_row, text="Position:").pack(side="left")
        ttk.Combobox(pos_row, textvariable=pos_var, values=pos_labels, state="readonly").pack(
            side="left", fill="x", expand=True, padx=(6, 0)
        )

        init_t = (
            (chapter.get("titleRu", "") if lang == "ru" else (chapter.get("titlePl", "") if lang == "pl" else chapter.get("title", "")))
            if chapter else ""
        )
        init_m = (
            (chapter.get("grammarMdRu", "") if lang == "ru" else (chapter.get("grammarMdPl", "") if lang == "pl" else chapter.get("grammarMd", "")))
            if chapter else ""
        )
        t_var = tk.StringVar(value=str(init_t or ""))
        trow = ttk.Frame(f)
        trow.pack(fill="x", pady=(0, 6))
        ttk.Label(trow, text=f"Chapter Title ({lang_tag}):", width=20).pack(side="left")
        ttk.Entry(trow, textvariable=t_var).pack(side="left", fill="x", expand=True)

        md_txt = self._make_markdown_editor(f, dlg, str(init_m or ""), lang_tag, height=18)

        def save(_e: Any = None) -> None:
            entered_t = t_var.get().strip()
            entered_m = md_txt.get("1.0", "end-1c")
            entered_p = part_var.get().strip()
            if not entered_t:
                messagebox.showwarning("Missing Title", f"Please enter a Chapter Title ({lang_tag}).", parent=dlg)
                return

            p_en = str(chapter.get("part", "") if chapter else "")
            p_ru = str(chapter.get("partRu", "") if chapter else "")
            p_pl = str(chapter.get("partPl", "") if chapter else "")
            t_en = str(chapter.get("title", "") if chapter else "")
            t_ru = str(chapter.get("titleRu", "") if chapter else "")
            t_pl = str(chapter.get("titlePl", "") if chapter else "")
            m_en = str(chapter.get("grammarMd", "") if chapter else "")
            m_ru = str(chapter.get("grammarMdRu", "") if chapter else "")
            m_pl = str(chapter.get("grammarMdPl", "") if chapter else "")

            if lang == "en":
                p_en, t_en, m_en = entered_p, entered_t, entered_m
            elif lang == "ru":
                p_ru, t_ru, m_ru = entered_p, entered_t, entered_m
                if not p_en.strip():
                    p_en = entered_p
                if not t_en.strip():
                    t_en = entered_t
            else:
                p_pl, t_pl, m_pl = entered_p, entered_t, entered_m
                if not p_en.strip():
                    p_en = entered_p
                if not t_en.strip():
                    t_en = entered_t

            saved = self.store.upsert_custom_book_chapter(
                book_id=str(book["id"]),
                chapter_id=chapter["id"] if chapter else None,
                part=p_en,
                part_ru=p_ru,
                part_pl=p_pl,
                title=t_en,
                title_ru=t_ru,
                grammar_md=m_en,
                grammar_md_ru=m_ru,
                title_pl=t_pl,
                grammar_md_pl=m_pl,
                level=self._parse_level_choice(lvl_var.get()),
                insert_position=pos_map.get(pos_var.get(), "keep"),
            )
            self._set_status(f"Saved chapter #{saved['id']} ({lang_tag}): {entered_t}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Chapter (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 960, 720)
