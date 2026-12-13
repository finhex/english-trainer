"""In-app 4-tab How-To Guide & Copy-Paste Examples dialog."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import tkinter as tk
from tkinter import filedialog, font as tkfont, messagebox, simpledialog, ttk


class GuideMixin:
    def _open_guide_dialog(self) -> None:
        dlg, f, btns = self._make_dialog("How-To Guide & Copy-Paste Examples", 920, 680)
        ttk.Label(
            f,
            text="Everything saves directly to app/assets/. Use the Fill Example button inside any editor to pre-fill a working template!",
            style="Muted.TLabel",
        ).pack(anchor="w", pady=(0, 8))

        nb = ttk.Notebook(f)
        nb.pack(fill="both", expand=True)

        guide_tabs: List[Tuple[str, str]] = [
            (
                "1. Books & Subchapters",
                "# How to Create & Organize Books\n\n"
                "### Reordering Books & Chapters\n"
                "- Select any book in the **All Books** list on the left and click **▲ Up**, **▼ Down**, or **Pos #** to move it to any exact position.\n"
                "- Select any chapter on the right and click **▲ Up**, **▼ Down**, **Pos #**, **+ Before**, or **+ After**.\n"
                "- **Main Book** and **Docs & Guides** can also be renamed per language (EN / RU / PL) and reordered freely.\n\n"
                "### Adding & Navigating Subchapters\n"
                "- Use Markdown headings (`#`, `##`, `###`, `####`) or HTML (`<h1>`–`<h4>`) inside any chapter.\n"
                "- Open the **Subchapter** dropdown at the top of the editor to jump to any existing heading, or click **+ Insert Subchapter** to place a new section before or after an existing one.\n"
                "- Switch between **Edit**, **Split View**, and **Markdown View** to preview your formatted chapter live, or click **Fill Example** for a ready template.\n\n"
                "### Example Book Chapter (Markdown)\n"
                "```markdown\n"
                "# Prepositions of Time\n\n"
                "### 1. AT — Exact Times\n"
                "- *The train leaves **at** 7:30.*\n"
                "- *We meet **at** noon.*\n\n"
                "### 2. ON — Days & Dates\n"
                "- *My exam is **on** Monday.*\n"
                "- *Born **on** May 12.*\n\n"
                "### 3. IN — Months, Years & Seasons\n"
                "- *We travel **in** summer.*\n"
                "- *She moved here **in** 2024.*\n"
                "```\n",
            ),
            (
                "2. Lessons (MD & HTML)",
                "# How to Build Lessons (Markdown or HTML)\n\n"
                "### Single-Language Editing\n"
                "- Pick **English (EN)**, **Russian (RU)**, or **Polish (PL)** in the top bar once — every dialog edits only that active language without overwriting the other two.\n"
                "- Click **+ New Group** on the left to add a Lesson Group, and reorder groups or lessons anytime with **▲ Up**, **▼ Down**, and **Pos #**.\n\n"
                "### Markdown vs HTML Format\n"
                "- In the Lesson Editor, set **Content Format** to **Markdown** (recommended) or **HTML**.\n"
                "- Click **Fill Example** in the toolbar to drop in a complete structured lesson with subchapters, examples, and a comparison table.\n\n"
                "### Example HTML Lesson\n"
                "```html\n"
                "<h2>Modals of Obligation</h2>\n"
                "<p>Use <strong>must</strong> for personal rules and <strong>have to</strong> for outside rules.</p>\n"
                "<h3>Quick Examples</h3>\n"
                "<ul>\n"
                "  <li><em>I must call my mom tonight.</em></li>\n"
                "  <li><em>You have to wear a helmet on site.</em></li>\n"
                "</ul>\n"
                "```\n",
            ),
            (
                "3. Practice Exercises",
                "# How to Fill All 6 Practice Exercise Types\n\n"
                "> **Shortcut:** Inside any Lesson's **Practice Exercises** tab, click **+ Add Exercise → Insert Ready Example**, or click **+ Add All 6 Example Types** to generate a full working set!\n\n"
                "### 1. Multiple Choice (`multiple_choice` — 1 correct answer)\n"
                "- **Prompt:** `She is very good ___ solving puzzles.`\n"
                "- **Correct Answer:** `at`\n"
                "- **Answer Options (one per line):** `at`, `in`, `on`, `for` (can be 2, 4, 6+ options)\n\n"
                "### 2. Multiple Selection (`multi_select` — 2+ correct answers)\n"
                "- **Prompt:** `Select ALL correct collocations with MAKE:`\n"
                "- **All Correct Answers (comma-sep):** `make a decision, make a mistake`\n"
                "- **Answer Options (one per line):** `make a decision`, `make a mistake`, `make homework`, `make a shower`\n\n"
                "### 3. Fill the Gap (`gap_fill` — 1 or multiple valid answers)\n"
                "- **Prompt:** `We arrived ___ the airport early.`\n"
                "- **Correct Answer:** `at`\n"
                "- **Multiple Valid Answers (optional):** leave blank for 1 answer, or enter `at, near` to allow multi-select.\n"
                "- **Distractors:** `in, on, to`\n\n"
                "### 4. Word Order (`word_order`)\n"
                "- **Prompt:** `Arrange the words into a polite question:`\n"
                "- **Correct Answer:** `Could you tell me the time?`\n"
                "- **Ordered Word Tiles:** `Could, you, tell, me, the, time?` (or leave blank to auto-split)\n"
                "- **Distractors:** `does, did`\n\n"
                "### 5. Sentence Builder (`sentence` — row per word slot)\n"
                "- **Prompt:** `Build: She has lived here since 2020.`\n"
                "- **Correct Answer:** `She has lived here since 2020.`\n"
                "- **Sentence Rows (one per line: `correct | wrong1 | wrong2`, use `a/b` for alternatives):**\n"
                "```text\n"
                "She | Her | Hers\n"
                "has | have | had\n"
                "lived | live | living\n"
                "here | there\n"
                "since | for | from\n"
                "2020.\n"
                "```\n\n"
                "### 6. Word Type / Part of Speech (`word_type`)\n"
                "- **Prompt:** `Tap the ADVERB in this sentence: She spoke calmly during the call.`\n"
                "- **Target POS:** `adverb`\n"
                "- **Correct Answer:** `calmly`\n"
                "- **Multiple Correct Words (optional):** leave blank for 1 word, or enter 2+ words separated by commas.\n"
                "- **Distractors:** `She, spoke, during, call`\n",
            ),
            (
                "4. Vocabulary & Dictionaries",
                "# Vocabulary, Categories & Custom Dictionaries\n\n"
                "### Vocabulary Words\n"
                "- Open **Vocabulary** to add/edit words, pick CEFR Level (A1–C2), check multiple Parts of Speech, and add RU/PL translations, definitions, and examples.\n"
                "- Inside **Edit Word**, switch to the **Custom Dictionaries** tab to add or edit that word across any of your custom dictionaries — or click **+ New Dictionary** right there!\n\n"
                "### Vocabulary Categories (Reorderable)\n"
                "- Open **Vocab Categories** to group words by topic (Travel, Medical, Work, etc.).\n"
                "- Use **▲ Up**, **▼ Down**, and **Pos #** to control the exact order shown in the app.\n\n"
                "### Custom Dictionaries (Appear Next to Cambridge, Diki, WordNet)\n"
                "- Open **Dictionaries** and click **+ Add Dictionary** (e.g. ID `oxford_notes`, Name `Oxford Study Notes`).\n"
                "- Use **▲ Up**, **▼ Down**, and **Pos #** next to the Dictionary selector to set the exact tab order inside Word Detail.\n"
                "- Click **+ Add Entry** for rich entries (translations, POS, definition, examples, notes) OR **Bulk Import** to paste many entries at once:\n"
                "```text\n"
                "time = время, czas, tiempo\n"
                "work = работа, praca, trabajo\n"
                "depend = зависеть, zależeć\n"
                "```\n"
                "Or rich JSON:\n"
                "```json\n"
                "{\n"
                "  \"resilient\": {\n"
                "    \"translations\": [\"устойчивый\", \"odporny\"],\n"
                "    \"pos\": \"adjective\",\n"
                "    \"definition\": \"Able to recover quickly from difficulties.\",\n"
                "    \"examples\": [\"Children are often very resilient.\"],\n"
                "    \"notes\": \"Think of a spring bouncing back.\"\n"
                "  }\n"
                "}\n"
                "```\n",
            ),
        ]

        tab_texts: List[str] = []
        for tab_title, md_body in guide_tabs:
            tab = ttk.Frame(nb, padding=8)
            nb.add(tab, text=tab_title)
            tw, tv = self._make_scrolled_text(tab, height=24, mono=False)
            tw.pack(fill="both", expand=True)
            self._render_markdown_into(tv, md_body)
            tv.configure(state="disabled")
            tab_texts.append(md_body)

        def copy_current_tab() -> None:
            idx = nb.index(nb.select())
            if 0 <= idx < len(tab_texts):
                self.root.clipboard_clear()
                self.root.clipboard_append(tab_texts[idx])
                self._set_status("Copied guide text to clipboard.")

        ttk.Button(btns, text="Copy This Tab", command=copy_current_tab).pack(side="left", padx=4)
        ttk.Button(btns, text="Close", style="Accent.TButton", command=dlg.destroy).pack(side="right", padx=4)
        dlg.bind("<Escape>", lambda _e: dlg.destroy())
        self._show_dialog(dlg, 920, 680)
