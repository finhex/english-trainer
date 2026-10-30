# English Trainer: project map

Where everything is, what each part does, how the parts connect, and how to
build the app. For step-by-step commands and fixes, see
[BUILD.md](BUILD.md); for what the app offers a learner, see
[README.md](README.md).

---

## 1. The big picture

English Trainer is an **offline** Flutter app (Android, Linux, Windows) for
learning English. The interface is in English, Russian or Polish. Everything
it shows is pre-built into JSON files that ship inside the app, and it never
goes online.

The work happens in three stages:

```
 SOURCES (raw material)        PIPELINES (Python scripts)       THE APP (Flutter)
 ──────────────────────        ──────────────────────────       ─────────────────
 grammar book (Markdown) ─┐
 course database (sqlite) ┼──► content_pipeline/ ──┐
 guides (docs/*.html) ────┘                        │
                                                   ├──► app/assets/*.json ──► app/lib/ (code)
 dictionaries, WordNet,   ─┐                       │          │                    │
 Wiktionary, SWOW,         ┼──► vocab_pipeline/ ───┘          └───── both go into ─┴──► builds in dist/
 Datamuse, ConceptNet…   ──┘                                         (APK, Linux zip, Windows zip)
```

- **The app reads only `app/assets/`.** It never runs a pipeline.
- **The pipelines write `app/assets/`.** They are run by hand, on this PC,
  when content changes.
- **The sources** are mostly outside git: some in `vocab_pipeline/sources/`,
  and two outside the project (section 8).

---

## 2. Folder map

`[git]` means the folder is on GitHub. `[local]` means it stays on this PC
only (git-ignored).

```
words/                              ← the project root
├── PROJECT_MAP.md                  this file
├── README.md                       what the app is, its features, content sources
├── BUILD.md                        how to build, test and update content, step by step
├── .github/workflows/
│   └── windows-build.yml   [git]   builds the Windows zip on GitHub on every push to main
│
├── app/                    [git]   THE FLUTTER APP
│   ├── pubspec.yaml                app name, VERSION, packages, the list of asset files
│   ├── lib/                        the app's code (Dart), see section 4
│   ├── assets/                     the app's data (JSON, fonts, icon), see section 5
│   ├── test/                       184 automated tests, see section 6
│   ├── android/  linux/  windows/  platform shells (icons, names, build settings)
│   └── build/              [local] Flutter's build output (made by `flutter build`)
│
├── content_pipeline/       [git]   BOOK, COURSE, GUIDES → app/assets/content.json, docs*.json, pl/
│   ├── course_en/                  English pages of the course
│   └── course_pl/                  the Polish pack (lessons, practice prompts)
│
├── vocab_pipeline/         [git]   VOCABULARY, DICTIONARIES, RELATED WORDS → app/assets/
│   ├── ru/                         Russian translations (DeepL, Wiktionary)
│   ├── pl/                         Polish word translations (FreeDict)
│   ├── wordlists/                  CEFR and frequency lists (CEFR-J, EFLLex, BNC/COCA), WikiPron
│   ├── cache/                      per-word caches the scripts made
│   ├── data/               [local] frequency list, ConceptNet and Wiktionary extracts
│   ├── sources/            [local] 2.1 GB of downloaded dictionaries and datasets
│   └── .venv/              [local] Python environment (NLTK, Morfeusz2)
│
├── docs/                   [git]   five illustrated guides (EN + RU), the Docs tab's source
├── dist/                   [local] FINISHED BUILDS: APK, Linux zip, Windows zip
├── backups/                [local] old copies of data files from before big edits
├── reports/                [local] research reports (related-words sources)
└── research_notes/         [local] the research's working notes
```

---

## 3. The app's hierarchy (what opens what)

### Start-up

```
main.dart
 ├─ registers the licences page
 ├─ loads the saved language, text size and theme
 └─ AppLoader (app_loader.dart)          the loading screen with its progress bar
     ├─ loads the content (book, course, guides) and the vocabulary in the background
     ├─ loads the saved progress, known words, speech and list settings
     └─ HomeScreen (screens/home_screen.dart)   the five tabs at the bottom
```

