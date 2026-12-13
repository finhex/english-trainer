"""Custom Dictionaries section: create/reorder dicts, rich word entries, Bulk Import, & settings dialogs."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk

from .constants import PAGE_SIZE
from .helpers import slugify


class DictionariesMixin:
    # =====================================================================
    # SECTION 8: CUSTOM DICTIONARIES (custom_dictionaries.json)
    # =====================================================================

    def _view_dictionaries(self) -> None:
        self._make_section_header(
            self.workspace,
            "Custom Dictionaries (Shown as Tabs in Word Detail)",
            [
                ("+ Add Dictionary", lambda: self._add_lang_dialog(), "Accent.TButton"),
            ],
        )

        lang_var = tk.StringVar(value="")
        q_var = tk.StringVar()
        page_state = {"page": 0, "items": []}
        dict_codes_order: List[str] = []

        bar = ttk.Frame(self.workspace)
        bar.pack(fill="x", pady=(8, 0))
        ttk.Label(bar, text="Dictionary:").pack(side="left", padx=(0, 6))
        lang_combo = ttk.Combobox(
            bar,
            textvariable=lang_var,
            values=[],
            state="readonly",
            width=30,
        )
        lang_combo.pack(side="left", padx=(0, 4))

        def sync_dict_combo(select_code: Optional[str] = None) -> None:
            dicts = self.store.custom_dicts["dictionaries"]
            dict_codes_order.clear()
            dict_codes_order.extend(list(dicts.keys()))
            vals = [
                f"{i}. {c} — {dicts[c].get('name', c)}"
                for i, c in enumerate(dict_codes_order, start=1)
            ]
            lang_combo.configure(values=vals)
            if not dict_codes_order:
                lang_var.set("")
                return
            if select_code and select_code in dict_codes_order:
                lang_combo.current(dict_codes_order.index(select_code))
            else:
                lang_combo.current(0)

        def current_code() -> Optional[str]:
            idx = lang_combo.current()
            if 0 <= idx < len(dict_codes_order):
                return dict_codes_order[idx]
            return dict_codes_order[0] if dict_codes_order else None

        def move_dict(delta: int) -> None:
            code = current_code()
            if not code:
                return
            if self.store.move_dictionary(code, delta):
                sync_dict_combo(select_code=code)
                self._set_status(f"Reordered dictionary '{code}' (tab order updated).")

        def set_dict_pos() -> None:
            code = current_code()
            if not code:
                messagebox.showinfo("No Dictionary", "Add a custom dictionary first.")
                return
            total = len(dict_codes_order)
            cur_idx = dict_codes_order.index(code) if code in dict_codes_order else 0
            dname = self.store.custom_dicts["dictionaries"].get(code, {}).get("name", code)
            pos = simpledialog.askinteger(
                "Move Dictionary Tab to Position",
                f"Move '{dname}' to position (1 .. {total}):",
                initialvalue=cur_idx + 1,
                minvalue=1,
                maxvalue=max(1, total),
                parent=self.root,
            )
            if pos is not None and self.store.set_dictionary_position(code, pos):
                sync_dict_combo(select_code=code)
                self._set_status(f"Moved dictionary '{dname}' to position #{pos}.")

        ttk.Button(bar, text="▲ Up", width=6, command=lambda: move_dict(-1)).pack(side="left", padx=2)
        ttk.Button(bar, text="▼ Down", width=7, command=lambda: move_dict(1)).pack(side="left", padx=2)
        ttk.Button(bar, text="Pos #", width=6, command=set_dict_pos).pack(side="left", padx=(2, 8))
        lang_combo.bind("<<ComboboxSelected>>", lambda _e: refresh(reset_page=True))

        sbar = self._make_search_bar(bar, q_var, lambda: refresh(reset_page=True))
        sbar.pack(side="left", fill="x", expand=True)

        tree = self._make_treeview(
            self.workspace,
            [
                ("word", "English Word", 180),
                ("trans", "Translations", 240),
                ("pos", "POS", 90),
                ("defn", "Definition / Notes", 340),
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

        def edit_current_dict() -> None:
            code = current_code()
            if not code:
                messagebox.showinfo("No Dictionary", "Add a custom dictionary first.")
                return
            self._add_lang_dialog(edit_code=code)

        def add_or_edit_entry(existing_word: Optional[str] = None) -> None:
            code = current_code()
            if not code:
                messagebox.showinfo("No Dictionary", "Add a custom dictionary first.")
                return
            dinfo = self.store.custom_dicts["dictionaries"][code]
            norm = self.store.get_dictionary_entry(code, existing_word) if existing_word else None
            dlg, f, btns = self._make_dialog("Edit Dictionary Entry" if existing_word else "Add Dictionary Entry", 680, 520)
            w_var = tk.StringVar(value=existing_word or "")
            t_var = tk.StringVar(value=", ".join(norm["translations"]) if norm else "")
            p_var = tk.StringVar(value=norm["pos"] if norm else "")
            def_var = tk.StringVar(value=norm["definition"] if norm else "")
            notes_var = tk.StringVar(value=norm["notes"] if norm else "")

            ttk.Label(f, text=f"Dictionary: {dinfo.get('name', code)} [{code}]", font=self.font_bold).pack(anchor="w", pady=(0, 8))
            grid = ttk.Frame(f)
            grid.pack(fill="x", pady=(0, 6))
            grid.columnconfigure(1, weight=1)
            ttk.Label(grid, text="English Word:").grid(row=0, column=0, sticky="w", padx=(0, 8), pady=3)
            ttk.Entry(grid, textvariable=w_var).grid(row=0, column=1, sticky="ew", pady=3)
            ttk.Label(grid, text="Translations (comma-sep):").grid(row=1, column=0, sticky="w", padx=(0, 8), pady=3)
            ttk.Entry(grid, textvariable=t_var).grid(row=1, column=1, sticky="ew", pady=3)
            ttk.Label(grid, text="Part of Speech (optional):").grid(row=2, column=0, sticky="w", padx=(0, 8), pady=3)
            ttk.Entry(grid, textvariable=p_var).grid(row=2, column=1, sticky="ew", pady=3)
            ttk.Label(grid, text="Definition (optional):").grid(row=3, column=0, sticky="w", padx=(0, 8), pady=3)
            ttk.Entry(grid, textvariable=def_var).grid(row=3, column=1, sticky="ew", pady=3)
            ttk.Label(grid, text="Notes / Mnemonic:").grid(row=4, column=0, sticky="w", padx=(0, 8), pady=3)
            ttk.Entry(grid, textvariable=notes_var).grid(row=4, column=1, sticky="ew", pady=3)

            ttk.Label(f, text="Example Sentences (one per line, optional):").pack(anchor="w")
            ex_wrap, ex_txt = self._make_scrolled_text(f, height=6)
            ex_wrap.pack(fill="both", expand=True, pady=(2, 4))
            if norm and norm.get("examples"):
                ex_txt.insert("1.0", "\n".join(norm["examples"]))

            def fill_entry_example() -> None:
                if not w_var.get().strip():
                    w_var.set("depend")
                t_var.set("зависеть, полагаться")
                p_var.set("verb")
                def_var.set("to be decided by or rely on someone or something")
                notes_var.set("Always followed by ON (depend on), never 'depend from'!")
                ex_txt.delete("1.0", "end")
                ex_txt.insert(
                    "1.0",
                    "It depends on the weather tomorrow.\n"
                    "You can always depend on me when you need help.",
                )

            def save(_e: Any = None) -> None:
                try:
                    self.store.upsert_dictionary_entry(
                        code,
                        w_var.get(),
                        translations=[x.strip() for x in t_var.get().split(",") if x.strip()],
                        pos=p_var.get(),
                        definition=def_var.get(),
                        examples=[x.strip() for x in ex_txt.get("1.0", "end-1c").splitlines() if x.strip()],
                        notes=notes_var.get(),
                    )
                    if existing_word and existing_word.strip().lower() != w_var.get().strip().lower():
                        self.store.delete_dictionary_entry(code, existing_word)
                    self._set_status(f"Saved [{code}] {w_var.get().strip().lower()}")
                    dlg.destroy()
                    refresh(reset_page=False)
                except ValueError as err:
                    messagebox.showwarning("Invalid Input", str(err), parent=dlg)

            ttk.Button(btns, text="Fill Example", command=fill_entry_example).pack(side="left", padx=4)
            ttk.Button(btns, text="Save Entry (Ctrl+S)", style="Accent.TButton", command=save).pack(side="right", padx=4)
            ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
            dlg.bind("<Control-s>", save)
            self._show_dialog(dlg, 680, 520)

        def bulk_import() -> None:
            code = current_code()
            if not code:
                messagebox.showinfo("No Dictionary", "Add a custom dictionary first.")
                return
            dlg, f, btns = self._make_dialog(f"Bulk Import into {code}", 720, 520)
            ttk.Label(
                f,
                text='Paste lines as  word = translation1, translation2   OR JSON  {"time": {"translations": ["..."], "definition": "..."}}:',
            ).pack(anchor="w", pady=(0, 6))
            box_wrap, box = self._make_scrolled_text(f, height=16, mono=True)
            box_wrap.pack(fill="both", expand=True)

            def fill_bulk_example() -> None:
                box.delete("1.0", "end")
                box.insert(
                    "1.0",
                    "time = tiempo, час, время\n"
                    "work = trabajo, praca, работа\n"
                    "depend = depender, zależeć, зависеть\n"
                    "resilient = resistente, odporny, устойчивый\n",
                )

            def do_import(_e: Any = None) -> None:
                try:
                    cnt = self.store.bulk_import_dictionary(code, box.get("1.0", "end-1c"))
                    self._set_status(f"Imported {cnt} entries into [{code}] dictionary.")
                    dlg.destroy()
                    refresh(reset_page=True)
                except Exception as err:
                    messagebox.showerror("Import Error", str(err), parent=dlg)

            ttk.Button(btns, text="Fill Example", command=fill_bulk_example).pack(side="left", padx=4)
            ttk.Button(btns, text="Import Entries", style="Accent.TButton", command=do_import).pack(side="right", padx=4)
            ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
            dlg.bind("<Control-s>", do_import)
            self._show_dialog(dlg, 720, 520)

        sync_dict_combo()

        def edit_selected_entry() -> None:
            sid = self._tree_selected_id(tree)
            if not sid:
                messagebox.showinfo("Select Entry", "Select a dictionary entry to edit first.")
                return
            add_or_edit_entry(sid)

        def del_entry() -> None:
            code = current_code()
            sid = self._tree_selected_id(tree)
            if not code or not sid:
                return
            if messagebox.askyesno("Confirm Delete", f"Delete '{sid}' from [{code}]?"):
                self.store.delete_dictionary_entry(code, sid)
                self._set_status(f"Deleted [{code}] {sid}")
                refresh(reset_page=False)

        def del_lang() -> None:
            code = current_code()
            if code and messagebox.askyesno("Confirm Delete", f"Delete entire custom dictionary '{code}'?"):
                self.store.delete_dictionary_lang(code)
                self._set_status(f"Deleted dictionary: {code}")
                self.render_section()

        ttk.Button(footer, text="Edit Dict Info", command=edit_current_dict).pack(side="left", padx=(0, 3))
        ttk.Button(footer, text="Delete Dict", command=del_lang).pack(side="left", padx=3)
        ttk.Button(footer, text="Bulk Import", command=bulk_import).pack(side="left", padx=3)
        ttk.Button(footer, text="+ Add Entry", style="Accent.TButton", command=lambda: add_or_edit_entry(None)).pack(side="right", padx=(3, 0))
        ttk.Button(footer, text="Edit Entry", command=edit_selected_entry).pack(side="right", padx=3)
        ttk.Button(footer, text="Delete Entry", style="Danger.TButton", command=del_entry).pack(side="right", padx=3)
        tree.bind("<Double-1>", lambda _e: edit_selected_entry())

        def refresh(reset_page: bool = False) -> None:
            code = current_code()
            if not code or code not in self.store.custom_dicts["dictionaries"]:
                page_state["items"] = []
                render_page()
                return
            words_map = self.store.custom_dicts["dictionaries"][code].get("words", {})
            q = q_var.get().strip().lower()
            items: List[Tuple[str, Dict[str, Any]]] = []
            for w in sorted(words_map.keys()):
                norm = self.store.normalize_dict_entry(words_map[w])
                if q:
                    hay = " ".join([
                        w,
                        " ".join(norm["translations"]),
                        norm["pos"],
                        norm["definition"],
                        norm["notes"],
                    ]).lower()
                    if q not in hay:
                        continue
                items.append((w, norm))
            page_state["items"] = items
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
            for w, norm in chunk:
                summary = norm["definition"] or norm["notes"] or (" | ".join(norm["examples"][:1]))
                tree.insert(
                    "",
                    "end",
                    iid=w,
                    values=(w, ", ".join(norm["translations"]), norm["pos"], summary),
                )
            update_pager(start, len(chunk), total, p, total_pages, "entries")

        refresh(reset_page=True)

    def _add_lang_dialog(
        self,
        edit_code: Optional[str] = None,
        parent: Optional[tk.Misc] = None,
        on_created: Optional[Any] = None,
    ) -> None:
        existing = self.store.custom_dicts["dictionaries"].get(edit_code, {}) if edit_code else {}
        dlg, f, btns = self._make_dialog(
            "Edit Custom Dictionary" if edit_code else "Add Custom Dictionary",
            520,
            320,
            parent=parent,
        )
        code_var = tk.StringVar(value=edit_code or "")
        name_var = tk.StringVar(value=str(existing.get("name", "")) if edit_code else "")
        desc_var = tk.StringVar(value=str(existing.get("description", "")) if edit_code else "")

        ttk.Label(f, text="Dictionary ID / Code (e.g. oxford, my_notes, es, medical):").pack(anchor="w")
        code_ent = ttk.Entry(f, textvariable=code_var)
        code_ent.pack(fill="x", pady=(2, 8))
        if edit_code:
            code_ent.configure(state="readonly")
        ttk.Label(f, text="Display Name (shown as a Dictionary tab in the app):").pack(anchor="w")
        ttk.Entry(f, textvariable=name_var).pack(fill="x", pady=(2, 8))
        ttk.Label(f, text="Description (optional):").pack(anchor="w")
        ttk.Entry(f, textvariable=desc_var).pack(fill="x", pady=(2, 8))

        def save(_e: Any = None) -> None:
            raw_code = code_var.get().strip()
            if not raw_code:
                messagebox.showwarning("Missing Code", "Enter a dictionary ID or code.", parent=dlg)
                return
            clean_code = slugify(raw_code, "dict")[:32]
            self.store.upsert_dictionary_lang(clean_code, name_var.get(), desc_var.get())
            self._set_status(f"Saved custom dictionary: {name_var.get().strip() or clean_code} [{clean_code}]")
            dlg.destroy()
            if on_created is not None:
                on_created(clean_code)
            else:
                self.render_section()

        def fill_dict_example() -> None:
            if not edit_code and not code_var.get().strip():
                code_var.set("oxford_notes")
            if not name_var.get().strip():
                name_var.set("Oxford Study Notes")
            if not desc_var.get().strip():
                desc_var.set("Personal definitions, collocations, and mnemonics shown in Word Detail.")

        if not edit_code:
            ttk.Button(btns, text="Fill Example", command=fill_dict_example).pack(side="left", padx=4)
        ttk.Button(
            btns,
            text="Save Dictionary" if edit_code else "Add Dictionary",
            style="Accent.TButton",
            command=save,
        ).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 520, 320, parent=parent)

    # -- Rename Built-in Titles (EN / RU / PL) & CEFR Levels --------------

    def _rename_builtin_dialog(self, key: str, default_name: str) -> None:
        lang = self.active_lang
        lang_tag = lang.upper()
        cur = self.store.studio_prefs.get("builtInMeta", {}).get(key, {})
        dlg, f, btns = self._make_dialog(f"Rename {default_name} ({lang_tag})", 560, 240)
        self._make_single_lang_banner(f)

        t_en = str(cur.get("title", default_name))
        t_ru = str(cur.get("titleRu", ""))
        t_pl = str(cur.get("titlePl", ""))
        init_val = t_ru if lang == "ru" else (t_pl if lang == "pl" else t_en)
        t_var = tk.StringVar(value=init_val)

        ttk.Label(f, text=f"Display Title ({lang_tag}):").pack(anchor="w")
        ttk.Entry(f, textvariable=t_var).pack(fill="x", pady=(2, 8))

        def save(_e: Any = None) -> None:
            val = t_var.get().strip()
            new_en = val if lang == "en" else t_en
            new_ru = val if lang == "ru" else t_ru
            new_pl = val if lang == "pl" else t_pl
            self.store.set_builtin_title(key, new_en or default_name, new_ru, new_pl)
            self._set_status(f"Renamed {key} ({lang_tag}) -> {val or default_name}")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 560, 240)

    def _rename_levels_dialog(self) -> None:
        dlg, f, btns = self._make_dialog("Rename CEFR Vocabulary Levels", 480, 380)
        vars_map: Dict[int, tk.StringVar] = {}
        for i in range(1, 7):
            row = ttk.Frame(f)
            row.pack(fill="x", pady=4)
            ttk.Label(row, text=f"Level {i}:", width=10).pack(side="left")
            v = tk.StringVar(value=self.store.level_label(i))
            ttk.Entry(row, textvariable=v).pack(side="left", fill="x", expand=True)
            vars_map[i] = v

        def save(_e: Any = None) -> None:
            self.store.set_level_names({i: v.get() for i, v in vars_map.items()})
            self._set_status("Updated CEFR level names in studio_prefs.json")
            dlg.destroy()
            self.render_section()

        ttk.Button(btns, text="Save Level Names", style="Accent.TButton", command=save).pack(side="right", padx=4)
        ttk.Button(btns, text="Cancel", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Control-s>", save)
        self._show_dialog(dlg, 480, 380)
