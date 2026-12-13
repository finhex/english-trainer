"""Vocabulary section: All Words, Edit Word (+ Custom Dicts tab), and Vocab Categories."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk

from .constants import DEFAULT_POS_LIST, PAGE_SIZE


class VocabMixin:
    # =====================================================================
    # SECTION 6: VOCABULARY (Main + Custom + EN/RU/PL + Selectable POS!)
    # =====================================================================

    def _export_all_words_dialog(self) -> None:
        lang = self.active_lang
        all_words = self.store.all_words_tagged()
        repo_root = self.store.assets_dir.parent.parent
        dest_path = (repo_root / "exports" / f"all_words_{lang}.json").resolve()

        proceed = messagebox.askyesno(
            "Export All Words (.json)",
            f"Export all {len(all_words)} words ({lang.upper()}) as JSON to this file?\n\n"
            f"Path:\n{dest_path}\n\n"
            "Click Yes to export or No to cancel.",
            parent=self.root,
        )
        if not proceed:
            return
        try:
            saved_path, count = self.store.export_all_words_json(dest_path, lang=lang, items=all_words)
            self._set_status(f"Exported {count} words (JSON) to {saved_path}")
            messagebox.showinfo(
                "Export Complete",
                f"Successfully exported {count} words as JSON!\n\nSaved to:\n{saved_path}",
                parent=self.root,
            )
        except Exception as exc:
            messagebox.showerror("Export Failed", f"Could not export word list:\n{exc}", parent=self.root)

    def _view_vocab(self) -> None:
        self._make_section_header(
            self.workspace,
            "Vocabulary — Main & Custom Words (EN · RU · PL)",
            [
                ("+ Add New Word", lambda: self._edit_word_dialog(None, "main"), "Accent.TButton"),
                ("Export All Words (.json)", self._export_all_words_dialog, ""),
                ("Rename CEFR Levels", self._rename_levels_dialog, ""),
            ],
        )

        filt = ttk.Frame(self.workspace)
        filt.pack(fill="x", pady=(8, 0))
        q_var = tk.StringVar()
        lvl_var = tk.StringVar(value="All Levels")
        pos_var = tk.StringVar(value="All POS")
        src_var = tk.StringVar(value="All")
        page_state = {"page": 0, "items": []}

        sbar = self._make_search_bar(filt, q_var, lambda: refresh(reset_page=True))
        sbar.pack(side="left", fill="x", expand=True, padx=(0, 8))

        lvl_box = ttk.Combobox(
            filt,
            textvariable=lvl_var,
            values=["All Levels"] + self._level_choices(),
            state="readonly",
            width=13,
        )
        lvl_box.pack(side="left", padx=3)
        lvl_box.bind("<<ComboboxSelected>>", lambda _e: refresh(reset_page=True))

        pos_box = ttk.Combobox(
            filt,
            textvariable=pos_var,
            values=["All POS"] + DEFAULT_POS_LIST,
            state="readonly",
            width=14,
        )
        pos_box.pack(side="left", padx=3)
        pos_box.bind("<<ComboboxSelected>>", lambda _e: refresh(reset_page=True))

        src_box = ttk.Combobox(
            filt,
            textvariable=src_var,
            values=["All", "Main only", "Custom only"],
            state="readonly",
            width=12,
        )
        src_box.pack(side="left", padx=3)
        src_box.bind("<<ComboboxSelected>>", lambda _e: refresh(reset_page=True))

        tree = self._make_treeview(
            self.workspace,
            [
                ("word", "Word (EN)", 160),
                ("src", "Source", 72),
                ("lvl", "Level", 68),
                ("pos", "POS", 130),
                ("ru", "Russian (RU)", 220),
                ("pl", "Polish (PL)", 220),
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

        _, update_pager = self._make_pagination_bar(self.workspace, step_page, jump_page)

        footer = ttk.Frame(self.workspace)
        footer.pack(fill="x")

        def selected_entry() -> Optional[Tuple[str, Dict[str, Any]]]:
            sid = self._tree_selected_id(tree)
            if sid is None:
                return None
            idx = int(sid)
            p = page_state["page"]
            full_idx = p * PAGE_SIZE + idx
            if 0 <= full_idx < len(page_state["items"]):
                return page_state["items"][full_idx]
            return None

        def on_edit() -> None:
            found = selected_entry()
            if not found:
                messagebox.showinfo("Select Word", "Select a word to edit first.")
                return
            src, w = found
            self._edit_word_dialog(w, src)

        def on_delete() -> None:
            found = selected_entry()
            if not found:
                messagebox.showinfo("Select Word", "Select a word to delete first.")
                return
            _, w = found
            if messagebox.askyesno("Confirm Delete", f"Delete word '{w.get('word')}' from vocabulary?"):
                self.store.delete_word(str(w.get("word", "")))
                self._set_status(f"Deleted word: {w.get('word')}")
                refresh(reset_page=False)

        ttk.Button(footer, text="Edit Selected Word", style="Accent.TButton", command=on_edit).pack(side="right", padx=3)
        ttk.Button(footer, text="Delete Word", style="Danger.TButton", command=on_delete).pack(side="right", padx=3)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(reset_page: bool = False) -> None:
            q = q_var.get().strip().lower()
            lf = lvl_var.get()
            pf = pos_var.get().lower()
            sf_val = src_var.get()
            lvl_num = int(lf.split(":")[0]) if ":" in lf else None

            res: List[Tuple[str, Dict[str, Any]]] = []
            for src, w in self.store.all_words_tagged():
                if sf_val == "Main only" and src != "main":
                    continue
                if sf_val == "Custom only" and src != "custom":
                    continue
                if lvl_num is not None and int(w.get("level", 1)) != lvl_num:
                    continue
                w_pos = [str(p).lower() for p in (w.get("pos") or [])]
                if pf != "all pos" and pf not in w_pos:
                    continue
                if q:
                    w_txt = str(w.get("word", "")).lower()
                    ru_txt = " ".join(str(r) for r in (w.get("ru") or [])).lower()
                    pl_txt = " ".join(self.store.word_pl_translations(w)).lower()
                    if q not in w_txt and q not in ru_txt and q not in pl_txt:
                        continue
                res.append((src, w))
            page_state["items"] = res
            if reset_page:
                page_state["page"] = 0
            render_page()

        def render_page() -> None:
            tree.delete(*tree.get_children())
            items = page_state["items"]
            total = len(items)
            total_pages = max(1, (total + PAGE_SIZE - 1) // PAGE_SIZE)
            p = min(page_state["page"], total_pages - 1)
            page_state["page"] = p
            start = p * PAGE_SIZE
            chunk = items[start : start + PAGE_SIZE]
            for i, (src, w) in enumerate(chunk):
                pl_vals = self.store.word_pl_translations(w)
                tree.insert(
                    "",
                    "end",
                    iid=str(i),
                    values=(
                        w.get("word", ""),
                        "Custom" if src == "custom" else "Main",
                        self.store.level_label(int(w.get("level", 1))),
                        ", ".join(w.get("pos") or []),
                        ", ".join((w.get("ru") or [])[:4]),
                        ", ".join(pl_vals[:4]),
                    ),
                )
            update_pager(start, len(chunk), total, p, total_pages, "words")

        refresh(reset_page=True)

    def _edit_word_dialog(self, word_obj: Optional[Dict[str, Any]], default_target: str) -> None:
        dlg, f, btns = self._make_dialog("Edit Word" if word_obj else "Add New Vocabulary Word", 920, 760)

        target_var = tk.StringVar(value=default_target)
        word_var = tk.StringVar(value=word_obj.get("word", "") if word_obj else "")
        lvl_var = tk.StringVar(value=self._level_choice_for(int(word_obj.get("level", 1)) if word_obj else 2))
        ru_var = tk.StringVar(value=", ".join(word_obj.get("ru") or []) if word_obj else "")
        pl_var = tk.StringVar(value=", ".join(self.store.word_pl_translations(word_obj)) if word_obj else "")

        existing_pos = [str(p).strip().lower() for p in (word_obj.get("pos") or ["noun"])] if word_obj else ["noun"]
        extra_pos = [p for p in existing_pos if p not in DEFAULT_POS_LIST]
        extra_pos_var = tk.StringVar(value=", ".join(extra_pos))

        existing_def = ""
        if word_obj and isinstance(word_obj.get("senses"), list) and word_obj["senses"]:
            existing_def = str(word_obj["senses"][0].get("definition", ""))
        def_var = tk.StringVar(value=existing_def)

        nb = ttk.Notebook(f)
        nb.pack(fill="both", expand=True)

        # -- Tab 1: Word Details ------------------------------------------
        tab_main = ttk.Frame(nb, padding=8)
        nb.add(tab_main, text="Word Details")

        top = ttk.Frame(tab_main)
        top.pack(fill="x", pady=(0, 8))
        ttk.Label(top, text="Save into:").pack(side="left")
        ttk.Combobox(top, textvariable=target_var, values=["main", "custom"], state="readonly", width=11).pack(
            side="left", padx=(6, 16)
        )
        ttk.Label(top, text="CEFR Level:").pack(side="left")
        ttk.Combobox(top, textvariable=lvl_var, values=self._level_choices(), state="readonly", width=12).pack(
            side="left", padx=(6, 0)
        )

        ttk.Label(tab_main, text="English Word:").pack(anchor="w")
        ttk.Entry(tab_main, textvariable=word_var).pack(fill="x", pady=(2, 8))

        ttk.Label(tab_main, text="Parts of Speech (click to select):").pack(anchor="w")
        pos_grid = ttk.Frame(tab_main)
        pos_grid.pack(fill="x", pady=(2, 6))
        pos_vars: Dict[str, tk.BooleanVar] = {}
        cols = 6
        for idx, ptag in enumerate(DEFAULT_POS_LIST):
            bv = tk.BooleanVar(value=(ptag in existing_pos))
            pos_vars[ptag] = bv
            ttk.Checkbutton(pos_grid, text=ptag, variable=bv).grid(
                row=idx // cols, column=idx % cols, sticky="w", padx=(0, 10), pady=1
            )

        extra_row = ttk.Frame(tab_main)
        extra_row.pack(fill="x", pady=(0, 8))
        ttk.Label(extra_row, text="Other POS (optional):").pack(side="left")
        ttk.Entry(extra_row, textvariable=extra_pos_var).pack(side="left", fill="x", expand=True, padx=(6, 0))

        tr_grid = ttk.Frame(tab_main)
        tr_grid.pack(fill="x", pady=(0, 8))
        tr_grid.columnconfigure(1, weight=1)
        ttk.Label(tr_grid, text="Russian (RU):").grid(row=0, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(tr_grid, textvariable=ru_var).grid(row=0, column=1, sticky="ew", pady=2)
        ttk.Label(tr_grid, text="Polish (PL):").grid(row=1, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(tr_grid, textvariable=pl_var).grid(row=1, column=1, sticky="ew", pady=2)
        ttk.Label(tr_grid, text="Definition (EN):").grid(row=2, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(tr_grid, textvariable=def_var).grid(row=2, column=1, sticky="ew", pady=2)

        ttk.Label(tab_main, text="Simple Explanation (optional):").pack(anchor="w")
        simple_wrap, simple_txt = self._make_scrolled_text(tab_main, height=3)
        simple_wrap.pack(fill="both", expand=True, pady=(2, 6))
        if word_obj:
            simple_txt.insert("1.0", word_obj.get("simple", ""))

        ttk.Label(tab_main, text="Example Sentences (one per line):").pack(anchor="w")
        ex_wrap, ex_txt = self._make_scrolled_text(tab_main, height=4)
        ex_wrap.pack(fill="both", expand=True, pady=(2, 4))
        if word_obj:
            ex_txt.insert("1.0", "\n".join(word_obj.get("myExamples") or []))

        # -- Tab 2: Custom Dictionaries (per-word entries + create new) ---
        tab_dicts = ttk.Frame(nb, padding=8)
        nb.add(tab_dicts, text=f"Custom Dictionaries ({len(self.store.custom_dicts['dictionaries'])})")

        # Working copy of this word's custom dictionary entries (None = delete)
        init_word_key = str(word_obj.get("word", "") if word_obj else "").strip().lower()
        pending_dicts: Dict[str, Optional[Dict[str, Any]]] = {}
        if init_word_key:
            for code, entry in self.store.get_word_dictionary_entries(init_word_key).items():
                pending_dicts[code] = dict(entry)

        d_top = ttk.Frame(tab_dicts)
        d_top.pack(fill="x", pady=(0, 6))
        ttk.Label(
            d_top,
            text="Assign or edit custom dictionary entries for this word (shown as Dictionary tabs in the app):",
            style="Muted.TLabel",
        ).pack(side="left", fill="x", expand=True)

        d_tree = self._make_treeview(
            tab_dicts,
            [
                ("code", "Code", 100),
                ("name", "Dictionary", 200),
                ("status", "Entry for Word", 460),
            ],
        )
        d_tree.configure(height=6)

        form_box = ttk.LabelFrame(tab_dicts, text="Selected Dictionary Entry for This Word", padding=8)
        form_box.pack(fill="both", expand=True, pady=(6, 0))

        active_dict_code: Dict[str, Optional[str]] = {"code": None}
        sel_dict_lbl = ttk.Label(form_box, text="Select a dictionary above to edit its entry for this word.", font=self.font_bold)
        sel_dict_lbl.pack(anchor="w", pady=(0, 6))

        dgrid = ttk.Frame(form_box)
        dgrid.pack(fill="x", pady=(0, 4))
        dgrid.columnconfigure(1, weight=1)
        d_tr_var = tk.StringVar()
        d_pos_var = tk.StringVar()
        d_def_var = tk.StringVar()
        d_notes_var = tk.StringVar()

        ttk.Label(dgrid, text="Translations (comma-sep):").grid(row=0, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(dgrid, textvariable=d_tr_var).grid(row=0, column=1, sticky="ew", pady=2)
        ttk.Label(dgrid, text="Part of Speech (optional):").grid(row=1, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(dgrid, textvariable=d_pos_var).grid(row=1, column=1, sticky="ew", pady=2)
        ttk.Label(dgrid, text="Definition (optional):").grid(row=2, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(dgrid, textvariable=d_def_var).grid(row=2, column=1, sticky="ew", pady=2)
        ttk.Label(dgrid, text="Notes / Mnemonic:").grid(row=3, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(dgrid, textvariable=d_notes_var).grid(row=3, column=1, sticky="ew", pady=2)

        ttk.Label(form_box, text="Examples (one per line, optional):").pack(anchor="w")
        d_ex_wrap, d_ex_txt = self._make_scrolled_text(form_box, height=3)
        d_ex_wrap.pack(fill="both", expand=True, pady=(2, 6))

        def _read_current_dict_form() -> Dict[str, Any]:
            return {
                "translations": [x.strip() for x in d_tr_var.get().split(",") if x.strip()],
                "pos": d_pos_var.get().strip(),
                "definition": d_def_var.get().strip(),
                "examples": [x.strip() for x in d_ex_txt.get("1.0", "end-1c").splitlines() if x.strip()],
                "notes": d_notes_var.get().strip(),
            }

        def _has_any_content(entry: Dict[str, Any]) -> bool:
            return bool(entry.get("translations") or entry.get("definition") or entry.get("examples") or entry.get("notes"))

        def commit_current_dict_form() -> None:
            code = active_dict_code["code"]
            if not code:
                return
            entry = _read_current_dict_form()
            if _has_any_content(entry):
                pending_dicts[code] = entry
            else:
                if code in pending_dicts:
                    pending_dicts[code] = None

        syncing_tree = {"busy": False}

        def _dict_summary(code: str) -> str:
            ent = pending_dicts.get(code)
            if ent:
                parts: List[str] = []
                if ent.get("translations"):
                    parts.append(", ".join(ent["translations"][:4]))
                if ent.get("definition"):
                    parts.append(ent["definition"][:60])
                if ent.get("notes") and not parts:
                    parts.append(ent["notes"][:60])
                return " · ".join(parts) or "(custom entry)"
            return "— (not set for this word)"

        def _update_single_row(code: Optional[str]) -> None:
            if not code or not d_tree.exists(code):
                return
            info = self.store.custom_dicts["dictionaries"].get(code, {})
            d_tree.item(code, values=(code, info.get("name", code), _dict_summary(code)))

        def refresh_dict_tree(select_code: Optional[str] = None) -> None:
            syncing_tree["busy"] = True
            try:
                dicts = self.store.custom_dicts["dictionaries"]
                nb.tab(tab_dicts, text=f"Custom Dictionaries ({len(dicts)})")
                d_tree.delete(*d_tree.get_children())
                for code, info in dicts.items():
                    d_tree.insert("", "end", iid=code, values=(code, info.get("name", code), _dict_summary(code)))
                target_sel = select_code or active_dict_code["code"]
                if target_sel and d_tree.exists(target_sel):
                    d_tree.selection_set(target_sel)
                    d_tree.focus(target_sel)
                    d_tree.see(target_sel)
            finally:
                syncing_tree["busy"] = False

        def load_dict_into_form(code: str) -> None:
            prev_code = active_dict_code["code"]
            if prev_code and prev_code != code:
                commit_current_dict_form()
                _update_single_row(prev_code)
            active_dict_code["code"] = code
            dinfo = self.store.custom_dicts["dictionaries"].get(code, {})
            sel_dict_lbl.configure(text=f"Dictionary: {dinfo.get('name', code)} [{code}]")
            ent = pending_dicts.get(code) or {}
            d_tr_var.set(", ".join(ent.get("translations") or []))
            d_pos_var.set(str(ent.get("pos") or ""))
            d_def_var.set(str(ent.get("definition") or ""))
            d_notes_var.set(str(ent.get("notes") or ""))
            d_ex_txt.delete("1.0", "end")
            d_ex_txt.insert("1.0", "\n".join(ent.get("examples") or []))

        def on_select_dict(_e: Any = None) -> None:
            if syncing_tree["busy"]:
                return
            sid = self._tree_selected_id(d_tree)
            if sid and sid != active_dict_code["code"]:
                load_dict_into_form(sid)

        def on_apply_dict() -> None:
            code = active_dict_code["code"]
            if not code:
                messagebox.showinfo("Select Dictionary", "Select a dictionary from the list first.", parent=dlg)
                return
            commit_current_dict_form()
            _update_single_row(code)

        def on_clear_dict() -> None:
            code = active_dict_code["code"]
            if not code:
                return
            pending_dicts[code] = None
            d_tr_var.set("")
            d_pos_var.set("")
            d_def_var.set("")
            d_notes_var.set("")
            d_ex_txt.delete("1.0", "end")
            _update_single_row(code)

        def on_new_dict_inline() -> None:
            def _after_add(new_code: str) -> None:
                load_dict_into_form(new_code)
                refresh_dict_tree(select_code=new_code)
            self._add_lang_dialog(parent=dlg, on_created=_after_add)

        ttk.Button(d_top, text="+ New Dictionary", style="Accent.TButton", command=on_new_dict_inline).pack(side="right")

        df_btns = ttk.Frame(form_box)
        df_btns.pack(fill="x")
        ttk.Button(df_btns, text="Apply Entry", style="Accent.TButton", command=on_apply_dict).pack(side="right", padx=(4, 0))
        ttk.Button(df_btns, text="Clear Entry", command=on_clear_dict).pack(side="right", padx=4)

        all_codes = list(self.store.custom_dicts["dictionaries"].keys())
        first_c = next((c for c in all_codes if pending_dicts.get(c)), all_codes[0]) if all_codes else None
        if first_c:
            load_dict_into_form(first_c)
        refresh_dict_tree(select_code=first_c)
        d_tree.bind("<<TreeviewSelect>>", on_select_dict)

        def save(_e: Any = None) -> None:
            if not word_var.get().strip():
                messagebox.showwarning("Missing Word", "Please enter an English word.", parent=dlg)
                return
            commit_current_dict_form()
            chosen_pos = [p for p, bv in pos_vars.items() if bv.get()]
            chosen_pos.extend([x.strip().lower() for x in extra_pos_var.get().split(",") if x.strip()])
            if not chosen_pos:
                chosen_pos = ["noun"]
            orig_w = word_obj.get("word") if word_obj else None
            saved = self.store.upsert_word(
                original_word=orig_w,
                target=target_var.get(),
                word=word_var.get(),
                level=self._parse_level_choice(lvl_var.get()),
                pos_list=chosen_pos,
                ru_list=[x.strip() for x in ru_var.get().split(",") if x.strip()],
                pl_list=[x.strip() for x in pl_var.get().split(",") if x.strip()],
                simple=simple_txt.get("1.0", "end-1c"),
                examples=[x.strip() for x in ex_txt.get("1.0", "end-1c").splitlines() if x.strip()],
                definition=def_var.get(),
            )
            if orig_w and orig_w.strip().lower() != saved["word"].strip().lower():
                self.store.rename_word_in_dictionaries(orig_w, saved["word"])
            dict_saved_count = 0
            for code, ent in pending_dicts.items():
                if code not in self.store.custom_dicts["dictionaries"]:
                    continue
                if ent is None or not _has_any_content(ent):
                    self.store.delete_dictionary_entry(code, saved["word"])
                else:
                    self.store.upsert_dictionary_entry(
                        code,
                        saved["word"],
                        translations=ent.get("translations") or [],
                        pos=ent.get("pos") or "",
                        definition=ent.get("definition") or "",
                        examples=ent.get("examples") or [],
                        notes=ent.get("notes") or "",
                    )
                    dict_saved_count += 1
            self._set_status(
                f"Saved word '{saved['word']}' into {target_var.get()} vocabulary"
                + (f" + {dict_saved_count} custom dict(s)." if dict_saved_count else ".")
            )
            dlg.destroy()
            self.render_section()

        def fill_word_example() -> None:
            if word_var.get().strip():
                if not messagebox.askyesno(
                    "Fill Word Example?",
                    "Replace the current fields with a sample vocabulary word?",
                    parent=dlg,
                ):
                    return
            word_var.set("resilient")
            lvl_var.set(self._level_choice_for(4))
            for ptag, bv in pos_vars.items():
                bv.set(ptag == "adjective")
            extra_pos_var.set("")
            ru_var.set("устойчивый, стойкий, жизнестойкий")
            pl_var.set("odporny, wytrzymały, elastyczny")
            def_var.set("able to recover quickly from difficult conditions or setbacks")
            simple_txt.delete("1.0", "end")
            simple_txt.insert("1.0", "Bounces back quickly after problems or stress.")
            ex_txt.delete("1.0", "end")
            ex_txt.insert(
                "1.0",
                "Children are often more resilient than adults expect.\n"
                "We need to build a resilient system that handles traffic spikes.",
            )

        ttk.Button(btns, text="Fill Example", command=fill_word_example).pack(side="left", padx=4)
        ttk.Button(btns, text="Save Word (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 920, 760)

    # =====================================================================
    # SECTION 7: VOCAB CATEGORIES (EN · RU · PL + Reorder + Word Picker!)
    # =====================================================================

    def _view_vocab_groups(self) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        self._make_section_header(
            self.workspace,
            f"Vocabulary Categories — {self._lang_name(lang)}",
            [("+ New Category", lambda: self._edit_vocab_group_dialog(None), "Accent.TButton")],
        )

        q_var = tk.StringVar()
        self._make_search_bar(self.workspace, q_var, lambda: refresh()).pack(fill="x", pady=(8, 0))

        tree = self._make_treeview(
            self.workspace,
            [
                ("title", f"Category Title ({lang_tag})", 300),
                ("langs", "Versions", 100),
                ("count", "Words", 65),
                ("preview", "Preview", 360),
            ],
        )

        footer = ttk.Frame(self.workspace)
        footer.pack(fill="x")
        cnt_lbl = ttk.Label(footer, text="", style="Muted.TLabel")
        cnt_lbl.pack(side="left")

        def selected_grp() -> Optional[Dict[str, Any]]:
            sid = self._tree_selected_id(tree)
            if not sid:
                return None
            return next((g for g in self.store.custom_vocab_groups["groups"] if str(g.get("id")) == sid), None)

        def on_edit() -> None:
            g = selected_grp()
            if not g:
                messagebox.showinfo("Select Category", "Select a vocabulary category first.")
                return
            self._edit_vocab_group_dialog(g)

        def on_insert_rel(kind: str) -> None:
            g = selected_grp()
            pos = f"{kind}:{g['id']}" if g else "end"
            self._edit_vocab_group_dialog(None, default_position=pos)

        def on_move(delta: int) -> None:
            g = selected_grp()
            if not g:
                return
            gid = str(g["id"])
            if self.store.move_vocab_group(gid, delta):
                refresh(select_id=gid)

        def on_set_pos() -> None:
            g = selected_grp()
            if not g:
                messagebox.showinfo("Select Category", "Select a vocabulary category first.")
                return
            total = len(self.store.custom_vocab_groups["groups"])
            gid = str(g["id"])
            cur_idx = next(
                (i for i, x in enumerate(self.store.custom_vocab_groups["groups"]) if str(x.get("id")) == gid),
                0,
            )
            pos = simpledialog.askinteger(
                "Move Vocabulary Category to Position",
                f"Move '{self._item_title(g, lang)}' to position (1 .. {total}):",
                initialvalue=cur_idx + 1,
                minvalue=1,
                maxvalue=max(1, total),
                parent=self.root,
            )
            if pos is not None and self.store.set_vocab_group_position(gid, pos):
                self._set_status(f"Moved category to position #{pos}.")
                refresh(select_id=gid)

        def on_delete() -> None:
            g = selected_grp()
            if g and messagebox.askyesno("Confirm Delete", f"Delete vocab category '{self._item_title(g, lang)}'?"):
                self.store.delete_vocab_group(str(g["id"]))
                self._set_status(f"Deleted vocab category: {g.get('title')}")
                refresh()

        ttk.Button(footer, text="Edit Category", style="Accent.TButton", command=on_edit).pack(side="right", padx=2)
        ttk.Button(footer, text="Delete", style="Danger.TButton", command=on_delete).pack(side="right", padx=2)
        ttk.Button(footer, text="+ After", command=lambda: on_insert_rel("after")).pack(side="right", padx=2)
        ttk.Button(footer, text="+ Before", command=lambda: on_insert_rel("before")).pack(side="right", padx=2)
        ttk.Button(footer, text="Pos #", command=on_set_pos).pack(side="right", padx=2)
        ttk.Button(footer, text="▼ Down", command=lambda: on_move(1)).pack(side="right", padx=2)
        ttk.Button(footer, text="▲ Up", command=lambda: on_move(-1)).pack(side="right", padx=2)
        tree.bind("<Double-1>", lambda _e: on_edit())

        def refresh(select_id: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            q = q_var.get().strip().lower()
            groups = self.store.custom_vocab_groups["groups"]
            shown = 0
            for idx, g in enumerate(groups, start=1):
                ws = g.get("words") or []
                if q:
                    hay = " ".join([
                        str(g.get("title", "")),
                        str(g.get("titleRu", "")),
                        str(g.get("titlePl", "")),
                        " ".join(ws),
                    ]).lower()
                    if q not in hay:
                        continue
                shown += 1
                tree.insert(
                    "",
                    "end",
                    iid=str(g["id"]),
                    values=(
                        f"{idx}. {self._item_title(g, lang)}",
                        self._lang_badge(g, check_md=False),
                        len(ws),
                        ", ".join(ws[:7]),
                    ),
                )
            if select_id and tree.exists(select_id):
                tree.selection_set(select_id)
                tree.focus(select_id)
                tree.see(select_id)
            cnt_lbl.configure(text=f"{shown} vocabulary categories")

        refresh()

    def _edit_vocab_group_dialog(
        self, grp: Optional[Dict[str, Any]], default_position: str = "end"
    ) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        dlg, f, btns = self._make_dialog(
            f"{'Edit' if grp else 'New'} Vocabulary Category ({lang_tag})", 920, 680
        )
        self._make_single_lang_banner(f)

        init_t = (
            (grp.get("titleRu", "") if lang == "ru" else (grp.get("titlePl", "") if lang == "pl" else grp.get("title", "")))
            if grp else ""
        )
        t_var = tk.StringVar(value=str(init_t or ""))
        desc_var = tk.StringVar(value=grp.get("description", "") if grp else "")

        pos_labels, pos_map = self._build_position_options(
            self.store.custom_vocab_groups["groups"],
            editing_id=grp["id"] if grp else None,
            label_fn=lambda i, x: f"#{i} {self._item_title(x, lang)[:40]}",
        )
        init_tok = "keep" if grp else default_position
        init_lbl = next((k for k, v in pos_map.items() if v == init_tok), pos_labels[0])
        pos_var = tk.StringVar(value=init_lbl)

        tg = ttk.Frame(f)
        tg.pack(fill="x", pady=(0, 8))
        tg.columnconfigure(1, weight=1)
        ttk.Label(tg, text=f"Category Title ({lang_tag}):").grid(row=0, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(tg, textvariable=t_var).grid(row=0, column=1, sticky="ew", pady=2)
        ttk.Label(tg, text="Description:").grid(row=1, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Entry(tg, textvariable=desc_var).grid(row=1, column=1, sticky="ew", pady=2)
        ttk.Label(tg, text="Position:").grid(row=2, column=0, sticky="w", padx=(0, 8), pady=2)
        ttk.Combobox(tg, textvariable=pos_var, values=pos_labels, state="readonly").grid(row=2, column=1, sticky="ew", pady=2)

        # Side-by-side: Dictionary Word Picker (Left) + Selected Group Words (Right)
        split = ttk.Frame(f)
        split.pack(fill="both", expand=True)
        left = ttk.Frame(split)
        left.pack(side="left", fill="both", expand=True, padx=(0, 8))
        right = ttk.Frame(split)
        right.pack(side="left", fill="both", expand=True)

        ttk.Label(left, text="Pick Words from Dictionary (double-click to add):", font=self.font_bold).pack(anchor="w")
        pick_q = tk.StringVar()
        pbar = ttk.Frame(left)
        pbar.pack(fill="x", pady=(4, 4))
        ttk.Entry(pbar, textvariable=pick_q).pack(side="left", fill="x", expand=True)

        c = self.c
        pick_list = tk.Listbox(
            left,
            bg=c["input_bg"],
            fg=c["fg"],
            selectbackground=c["select_bg"],
            selectforeground=c["select_fg"],
            font=self.font_ui,
            relief="solid",
            bd=1,
        )
        pick_list.pack(fill="both", expand=True)

        all_dict_words = sorted({str(w.get("word", "")).strip() for _, w in self.store.all_words_tagged() if str(w.get("word", "")).strip()})

        def refresh_picker(*_a: Any) -> None:
            q = pick_q.get().strip().lower()
            pick_list.delete(0, "end")
            matches = [w for w in all_dict_words if not q or q in w.lower()][:80]
            for w in matches:
                pick_list.insert("end", w)

        pick_q.trace_add("write", refresh_picker)

        ttk.Label(right, text="Words in Category (one per line):", font=self.font_bold).pack(anchor="w")
        w_wrap, w_txt = self._make_scrolled_text(right, height=11)
        w_wrap.pack(fill="both", expand=True, pady=(4, 0))
        if grp:
            w_txt.insert("1.0", "\n".join(grp.get("words") or []))

        def add_picked(_e: Any = None) -> None:
            sel = pick_list.curselection()
            if not sel:
                return
            w = pick_list.get(sel[0]).strip()
            existing = {x.strip().lower() for x in re.split(r"[\n,;]+", w_txt.get("1.0", "end-1c")) if x.strip()}
            if w.lower() not in existing:
                cur = w_txt.get("1.0", "end-1c").rstrip()
                w_txt.delete("1.0", "end")
                w_txt.insert("1.0", (cur + "\n" + w) if cur else w)

        ttk.Button(pbar, text="+ Add", style="Accent.TButton", command=add_picked).pack(side="left", padx=(4, 0))
        pick_list.bind("<Double-1>", add_picked)
        refresh_picker()

        def save(_e: Any = None) -> None:
            entered_t = t_var.get().strip()
            if not entered_t:
                messagebox.showwarning(
                    "Missing Title",
                    f"Please enter a Category Title ({lang_tag}).",
                    parent=dlg,
                )
                return
            t_en = str(grp.get("title", "") if grp else "")
            t_ru = str(grp.get("titleRu", "") if grp else "")
            t_pl = str(grp.get("titlePl", "") if grp else "")
            if lang == "en":
                t_en = entered_t
            elif lang == "ru":
                t_ru = entered_t
                if not t_en.strip():
                    t_en = entered_t
            else:
                t_pl = entered_t
                if not t_en.strip():
                    t_en = entered_t

            raw = w_txt.get("1.0", "end-1c")
            words = [x.strip() for x in re.split(r"[\n,;]+", raw) if x.strip()]
            saved = self.store.upsert_vocab_group(
                grp.get("id") if grp else None,
                t_en,
                t_ru,
                desc_var.get(),
                words,
                title_pl=t_pl,
                insert_position=pos_map.get(pos_var.get(), "keep"),
            )
            self._set_status(f"Saved vocab category ({lang_tag}): '{entered_t}' ({len(saved['words'])} words)")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Category (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 920, 680)
