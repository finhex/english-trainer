# English Trainer — Complete Python Studio UI Guide

A complete, practical guide to using and customizing the **English Trainer Native Desktop Content Editor** (`studio_ui.py` + `studio_app/`).

Every change you save writes directly and atomically to `app/assets/*.json` (and `app/assets/studio_prefs.json`), so your books, lessons, practice exercises, vocabulary words, categories, and custom dictionaries immediately appear in the Flutter app on Linux, Windows, and Android.

---

## 1. Quick Start & Launching

Make sure Python 3 and Tkinter are installed once on your machine:

- **CachyOS / Arch Linux:**
  ```bash
  sudo pacman -S --needed python tk
  ```
- **Ubuntu / Debian:**
  ```bash
  sudo apt install python3-tk
  ```
- **Fedora:**
  ```bash
  sudo dnf install python3-tkinter
  ```
- **Windows:** Install Python from [python.org](https://www.python.org) (Tkinter is included by default).

Run from the root of your `english-trainer/` folder:

```bash
cd english-trainer
python3 studio_ui.py
```

Alternative launch commands:

```bash
# Run as a Python package
python3 -m studio_app

# Point explicitly to a different english-trainer/ or app/assets/ directory
python3 studio_ui.py --assets /path/to/english-trainer/app/assets
```

---

## 2. Window Layout, Top Controls & Keyboard Shortcuts

### Top Toolbar
- **Open Folder...** — Switch to a different `english-trainer/` or `app/assets/` folder at any time.
- **Reload** — Re-read all JSON files from disk.
- **A- / 100% / A+** — Scale all UI and Markdown preview fonts from `80%` to `200%`.
- **Light Mode / Dark Mode** — Switch between dark and light themes instantly.
- **Guide & Examples** — Open the built-in 4-tab quick reference with copy-paste templates.

### Editing Language Bar (`English (EN)` · `Russian (RU)` · `Polish (PL)`)
Pick the language you want to edit **once** at the top of the window. Every dialog automatically edits only that selected language version without wiping out the other two languages. You can switch languages anytime to add or edit Russian or Polish translations for titles, chapters, docs, lessons, or vocab categories.

### Keyboard Shortcuts
| Shortcut | Action |
| --- | --- |
| `Ctrl+F` | Jump straight to the active Filter / Search bar |
| `Ctrl+S` | Save in any open editor dialog |
| `Esc` | Close the active dialog cleanly |
| `Ctrl+=` / `Ctrl++` | Zoom text larger |
| `Ctrl+-` | Zoom text smaller |
| `Ctrl+0` | Reset zoom to `100%` |
| `Double-click` | Open the selected book, chapter, lesson, word, category, or dictionary entry |

---

## 3. Books Section (Main Book, Docs & Guides, Custom Books)

Click **Books** in the left sidebar. Everything book-related lives in one unified screen:

### Left Panel: All Books
- Lists **Main Book**, **Docs & Guides**, and all **Custom Books** with their item counts and positions (`1.`, `2.`, `3.`…).
- **+ New Book** — Create a brand-new custom book with title and subtitle.
- **Edit / Rename** — Rename any book (including Main Book and Docs & Guides!) for the active language.
- **Delete** — Delete a custom book (built-in Main Book and Docs & Guides are protected from deletion).
- **▲ Up / ▼ Down / Pos #** — Reorder books freely! Click **Pos #** to jump a book straight to any exact position (for example, move book #10 directly to position #2).

### Right Panel: Chapters / Docs
- **Filter** — Filter chapters or docs by title, part, or content; click `×` to clear.
- **▲ Up / ▼ Down / Pos #** — Reorder chapters or docs in any book.
- **+ Before / + After** — Insert a new chapter or doc directly before or after the currently selected item.
- **View MD** — Open a fast read-only formatted Markdown preview of the selected chapter/doc.
- **Manage Parts** (Main Book & Docs) — Rename or translate section/part headers per language. Custom Book chapters also save per-language `Section / Part (EN/RU/PL)` headers directly in the chapter editor.
- **Enable / Disable (Yes/No)** — Hide or show chapters/docs without deleting them.

### Markdown Editor, Subchapters & Live Preview
Inside any Chapter, Doc, or Lesson editor:
1. **Subchapter dropdown** — Automatically detects all Markdown headings (`#`, `##`, `###`, `####`, `#####`) and HTML headings (`<h1>`–`<h5>`). Select any heading and click **Jump** (or pick it from the dropdown) to scroll straight to it in both Edit and Preview views. Click `↻` to refresh the list manually.
2. **+ Insert Subchapter** — Choose *At Start*, *At Cursor*, *At End*, or *Before / After* any existing subchapter, enter a heading and content (or click **Fill Example**), and insert cleanly.
3. **View Mode (`Edit` · `Split View` · `Markdown View`)** — Write raw Markdown/HTML, preview side-by-side in Split View, or read full-width formatted Markdown View.
4. **Fill Example** — One-click button in the toolbar that populates a complete, ready-to-edit chapter template with subchapters, bullet lists, a comparison table, and a tip callout.

---

## 4. Lessons & Practice Exercises Section

Click **Lessons** in the left sidebar.

### Left Panel: Lesson Groups
- Lists **Main Lessons** and all **Custom Lesson Groups**.
- Create groups with **+ New Group**, rename with **Edit / Rename**, and reorder with **▲ Up**, **▼ Down**, and **Pos #**.

### Right Panel: Lessons
- Click **+ Add Lesson** (or **+ Before / + After** to place relative to a selected row), **Edit**, **View MD**, **▲ Up / ▼ Down / Pos #**, or **Delete**.
- Inside the Lesson Editor:
  - **Content Tab**: Pick **Content Format** (`Markdown` or `HTML`), set the localized `Topic / Part (EN/RU/PL)` header, write your lesson with subchapters, preview in `Split View` / `Markdown View`, or click **Fill Example** (or **Insert HTML Example** for HTML lessons).
  - **Practice Exercises Tab**: Add, edit, reorder (`▲ Up / ▼ Down`), or delete practice questions for this lesson. Prompts and answer **Explanations** are editable per active language (`EN`, `RU`, `PL`) so feedback after answering matches the learner's selected app language.

### All 6 Practice Exercise Types (With Examples)

> **Fastest way to learn any exercise format:** Open a lesson → **Practice Exercises** tab → click **+ Add Exercise** → pick any type from the dropdown → click **Insert Ready Example**! Or click **+ Add All 6 Example Types** to populate a complete working set of all 6 types at once.

#### 1. Multiple Choice (`multiple_choice` — 1 correct answer, 2–6+ options)
- **Prompt:** `The cat leaped silently ___ the kitchen counter.`
- **Correct Answer:** `onto`
- **Answer Options (one per line):**
  ```text
  onto
  into
  at
  by
  through
  ```
- **Explanation (optional):** `Use 'onto' for movement ending on top of a surface.`

#### 2. Multiple Selection (`multi_select` — 2 or more correct answers)
- **Prompt:** `Select ALL natural fixed phrases with 'by' meaning accidentally:`
- **All Correct Answers (comma-separated):** `by chance, by accident, by mistake`
- **Answer Options (one per line):**
  ```text
  by chance
  by accident
  by mistake
  by a chance
  on accident
  ```
- **Explanation:** `'by chance', 'by accident', and 'by mistake' use bare nouns after 'by'.`

#### 3. Gap Fill (`gap_fill` — 1 answer OR multiple valid answers)
- **Prompt:** `We can stay in touch ___ email or phone.`
- **Correct Answer:** `by`
- **Multiple Valid Answers (optional):** Leave blank for a single-choice gap, OR enter `by, via` so learners select all valid words.
- **Distractors (comma-separated):** `with, at, onto, under`

#### 4. Word Order (`word_order` — arrange word tiles + wrong distractors)
- **Prompt:** `Put the words in order: How comfortable his room was!`
- **Correct Answer:** `How comfortable his room was!`
- **Ordered Word Tiles (optional, comma-separated):** `How, comfortable, his, room, was!` *(auto-split from Correct Answer if left blank)*
- **Distractors (comma-separated):** `is, what`

#### 5. Sentence Builder (`sentence` — row per word slot; also unlocks Reverse practice!)
- **Prompt:** `We are having a party! (Translate / build phrase)`
- **Correct Answer:** `We are having a party`
- **Sentence Rows** *(one row per word slot: `correct | wrong1 | wrong2`; separate alternative correct answers with `/`, e.g. `don't/do not | doesn't`)*:
  ```text
  We | I | They
  are | is | do
  having | have | had
  a | the
  party | car
  ```

#### 6. Word Type / Part of Speech (`word_type` — 1 or multiple words of target POS)
- **Target POS:** `adjective`
- **Correct Answer:** `grateful`
- **Multiple Correct Words (optional):** Leave blank for 1 word, OR enter `grateful, sincere` for multi-select.
- **Distractors (comma-separated):** `empathy, apologize, warmly`

---

## 5. Vocabulary Section (All Words & Edit Word)

Click **Vocabulary** in the left sidebar.

- Filter by keyword, source (`All`, `Main`, `Custom`), or CEFR Level (`A1`–`C2`).
- Click **Rename Levels** to customize the display names of levels 1–6.
- Click **Export All Words (.json)** to export the full vocabulary list as structured JSON (with level, POS, and translations for all languages). A **Yes / No** confirmation dialog always shows the exact destination file path (`exports/all_words_<lang>.json`) before writing and confirms the saved path once finished.
- Click **+ Add Word** or double-click any word to open **Edit Word**:
  - **Tab 1 — Word Details**: Choose `main` or `custom` target, CEFR level, check any combination of Parts of Speech (or type extra POS), enter Russian (RU) and Polish (PL) translations, English definition, simple explanation, and example sentences (one per line). Click **Fill Example** to see a complete sample word (`resilient`).
  - **Tab 2 — Custom Dictionaries**: View and edit this word's entry in every custom dictionary directly from the Word Editor!
    - Click a dictionary in the top list to load its fields below.
    - Edit **Translations**, **Part of Speech**, **Definition**, **Notes / Mnemonic**, and **Examples**, then click **Apply Entry** (or switch dictionaries — changes auto-commit!).
    - Click **+ New Dictionary** right inside the Word Editor to create a brand-new custom dictionary on the spot.
    - Click **Save Word (Ctrl+S)** to write both the word and all its custom dictionary entries at once.

---

## 6. Vocab Categories Section

Click **Vocab Categories** in the left sidebar.

- Groups words into themed study decks (e.g. Travel & Airport, Business & Work, Medical, IT & Software) that appear after "All Words" in the Flutter app with full known-word progress bars and Random Word practice.
- Click **+ New Category** (or **+ Before / + After**), pick a title for the active language, and use the built-in searchable **Word Picker** to add/remove words (or paste comma-separated words).
- Use **▲ Up**, **▼ Down**, and **Pos #** to control the exact display order of categories in the app.

---

## 7. Custom Dictionaries Section

Click **Dictionaries** in the left sidebar.

Every custom dictionary you add here appears as its own selectable **Dictionary Tab** inside Flutter's **Word Detail** screen — right next to **Cambridge**, **Diki**, **WooordHunt**, **YaDictionary**, **WordNet**, and **FreeDict**!

- **+ Add Dictionary** — Create a new custom dictionary (e.g., ID `oxford_notes`, Display Name `Oxford Study Notes`, optional Description). Click **Fill Example** if you want a sample filled in.
- **Reorder Dictionary Tabs (`▲ Up`, `▼ Down`, `Pos #`)** — Right next to the Dictionary dropdown! The order `1., 2., 3.…` here is the exact order your custom dictionary tabs appear in the Flutter app.
- **+ Add Entry / Edit Entry** — Add a rich entry for any English word: translations, POS badge, definition, example sentences (playable with TTS in Flutter), and personal notes/mnemonics. Click **Fill Example** for a ready template.
- **Bulk Import** — Add dozens or hundreds of entries at once in either format (click **Fill Example** inside Bulk Import to test):
  - **Simple `word = translations` lines:**
    ```text
    time = tiempo, час, время
    work = trabajo, praca, работа
    depend = depender, zależeć, зависеть
    ```
  - **Rich JSON object:**
    ```json
    {
      "resilient": {
        "translations": ["устойчивый", "odporny"],
        "pos": "adjective",
        "definition": "Able to recover quickly from difficulties.",
        "examples": ["Children are often very resilient."],
        "notes": "Think of a spring bouncing back."
      }
    }
    ```

---

## 8. Modular Python Project Structure (`studio_app/`)

The Python Studio UI is split into clean, small files inside `studio_app/` so you can easily find and edit any single feature without scrolling through thousands of lines:

| File | Responsibility |
| --- | --- |
| `studio_ui.py` | Tiny 40-line launcher (`python3 studio_ui.py`) |
| `studio_app/constants.py` | Dark/Light theme colors, POS list, CEFR names, all 6 Practice types & ready examples |
| `studio_app/helpers.py` | Atomic JSON read/write, `slugify`, positioning helper, Markdown/HTML subchapter detector & inserter |
| `studio_app/store.py` | `ContentDataStore` — all file persistence, CRUD, and reordering across `app/assets/*.json` |
| `studio_app/ui_base.py` | `UIBaseMixin` — main window shell, topbar, language bar, zoom, theming, dialogs, Treeview, Markdown editor & live preview |
| `studio_app/view_books.py` | `BooksMixin` — All Books sidebar, Main Book chapters, Docs & Guides, Custom Books & chapter dialogs |
| `studio_app/view_lessons.py` | `LessonsMixin` — Lesson Groups, Markdown/HTML lesson editor, and all 6 Practice Exercise builders |
| `studio_app/view_vocab.py` | `VocabMixin` — Vocabulary browser, Edit Word dialog (+ Custom Dictionaries tab), Vocab Categories |
| `studio_app/view_dictionaries.py` | `DictionariesMixin` — Custom Dictionaries manager, tab ordering, rich entry dialog, Bulk Import, built-in rename dialogs |
| `studio_app/guide.py` | `GuideMixin` — In-app 4-tab **Guide & Examples** window |
| `studio_app/app.py` | Combines all mixins into `StudioApp` and defines `launch_desktop_gui()` & `main()` |

### Data Files Modified in `app/assets/`
- `content.json` — Main Book chapters & Main Lessons
- `docs.json` — Docs & Guides
- `custom_books.json` — Custom Books & their chapters
- `custom_lessons.json` — Custom Lesson Groups, lessons & practice exercises
- `vocab.json` & `custom_words.json` — Main & Custom Vocabulary words
- `custom_vocab_groups.json` — Vocabulary Categories & their display order
- `custom_dictionaries.json` — Custom Dictionaries, their tab order, and all word entries
- `studio_prefs.json` — Book/group display order, enabled/disabled flags, built-in renamed titles, and custom CEFR level names
- `pl/parts_pl.json` — Polish part-header translations

---

## 9. Quick Sanity Check & Troubleshooting

- **Syntax check all Python modules after editing:**
  ```bash
  python3 -m py_compile studio_ui.py studio_app/*.py
  ```
- **Always extract updated ZIPs into a fresh folder** (or remove the old `studio_app/` and `app/lib/` folders first) so no stale files remain.
- **Content not showing?** Check the status bar at the bottom of the Studio UI window to confirm it loaded `.../english-trainer/app/assets`, or click **Open Folder...** to pick your project root.
