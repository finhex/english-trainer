"""Core UI shell, theming, font scaling, dialogs, Treeview, and Markdown editor/preview."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk

from .constants import DEFAULT_LEVEL_NAMES, DEFAULT_POS_LIST, PAGE_SIZE, THEMES
from .helpers import extract_subchapters, find_assets_dir, insert_subchapter_into_md
from .store import ContentDataStore


class UIBaseMixin:
    def __init__(self, root: tk.Tk, store: ContentDataStore) -> None:
        self.root = root
        self.store = store
        self.theme_name = "dark"
        self.text_scale = 1.0  # 0.8 .. 2.0
        self.active_section = "books"
        self.active_lang = "en"  # Global book / editor language version: 'en', 'ru', 'pl'
        self._selected_book_key = "__main_book__"
        self._selected_lesson_group_key = "__main_lessons__"
        self.status_var = tk.StringVar(value=f"Loaded assets from {store.assets_dir}")

        self.font_ui = tkfont.Font(family="Sans", size=11)
        self.font_bold = tkfont.Font(family="Sans", size=11, weight="bold")
        self.font_title = tkfont.Font(family="Sans", size=14, weight="bold")
        self.font_small = tkfont.Font(family="Sans", size=10)
        self.font_mono = tkfont.Font(family="Monospace", size=11)

        self.root.title("English Trainer — Content Editor")
        self.root.geometry("1280x820")
        self.root.minsize(760, 560)

        self.style = ttk.Style(self.root)
        try:
            self.style.theme_use("clam")
        except Exception:
            pass

        self._nav_buttons: Dict[str, tk.Button] = {}
        self._lang_buttons: Dict[str, tk.Button] = {}
        self._build_shell()
        self._apply_theme()
        self._apply_fonts()
        self.select_section("books")

        self.root.bind("<Control-f>", lambda _e: self._focus_search())
        self.root.bind("<Control-plus>", lambda _e: self.change_scale(0.1))
        self.root.bind("<Control-equal>", lambda _e: self.change_scale(0.1))
        self.root.bind("<Control-minus>", lambda _e: self.change_scale(-0.1))
        self.root.bind("<Control-0>", lambda _e: self.set_scale(1.0))

        if not (self.store.assets_dir / "content.json").is_file():
            self.root.after(
                150,
                lambda: self._set_status(
                    f"Note: content.json not found in {self.store.assets_dir} — click 'Open Folder...' to pick english-trainer/"
                ),
            )

    # -- Styling & Text Scale ---------------------------------------------

    @property
    def c(self) -> Dict[str, str]:
        return THEMES[self.theme_name]

    def _apply_fonts(self) -> None:
        s = self.text_scale
        self.font_ui.configure(size=max(8, round(11 * s)))
        self.font_bold.configure(size=max(8, round(11 * s)))
        self.font_title.configure(size=max(10, round(14 * s)))
        self.font_small.configure(size=max(8, round(9.5 * s)))
        self.font_mono.configure(size=max(8, round(10.5 * s)))
        row_h = max(24, round(30 * s))
        self.style.configure("Treeview", font=self.font_ui, rowheight=row_h)
        self.style.configure("Treeview.Heading", font=self.font_bold)
        self.style.configure("TLabel", font=self.font_ui)
        self.style.configure("TButton", font=self.font_ui, padding=(9, 4))
        self.style.configure("TEntry", font=self.font_ui)
        self.style.configure("TSpinbox", font=self.font_ui)
        self.style.configure("TCombobox", font=self.font_ui)
        self.style.configure("TCheckbutton", font=self.font_ui)
        self.style.configure("TNotebook.Tab", font=self.font_bold, padding=(12, 6))
        self.root.option_add("*TCombobox*Listbox.font", self.font_ui)
        self.scale_label.configure(text=f"{int(round(s * 100))}%")

    def change_scale(self, delta: float) -> None:
        self.set_scale(self.text_scale + delta)

    def set_scale(self, value: float) -> None:
        self.text_scale = max(0.8, min(2.0, round(value, 2)))
        self._apply_fonts()

    def toggle_theme(self) -> None:
        self.theme_name = "light" if self.theme_name == "dark" else "dark"
        self._apply_theme()
        self.render_section()

    def _apply_theme(self) -> None:
        c = self.c
        self.root.configure(bg=c["bg"])
        self.style.configure(".", background=c["bg"], foreground=c["fg"])
        self.style.configure("TFrame", background=c["bg"])
        self.style.configure("Panel.TFrame", background=c["panel"])
        self.style.configure("TLabel", background=c["bg"], foreground=c["fg"])
        self.style.configure("Panel.TLabel", background=c["panel"], foreground=c["fg"])
        self.style.configure("Muted.TLabel", background=c["bg"], foreground=c["muted"])
        self.style.configure("TButton", background=c["surface"], foreground=c["fg"], bordercolor=c["border"])
        self.style.map("TButton", background=[("active", c["accent"])], foreground=[("active", c["accent_fg"])])
        self.style.configure("Accent.TButton", background=c["accent"], foreground=c["accent_fg"])
        self.style.map("Accent.TButton", background=[("active", c["accent"])])
        self.style.configure("Danger.TButton", background=c["danger"], foreground="#ffffff")
        self.style.map("Danger.TButton", background=[("active", c["danger"])])

        # High-contrast inputs, Comboboxes (incl. readonly!) & Spinboxes in Dark & Light modes
        self.style.configure(
            "TEntry",
            fieldbackground=c["input_bg"],
            foreground=c["fg"],
            insertcolor=c["fg"],
            bordercolor=c["border"],
        )
        self.style.map(
            "TEntry",
            fieldbackground=[("readonly", c["input_bg"]), ("disabled", c["surface"])],
            foreground=[("readonly", c["fg"]), ("disabled", c["muted"])],
        )
        self.style.configure(
            "TSpinbox",
            fieldbackground=c["input_bg"],
            foreground=c["fg"],
            background=c["surface"],
            arrowcolor=c["fg"],
            bordercolor=c["border"],
        )
        self.style.map(
            "TSpinbox",
            fieldbackground=[("readonly", c["input_bg"]), ("disabled", c["surface"])],
            foreground=[("readonly", c["fg"]), ("disabled", c["muted"])],
            arrowcolor=[("active", c["accent_fg"]), ("disabled", c["muted"])],
        )
        self.style.configure(
            "TCombobox",
            fieldbackground=c["input_bg"],
            foreground=c["fg"],
            background=c["surface"],
            arrowcolor=c["fg"],
            bordercolor=c["border"],
            lightcolor=c["border"],
            darkcolor=c["border"],
            selectbackground=c["select_bg"],
            selectforeground=c["select_fg"],
        )
        self.style.map(
            "TCombobox",
            fieldbackground=[("readonly", c["input_bg"]), ("disabled", c["surface"]), ("!disabled", c["input_bg"])],
            foreground=[("readonly", c["fg"]), ("disabled", c["muted"]), ("!disabled", c["fg"])],
            background=[("readonly", c["surface"]), ("active", c["accent"])],
            arrowcolor=[("readonly", c["fg"]), ("active", c["accent_fg"]), ("disabled", c["muted"])],
            selectbackground=[("readonly", c["input_bg"])],
            selectforeground=[("readonly", c["fg"])],
        )
        self.root.option_add("*TCombobox*Listbox.background", c["panel"])
        self.root.option_add("*TCombobox*Listbox.foreground", c["fg"])
        self.root.option_add("*TCombobox*Listbox.selectBackground", c["select_bg"])
        self.root.option_add("*TCombobox*Listbox.selectForeground", c["select_fg"])
        self.root.option_add("*TCombobox*Listbox.font", self.font_ui)

        self.style.configure("TNotebook", background=c["bg"], bordercolor=c["border"])
        self.style.configure("TNotebook.Tab", background=c["surface"], foreground=c["fg"])
        self.style.map(
            "TNotebook.Tab",
            background=[("selected", c["accent"])],
            foreground=[("selected", c["accent_fg"])],
        )
        self.style.configure(
            "Treeview",
            background=c["panel"],
            fieldbackground=c["panel"],
            foreground=c["fg"],
            bordercolor=c["border"],
        )
        self.style.map(
            "Treeview",
            background=[("selected", c["select_bg"])],
            foreground=[("selected", c["select_fg"])],
        )
        self.style.configure("Treeview.Heading", background=c["surface"], foreground=c["fg"])
        self.style.configure("TCheckbutton", background=c["bg"], foreground=c["fg"])
        self.style.map(
            "TCheckbutton",
            background=[("active", c["surface"])],
            foreground=[("active", c["fg"])],
            indicatorcolor=[("selected", c["accent"]), ("!selected", c["input_bg"])],
        )

        self.topbar.configure(bg=c["panel"])
        self.topbar_row1.configure(bg=c["panel"])
        self.topbar_row2.configure(bg=c["panel"])
        self.langbar.configure(bg=c["panel"])
        self.langbar_lbl.configure(bg=c["panel"], fg=c["muted"])
        self.langbar_hint.configure(bg=c["panel"], fg=c["muted"])
        self.sidebar.configure(bg=c["panel"])
        self.statusbar.configure(bg=c["panel"])
        self.status_lbl.configure(bg=c["panel"], fg=c["muted"])
        self.brand_lbl.configure(bg=c["panel"], fg=c["fg"])
        self.stats_lbl.configure(bg=c["panel"], fg=c["muted"])
        self.scale_label.configure(bg=c["panel"], fg=c["fg"])
        self.theme_btn.configure(text="Light Mode" if self.theme_name == "dark" else "Dark Mode")
        self._refresh_nav_styles()
        self._refresh_lang_styles()

    def _refresh_nav_styles(self) -> None:
        c = self.c
        for key, btn in self._nav_buttons.items():
            active = key == self.active_section
            btn.configure(
                bg=c["accent"] if active else c["panel"],
                fg=c["accent_fg"] if active else c["fg"],
                activebackground=c["accent"],
                activeforeground=c["accent_fg"],
            )

    def _refresh_lang_styles(self) -> None:
        c = self.c
        for code, btn in self._lang_buttons.items():
            active = code == self.active_lang
            btn.configure(
                bg=c["accent"] if active else c["surface"],
                fg=c["accent_fg"] if active else c["fg"],
                activebackground=c["accent"],
                activeforeground=c["accent_fg"],
            )

    def set_active_lang(self, lang: str) -> None:
        if lang not in ("en", "ru", "pl"):
            return
        self.active_lang = lang
        self._refresh_lang_styles()
        names = {"en": "English (EN)", "ru": "Russian (RU)", "pl": "Polish (PL)"}
        self._set_status(f"Active language: {names[lang]} — all dialogs edit only this language")
        self.render_section()

    @staticmethod
    def _lang_name(lang: str) -> str:
        return {"en": "English (EN)", "ru": "Russian (RU)", "pl": "Polish (PL)"}.get(lang, "English (EN)")

    @staticmethod
    def _item_title(item: Dict[str, Any], lang: str) -> str:
        if lang == "ru":
            return str(item.get("titleRu") or "").strip() or f"[EN] {item.get('title', '')}"
        if lang == "pl":
            return str(item.get("titlePl") or "").strip() or f"[EN] {item.get('title', '')}"
        return str(item.get("title") or "").strip()

    @staticmethod
    def _lang_badge(item: Dict[str, Any], check_md: bool = True) -> str:
        tags: List[str] = []
        if str(item.get("title", "")).strip() or (check_md and str(item.get("grammarMd", "")).strip()):
            tags.append("EN")
        if str(item.get("titleRu", "")).strip() or (check_md and str(item.get("grammarMdRu", "")).strip()):
            tags.append("RU")
        if str(item.get("titlePl", "")).strip() or (check_md and str(item.get("grammarMdPl", "")).strip()):
            tags.append("PL")
        return " · ".join(tags) if tags else "—"

    @staticmethod
    def _lesson_format_badge(item: Dict[str, Any], lang: str) -> str:
        has_md = bool(
            str(
                item.get("grammarMdRu" if lang == "ru" else ("grammarMdPl" if lang == "pl" else "grammarMd"), "")
            ).strip()
        )
        if lang == "ru":
            has_html = bool(item.get("htmlLight") or item.get("htmlDark"))
        elif lang == "pl":
            has_html = bool(item.get("htmlPlLight") or item.get("htmlPlDark"))
        else:
            has_html = bool(item.get("htmlEnLight") or item.get("htmlEnDark"))
        if has_html and has_md:
            return "HTML + MD"
        if has_html:
            return "HTML"
        if has_md:
            return "MD"
        return "—"

    # -- Main Shell Layout (Responsive — NEVER clips buttons on small windows!) --

    def _build_shell(self) -> None:
        self.topbar = tk.Frame(self.root, padx=12, pady=8)
        self.topbar.pack(side="top", fill="x")

        # Row 1: Brand + compact stats
        self.topbar_row1 = tk.Frame(self.topbar, bg=self.c["panel"])
        self.topbar_row1.pack(side="top", fill="x")
        self.brand_lbl = tk.Label(
            self.topbar_row1, text="English Trainer — Content Editor", font=self.font_title, anchor="w"
        )
        self.brand_lbl.pack(side="left", padx=(0, 12))
        self.stats_lbl = tk.Label(self.topbar_row1, text="", font=self.font_small, anchor="w")
        self.stats_lbl.pack(side="left", fill="x", expand=True)

        # Row 2: Utility toolbar left-aligned so buttons NEVER disappear off the right edge!
        self.topbar_row2 = tk.Frame(self.topbar, bg=self.c["panel"])
        self.topbar_row2.pack(side="top", fill="x", pady=(6, 0))
        ttk.Button(self.topbar_row2, text="Open Folder...", command=self._choose_folder).pack(side="left", padx=(0, 4))
        ttk.Button(self.topbar_row2, text="Reload", command=self._reload_all).pack(side="left", padx=4)
        ttk.Button(self.topbar_row2, text="A-", width=3, command=lambda: self.change_scale(-0.1)).pack(side="left", padx=(10, 2))
        self.scale_label = tk.Label(self.topbar_row2, text="100%", font=self.font_bold, width=5)
        self.scale_label.pack(side="left")
        ttk.Button(self.topbar_row2, text="A+", width=3, command=lambda: self.change_scale(0.1)).pack(side="left", padx=(2, 8))
        self.theme_btn = ttk.Button(self.topbar_row2, text="Light Mode", command=self.toggle_theme)
        self.theme_btn.pack(side="left", padx=4)
        ttk.Button(
            self.topbar_row2,
            text="Guide & Examples",
            style="Accent.TButton",
            command=self._open_guide_dialog,
        ).pack(side="left", padx=(10, 4))

        # Row 3: Global Language Version selector (pick EN / RU / PL once — all dialogs edit ONLY this language!)
        self.langbar = tk.Frame(self.root, padx=12, pady=6)
        self.langbar.pack(side="top", fill="x")
        self.langbar_lbl = tk.Label(
            self.langbar,
            text="Editing Language:",
            font=self.font_bold,
        )
        self.langbar_lbl.pack(side="left", padx=(0, 8))
        for code, lbl in [("en", "English (EN)"), ("ru", "Russian (RU)"), ("pl", "Polish (PL)")]:
            b = tk.Button(
                self.langbar,
                text=lbl,
                font=self.font_bold,
                padx=10,
                pady=3,
                bd=0,
                relief="flat",
                cursor="hand2",
                command=lambda lg=code: self.set_active_lang(lg),
            )
            b.pack(side="left", padx=3)
            self._lang_buttons[code] = b
        self.langbar_hint = tk.Label(
            self.langbar,
            text="(Dialogs edit only the chosen language)",
            font=self.font_small,
        )
        self.langbar_hint.pack(side="left", padx=(10, 0))

        body = ttk.Frame(self.root)
        body.pack(side="top", fill="both", expand=True)

        # Unified 5-item Sidebar: Books (all books together), Lessons (all lessons together), Vocabulary, Categories, Dicts
        self.sidebar = tk.Frame(body, width=196, padx=8, pady=10)
        self.sidebar.pack(side="left", fill="y")
        self.sidebar.pack_propagate(False)

        nav_items = [
            ("books", "Books"),
            ("lessons", "Lessons"),
            ("vocab", "Vocabulary"),
            ("vocab_groups", "Vocab Categories"),
            ("dictionaries", "Dictionaries"),
        ]
        for key, label in nav_items:
            btn = tk.Button(
                self.sidebar,
                text=label,
                font=self.font_bold,
                anchor="w",
                padx=12,
                pady=10,
                bd=0,
                relief="flat",
                cursor="hand2",
                command=lambda k=key: self.select_section(k),
            )
            btn.pack(fill="x", pady=3)
            self._nav_buttons[key] = btn

        self.workspace = ttk.Frame(body, padding=10)
        self.workspace.pack(side="left", fill="both", expand=True)

        self.statusbar = tk.Frame(self.root, padx=12, pady=5)
        self.statusbar.pack(side="bottom", fill="x")
        self.status_lbl = tk.Label(
            self.statusbar, textvariable=self.status_var, font=self.font_small, anchor="w"
        )
        self.status_lbl.pack(side="left", fill="x", expand=True)

        self._search_entry: Optional[ttk.Entry] = None
        self._update_header_stats()

    def _update_header_stats(self) -> None:
        st = self.store.stats()
        total_books = 2 + st["custom_books"]
        total_groups = 1 + st["custom_lesson_groups"]
        self.stats_lbl.configure(
            text=(
                f"Books: {total_books} ({st['main_book']} ch + {st['docs']} docs)  ·  "
                f"Lesson Groups: {total_groups}  ·  "
                f"Words: {st['main_words'] + st['custom_words']:,}  ·  "
                f"Categories: {st['vocab_groups']}"
            )
        )
        self._nav_buttons["books"].configure(text=f"Books ({total_books})")
        self._nav_buttons["lessons"].configure(text=f"Lessons ({total_groups})")
        self._nav_buttons["vocab"].configure(text=f"Vocabulary ({st['main_words'] + st['custom_words']:,})")
        self._nav_buttons["vocab_groups"].configure(text=f"Vocab Categories ({st['vocab_groups']})")
        self._nav_buttons["dictionaries"].configure(text=f"Dictionaries ({st['dicts']})")

    def _set_status(self, msg: str) -> None:
        self.status_var.set(msg)
        self._update_header_stats()

    def _focus_search(self) -> None:
        if self._search_entry is not None:
            try:
                self._search_entry.focus_set()
                self._search_entry.select_range(0, "end")
            except Exception:
                pass

    def _choose_folder(self) -> None:
        chosen = filedialog.askdirectory(
            title="Select english-trainer/ folder or app/assets/ folder",
            initialdir=str(self.store.assets_dir.parent),
        )
        if not chosen:
            return
        self.store.assets_dir = find_assets_dir(chosen)
        self.store.reload()
        self._set_status(f"Switched project folder to {self.store.assets_dir}")
        self.render_section()

    def _reload_all(self) -> None:
        self.store.reload()
        self._set_status(f"Reloaded all JSON files from {self.store.assets_dir}")
        self.render_section()

    def select_section(self, key: str) -> None:
        self.active_section = key
        self._refresh_nav_styles()
        self.render_section()

    def _clear_workspace(self) -> None:
        self._search_entry = None
        for w in self.workspace.winfo_children():
            w.destroy()

    def render_section(self) -> None:
        self._clear_workspace()
        dispatch = {
            "books": self._view_books,
            "lessons": self._view_lessons,
            "vocab": self._view_vocab,
            "vocab_groups": self._view_vocab_groups,
            "dictionaries": self._view_dictionaries,
        }
        dispatch.get(self.active_section, self._view_books)()

    def _make_section_header(
        self,
        parent: tk.Widget,
        title: str,
        buttons: List[Tuple[str, Any, str]],
    ) -> ttk.Frame:
        """Two-row non-clipping header: title on row 1, action buttons left-aligned on row 2."""
        box = ttk.Frame(parent)
        box.pack(fill="x", pady=(0, 6))
        ttk.Label(box, text=title, font=self.font_title).pack(anchor="w")
        if buttons:
            brow = ttk.Frame(box)
            brow.pack(fill="x", pady=(4, 0))
            for txt, cmd, style_name in buttons:
                kw: Dict[str, Any] = {"text": txt, "command": cmd}
                if style_name:
                    kw["style"] = style_name
                ttk.Button(brow, **kw).pack(side="left", padx=(0, 6))
        return box

    def _make_single_lang_banner(self, parent: tk.Widget, extra_note: str = "") -> None:
        """Clear single-language indicator inside dialogs (no cluttered 3-language tabs!)."""
        c = self.c
        bar = tk.Frame(parent, bg=c["panel"], padx=10, pady=6, highlightthickness=1, highlightbackground=c["border"])
        bar.pack(fill="x", pady=(0, 8))
        msg = f"Editing: {self._lang_name(self.active_lang)}"
        if extra_note:
            msg += f"  —  {extra_note}"
        else:
            msg += "  (Switch language in the top bar to edit another version)"
        tk.Label(bar, text=msg, font=self.font_bold, bg=c["panel"], fg=c["accent"]).pack(side="left")

    # -- Helper UI builders -----------------------------------------------

    def _level_choices(self) -> List[str]:
        return [f"{i}: {self.store.level_label(i)}" for i in range(1, 7)]

    def _level_choice_for(self, level: int) -> str:
        lv = max(1, min(6, int(level or 1)))
        return f"{lv}: {self.store.level_label(lv)}"

    @staticmethod
    def _parse_level_choice(text: str) -> int:
        try:
            return max(1, min(6, int(str(text).split(":")[0].strip())))
        except Exception:
            return 1

    @staticmethod
    def _build_position_options(
        items: List[Dict[str, Any]],
        editing_id: Optional[Any] = None,
        label_fn: Any = None,
    ) -> Tuple[List[str], Dict[str, str]]:
        """Build readable combobox labels -> position tokens ('keep', 'start', 'end', 'before:<id>', 'after:<id>')."""
        labels: List[str] = []
        mapping: Dict[str, str] = {}
        if editing_id is not None:
            lbl = "Keep current position"
            labels.append(lbl)
            mapping[lbl] = "keep"
        labels.append("At End (append)")
        mapping["At End (append)"] = "end"
        labels.append("At Start (first)")
        mapping["At Start (first)"] = "start"
        for idx, it in enumerate(items, 1):
            iid = it.get("id")
            if editing_id is not None and str(iid) == str(editing_id):
                continue
            name = label_fn(idx, it) if label_fn else f"#{idx} {str(it.get('title', ''))[:42]}"
            b_lbl = f"Before: {name}"
            a_lbl = f"After: {name}"
            labels.append(b_lbl)
            mapping[b_lbl] = f"before:{iid}"
            labels.append(a_lbl)
            mapping[a_lbl] = f"after:{iid}"
        return labels, mapping

    def _make_search_bar(
        self, parent: ttk.Frame, var: tk.StringVar, on_change: Any
    ) -> ttk.Frame:
        bar = ttk.Frame(parent)
        ttk.Label(bar, text="Filter:").pack(side="left", padx=(0, 6))
        ent = ttk.Entry(bar, textvariable=var, width=32)
        ent.pack(side="left", fill="x", expand=True)
        self._search_entry = ent
        var.trace_add("write", lambda *_: on_change())
        ttk.Button(bar, text="×", width=3, command=lambda: var.set("")).pack(side="left", padx=(4, 0))
        return bar

    def _make_treeview(
        self, parent: ttk.Frame, columns: List[Tuple[str, str, int]]
    ) -> ttk.Treeview:
        wrap = ttk.Frame(parent)
        wrap.pack(fill="both", expand=True, pady=(8, 6))
        col_ids = [c[0] for c in columns]
        tree = ttk.Treeview(wrap, columns=col_ids, show="headings", selectmode="browse")
        for cid, heading, width in columns:
            tree.heading(cid, text=heading)
            tree.column(cid, width=width, anchor="w", stretch=(width >= 200))
        vsb = ttk.Scrollbar(wrap, orient="vertical", command=tree.yview)
        hsb = ttk.Scrollbar(wrap, orient="horizontal", command=tree.xview)
        tree.configure(yscrollcommand=vsb.set, xscrollcommand=hsb.set)
        tree.grid(row=0, column=0, sticky="nsew")
        vsb.grid(row=0, column=1, sticky="ns")
        hsb.grid(row=1, column=0, sticky="ew")
        wrap.rowconfigure(0, weight=1)
        wrap.columnconfigure(0, weight=1)
        return tree

    def _tree_selected_id(self, tree: ttk.Treeview) -> Optional[str]:
        sel = tree.selection()
        if sel:
            return str(sel[0])
        foc = tree.focus()
        return str(foc) if foc else None

    def _make_scrolled_text(
        self, parent: tk.Widget, height: int = 10, mono: bool = False
    ) -> Tuple[ttk.Frame, tk.Text]:
        c = self.c
        frame = ttk.Frame(parent)
        txt = tk.Text(
            frame,
            height=height,
            wrap="word",
            font=self.font_mono if mono else self.font_ui,
            bg=c["input_bg"],
            fg=c["fg"],
            insertbackground=c["fg"],
            selectbackground=c["select_bg"],
            selectforeground=c["select_fg"],
            relief="solid",
            bd=1,
            padx=8,
            pady=6,
            undo=True,
        )
        vsb = ttk.Scrollbar(frame, orient="vertical", command=txt.yview)
        txt.configure(yscrollcommand=vsb.set)
        txt.grid(row=0, column=0, sticky="nsew")
        vsb.grid(row=0, column=1, sticky="ns")
        frame.rowconfigure(0, weight=1)
        frame.columnconfigure(0, weight=1)
        return frame, txt

    def _setup_markdown_preview_tags(self, txt: tk.Text) -> None:
        c = self.c
        base_fam = (
            self.font_ui.cget("family")
            if hasattr(self.font_ui, "cget")
            else (self.font_ui[0] if isinstance(self.font_ui, (tuple, list)) else "TkDefaultFont")
        )
        mono_fam = (
            self.font_mono.cget("family")
            if hasattr(self.font_mono, "cget")
            else (self.font_mono[0] if isinstance(self.font_mono, (tuple, list)) else "TkFixedFont")
        )
        sc = getattr(self, "text_scale", 1.0)
        sz = lambda pt: max(8, int(round(pt * sc)))
        txt.tag_configure("h1", font=(base_fam, sz(16), "bold"), foreground=c["accent"], spacing1=10, spacing3=6)
        txt.tag_configure("h2", font=(base_fam, sz(14), "bold"), foreground=c["fg"], spacing1=9, spacing3=5)
        txt.tag_configure("h3", font=(base_fam, sz(12), "bold"), foreground=c["accent"], spacing1=8, spacing3=4)
        txt.tag_configure("h4", font=(base_fam, sz(11), "bold"), foreground=c["fg"], spacing1=6, spacing3=3)
        txt.tag_configure("p", font=(base_fam, sz(10)), foreground=c["fg"], spacing1=2, spacing3=4)
        txt.tag_configure("bold", font=(base_fam, sz(10), "bold"), foreground=c["fg"])
        txt.tag_configure("italic", font=(base_fam, sz(10), "italic"), foreground=c["fg"])
        txt.tag_configure("bolditalic", font=(base_fam, sz(10), "bold italic"), foreground=c["fg"])
        txt.tag_configure("code_inline", font=(mono_fam, sz(9)), background=c["surface"], foreground=c["accent"])
        txt.tag_configure("code_block", font=(mono_fam, sz(9)), background=c["surface"], foreground=c["fg"], lmargin1=16, lmargin2=16, spacing1=2, spacing3=2)
        txt.tag_configure("quote", font=(base_fam, sz(10), "italic"), foreground=c["muted"], lmargin1=18, lmargin2=18, spacing1=3, spacing3=4)
        txt.tag_configure("bullet", font=(base_fam, sz(10)), foreground=c["fg"], lmargin1=16, lmargin2=28, spacing1=1, spacing3=3)
        txt.tag_configure("table", font=(mono_fam, sz(9)), foreground=c["fg"], background=c["panel"], lmargin1=8, lmargin2=8)
        txt.tag_configure("link", font=(base_fam, sz(10), "underline"), foreground=c["accent"])
        txt.tag_configure("hr", font=(base_fam, sz(8)), foreground=c["border"], spacing1=6, spacing3=6)

    def _insert_md_inline(self, preview: tk.Text, text: str, base_tag: str = "p") -> None:
        # Strip simple inline HTML spans while preserving readable text
        cleaned = re.sub(r"<br\s*/?>", "\n", text, flags=re.I)
        cleaned = re.sub(r"</?(?:span|div|p|section|article|table|tr|td|th|thead|tbody|ul|ol)[^>]*>", "", cleaned, flags=re.I)
        cleaned = re.sub(r"<(?:b|strong)\b[^>]*>(.*?)</(?:b|strong)>", r"**\1**", cleaned, flags=re.I)
        cleaned = re.sub(r"<(?:i|em)\b[^>]*>(.*?)</(?:i|em)>", r"*\1*", cleaned, flags=re.I)
        cleaned = re.sub(r"<code\b[^>]*>(.*?)</code>", r"`\1`", cleaned, flags=re.I)
        cleaned = re.sub(r"<[^>]+>", "", cleaned)
        token_re = re.compile(
            r"(\*\*\*[^*]+?\*\*\*|\*\*[^*]+?\*\*|__[^_]+?__|`[^`]+?`|\[[^\]]+?\]\([^)]+?\)|\*[^*\n]+?\*)"
        )
        pos = 0
        for m in token_re.finditer(cleaned):
            if m.start() > pos:
                preview.insert("end", cleaned[pos:m.start()], (base_tag,))
            tok = m.group(0)
            if tok.startswith("***") and tok.endswith("***"):
                preview.insert("end", tok[3:-3], (base_tag, "bolditalic"))
            elif (tok.startswith("**") and tok.endswith("**")) or (tok.startswith("__") and tok.endswith("__")):
                preview.insert("end", tok[2:-2], (base_tag, "bold"))
            elif tok.startswith("`") and tok.endswith("`"):
                preview.insert("end", f" {tok[1:-1]} ", (base_tag, "code_inline"))
            elif tok.startswith("[") and "](" in tok and tok.endswith(")"):
                lbl = tok[1 : tok.index("](")]
                preview.insert("end", lbl, (base_tag, "link"))
            elif tok.startswith("*") and tok.endswith("*"):
                preview.insert("end", tok[1:-1], (base_tag, "italic"))
            else:
                preview.insert("end", tok, (base_tag,))
            pos = m.end()
        if pos < len(cleaned):
            preview.insert("end", cleaned[pos:], (base_tag,))

    def _render_markdown_into(self, preview: tk.Text, md_text: str) -> Dict[int, str]:
        """Render Markdown text into a read-only tk.Text widget; returns {src_line: preview_index}."""
        self._setup_markdown_preview_tags(preview)
        preview.configure(state="normal")
        preview.delete("1.0", "end")
        line_anchors: Dict[int, str] = {}
        lines = (md_text or "").splitlines()
        if not lines:
            preview.insert("end", "(Empty — switch to Edit or Split mode to write Markdown content.)", ("quote",))
            preview.configure(state="disabled")
            return line_anchors

        in_code = False
        for src_ln, raw in enumerate(lines, 1):
            s = raw.strip()
            if s.startswith("```"):
                in_code = not in_code
                continue
            if in_code:
                preview.insert("end", raw + "\n", ("code_block",))
                continue
            if not s:
                preview.insert("end", "\n")
                continue
            if re.match(r"^([-*_])\1{2,}$", s):
                preview.insert("end", "─" * 56 + "\n", ("hr",))
                continue
            hm = re.match(r"^(#{1,5})\s+(.+?)\s*#*$", s)
            if hm:
                lvl = min(4, len(hm.group(1)))
                line_anchors[src_ln] = preview.index("end-1c")
                self._insert_md_inline(preview, hm.group(2).strip(), f"h{lvl}")
                preview.insert("end", "\n", (f"h{lvl}",))
                continue
            html_h = re.match(r"^<h([1-5])\b[^>]*>(.*?)</h\1>", s, re.I)
            if html_h:
                lvl = min(4, int(html_h.group(1)))
                line_anchors[src_ln] = preview.index("end-1c")
                self._insert_md_inline(preview, html_h.group(2).strip(), f"h{lvl}")
                preview.insert("end", "\n", (f"h{lvl}",))
                continue
            if s.startswith(">"):
                qtxt = s.lstrip(">").strip()
                self._insert_md_inline(preview, f"┃  {qtxt}", "quote")
                preview.insert("end", "\n", ("quote",))
                continue
            if s.startswith("|") and s.endswith("|"):
                if re.match(r"^\|[\s:\-|]+\|$", s):
                    continue
                cells = [c.strip() for c in s.strip("|").split("|")]
                preview.insert("end", "  │  ".join(cells) + "\n", ("table",))
                continue
            bm = re.match(r"^[-*+]\s+(.+)$", s)
            if bm:
                self._insert_md_inline(preview, f"•  {bm.group(1)}", "bullet")
                preview.insert("end", "\n", ("bullet",))
                continue
            nm = re.match(r"^(\d+[.)])\s+(.+)$", s)
            if nm:
                self._insert_md_inline(preview, f"{nm.group(1)}  {nm.group(2)}", "bullet")
                preview.insert("end", "\n", ("bullet",))
                continue
            self._insert_md_inline(preview, raw, "p")
            preview.insert("end", "\n", ("p",))

        preview.configure(state="disabled")
        return line_anchors

    def _open_markdown_preview_dialog(self, title: str, md_text: str) -> None:
        dlg, f, btns = self._make_dialog(f"Markdown View — {title}", 920, 700)
        bar = ttk.Frame(f)
        bar.pack(fill="x", pady=(0, 6))
        subs = extract_subchapters(md_text)
        ttk.Label(bar, text=f"Subchapters ({len(subs)}):").pack(side="left", padx=(0, 6))
        sub_var = tk.StringVar(value="")
        sub_map: Dict[str, int] = {}
        vals: List[str] = []
        for ln, h in subs:
            lbl = f"L{ln}: {h}"
            vals.append(lbl)
            sub_map[lbl] = ln
        combo = ttk.Combobox(bar, textvariable=sub_var, values=vals or ["(No subchapters)"], state="readonly", width=48)
        combo.pack(side="left", fill="x", expand=True, padx=(0, 6))
        if vals:
            sub_var.set(vals[0])
        else:
            sub_var.set("(No subchapters)")

        p_wrap, p_txt = self._make_scrolled_text(f, height=22, mono=False)
        p_wrap.pack(fill="both", expand=True)
        anchors = self._render_markdown_into(p_txt, md_text)

        def jump(_e: Any = None) -> None:
            ln = sub_map.get(sub_var.get())
            idx = anchors.get(ln) if ln else None
            if idx:
                p_txt.see(idx)

        combo.bind("<<ComboboxSelected>>", jump)
        ttk.Button(bar, text="Jump", command=jump).pack(side="left")
        ttk.Button(btns, text="Close", style="Accent.TButton", command=dlg.destroy).pack(side="right", padx=4)
        self._show_dialog(dlg, 920, 700)

    def _make_markdown_editor(
        self,
        parent: ttk.Frame,
        dlg: tk.Toplevel,
        initial_md: str,
        lang_label: str,
        height: int = 18,
    ) -> tk.Text:
        """Full Markdown editor with live Subchapters jump/insert + Edit / Split / Markdown View modes."""
        bar1 = ttk.Frame(parent)
        bar1.pack(fill="x", pady=(0, 4))
        ttk.Label(bar1, text=f"Subchapters ({lang_label}):").pack(side="left", padx=(0, 6))

        sub_var = tk.StringVar(value="")
        sub_combo = ttk.Combobox(bar1, textvariable=sub_var, state="readonly", width=40)
        sub_combo.pack(side="left", fill="x", expand=True, padx=(0, 6))
        sub_line_map: Dict[str, int] = {}

        bar2 = ttk.Frame(parent)
        bar2.pack(fill="x", pady=(0, 6))
        mode_var = tk.StringVar(value="edit")
        sub_count_lbl = ttk.Label(bar2, text="", style="Muted.TLabel")
        sub_count_lbl.pack(side="right")

        body = ttk.Frame(parent)
        body.pack(fill="both", expand=True, pady=(0, 4))

        edit_wrap, txt = self._make_scrolled_text(body, height=height, mono=True)
        prev_wrap, prev_txt = self._make_scrolled_text(body, height=height, mono=False)
        txt.insert("1.0", str(initial_md or ""))

        preview_anchors: Dict[int, str] = {}
        debounce_id: Dict[str, Any] = {"id": None}

        def refresh_preview() -> None:
            preview_anchors.clear()
            preview_anchors.update(self._render_markdown_into(prev_txt, txt.get("1.0", "end-1c")))

        def refresh_subs() -> None:
            subs = extract_subchapters(txt.get("1.0", "end-1c"))
            sub_line_map.clear()
            vals: List[str] = []
            for ln, h in subs:
                lbl = f"L{ln}: {h}"
                vals.append(lbl)
                sub_line_map[lbl] = ln
            sub_combo["values"] = vals or ["(No subchapters yet)"]
            if vals and sub_var.get() not in vals:
                sub_var.set(vals[0])
            elif not vals:
                sub_var.set("(No subchapters yet)")
            sub_count_lbl.configure(text=f"{len(vals)} subchapter{'s' if len(vals) != 1 else ''} detected")

        def apply_mode(mode: str) -> None:
            mode_var.set(mode)
            edit_wrap.pack_forget()
            prev_wrap.pack_forget()
            if mode == "edit":
                edit_wrap.pack(fill="both", expand=True)
            elif mode == "preview":
                refresh_preview()
                prev_wrap.pack(fill="both", expand=True)
            else:
                refresh_preview()
                edit_wrap.pack(side="left", fill="both", expand=True, padx=(0, 6))
                prev_wrap.pack(side="left", fill="both", expand=True)
            for m_key, btn in mode_btns.items():
                btn.configure(style="Accent.TButton" if m_key == mode else "TButton")

        def jump_to_sub(_e: Any = None) -> None:
            refresh_subs()
            ln = sub_line_map.get(sub_var.get())
            if not ln:
                return
            if mode_var.get() in ("edit", "split"):
                pos = f"{ln}.0"
                txt.tag_remove("sel", "1.0", "end")
                txt.mark_set("insert", pos)
                txt.see(pos)
                txt.tag_add("sel", pos, f"{ln}.end")
                txt.focus_set()
            if mode_var.get() in ("preview", "split"):
                idx = preview_anchors.get(ln)
                if idx:
                    prev_txt.see(idx)

        def open_insert_sub() -> None:
            subs = extract_subchapters(txt.get("1.0", "end-1c"))
            sd, sf, sb = self._make_dialog(f"Insert Subchapter ({lang_label})", 640, 420, parent=dlg)
            heading_var = tk.StringVar(value="")
            pos_var = tk.StringVar(value="At End")

            pos_labels = ["At End", "At Cursor", "At Start"]
            pos_map = {"At End": "end", "At Cursor": "cursor", "At Start": "start"}
            for ln, h in subs:
                b = f"Before: {h}"
                a = f"After: {h}"
                pos_labels.extend([b, a])
                pos_map[b] = f"before:{ln}"
                pos_map[a] = f"after:{ln}"

            ttk.Label(sf, text="Insert Position (between subchapters):").pack(anchor="w")
            ttk.Combobox(sf, textvariable=pos_var, values=pos_labels, state="readonly").pack(fill="x", pady=(2, 8))

            ttk.Label(sf, text="Subchapter Heading (e.g. 12.4 Special Cases):").pack(anchor="w")
            ttk.Entry(sf, textvariable=heading_var).pack(fill="x", pady=(2, 8))

            ttk.Label(sf, text="Subchapter Content (Markdown):").pack(anchor="w")
            bw, btxt = self._make_scrolled_text(sf, height=10, mono=True)
            bw.pack(fill="both", expand=True, pady=(2, 4))

            def do_insert(_e: Any = None) -> None:
                h = heading_var.get().strip()
                if not h:
                    messagebox.showwarning("Heading Required", "Please enter a subchapter heading.", parent=sd)
                    return
                body_md = btxt.get("1.0", "end-1c")
                token = pos_map.get(pos_var.get(), "end")
                if token == "cursor":
                    snippet = f"\n\n### {h}\n\n{body_md.strip()}\n\n"
                    txt.insert("insert", snippet)
                else:
                    updated = insert_subchapter_into_md(txt.get("1.0", "end-1c"), h, body_md, token)
                    txt.delete("1.0", "end")
                    txt.insert("1.0", updated)
                refresh_subs()
                if mode_var.get() in ("preview", "split"):
                    refresh_preview()
                sd.destroy()

            def fill_sub_example() -> None:
                if not heading_var.get().strip():
                    heading_var.set("1.1 Key Usage & Common Patterns")
                btxt.delete("1.0", "end")
                btxt.insert(
                    "1.0",
                    "Explain the rule clearly in 1–2 short sentences.\n\n"
                    "- **Pattern:** Subject + verb + complement\n"
                    "- **Example:** *She speaks English fluently every day.*\n\n"
                    "> **Tip:** Watch out for irregular forms in past tense!\n",
                )

            ttk.Button(sb, text="Fill Example", command=fill_sub_example).pack(side="left", padx=4)
            ttk.Button(sb, text="Insert Subchapter", style="Accent.TButton", command=do_insert).pack(side="right", padx=4)
            ttk.Button(sb, text="Cancel", command=sd.destroy).pack(side="right", padx=4)
            sd.bind("<Control-s>", do_insert)
            self._show_dialog(sd, 640, 420, parent=dlg)

        def on_text_edit(_e: Any = None) -> None:
            if debounce_id["id"] is not None:
                try:
                    dlg.after_cancel(debounce_id["id"])
                except Exception:
                    pass
            def _run() -> None:
                debounce_id["id"] = None
                if not dlg.winfo_exists():
                    return
                refresh_subs()
                if mode_var.get() in ("preview", "split"):
                    refresh_preview()
            debounce_id["id"] = dlg.after(260, _run)

        def fill_md_example() -> None:
            existing_txt = txt.get("1.0", "end-1c").strip()
            if existing_txt:
                if not messagebox.askyesno(
                    "Replace With Example?",
                    "This editor already has content.\nReplace it with a ready-to-edit Markdown example?",
                    parent=dlg,
                ):
                    return
            sample_md = (
                "# Lesson / Chapter Title\n\n"
                "Short introduction explaining what learners will master in this section.\n\n"
                "### 1. Core Rule & Structure\n\n"
                "Use **bold** for key terms and *italics* for example sentences.\n\n"
                "- **Affirmative:** *I have worked here for three years.*\n"
                "- **Negative:** *I haven't finished the report yet.*\n"
                "- **Question:** *Have you ever visited London?*\n\n"
                "### 2. Quick Comparison Table\n\n"
                "| Form | Example | When to Use |\n"
                "| --- | --- | --- |\n"
                "| Present Simple | *She works daily.* | Habits & routines |\n"
                "| Present Continuous | *She is working now.* | Happening right now |\n\n"
                "### 3. Common Mistakes to Avoid\n\n"
                "> **Tip:** Avoid translating word-for-word. Always check the preposition that goes with the verb (`depend on`, `interested in`, `good at`).\n"
            )
            txt.delete("1.0", "end")
            txt.insert("1.0", sample_md)
            refresh_subs()
            if mode_var.get() in ("preview", "split"):
                refresh_preview()

        sub_combo.configure(postcommand=refresh_subs)
        sub_combo.bind("<<ComboboxSelected>>", jump_to_sub)
        ttk.Button(bar1, text="Jump", command=jump_to_sub).pack(side="left", padx=2)
        ttk.Button(bar1, text="↻", width=3, command=refresh_subs).pack(side="left", padx=2)
        ttk.Button(bar1, text="+ Insert Subchapter", style="Accent.TButton", command=open_insert_sub).pack(side="left", padx=(4, 0))

        ttk.Label(bar2, text="View Mode:").pack(side="left", padx=(0, 6))
        mode_btns: Dict[str, ttk.Button] = {}
        for m_key, m_lbl in [("edit", "Edit"), ("split", "Split View"), ("preview", "Markdown View")]:
            btn = ttk.Button(bar2, text=m_lbl, command=lambda mk=m_key: apply_mode(mk))
            btn.pack(side="left", padx=2)
            mode_btns[m_key] = btn
        ttk.Button(bar2, text="Fill Example", command=fill_md_example).pack(side="right", padx=2)

        txt.bind("<KeyRelease>", on_text_edit)
        apply_mode("edit")
        refresh_subs()
        dlg.after_idle(refresh_subs)
        return txt

    def _attach_subchapter_toolbar(
        self, parent: ttk.Frame, dlg: tk.Toplevel, txt: tk.Text, lang_label: str
    ) -> None:
        """Legacy helper kept for compatibility; auto-refreshes after idle."""
        bar = ttk.Frame(parent)
        bar.pack(fill="x", pady=(0, 6))
        ttk.Label(bar, text=f"Subchapters ({lang_label}):").pack(side="left", padx=(0, 6))
        sub_var = tk.StringVar(value="")
        sub_combo = ttk.Combobox(bar, textvariable=sub_var, state="readonly", width=46)
        sub_combo.pack(side="left", fill="x", expand=True, padx=(0, 6))
        sub_line_map: Dict[str, int] = {}

        def refresh_subs() -> None:
            subs = extract_subchapters(txt.get("1.0", "end-1c"))
            sub_line_map.clear()
            vals = [f"L{ln}: {h}" for ln, h in subs]
            for (ln, _), lbl in zip(subs, vals):
                sub_line_map[lbl] = ln
            sub_combo["values"] = vals or ["(No subchapters yet)"]
            sub_var.set(vals[0] if vals else "(No subchapters yet)")

        def jump_to_sub(_e: Any = None) -> None:
            ln = sub_line_map.get(sub_var.get())
            if ln:
                pos = f"{ln}.0"
                txt.tag_remove("sel", "1.0", "end")
                txt.mark_set("insert", pos)
                txt.see(pos)
                txt.tag_add("sel", pos, f"{ln}.end")
                txt.focus_set()

        sub_combo.configure(postcommand=refresh_subs)
        sub_combo.bind("<<ComboboxSelected>>", jump_to_sub)
        ttk.Button(bar, text="Jump", command=jump_to_sub).pack(side="left", padx=2)
        ttk.Button(bar, text="↻", width=3, command=refresh_subs).pack(side="left", padx=2)
        dlg.after_idle(refresh_subs)

    def _make_dialog(
        self, title: str, width: int = 880, height: int = 700, parent: Optional[tk.Misc] = None
    ) -> Tuple[tk.Toplevel, ttk.Frame, ttk.Frame]:
        owner = parent or self.root
        dlg = tk.Toplevel(owner)
        dlg.withdraw()
        dlg.title(title)
        dlg.configure(bg=self.c["bg"])
        dlg.minsize(min(width, 460), min(height, 260))
        dlg.rowconfigure(0, weight=1)
        dlg.columnconfigure(0, weight=1)

        body = ttk.Frame(dlg, padding=(16, 14, 16, 10))
        body.grid(row=0, column=0, sticky="nsew")

        btns = ttk.Frame(dlg, padding=(16, 8, 16, 14))
        btns.grid(row=1, column=0, sticky="ew")
        return dlg, body, btns

    def _show_dialog(
        self, dlg: tk.Toplevel, width: int, height: int, parent: Optional[tk.Misc] = None
    ) -> None:
        owner = parent or self.root
        dlg.update_idletasks()
        scr_w = dlg.winfo_screenwidth()
        scr_h = dlg.winfo_screenheight()
        w = min(width, max(480, scr_w - 80))
        h = min(height, max(300, scr_h - 100))
        try:
            ox = owner.winfo_rootx() + (owner.winfo_width() - w) // 2
            oy = owner.winfo_rooty() + (owner.winfo_height() - h) // 2
        except Exception:
            ox = (scr_w - w) // 2
            oy = (scr_h - h) // 2
        x = max(20, min(ox, max(20, scr_w - w - 20)))
        y = max(20, min(oy, max(20, scr_h - h - 40)))
        dlg.geometry(f"{w}x{h}+{x}+{y}")
        try:
            dlg.transient(owner)
        except tk.TclError:
            pass
        def _close_dlg(_e: Any = None) -> None:
            try:
                dlg.grab_release()
            except Exception:
                pass
            try:
                if dlg.winfo_exists():
                    dlg.destroy()
            except Exception:
                pass

        dlg.protocol("WM_DELETE_WINDOW", _close_dlg)
        dlg.bind("<Escape>", _close_dlg)
        dlg.deiconify()
        dlg.lift()
        dlg.focus_set()

        def _safe_grab() -> None:
            try:
                if dlg.winfo_exists() and dlg.winfo_viewable():
                    dlg.grab_set()
            except tk.TclError:
                pass

        dlg.after(40, _safe_grab)

    def _make_lang_switcher(
        self,
        parent: tk.Widget,
        initial_lang: str,
        on_switch: Any,
        hint: str = "Switch language version — all 3 versions (EN / RU / PL) are saved together",
    ) -> Tuple[tk.Frame, Any]:
        """Clean single-row Version selector bar inside dialogs: [ English (EN) ] [ Russian (RU) ] [ Polish (PL) ]."""
        c = self.c
        bar = tk.Frame(parent, bg=c["panel"], padx=10, pady=7)
        bar.pack(fill="x", pady=(0, 10))
        tk.Label(bar, text="Editing Version:", font=self.font_bold, bg=c["panel"], fg=c["fg"]).pack(
            side="left", padx=(0, 8)
        )
        state = {"lang": initial_lang}
        btns: Dict[str, tk.Button] = {}

        def update_styles() -> None:
            for code, b in btns.items():
                act = code == state["lang"]
                b.configure(
                    bg=c["accent"] if act else c["surface"],
                    fg=c["accent_fg"] if act else c["fg"],
                    activebackground=c["accent"],
                    activeforeground=c["accent_fg"],
                )

        def select(code: str) -> None:
            if code == state["lang"]:
                return
            old = state["lang"]
            state["lang"] = code
            update_styles()
            on_switch(old, code)

        for code, lbl in [("en", "English (EN)"), ("ru", "Russian (RU)"), ("pl", "Polish (PL)")]:
            b = tk.Button(
                bar,
                text=lbl,
                font=self.font_bold,
                padx=10,
                pady=3,
                bd=0,
                relief="flat",
                cursor="hand2",
                command=lambda lg=code: select(lg),
            )
            b.pack(side="left", padx=3)
            btns[code] = b

        tk.Label(bar, text=hint, font=self.font_small, bg=c["panel"], fg=c["muted"]).pack(
            side="right", padx=(8, 0)
        )
        update_styles()
        return bar, lambda: state["lang"]

    def _make_pagination_bar(
        self,
        parent: tk.Widget,
        on_page_delta: Any,
        on_page_jump: Any,
    ) -> Tuple[ttk.Frame, Any]:
        """Dedicated full-width pagination bar so Prev/Next buttons NEVER clip or vanish!"""
        pbar = ttk.Frame(parent)
        pbar.pack(fill="x", pady=(0, 6))

        first_btn = ttk.Button(pbar, text="« First", command=lambda: on_page_jump(0))
        prev_btn = ttk.Button(pbar, text="< Prev 50", command=lambda: on_page_delta(-1))
        page_lbl = ttk.Label(pbar, text="", style="Muted.TLabel", anchor="center")
        next_btn = ttk.Button(pbar, text="Next 50 >", command=lambda: on_page_delta(1))
        last_btn = ttk.Button(pbar, text="Last »", command=lambda: on_page_jump(-1))

        first_btn.pack(side="left", padx=(0, 3))
        prev_btn.pack(side="left", padx=(0, 6))
        page_lbl.pack(side="left", fill="x", expand=True)
        last_btn.pack(side="right", padx=(3, 0))
        next_btn.pack(side="right", padx=(6, 0))

        def update(start: int, shown: int, total: int, page: int, total_pages: int, noun: str) -> None:
            shown_start = start + 1 if total else 0
            shown_end = min(total, start + shown)
            page_lbl.configure(
                text=f"Showing {shown_start:,}–{shown_end:,} of {total:,} {noun}  (Page {page + 1} / {total_pages})"
            )
            at_start = page <= 0
            at_end = page >= total_pages - 1
            first_btn.configure(state="disabled" if at_start else "normal")
            prev_btn.configure(state="disabled" if at_start else "normal")
            next_btn.configure(state="disabled" if at_end else "normal")
            last_btn.configure(state="disabled" if at_end else "normal")

        return pbar, update

    def _manage_parts_dialog(self, is_doc: bool = False) -> None:
        """Edit, rename, or translate Parts / Sections for the active language."""
        lang = self.active_lang
        lang_tag = lang.upper()
        kind_lbl = "Docs Categories" if is_doc else "Main Book Parts / Sections"
        dlg, f, btns = self._make_dialog(f"Manage {kind_lbl} ({lang_tag})", 820, 560)
        self._make_single_lang_banner(
            f,
            "Renames the part key (EN)" if lang == "en" else f"Edits {self._lang_name(lang)} display name for each part",
        )

        cols = [("en", "Part Key (EN)", 340), ("cnt", "Items", 70)]
        if lang != "en":
            cols = [("en", "Part Key (EN)", 280), ("tr", f"{self._lang_name(lang)} Name", 280), ("cnt", "Items", 65)]
        tree = self._make_treeview(f, cols)

        edit_box = ttk.Frame(f)
        edit_box.pack(fill="x", pady=(6, 4))
        cur_orig = {"en": ""}
        name_var = tk.StringVar()

        row = ttk.Frame(edit_box)
        row.pack(fill="x", pady=2)
        lbl_txt = "Part Name (EN):" if lang == "en" else f"{self._lang_name(lang)} Translation:"
        ttk.Label(row, text=lbl_txt, width=22).pack(side="left")
        ttk.Entry(row, textvariable=name_var).pack(side="left", fill="x", expand=True)

        def get_parts_with_counts() -> List[Tuple[str, int]]:
            items = self.store.docs["lessons"] if is_doc else self.store.main_book_chapters()
            counts: Dict[str, int] = {}
            order: List[str] = []
            for it in items:
                p = str(it.get("part", "")).strip()
                if not p:
                    continue
                if p not in counts:
                    order.append(p)
                    counts[p] = 0
                counts[p] += 1
            for k in self.store.studio_prefs.get("partTranslations", {}).keys():
                if k not in counts and not is_doc:
                    order.append(k)
                    counts[k] = 0
            return [(p, counts[p]) for p in order]

        def refresh(select_en: Optional[str] = None) -> None:
            tree.delete(*tree.get_children())
            for i, (p, cnt) in enumerate(get_parts_with_counts()):
                iid = f"p_{i}"
                if lang == "en":
                    tree.insert("", "end", iid=iid, values=(p, cnt))
                else:
                    tr = self.store.part_translation_raw(p, lang, is_doc=is_doc)
                    tree.insert("", "end", iid=iid, values=(p, tr, cnt))
                if select_en and p == select_en:
                    tree.selection_set(iid)
                    tree.focus(iid)
                    tree.see(iid)

        def on_select(_e: Any = None) -> None:
            sid = self._tree_selected_id(tree)
            if not sid:
                return
            vals = tree.item(sid, "values")
            if not vals:
                return
            en = str(vals[0])
            cur_orig["en"] = en
            if lang == "en":
                name_var.set(en)
            else:
                name_var.set(self.store.part_translation_raw(en, lang, is_doc=is_doc))

        def apply_edit() -> None:
            val = name_var.get().strip()
            if not val:
                messagebox.showwarning("Missing Name", "Please enter a Part name.", parent=dlg)
                return
            old_en = cur_orig["en"]
            if lang == "en":
                if old_en and old_en != val:
                    self.store.rename_part(old_en, val, is_doc=is_doc)
                cur_orig["en"] = val
                self._set_status(f"Saved Part: {val}")
                refresh(select_en=val)
            else:
                if not old_en:
                    messagebox.showinfo("Select a Part", "Select an existing Part from the list above to translate it.", parent=dlg)
                    return
                self.store.set_part_translation(old_en, lang, val, is_doc=is_doc)
                refresh(select_en=old_en)
                self._set_status(f"Updated {lang_tag} part name -> {val}")

        def start_new() -> None:
            cur_orig["en"] = ""
            name_var.set("")

        tree.bind("<<TreeviewSelect>>", on_select)
        act = ttk.Frame(edit_box)
        act.pack(fill="x", pady=(6, 0))
        ttk.Button(act, text="New Part", command=start_new).pack(side="left", padx=(0, 6))
        ttk.Button(act, text="Apply / Save Part", style="Accent.TButton", command=apply_edit).pack(side="left")

        ttk.Button(btns, text="Done", style="Accent.TButton", command=lambda: (dlg.destroy(), self.render_section())).pack(
            side="right", padx=4
        )
        refresh()
        self._show_dialog(dlg, 820, 560)