### The five tabs

```
HomeScreen
├── 1. Lessons ─── LessonsScreen                 the 32 course lessons and how far each got
│                   └─ LessonHomeScreen          "read the explanation" or "practise"
│                       ├─ LessonDetailScreen    the lesson's grammar page
│                       └─ PracticeScreen        one practice: word order / gap fill / reverse
│                           └─ widgets: word_order_exercise, gap_fill_exercise, sentence_exercise
│
├── 2. Vocabulary ─ WordsScreen                  the 18,390 words grouped by level A1…C2
│                   └─ WordListScreen            a level's words: search, sort, filters, To learn/Known
│                       └─ WordDetailScreen      ONE WORD'S PAGE:
│                           ├─ meanings, examples, Russian/Polish, IPA, speaker buttons
│                           ├─ dictionary tabs: Cambridge, Diki, WooordHunt, Yandex Dictionary
│                           │     (widgets: cambridge_entry, diki_entry, wooordhunt_entry, yadictionary_entry)
│                           └─ related words: Same meaning, Opposite, Word family, Same topic, Goes with
│                                 └─ each row opens a WordListScreen of those words → their own pages
│
├── 3. Book ─────── BookScreen                   the grammar book: 324 chapters + appendices
│                   └─ ChapterReaderScreen       one chapter
│
├── 4. Docs ─────── BookScreen(docs: true)       the five illustrated guides
│                   └─ drawn by docs/doc_view.dart, as the HTML pages look
│
└── 5. Settings ─── SettingsScreen               language, theme, text size, speech, list header,
                                                 reset progress, About, licences
```

### What is saved on the phone or PC

| What | Code | Kept in |
|---|---|---|
| Words marked Known (in the order marked) | `words_store.dart` | the device's app settings |
| Lesson practice progress and unlocks | `progress_store.dart` | the device's app settings |
| Language, theme, text size, speech, list header | `locale_store.dart`, `theme_store.dart`, `text_scale_store.dart`, `tts_service.dart`, `list_header.dart` | the device's app settings |

Nothing is synced anywhere: uninstalling the app loses it.

---

## 4. What each code file is (`app/lib/`)

### Start, data and settings

