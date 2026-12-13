"""Lessons section: Lesson Groups, Markdown/HTML lessons, and all 6 Practice Exercise builders."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk

from .constants import DEFAULT_POS_LIST, HTML_LESSON_EXAMPLE, PAGE_SIZE, PRACTICE_EXAMPLES, PRACTICE_TYPES


class LessonsMixin:
    # =====================================================================
    # SECTION 2: UNIFIED LESSONS (Main Lessons + All Custom Lesson Groups)
    # =====================================================================

    @staticmethod
    def _practice_summary(practices_obj: Any) -> str:
        if not isinstance(practices_obj, dict) or not practices_obj:
            return "0"
        short = {
            "multiple_choice": "MC",
            "multi_select": "Multi",
            "gap_fill": "Gap",
            "word_order": "Order",
            "sentence": "Sent",
            "word_type": "POS",
            "reverse": "Rev",
        }
        total = 0
        tags: List[str] = []
        for k, blk in practices_obj.items():
            items = blk.get("items", []) if isinstance(blk, dict) else (blk if isinstance(blk, list) else [])
            if items:
                total += len(items)
                tags.append(short.get(k, k))
        return f"{total} ({', '.join(tags)})" if tags else "0"

    def _view_lessons(self) -> None:
        lang = self.active_lang
        c = self.c

        split = ttk.Frame(self.workspace)
        split.pack(fill="both", expand=True)

        # Left pane: Main Lessons + All Custom Lesson Groups together!
        left = ttk.Frame(split, width=275)
        left.pack(side="left", fill="y", padx=(0, 10))
        left.pack_propagate(False)

        lhdr = ttk.Frame(left)
        lhdr.pack(fill="x", pady=(0, 4))
        ttk.Label(lhdr, text="All Lesson Groups", font=self.font_bold).pack(side="left")
        ttk.Button(
            lhdr, text="+ New Group", style="Accent.TButton", command=lambda: self._edit_lesson_group_dialog(None)
        ).pack(side="right")

        grp_list = tk.Listbox(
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
        grp_list.pack(fill="both", expand=True, pady=(2, 6))

        lbtns = ttk.Frame(left)
        lbtns.pack(fill="x", pady=(0, 4))
        lmove = ttk.Frame(left)
        lmove.pack(fill="x")

        right = ttk.Frame(split)
        right.pack(side="left", fill="both", expand=True)

        grp_keys: List[str] = []

        def build_group_list() -> None:
            grp_keys.clear()
            grp_list.delete(0, "end")
            ml_title = self.store.builtin_title("mainLessons", "Main Lessons", lang)
            by_id = {str(g["id"]): g for g in self.store.custom_lessons["groups"]}
            for pos_i, key in enumerate(self.store.ordered_lesson_group_keys(), 1):
                grp_keys.append(key)
                if key == "__main_lessons__":
                    grp_list.insert("end", f"{pos_i}. ★ {ml_title} ({len(self.store.main_lessons())})")
                elif key in by_id:
                    g = by_id[key]
                    grp_list.insert("end", f"{pos_i}. {self._item_title(g, lang)} ({len(g.get('lessons', []))})")

            if self._selected_lesson_group_key not in grp_keys:
                self._selected_lesson_group_key = grp_keys[0] if grp_keys else "__main_lessons__"
            sel_idx = grp_keys.index(self._selected_lesson_group_key)
            grp_list.selection_clear(0, "end")
            grp_list.selection_set(sel_idx)
            grp_list.activate(sel_idx)
            grp_list.see(sel_idx)

        def current_custom_group() -> Optional[Dict[str, Any]]:
            if self._selected_lesson_group_key == "__main_lessons__":
                return None
            return next(
                (g for g in self.store.custom_lessons["groups"] if str(g.get("id")) == self._selected_lesson_group_key),
                None,
            )

        def render_right() -> None:
            self._search_entry = None
            for w in right.winfo_children():
                w.destroy()
            if self._selected_lesson_group_key == "__main_lessons__":
                self._render_lessons_table_pane(right, custom_group=None)
            else:
                g = current_custom_group()
                if g is None:
                    self._selected_lesson_group_key = "__main_lessons__"
                    self._render_lessons_table_pane(right, custom_group=None)
                else:
                    self._render_lessons_table_pane(right, custom_group=g)

        def on_pick_group(_e: Any = None) -> None:
            sel = grp_list.curselection()
            if not sel:
                return
            idx = sel[0]
            if 0 <= idx < len(grp_keys):
                self._selected_lesson_group_key = grp_keys[idx]
                render_right()

        def on_move_group(delta: int) -> None:
            if self.store.move_lesson_group_in_order(self._selected_lesson_group_key, delta):
                self._set_status("Updated lesson group position.")
                build_group_list()

        def on_set_group_pos() -> None:
            if not grp_keys or self._selected_lesson_group_key not in grp_keys:
                return
            cur_pos = grp_keys.index(self._selected_lesson_group_key) + 1
            new_pos = simpledialog.askinteger(
                "Move Lesson Group to Position",
                f"Enter new position (1 – {len(grp_keys)}):",
                initialvalue=cur_pos,
                minvalue=1,
                maxvalue=len(grp_keys),
                parent=self.root,
            )
            if new_pos is not None and self.store.set_lesson_group_position(self._selected_lesson_group_key, new_pos):
                self._set_status(f"Moved lesson group to position #{new_pos}.")
                build_group_list()

        def on_edit_group_meta() -> None:
            if self._selected_lesson_group_key == "__main_lessons__":
                self._rename_builtin_dialog("mainLessons", "Main Lessons")
            else:
                g = current_custom_group()
                if g:
                    self._edit_lesson_group_dialog(g)

        def on_delete_group() -> None:
            g = current_custom_group()
            if not g:
                messagebox.showinfo("Built-in Group", "Main Lessons cannot be deleted (you can rename or edit/disable individual lessons).")
                return
            if messagebox.askyesno("Confirm Delete", f"Delete lesson group '{self._item_title(g, lang)}' and all its lessons?"):
                self.store.delete_custom_lesson_group(str(g["id"]))
                self._selected_lesson_group_key = "__main_lessons__"
                self._set_status(f"Deleted lesson group: {g.get('title')}")
                self.render_section()

        ttk.Button(lbtns, text="Edit / Rename", command=on_edit_group_meta).pack(side="left", padx=(0, 4))
        ttk.Button(lbtns, text="Delete", style="Danger.TButton", command=on_delete_group).pack(side="left")
        ttk.Button(lmove, text="▲ Up", command=lambda: on_move_group(-1)).pack(side="left", padx=(0, 3))
        ttk.Button(lmove, text="▼ Down", command=lambda: on_move_group(1)).pack(side="left", padx=(0, 3))
        ttk.Button(lmove, text="Pos #", command=on_set_group_pos).pack(side="left")

        grp_list.bind("<<ListboxSelect>>", on_pick_group)
        grp_list.bind("<Double-1>", lambda _e: on_edit_group_meta())

        build_group_list()
        render_right()

    def _render_lessons_table_pane(
        self, parent: ttk.Frame, custom_group: Optional[Dict[str, Any]]
    ) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        is_main = custom_group is None
        group_id = None if is_main else str(custom_group["id"])
        title_txt = (
            self.store.builtin_title("mainLessons", "Main Lessons", lang)
            if is_main
            else self._item_title(custom_group, lang)
        )

        hdr_btns: List[Tuple[str, Any, str]] = [
            ("+ Add Lesson", lambda: self._edit_lesson_dialog(None, custom_group_id=group_id), "Accent.TButton"),
        ]
        if is_main:
            hdr_btns.append(("Rename Group", lambda: self._rename_builtin_dialog("mainLessons", "Main Lessons"), ""))
        else:
            hdr_btns.append(("Edit Group Info", lambda: self._edit_lesson_group_dialog(custom_group), ""))
        self._make_section_header(parent, f"{title_txt} — {self._lang_name(lang)}", hdr_btns)

        q_var = tk.StringVar()
        self._make_search_bar(parent, q_var, lambda: refresh()).pack(fill="x", pady=(4, 0))

        cols = [
            ("no", "#", 42),
            ("title", f"Lesson Title ({lang_tag})", 250),
            ("fmt", "Format", 76),
            ("prac", "Practices", 155),
            ("lvl", "Lvl", 52),
        ]
        if is_main:
            cols.append(("status", "Status", 72))
        cols.append(("langs", "Versions", 84))
        tree = self._make_treeview(parent, cols)

        footer = ttk.Frame(parent)
        footer.pack(fill="x")
        cnt_lbl = ttk.Label(footer, text="", style="Muted.TLabel")
        cnt_lbl.pack(side="left")

        def all_lessons() -> List[Dict[str, Any]]:
            return self.store.main_lessons() if is_main else list(custom_group.get("lessons", []))

        def selected_lesson() -> Optional[Dict[str, Any]]:
            sid = self._tree_selected_id(tree)
            if not sid:
                return None
            return next((l for l in all_lessons() if str(l["id"]) == sid), None)

        def on_edit() -> None:
            l = selected_lesson()
            if not l:
                messagebox.showinfo("Select Lesson", "Select a lesson to edit first.")
                return
            self._edit_lesson_dialog(l, custom_group_id=group_id)

        def on_insert_rel(kind: str) -> None:
            l = selected_lesson()
            pos = f"{kind}:{l['id']}" if l else "end"
            self._edit_lesson_dialog(None, custom_group_id=group_id, default_position=pos)

        def on_move(delta: int) -> None:
            l = selected_lesson()
            if not l:
                return
            lid = int(l["id"])
            ok = self.store.move_main_lesson(lid, delta) if is_main else self.store.move_custom_lesson(str(group_id), lid, delta)
            if ok:
                refresh(select_id=str(lid))

        def on_toggle_disable() -> None:
            l = selected_lesson()
            if not l or not is_main:
                return
            lid = int(l["id"])
            cur = self.store.is_lesson_disabled(lid)
            self.store.set_lesson_disabled(lid, not cur)
            self._set_status(f"Lesson #{lid} {'enabled' if cur else 'disabled'}.")
            refresh(select_id=str(lid))

        def on_delete() -> None:
            l = selected_lesson()
            if not l:
                return
            if messagebox.askyesno("Confirm Delete", f"Delete lesson '{self._item_title(l, lang)}'?"):
                if is_main:
                    self.store.delete_main_lesson(int(l["id"]))
                else:
                    self.store.delete_custom_lesson(str(group_id), int(l["id"]))
                self._set_status(f"Deleted lesson #{l['id']}")
                refresh()

        def on_set_pos() -> None:
            l = selected_lesson()
            if not l:
                return
            ls = all_lessons()
            lid = int(l["id"])
            cur = next((i + 1 for i, x in enumerate(ls) if int(x.get("id", -1)) == lid), 1)
            pos = simpledialog.askinteger(
                "Move Lesson to Position",
                f"Enter new position (1 – {len(ls)}):",
                initialvalue=cur,
                minvalue=1,
                maxvalue=len(ls),
                parent=self.root,
            )
            if pos is None:
                return
            ok = (
                self.store.set_main_lesson_position(lid, pos)
                if is_main
                else self.store.set_custom_lesson_position(str(group_id), lid, pos)
            )
            if ok:
                self._set_status(f"Moved lesson #{lid} to position {pos}")
                refresh(select_id=str(lid))

        def on_preview_md() -> None:
            l = selected_lesson()
            if not l:
                messagebox.showinfo("Select Lesson", "Select a lesson first.")
                return
            md = l.get("grammarMdRu", "") if lang == "ru" else (l.get("grammarMdPl", "") if lang == "pl" else l.get("grammarMd", ""))
            self._open_markdown_preview_dialog(f"{self._item_title(l, lang)} ({lang.upper()})", str(md or l.get("grammarMd", "") or ""))

        ttk.Button(footer, text="▲ Up", command=lambda: on_move(-1)).pack(side="left", padx=(8, 2))
        ttk.Button(footer, text="▼ Down", command=lambda: on_move(1)).pack(side="left", padx=2)
        ttk.Button(footer, text="Pos #", command=on_set_pos).pack(side="left", padx=2)
        ttk.Button(footer, text="+ Before", command=lambda: on_insert_rel("before")).pack(side="left", padx=2)
        ttk.Button(footer, text="+ After", command=lambda: on_insert_rel("after")).pack(side="left", padx=2)
        if is_main:
            ttk.Button(footer, text="Enable / Disable", command=on_toggle_disable).pack(side="left", padx=(6, 2))
        ttk.Button(footer, text="Edit Lesson", style="Accent.TButton", command=on_edit).pack(side="right", padx=(4, 0))
        ttk.Button(footer, text="View MD", command=on_preview_md).pack(side="right", padx=2)
        ttk.Button(footer, text="Delete", style="Danger.TButton", command=on_delete).pack(side="right", padx=2)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(select_id: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            q = q_var.get().strip().lower()
            shown = 0
            for idx, l in enumerate(all_lessons(), 1):
                if q:
                    hay = " ".join([
                        str(l.get("title", "")),
                        str(l.get("titleRu", "")),
                        str(l.get("titlePl", "")),
                        str(l.get("part", "")),
                    ]).lower()
                    if q not in hay:
                        continue
                shown += 1
                row_vals: List[Any] = [
                    l.get("courseNo", idx),
                    self._item_title(l, lang),
                    self._lesson_format_badge(l, lang),
                    self._practice_summary(l.get("practices")),
                    self.store.level_label(int(l.get("level", 1))),
                ]
                if is_main:
                    row_vals.append("Disabled" if self.store.is_lesson_disabled(int(l["id"])) else "Active")
                row_vals.append(self._lang_badge(l))
                tree.insert("", "end", iid=str(l["id"]), values=tuple(row_vals))
            if select_id and tree.exists(select_id):
                tree.selection_set(select_id)
                tree.focus(select_id)
                tree.see(select_id)
            cnt_lbl.configure(text=f"{shown} lessons")

        refresh()

    def _edit_lesson_group_dialog(self, grp: Optional[Dict[str, Any]]) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(f"{'Edit' if grp else 'New'} Lesson Group ({lang_tag})", 620, 310)
        self._make_single_lang_banner(f)

        init_t = (
            (grp.get("titleRu", "") if lang == "ru" else (grp.get("titlePl", "") if lang == "pl" else grp.get("title", "")))
            if grp else ""
        )
        init_d = (
            (grp.get("descriptionRu", "") if lang == "ru" else (grp.get("descriptionPl", "") if lang == "pl" else grp.get("description", "")))
            if grp else ""
        )
        t_var = tk.StringVar(value=str(init_t or ""))
        d_var = tk.StringVar(value=str(init_d or ""))

        ttk.Label(f, text=f"Group Title ({lang_tag}):").pack(anchor="w")
        ttk.Entry(f, textvariable=t_var).pack(fill="x", pady=(2, 8))
        ttk.Label(f, text=f"Description ({lang_tag}, optional):").pack(anchor="w")
        ttk.Entry(f, textvariable=d_var).pack(fill="x", pady=(2, 8))

        def save(_e: Any = None) -> None:
            entered_t = t_var.get().strip()
            entered_d = d_var.get().strip()
            if not entered_t:
                messagebox.showwarning("Missing Title", f"Please enter a Group Title ({lang_tag}).", parent=dlg)
                return

            t_en = str(grp.get("title", "") if grp else "")
            t_ru = str(grp.get("titleRu", "") if grp else "")
            t_pl = str(grp.get("titlePl", "") if grp else "")
            d_en = str(grp.get("description", "") if grp else "")
            d_ru = str(grp.get("descriptionRu", "") if grp else "")
            d_pl = str(grp.get("descriptionPl", "") if grp else "")

            if lang == "en":
                t_en, d_en = entered_t, entered_d
            elif lang == "ru":
                t_ru, d_ru = entered_t, entered_d
                if not t_en.strip():
                    t_en = entered_t
            else:
                t_pl, d_pl = entered_t, entered_d
                if not t_en.strip():
                    t_en = entered_t

            saved = self.store.upsert_custom_lesson_group(
                grp.get("id") if grp else None,
                title=t_en,
                title_ru=t_ru,
                description=d_en,
                title_pl=t_pl,
                description_ru=d_ru,
                description_pl=d_pl,
            )
            self._selected_lesson_group_key = str(saved["id"])
            self._set_status(f"Saved lesson group ({lang_tag}): {entered_t}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Group (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 620, 310)

    # -- Full Single-Language Lesson Editor (Markdown + HTML + All 5 Practice Types!) --

    @staticmethod
    def _serialize_sentence_rows(item: Dict[str, Any]) -> str:
        slots = item.get("slots") or []
        rows = item.get("rows") or []
        if not slots and item.get("tokens"):
            slots = [[t] for t in item["tokens"]]
        lines: List[str] = []
        for i, sl in enumerate(slots):
            sl_list = [str(x).strip() for x in (sl if isinstance(sl, list) else [sl]) if str(x).strip()]
            if not sl_list:
                continue
            head = "/".join(sl_list)
            row_items = rows[i] if i < len(rows) and isinstance(rows[i], list) else []
            wrongs = [str(w).strip() for w in row_items if str(w).strip() and str(w).strip() not in sl_list]
            lines.append(" | ".join([head] + wrongs))
        return "\n".join(lines)

    @staticmethod
    def _parse_sentence_rows(text: str) -> Tuple[List[List[str]], List[List[str]], List[str]]:
        slots: List[List[str]] = []
        rows: List[List[str]] = []
        tokens: List[str] = []
        for raw in text.splitlines():
            line = raw.strip()
            if not line:
                continue
            parts = [p.strip() for p in line.split("|") if p.strip()]
            if not parts:
                continue
            slot = [s.strip() for s in parts[0].split("/") if s.strip()]
            if not slot:
                continue
            row = list(slot)
            for w in parts[1:]:
                if w not in row:
                    row.append(w)
            slots.append(slot)
            rows.append(row)
            tokens.append(slot[0])
        return slots, rows, tokens

    def _edit_lesson_dialog(
        self,
        lesson: Optional[Dict[str, Any]],
        custom_group_id: Optional[str] = None,
        default_position: str = "end",
    ) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(
            f"{'Edit' if lesson else 'Add'} Lesson ({lang_tag})", 1020, 780
        )
        self._make_single_lang_banner(
            f, "Supports Markdown, optional HTML (Light/Dark), and all 5 practice types"
        )

        init_part = (
            self.store.item_part_label(lesson, lang)
            if lesson
            else ("Курс" if lang == "ru" else ("Kurs" if lang == "pl" else "Course"))
        )
        part_var = tk.StringVar(value=init_part)
        lvl_var = tk.StringVar(value=self._level_choice_for(int(lesson.get("level", 2)) if lesson else 2))

        siblings = (
            self.store.main_lessons()
            if custom_group_id is None
            else next(
                (g.get("lessons", []) for g in self.store.custom_lessons["groups"] if g.get("id") == custom_group_id),
                [],
            )
        )
        pos_labels, pos_map = self._build_position_options(
            siblings,
            editing_id=lesson["id"] if lesson else None,
            label_fn=lambda i, x: f"#{x.get('courseNo', i)} {self._item_title(x, lang)[:42]}",
        )
        init_tok = "keep" if lesson else default_position
        init_lbl = next((k for k, v in pos_map.items() if v == init_tok), pos_labels[0])
        pos_var = tk.StringVar(value=init_lbl)

        top = ttk.Frame(f)
        top.pack(fill="x", pady=(0, 6))
        ttk.Label(top, text=f"Topic / Part ({lang_tag}):").pack(side="left")
        ttk.Entry(top, textvariable=part_var).pack(side="left", fill="x", expand=True, padx=(6, 10))
        ttk.Label(top, text="Level:").pack(side="left")
        ttk.Combobox(top, textvariable=lvl_var, values=self._level_choices(), state="readonly", width=11).pack(
            side="left", padx=(4, 10)
        )
        ttk.Label(top, text="Position:").pack(side="left")
        ttk.Combobox(top, textvariable=pos_var, values=pos_labels, state="readonly", width=26).pack(
            side="left", padx=(4, 0)
        )

        init_t = (
            (lesson.get("titleRu", "") if lang == "ru" else (lesson.get("titlePl", "") if lang == "pl" else lesson.get("title", "")))
            if lesson else ""
        )
        init_m = (
            (lesson.get("grammarMdRu", "") if lang == "ru" else (lesson.get("grammarMdPl", "") if lang == "pl" else lesson.get("grammarMd", "")))
            if lesson else ""
        )
        html_l_key = "htmlLight" if lang == "ru" else ("htmlPlLight" if lang == "pl" else "htmlEnLight")
        html_d_key = "htmlDark" if lang == "ru" else ("htmlPlDark" if lang == "pl" else "htmlEnDark")
        init_html_l = "\n\n".join(lesson.get(html_l_key) or []) if lesson else ""
        init_html_d = "\n\n".join(lesson.get(html_d_key) or []) if lesson else ""

        t_var = tk.StringVar(value=str(init_t or ""))
        trow = ttk.Frame(f)
        trow.pack(fill="x", pady=(0, 6))
        ttk.Label(trow, text=f"Lesson Title ({lang_tag}):", width=20).pack(side="left")
        ttk.Entry(trow, textvariable=t_var).pack(side="left", fill="x", expand=True)

        nb = ttk.Notebook(f)
        nb.pack(fill="both", expand=True)

        # -- Tab 1: Markdown Content --------------------------------------
        tab_md = ttk.Frame(nb, padding=8)
        nb.add(tab_md, text=f"Markdown ({lang_tag})")
        md_txt = self._make_markdown_editor(tab_md, dlg, str(init_m or ""), lang_tag, height=16)

        # -- Tab 2: HTML Content (Optional — Light & Dark) ----------------
        tab_html = ttk.Frame(nb, padding=8)
        nb.add(tab_html, text=f"HTML ({lang_tag}, optional)")

        hbar = ttk.Frame(tab_html)
        hbar.pack(fill="x", pady=(0, 6))
        ttk.Label(
            hbar,
            text="Optional HTML overrides Markdown when filled. Leave empty to render Markdown.",
            style="Muted.TLabel",
        ).pack(side="left")

        def insert_html_ex() -> None:
            if html_l_txt.get("1.0", "end-1c").strip():
                if not messagebox.askyesno("Replace HTML?", "Replace current Light HTML with the sample HTML?", parent=dlg):
                    return
            html_l_txt.delete("1.0", "end")
            html_l_txt.insert("1.0", HTML_LESSON_EXAMPLE)
            if not html_d_txt.get("1.0", "end-1c").strip():
                html_d_txt.insert("1.0", HTML_LESSON_EXAMPLE)

        def copy_light_to_dark() -> None:
            html_d_txt.delete("1.0", "end")
            html_d_txt.insert("1.0", html_l_txt.get("1.0", "end-1c"))

        def clear_html() -> None:
            html_l_txt.delete("1.0", "end")
            html_d_txt.delete("1.0", "end")

        hbtns = ttk.Frame(tab_html)
        hbtns.pack(fill="x", pady=(0, 6))
        ttk.Button(hbtns, text="Insert HTML Example", style="Accent.TButton", command=insert_html_ex).pack(side="left", padx=(0, 6))
        ttk.Button(hbtns, text="Copy Light → Dark", command=copy_light_to_dark).pack(side="left", padx=(0, 6))
        ttk.Button(hbtns, text="Clear HTML (Use Markdown)", command=clear_html).pack(side="left")

        ttk.Label(tab_html, text=f"HTML Light Theme ({lang_tag}):", font=self.font_bold).pack(anchor="w")
        hl_wrap, html_l_txt = self._make_scrolled_text(tab_html, height=8, mono=True)
        hl_wrap.pack(fill="both", expand=True, pady=(2, 6))
        html_l_txt.insert("1.0", init_html_l)

        ttk.Label(tab_html, text=f"HTML Dark Theme ({lang_tag}, optional — uses Light if blank):", font=self.font_bold).pack(anchor="w")
        hd_wrap, html_d_txt = self._make_scrolled_text(tab_html, height=7, mono=True)
        hd_wrap.pack(fill="both", expand=True, pady=(2, 0))
        html_d_txt.insert("1.0", init_html_d)

        # -- Tab 3: Practice Exercises (All 5 Types + Examples!) ----------
        tab_pr = ttk.Frame(nb, padding=8)
        ex_list: List[Dict[str, Any]] = self.store.flatten_practices(lesson.get("practices", {}) if lesson else {})
        nb.add(tab_pr, text=f"Practice Exercises ({len(ex_list)})")

        ptools = ttk.Frame(tab_pr)
        ptools.pack(fill="x", pady=(0, 4))

        ex_tree = self._make_treeview(
            tab_pr,
            [
                ("idx", "#", 36),
                ("type", "Type", 130),
                ("prompt", "Prompt / Target", 270),
                ("answer", "Correct Answer", 170),
                ("extra", "Options / Distractors / Rows", 260),
            ],
        )

        type_label_map = dict(PRACTICE_TYPES)

        def format_extra(it: Dict[str, Any]) -> str:
            pt = str(it.get("type", ""))
            ans_list = [str(x) for x in (it.get("answers") or []) if str(x).strip()]
            if pt == "multiple_choice":
                opts = it.get("options") or []
                return f"{len(opts)} opts: " + ", ".join(opts[:5])
            if pt == "multi_select":
                opts = it.get("options") or []
                return f"pick {len(ans_list)} of {len(opts)}: " + ", ".join(opts[:5])
            if pt == "sentence":
                rows = it.get("rows") or []
                return f"{len(rows)} rows (enables Reverse)"
            if pt == "word_type":
                pos = it.get("pos", "noun")
                ds = it.get("distractors") or []
                multi_tag = f" [MULTI {len(ans_list)}]" if len(ans_list) > 1 else ""
                return f"POS={pos}{multi_tag} | wrong: " + ", ".join(ds[:4])
            if pt == "word_order":
                toks = it.get("tokens") or []
                ds = it.get("distractors") or []
                return f"{len(toks)} tiles" + (f" + wrong: {', '.join(ds[:3])}" if ds else "")
            ds = it.get("distractors") or []
            multi_tag = f"[MULTI {len(ans_list)}] " if len(ans_list) > 1 else ""
            return multi_tag + ("wrong: " + ", ".join(ds[:5]) if ds else "")

        def refresh_ex(select_idx: Optional[int] = None) -> None:
            ex_tree.delete(*ex_tree.get_children())
            for i, it in enumerate(ex_list):
                pt = str(it.get("type", "multiple_choice"))
                p_disp = (
                    (it.get("promptPl") or it.get("prompt") or "")
                    if lang == "pl"
                    else ((it.get("promptRu") or it.get("prompt") or "") if lang == "ru" else (it.get("prompt") or ""))
                )
                if pt == "word_type" and not p_disp:
                    p_disp = f"[Pick {it.get('pos', 'noun')}]"
                ans_disp = ", ".join(it.get("answers") or []) or str(it.get("answer", ""))
                ex_tree.insert(
                    "",
                    "end",
                    iid=str(i),
                    values=(
                        i + 1,
                        type_label_map.get(pt, pt).split(" (")[0],
                        p_disp[:70],
                        ans_disp[:55],
                        format_extra(it)[:75],
                    ),
                )
            nb.tab(tab_pr, text=f"Practice Exercises ({len(ex_list)})")
            if select_idx is not None and 0 <= select_idx < len(ex_list):
                ex_tree.selection_set(str(select_idx))
                ex_tree.focus(str(select_idx))
                ex_tree.see(str(select_idx))

        def open_ex_editor(edit_idx: Optional[int] = None) -> None:
            orig = copy.deepcopy(ex_list[edit_idx]) if edit_idx is not None else {
                "type": "multiple_choice",
                "prompt": "",
                "promptRu": "",
                "promptPl": "",
                "answer": "",
                "answers": [],
                "options": [],
                "distractors": [],
                "tokens": [],
                "slots": [],
                "rows": [],
                "pos": "noun",
                "explanation": "",
                "explanationRu": "",
                "explanationPl": "",
            }
            ed, ef, eb = self._make_dialog(
                f"{'Edit' if edit_idx is not None else 'Add'} Practice Exercise ({lang_tag})",
                840,
                720,
                parent=dlg,
            )

            code_to_lbl = {k: v for k, v in PRACTICE_TYPES}
            lbl_to_code = {v: k for k, v in PRACTICE_TYPES}
            init_type = str(orig.get("type") or "multiple_choice")
            if init_type not in code_to_lbl:
                init_type = "multiple_choice"

            type_var = tk.StringVar(value=code_to_lbl[init_type])
            pos_var_ex = tk.StringVar(value=str(orig.get("pos") or "noun"))
            init_prompt = (
                (orig.get("promptPl") or orig.get("prompt") or "")
                if lang == "pl"
                else ((orig.get("promptRu") or orig.get("prompt") or "") if lang == "ru" else (orig.get("prompt") or ""))
            )
            init_expl = (
                (orig.get("explanationPl") or orig.get("explanation") or "")
                if lang == "pl"
                else ((orig.get("explanationRu") or orig.get("explanation") or "") if lang == "ru" else (orig.get("explanation") or ""))
            )
            prompt_var = tk.StringVar(value=str(init_prompt))
            orig_answers = [str(x).strip() for x in (orig.get("answers") or []) if str(x).strip()]
            ans_var = tk.StringVar(value=str(orig.get("answer") or (orig_answers[0] if orig_answers else "")))
            multi_ans_var = tk.StringVar(value=", ".join(orig_answers))
            dist_var = tk.StringVar(value=", ".join(orig.get("distractors") or []))
            tok_var = tk.StringVar(value=", ".join(orig.get("tokens") or []))
            expl_var = tk.StringVar(value=str(init_expl))

            # Top row: Practice Type selector + Insert Ready Example button
            tbar = ttk.Frame(ef)
            tbar.pack(fill="x", pady=(0, 6))
            ttk.Label(tbar, text="Practice Type:", font=self.font_bold).pack(side="left")
            type_combo = ttk.Combobox(
                tbar, textvariable=type_var, values=[v for _, v in PRACTICE_TYPES], state="readonly", width=46
            )
            type_combo.pack(side="left", fill="x", expand=True, padx=(6, 8))

            def load_ready_example() -> None:
                code = lbl_to_code.get(type_var.get(), "multiple_choice")
                ex = PRACTICE_EXAMPLES.get(code)
                if not ex:
                    return
                ex_p = (
                    (ex.get("promptPl") or ex.get("prompt", ""))
                    if lang == "pl"
                    else ((ex.get("promptRu") or ex.get("prompt", "")) if lang == "ru" else ex.get("prompt", ""))
                )
                ex_e = (
                    (ex.get("explanationPl") or ex.get("explanation", ""))
                    if lang == "pl"
                    else ((ex.get("explanationRu") or ex.get("explanation", "")) if lang == "ru" else ex.get("explanation", ""))
                )
                prompt_var.set(ex_p)
                ans_var.set(ex.get("answer", ""))
                multi_ans_var.set(", ".join(ex.get("answers") or []))
                dist_var.set(", ".join(ex.get("distractors") or []))
                tok_var.set(", ".join(ex.get("tokens") or []))
                pos_var_ex.set(ex.get("pos") or "noun")
                expl_var.set(ex_e)
                opts_txt.delete("1.0", "end")
                opts_txt.insert("1.0", "\n".join(ex.get("options") or []))
                rows_txt.delete("1.0", "end")
                rows_txt.insert("1.0", ex.get("rows_text", ""))

            ttk.Button(tbar, text="Insert Ready Example", style="Accent.TButton", command=load_ready_example).pack(side="right")

            # Live Format Guide box (updates automatically per practice type!)
            guide_frame = tk.Frame(
                ef, bg=self.c["panel"], padx=10, pady=8, highlightthickness=1, highlightbackground=self.c["border"]
            )
            guide_frame.pack(fill="x", pady=(0, 8))
            guide_lbl = tk.Label(
                guide_frame,
                text="",
                font=self.font_small,
                bg=self.c["panel"],
                fg=self.c["fg"],
                justify="left",
                anchor="w",
                wraplength=760,
            )
            guide_lbl.pack(fill="x")

            # Common fields
            prompt_row = ttk.Frame(ef)
            prompt_row.pack(fill="x", pady=(0, 6))
            p_lbl_txt = f"Prompt ({lang_tag}, Question / Sentence with ___):"
            ttk.Label(prompt_row, text=p_lbl_txt).pack(anchor="w")
            ttk.Entry(prompt_row, textvariable=prompt_var).pack(fill="x", pady=(2, 0))

            ans_row = ttk.Frame(ef)
            ans_row.pack(fill="x", pady=(0, 6))
            ans_lbl = ttk.Label(ans_row, text="Correct Answer:")
            ans_lbl.pack(anchor="w")
            ttk.Entry(ans_row, textvariable=ans_var).pack(fill="x", pady=(2, 0))

            # Dynamic type-specific container
            dyn = ttk.Frame(ef)
            dyn.pack(fill="both", expand=True, pady=(0, 6))

            # 0) Multiple Correct Answers (for multi_select, and optional for gap_fill / word_type!)
            multi_ans_box = ttk.Frame(dyn)
            multi_ans_lbl = ttk.Label(
                multi_ans_box,
                text="All Correct Answers (comma-separated, 2+ answers — enables multi-select!):",
            )
            multi_ans_lbl.pack(anchor="w")
            ttk.Entry(multi_ans_box, textvariable=multi_ans_var).pack(fill="x", pady=(2, 0))

            # 1) Multiple Choice / Multi-Select options box
            mc_box = ttk.Frame(dyn)
            mc_lbl = ttk.Label(mc_box, text="Answer Options (one per line — include all correct answers + wrong choices):")
            mc_lbl.pack(anchor="w")
            mc_wrap, opts_txt = self._make_scrolled_text(mc_box, height=6)
            mc_wrap.pack(fill="both", expand=True, pady=(2, 0))
            opts_txt.insert("1.0", "\n".join(orig.get("options") or []))

            # 2) POS selector for word_type
            pos_box = ttk.Frame(dyn)
            ttk.Label(pos_box, text="Target Part of Speech (POS):").pack(side="left")
            ttk.Combobox(pos_box, textvariable=pos_var_ex, values=DEFAULT_POS_LIST, width=20).pack(side="left", padx=(6, 0))

            # 3) Word Order tiles
            tok_box = ttk.Frame(dyn)
            ttk.Label(tok_box, text="Ordered Word Tiles (comma-separated, optional — auto-split from Answer if blank):").pack(anchor="w")
            ttk.Entry(tok_box, textvariable=tok_var).pack(fill="x", pady=(2, 0))

            # 4) Distractors (gap_fill, word_order, word_type)
            dist_box = ttk.Frame(dyn)
            ttk.Label(dist_box, text="Distractors / Wrong Choices (comma-separated):").pack(anchor="w")
            ttk.Entry(dist_box, textvariable=dist_var).pack(fill="x", pady=(2, 0))

            # 5) Sentence Builder rows/slots
            sent_box = ttk.Frame(dyn)
            ttk.Label(
                sent_box,
                text="Sentence Rows (one row per word:  correct | wrong1 | wrong2   — use a/b for alternative answers):",
            ).pack(anchor="w")
            sent_wrap, rows_txt = self._make_scrolled_text(sent_box, height=7, mono=True)
            sent_wrap.pack(fill="both", expand=True, pady=(2, 0))
            rows_txt.insert("1.0", self._serialize_sentence_rows(orig))

            # Explanation (per active language, always shown at bottom)
            expl_row = ttk.Frame(ef)
            expl_row.pack(fill="x", pady=(4, 0))
            ttk.Label(expl_row, text=f"Explanation ({lang_tag}, optional, shown after answering):").pack(anchor="w")
            ttk.Entry(expl_row, textvariable=expl_var).pack(fill="x", pady=(2, 0))

            def sync_fields(_e: Any = None) -> None:
                code = lbl_to_code.get(type_var.get(), "multiple_choice")
                guide_lbl.configure(text=PRACTICE_EXAMPLES.get(code, {}).get("guide", ""))
                for w in (multi_ans_box, mc_box, pos_box, tok_box, dist_box, sent_box):
                    w.pack_forget()
                if code == "multi_select":
                    ans_lbl.configure(text="Primary Answer / Display Summary (auto-filled from All Correct Answers):")
                    multi_ans_lbl.configure(text="All Correct Answers (comma-separated, 2+ correct options):")
                    multi_ans_box.pack(fill="x", pady=(0, 6))
                    mc_box.pack(fill="both", expand=True, pady=(0, 4))
                elif code == "multiple_choice":
                    ans_lbl.configure(text="Correct Answer:")
                    mc_box.pack(fill="both", expand=True, pady=(0, 4))
                elif code == "gap_fill":
                    ans_lbl.configure(text="Correct Answer:")
                    multi_ans_lbl.configure(text="Multiple Valid Answers (optional, comma-separated — leave blank for single answer):")
                    multi_ans_box.pack(fill="x", pady=(0, 6))
                    dist_box.pack(fill="x", pady=(0, 6))
                elif code == "word_order":
                    ans_lbl.configure(text="Correct Answer:")
                    tok_box.pack(fill="x", pady=(0, 6))
                    dist_box.pack(fill="x", pady=(0, 6))
                elif code == "sentence":
                    ans_lbl.configure(text="Correct Answer:")
                    sent_box.pack(fill="both", expand=True, pady=(0, 4))
                elif code == "word_type":
                    ans_lbl.configure(text="Correct Answer:")
                    pos_box.pack(fill="x", pady=(0, 6))
                    multi_ans_lbl.configure(text="Multiple Correct Words of this POS (optional, comma-separated — leave blank for 1 word):")
                    multi_ans_box.pack(fill="x", pady=(0, 6))
                    dist_box.pack(fill="x", pady=(0, 6))

            type_combo.bind("<<ComboboxSelected>>", sync_fields)
            sync_fields()

            def save_ex(_e: Any = None) -> None:
                code = lbl_to_code.get(type_var.get(), "multiple_choice")
                ans = ans_var.get().strip()
                multi_ans = [x.strip() for x in re.split(r"[\n,;]+", multi_ans_var.get()) if x.strip()]
                prm = prompt_var.get().strip()
                if code == "multi_select" and not multi_ans and ans:
                    multi_ans = [x.strip() for x in ans.split(",") if x.strip()]
                if not ans and multi_ans:
                    ans = ", ".join(multi_ans)
                if not ans:
                    messagebox.showwarning("Missing Answer", "Please enter the Correct Answer.", parent=ed)
                    return

                item: Dict[str, Any] = copy.deepcopy(orig)
                item["type"] = code
                expl_entered = expl_var.get().strip()
                if lang == "pl":
                    item["promptPl"] = prm
                    if not str(item.get("prompt", "")).strip():
                        item["prompt"] = prm
                    item["explanationPl"] = expl_entered
                    if not str(item.get("explanation", "")).strip():
                        item["explanation"] = expl_entered
                elif lang == "ru":
                    item["promptRu"] = prm
                    if not str(item.get("prompt", "")).strip():
                        item["prompt"] = prm
                    item["explanationRu"] = expl_entered
                    if not str(item.get("explanation", "")).strip():
                        item["explanation"] = expl_entered
                else:
                    item["prompt"] = prm
                    item["explanation"] = expl_entered
                item["answer"] = ans

                dists = [x.strip() for x in dist_var.get().split(",") if x.strip()]
                toks = [x.strip() for x in tok_var.get().split(",") if x.strip()]
                opts = [x.strip() for x in re.split(r"[\n,]+", opts_txt.get("1.0", "end-1c")) if x.strip()]

                if code == "multi_select":
                    if len(multi_ans) < 2:
                        messagebox.showwarning(
                            "Multiple Answers Needed",
                            "Enter at least 2 correct answers (comma-separated) for Multiple Selection.",
                            parent=ed,
                        )
                        return
                    for a in multi_ans:
                        if a not in opts:
                            opts.append(a)
                    if len(opts) < len(multi_ans) + 1:
                        messagebox.showwarning(
                            "Add Distractors",
                            "Add at least 1 wrong option in Answer Options for Multiple Selection.",
                            parent=ed,
                        )
                        return
                    item["answers"] = multi_ans
                    item["answer"] = ", ".join(multi_ans)
                    item["options"] = opts
                    item["distractors"] = [o for o in opts if o not in multi_ans]
                    item.pop("slots", None)
                    item.pop("rows", None)
                elif code == "multiple_choice":
                    if ans not in opts:
                        opts.insert(0, ans)
                    if len(opts) < 2:
                        messagebox.showwarning("More Options Needed", "Enter at least 2 options for Multiple Choice.", parent=ed)
                        return
                    item["options"] = opts
                    item["distractors"] = [o for o in opts if o != ans]
                    item.pop("answers", None)
                    item.pop("slots", None)
                    item.pop("rows", None)
                elif code == "sentence":
                    slots, rows, r_toks = self._parse_sentence_rows(rows_txt.get("1.0", "end-1c"))
                    if not slots:
                        r_toks = ans.split()
                        slots = [[t] for t in r_toks]
                        rows = [[t] for t in r_toks]
                    item["slots"] = slots
                    item["rows"] = rows
                    item["tokens"] = r_toks
                    item["distractors"] = dists
                    item["options"] = []
                    item.pop("answers", None)
                elif code == "word_order":
                    item["tokens"] = toks or ans.split()
                    item["distractors"] = dists
                    item["options"] = []
                    item.pop("answers", None)
                    item.pop("slots", None)
                    item.pop("rows", None)
                elif code == "word_type":
                    item["pos"] = pos_var_ex.get().strip() or "noun"
                    if len(multi_ans) > 1:
                        if ans and ans not in multi_ans and "," not in ans:
                            multi_ans.insert(0, ans)
                        item["answers"] = multi_ans
                        item["answer"] = ", ".join(multi_ans)
                    else:
                        item.pop("answers", None)
                    item["distractors"] = dists
                    item["options"] = []
                    item["tokens"] = []
                    item.pop("slots", None)
                    item.pop("rows", None)
                else:  # gap_fill
                    if len(multi_ans) > 1:
                        if ans and ans not in multi_ans and "," not in ans:
                            multi_ans.insert(0, ans)
                        item["answers"] = multi_ans
                        item["answer"] = ", ".join(multi_ans)
                    else:
                        item.pop("answers", None)
                    item["distractors"] = dists
                    item["options"] = []
                    item["tokens"] = []
                    item.pop("slots", None)
                    item.pop("rows", None)

                if edit_idx is None:
                    ex_list.append(item)
                    new_i = len(ex_list) - 1
                else:
                    ex_list[edit_idx] = item
                    new_i = edit_idx
                ed.destroy()
                refresh_ex(select_idx=new_i)

            ttk.Button(eb, text="Save Exercise (Ctrl+S)", style="Accent.TButton", command=save_ex).pack(side="right", padx=4)
            ttk.Button(eb, text="Cancel", command=ed.destroy).pack(side="right", padx=4)
            ed.bind("<Control-s>", save_ex)
            self._show_dialog(ed, 840, 720, parent=dlg)

        def add_all_type_examples() -> None:
            for code, _lbl in PRACTICE_TYPES:
                ex = PRACTICE_EXAMPLES[code]
                it: Dict[str, Any] = {
                    "type": code,
                    "prompt": ex.get("prompt", ""),
                    "promptRu": ex.get("promptRu", ""),
                    "promptPl": ex.get("promptPl", ""),
                    "answer": ex.get("answer", ""),
                    "options": list(ex.get("options") or []),
                    "distractors": list(ex.get("distractors") or []),
                    "tokens": list(ex.get("tokens") or []),
                    "explanation": ex.get("explanation", ""),
                    "explanationRu": ex.get("explanationRu", ""),
                    "explanationPl": ex.get("explanationPl", ""),
                }
                if ex.get("answers"):
                    it["answers"] = list(ex["answers"])
                if code == "sentence":
                    slots, rows, toks = self._parse_sentence_rows(ex.get("rows_text", ""))
                    it["slots"] = slots
                    it["rows"] = rows
                    it["tokens"] = toks
                if code == "word_type":
                    it["pos"] = ex.get("pos", "adjective")
                ex_list.append(it)
            refresh_ex(select_idx=len(ex_list) - 1)

        def sel_ex_idx() -> Optional[int]:
            sid = self._tree_selected_id(ex_tree)
            return int(sid) if sid is not None and sid.isdigit() else None

        def edit_sel_ex() -> None:
            i = sel_ex_idx()
            if i is None:
                messagebox.showinfo("Select Exercise", "Select an exercise first.", parent=dlg)
                return
            open_ex_editor(i)

        def dup_sel_ex() -> None:
            i = sel_ex_idx()
            if i is None:
                return
            ex_list.insert(i + 1, copy.deepcopy(ex_list[i]))
            refresh_ex(select_idx=i + 1)

        def move_sel_ex(delta: int) -> None:
            i = sel_ex_idx()
            if i is None:
                return
            ni = i + delta
            if 0 <= ni < len(ex_list):
                ex_list[i], ex_list[ni] = ex_list[ni], ex_list[i]
                refresh_ex(select_idx=ni)

        def del_sel_ex() -> None:
            i = sel_ex_idx()
            if i is None:
                return
            ex_list.pop(i)
            refresh_ex(select_idx=min(i, len(ex_list) - 1) if ex_list else None)

        ttk.Button(ptools, text="+ Add Exercise", style="Accent.TButton", command=lambda: open_ex_editor(None)).pack(side="left", padx=(0, 4))
        ttk.Button(ptools, text="+ Insert Examples (All 5 Types)", command=add_all_type_examples).pack(side="left", padx=(0, 8))
        ttk.Button(ptools, text="Edit", command=edit_sel_ex).pack(side="left", padx=2)
        ttk.Button(ptools, text="Duplicate", command=dup_sel_ex).pack(side="left", padx=2)
        ttk.Button(ptools, text="▲", width=3, command=lambda: move_sel_ex(-1)).pack(side="left", padx=2)
        ttk.Button(ptools, text="▼", width=3, command=lambda: move_sel_ex(1)).pack(side="left", padx=2)
        ttk.Button(ptools, text="Delete", style="Danger.TButton", command=del_sel_ex).pack(side="left", padx=(6, 0))
        ex_tree.bind("<Double-1>", lambda _e: edit_sel_ex())
        refresh_ex()

        def save(_e: Any = None) -> None:
            entered_t = t_var.get().strip()
            entered_m = md_txt.get("1.0", "end-1c")
            entered_p = part_var.get().strip()
            if not entered_t:
                messagebox.showwarning("Missing Title", f"Please enter a Lesson Title ({lang_tag}).", parent=dlg)
                return

            p_en = str(lesson.get("part", "") if lesson else "")
            p_ru = str(lesson.get("partRu", "") if lesson else "")
            p_pl = str(lesson.get("partPl", "") if lesson else "")
            t_en = str(lesson.get("title", "") if lesson else "")
            t_ru = str(lesson.get("titleRu", "") if lesson else "")
            t_pl = str(lesson.get("titlePl", "") if lesson else "")
            m_en = str(lesson.get("grammarMd", "") if lesson else "")
            m_ru = str(lesson.get("grammarMdRu", "") if lesson else "")
            m_pl = str(lesson.get("grammarMdPl", "") if lesson else "")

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

            hl_raw = html_l_txt.get("1.0", "end-1c").strip()
            hd_raw = html_d_txt.get("1.0", "end-1c").strip()
            html_updates: Dict[str, List[str]] = {
                html_l_key: [hl_raw] if hl_raw else [],
                html_d_key: [hd_raw] if hd_raw else ([hl_raw] if hl_raw else []),
            }

            pos_tok = pos_map.get(pos_var.get(), "keep")
            if custom_group_id is None:
                saved = self.store.upsert_main_lesson(
                    lesson_id=lesson["id"] if lesson else None,
                    part=p_en,
                    part_ru=p_ru,
                    part_pl=p_pl,
                    title=t_en,
                    title_ru=t_ru,
                    grammar_md=m_en,
                    grammar_md_ru=m_ru,
                    level=self._parse_level_choice(lvl_var.get()),
                    flat_practices=ex_list,
                    title_pl=t_pl,
                    grammar_md_pl=m_pl,
                    insert_position=pos_tok,
                    html_updates=html_updates,
                )
            else:
                saved = self.store.upsert_custom_lesson(
                    group_id=custom_group_id,
                    lesson_id=lesson["id"] if lesson else None,
                    part=p_en,
                    part_ru=p_ru,
                    part_pl=p_pl,
                    title=t_en,
                    title_ru=t_ru,
                    grammar_md=m_en,
                    grammar_md_ru=m_ru,
                    level=self._parse_level_choice(lvl_var.get()),
                    flat_practices=ex_list,
                    title_pl=t_pl,
                    grammar_md_pl=m_pl,
                    insert_position=pos_tok,
                    html_updates=html_updates,
                )
            self._set_status(f"Saved lesson #{saved['id']} ({lang_tag}): {entered_t} ({len(ex_list)} exercises)")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Lesson (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 1020, 780)