| File | What it does |
|---|---|
| `main.dart` | the entry point: starts the app and the loading screen |
| `app_loader.dart` | the loading screen; loads everything in the background, then opens the tabs |
| `asset_json.dart` | reads the big JSON files on background threads, two at a time |
| `json_index.dart` | fast JSON decoding; indexes a file so one entry can be decoded when asked |
| `content_repository.dart` | holds the book, course and guides (`content.json`, `docs*.json`) |
| `models.dart` | the shapes of the book and course data (chapters, lessons, practices) |
| `vocab_repository.dart` | holds the vocabulary and its overlays (`words.json`, Russian, FreeDict, related words, frequency) |
| `vocab_models.dart` | the shapes of a word: parts of speech, meanings, translations |
| `dictionary_shards.dart` | loads one word's file of a dictionary split into 256 files |
| `polish_pack.dart` | the Polish layer from `assets/pl/` (removable) |
| `app_config.dart` | practice settings read from `content.json` (labels, order, targets) |
| `strings.dart` | all interface text in English and Russian (Polish is in `assets/pl/ui_pl.json`) |
| `licenses.dart` | the licences and credits page |
| `version.dart` | the version shown in About; must equal `pubspec.yaml`'s |
| `words_store.dart` | Known words |
| `progress_store.dart` | lesson progress and the unlock rule |
| `locale_store.dart` | interface language |
| `theme_store.dart` | light / dark / system |
| `text_scale_store.dart` | text size |
| `tts_service.dart` | speech: plays only when a speaker or Listen is pressed |
| `list_header.dart` | the "Search and filters stay on top" setting |
| `reverse_practice.dart` | builds the reverse practice (English shown, the learner's language built) |
| `app_theme.dart` | colours and shapes, matching the imported course |
| `markdown_style.dart` | how the book's Markdown is drawn (tables, code, quotes) |
| `cambridge_text.dart`, `diki_text.dart`, `ru_dict_text.dart` | turn each dictionary's shorthand labels into readable words |

### Screens (`lib/screens/`)

| File | Screen |
|---|---|
| `home_screen.dart` | the five-tab shell |
| `lessons_screen.dart` | the lesson list |
| `lesson_home_screen.dart` | read or practise one lesson |
| `lesson_detail_screen.dart` | a lesson's explanation and its practices |
| `practice_screen.dart` | the practice engine |
| `words_screen.dart` | vocabulary by level |
| `word_list_screen.dart` | any list of words: a level, Known, a related-words row |
| `word_detail_screen.dart` | a word's page |
| `book_screen.dart` | the book and the Docs tab, and the chapter reader |
| `settings_screen.dart` | settings and About |
| `guides_screen.dart` | an older list of reference chapters; no screen opens it now |

### Building blocks (`lib/widgets/`, `lib/docs/`)

| File | What it is |
|---|---|
| `word_order_exercise.dart`, `gap_fill_exercise.dart`, `sentence_exercise.dart` | the three kinds of exercise |
| `cambridge_entry.dart`, `diki_entry.dart`, `wooordhunt_entry.dart`, `yadictionary_entry.dart`, `ru_dict_parts.dart` | the dictionary tabs on a word's page |
| `whole_words.dart` | text that wraps between words, never inside one; shrinks a long word to fit |
| `side_scrollbar.dart` | the always-visible, draggable scrollbar of long lists |
| `size_slider.dart`, `chosen_size.dart` | the text-size control and its preview |
| `copyable.dart` | selectable text with Copy and Listen |
| `page_width.dart` | keeps pages a readable width on big screens |
| `loading.dart` | a spinner with a line saying what is loading |
| `whole_list.dart` | lays out a short list whole |
| `docs/doc_view.dart` | draws a guide's HTML page as it looks in a browser |
| `docs/doc_reading.dart` | the guides' zoom and reading settings |

---

## 5. The app's data (`app/assets/`)

| File or folder | Size | What it holds | Made by |
|---|---|---|---|
| `content.json` | 19 MB | the book (EN + RU), the course lessons and their 11,504 practice sentences | `content_pipeline/` |
| `docs.json`, `docs_pages.json` | 3 MB | the five guides | `content_pipeline/build_docs.py` |
| `words.json` | 11 MB | **the vocabulary: 18,390 words**, level, parts of speech, meanings, examples, Russian | `vocab_pipeline/` (built up step by step) |
| `word_full.json` | 29 MB | FreeDict entries: forms, etymology, more meanings | `vocab_pipeline/` |
| `word_ru.json`, `definitions_ru.json`, `examples_ru.json`, `freedict_ru.json`, `parts_ru.json` | 11 MB | the Russian layer | `vocab_pipeline/ru/` |
| `related.json` | 6 MB | each word's five related-word rows | `vocab_pipeline/build_related.py` |
| `frequency.json` | 0.2 MB | all words, most common first ("Common first") | `vocab_pipeline/build_related.py` |
| `ipa.json` | 1 MB | British and American transcriptions | `vocab_pipeline/gen_ipa.py` |
| `pairings.json`, `top3000.json`, `irregular_verbs.json` | 0.7 MB | word pairings, the 3,000 most common words, irregular verbs | `vocab_pipeline/` |
| `cambridge/`, `diki/`, `wooordhunt/`, `yadictionary/` | 215 MB | the four dictionaries, 256 files each | `vocab_pipeline/build_*.py` |
| `pl/` | 2 MB | the Polish pack: interface, lessons, practice, words | `content_pipeline/course_pl/`, `vocab_pipeline/pl/` |
| `fonts/`, `icon/`, `licenses/` | 1.4 MB | typefaces, the app icon, the licence texts | by hand |

Every asset must be listed in `app/pubspec.yaml`, one entry per file or
folder.

---

## 6. Tests (`app/test/`)

184 tests, run with `flutter test --no-pub` from `app/` (7 to 14 minutes).
They check the data (no broken words, opposites both ways, related-word
rules), every screen at phone and desktop sizes and at 100–400% text (no
word broken mid-line, no text running past its box), scrolling, the
dictionaries, speech, settings and the version. `every_screen.dart` is
shared by several tests: it walks through every screen.

---

## 7. How to build

All commands assume Flutter is on the PATH (`export PATH="$HOME/flutter/bin:$PATH"`).

| Goal | Command (from `app/`) | Result |
|---|---|---|
| Try it on this PC | `flutter run -d linux` | the app opens |
| Linux build | `flutter build linux --release`, then zip `build/linux/x64/release/bundle` (BUILD.md §1) | `dist/english_trainer-linux.zip` |
| Android | `JAVA_HOME=/usr/lib/jvm/java-21-temurin ANDROID_SDK_ROOT=$HOME/Android/sdk flutter build apk --release`, then copy the APK (BUILD.md §2) | `dist/english_trainer.apk` |
| Windows | push to `main`; GitHub builds it in about 10 minutes (BUILD.md §3) | release "windows-latest" → `dist/EnglishTrainer-Windows.zip` |
| Tests | `flutter test --no-pub` | must say "All tests passed!" |

**A new version:** change `version:` in `app/pubspec.yaml` (e.g.
`0.2.10+14`: the name, then a number that always goes up) and
`appVersion` in `app/lib/version.dart` to the same name, run the tests,
build, commit, push.

---

## 8. Where the raw material is

| What | Where | In git? |
|---|---|---|
| The grammar book (EN + RU Markdown) | `/run/media/konako/Data Disk/Docs/Obsidian/Project Write/English Sentences Structure/` | no (its own folder) |
| The «1st English» course database | `/home/konako/Documents/Claude/eng1stApp/desktop/assets/content.db` | no |
| The guides | `docs/*.html` | yes |
| Dictionaries and datasets: Wiktionary (kaikki), WordNet (OEWN, 3.1 counts), FreeDict, MorphyNet, ConceptNet, SWOW, the Datamuse harvest, LDNOOBW | `vocab_pipeline/sources/` (`~/tools/dicts` links to it) | no: 2.1 GB, and SWOW may not be passed on |
| Raw dictionary exports (`wordso/wordsp/wordh/wordy.json`) | `vocab_pipeline/` | no (over 100 MB); the `*.ready.json` copies are |

---

## 9. Which script to run for what

The full instructions are in [BUILD.md §5](BUILD.md). Scripts marked
*report* change nothing until run again with `--write`.

| You changed… | Run | Updates |
|---|---|---|
| the grammar book | `content_pipeline/refresh_book.py` | the book in `content.json` |
| a guide in `docs/` | `content_pipeline/build_docs.py` | `docs.json`, `docs_pages.json` |
| a course practice sentence | `content_pipeline/practice_fixes.json` → `course_practice.py` (*report*) | the course in `content.json` |
| the Polish course | `content_pipeline/course_pl/build.py` | `assets/pl/` |
| words to remove | `vocab_pipeline/removed_words.json` → `remove_words.py` (*report*) | every file keyed by a word |
| new dictionary exports | `add_dictionary_words.py`, then `build_cambridge.py` / `build_diki.py` / `build_wooordhunt.py` / `build_yadictionary.py` | the word list, the dictionary folders |
| the related-words rules | `vocab_pipeline/build_related.py` (about 2.5 minutes, under 4 GB) | `related.json`, `frequency.json` |
| Russian translations | `vocab_pipeline/ru/translate_deepl.py`, `translate_words.py` | the Russian layer |
| pronunciations | `vocab_pipeline/gen_ipa.py` | `ipa.json` |

**Never rerun these:** `content_pipeline/extract.py`,
`vocab_pipeline/build_vocab.py`, `vocab_pipeline/ru/build_ru.py`. They
rebuild from the original sources and would throw away months of fixes.

---

## 10. Private files: never on GitHub

| File | What |
|---|---|
| `vocab_pipeline/ru/deepl_key.txt` | the DeepL API key |
| `email.txt` | a private contact address |
| `vocab_pipeline/sources/` | the downloaded datasets (licences, size) |

All three are in `.gitignore`. The GitHub access token lives outside the
project, in Claude Code's settings.
