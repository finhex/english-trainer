# Build & Launch Guide: English Trainer

How to set up, build, launch and test the app, and how to update its content
safely. What the app contains and where the data comes from is in
[README.md](README.md).

- **Project root:** `~/Documents/Claude/_git-backups/apps/words/`
- **Flutter app:** `app/`
- **Book and course pipeline:** `content_pipeline/`
- **Vocabulary and dictionary pipeline:** `vocab_pipeline/`
- **Local builds:** `dist/` (git-ignored)

---

## 0. One-time setup (already done on this machine)

| Tool | Location | Notes |
|------|----------|-------|
| Flutter SDK 3.44.8 (stable) | `~/flutter` | `~/flutter/bin` is on the PATH (`~/.bashrc`) |
| Java (Temurin 21) | `/usr/lib/jvm/java-21-temurin` | for Android builds |
| Android SDK | `~/Android/sdk` | platforms 35 + 36, build-tools 35 + 36, NDK, CMake |
| Python 3 | system | both pipelines |
| Python venv | `vocab_pipeline/.venv` | NLTK (WordNet, CMU dictionary), Morfeusz2 (Polish morphology) |
| Dictionary sources | `vocab_pipeline/sources/` | kaikki.org Wiktionary, FreeDict eng-rus / eng-pol, Open English WordNet 2025, WordNet 3.1's counts, MorphyNet, ConceptNet 5.7, SWOW-EN18, the Datamuse harvest, LDNOOBW (about 2 GB; kept out of git - `~/tools/dicts` links to it) |
| LanguageTool 6.6 | `~/tools/LanguageTool-6.6/` | optional, for checking Polish text |

In a fresh terminal, these make Android builds work:

```bash
export PATH="$HOME/flutter/bin:$PATH"
export JAVA_HOME="/usr/lib/jvm/java-21-temurin"
export ANDROID_SDK_ROOT="$HOME/Android/sdk"
```

---

## 1. Launch on Linux: the fastest way to try a change

```bash
cd ~/Documents/Claude/_git-backups/apps/words/app
flutter run -d linux        # builds and opens the window; r = hot reload, q = quit
```

Release build, and run it without rebuilding:

```bash
flutter build linux --release
build/linux/x64/release/bundle/english_trainer
```

A zip to copy to another Linux machine (what `dist/` holds):

```bash
cd build/linux/x64/release
cp -r bundle english_trainer
zip -qr ../../../../../dist/english_trainer-linux.zip english_trainer
rm -rf english_trainer
```

> If no window appears, it may be behind a full-screen app: Alt+Tab to
> "English Trainer".

---

## 2. Build the Android APK

```bash
cd ~/Documents/Claude/_git-backups/apps/words/app
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk ../dist/english_trainer.apk
```

About 138 MB (the four split dictionaries are most of it). The first
build takes several minutes; later ones about 2.

### Install on a phone

- **USB:** enable USB debugging, plug in, then
  `adb install -r dist/english_trainer.apk`
- **By hand:** copy the `.apk` to the phone, tap it, allow "Install unknown apps".

> Signed with the debug key: fine for personal use, not for the Play Store.
> App id `com.englishtrainer.app`, Android 7.0 (API 24) and later.

---

## 3. Build for Windows (in the cloud)

Windows builds need Windows, so GitHub Actions makes them:
`.github/workflows/windows-build.yml` runs on **every push to `main`**, or by
hand from the repo's **Actions** tab (*Build Windows → Run workflow*).

1. Push, then open the run under **Actions** (it takes about 3 minutes).
2. Open the repo's **Releases** and download `EnglishTrainer-Windows.zip` from
   **windows-latest**, which always holds the newest build.
3. Unzip it and double-click `english_trainer.exe`. It is portable: no install.

The build goes to a release, not to the run's Artifacts: artifact storage is
capped per account, and at ~59 MB a build it filled up until uploads failed.

On a Windows PC with Visual Studio: `flutter build windows --release`, output in
`build\windows\x64\runner\Release\`.

---

## 4. Test

```bash
cd ~/Documents/Claude/_git-backups/apps/words/app
flutter analyze              # should say "No issues found!"
flutter test                 # 184 tests, about 7 to 14 minutes
CAMBRIDGE_ALL=1 DIKI_ALL=1 flutter test test/cambridge_entry_test.dart test/diki_entry_test.dart
WOOORDHUNT_ALL=1 YADICTIONARY_ALL=1 flutter test test/wooordhunt_entry_test.dart test/yadictionary_entry_test.dart
SWEEP_ALL=1 flutter test test/reader_sweep_test.dart   # every book and guide page, about 1.5 hours
LESSONS_ALL=1 flutter test test/lesson_tables_test.dart   # every lesson's tables, about 1.5 minutes
flutter doctor               # environment health
```

The `*_ALL=1` runs render every word of those dictionaries, or every page of the
book and the guides, instead of a sample, and take much longer;
`SWEEP_SHOTS=<folder>` keeps a picture of each page the sweep reads. Run the tests after any content change, not only after
code changes: most of them read the real assets.

---

## 5. Update the content

The app reads only `app/assets/`. The pipelines write it, and each script's
docstring explains itself. Scripts that say *report* change nothing without
`--write`: run them once without it and read the report first.

> **Do not rebuild from scratch.** The data has been built up step by step
> (words added, senses cleaned, translations mended), and three scripts would
> throw that away:
>
> - `content_pipeline/extract.py` rebuilds all of `content.json`, book and
>   practices, and would undo the course import and every fix since
> - `vocab_pipeline/build_vocab.py` rebuilds `words.json` from the original
>   10,000-word list
> - `vocab_pipeline/ru/build_ru.py` restores that old English-only list before
>   adding Russian
>
> Use the update scripts below instead. Commit before any bigger run, so
> `git diff` shows what changed and `git checkout` can undo it.

### 5a. The book was edited

The book lives in Obsidian:
`/run/media/konako/Data Disk/Docs/Obsidian/Project Write/English Sentences Structure/english_grammar_phonetics_book_v6.md`
and `…_v6_RU.md`.

```bash
python3 content_pipeline/refresh_book.py --dry-run   # what would change
python3 content_pipeline/refresh_book.py
```

It updates chapter titles, text and Part names in both languages, follows a
chapter that changed Part, and adds new chapters and appendices as reference
chapters of their Part, touching nothing else. A new appendix needs an id in
its `APP_ID` map, because ids 912-943 belong to the course: Appendix L is 944,
M-O are 945-947, and the next one takes 948.

A chapter the book *renumbers* keeps the id of its number, so the chapter that
had that number is rewritten in place — when Part XXXVII arrived, chapter 310
stopped being the Afterword and became *Get*, and the Afterword came back as
322. Nothing in the app is keyed on a book chapter's id (they carry no
practice), so that costs nothing, but check `--dry-run` for a title that
changes where you did not expect one.

### 5a′. The guides (Docs tab) were edited

The illustrated guides are the HTML pages in `docs/`, English and Russian
(`english-<topic>-en.html` / `-ru.html`). The Docs tab shows them as their
pages look, at any size, or as plain text.

```bash
python3 content_pipeline/build_docs.py   # about a minute; needs bs4, lxml and node
```

It writes two files:
- `app/assets/docs.json`: each Part as a chapter (the contents list, the
  search, the plain-text view);
- `app/assets/docs_pages.json`: each Part as its page looks. The page's own
  stylesheet is applied to every element at every width it tells apart
  (`docs_css.py`), the diagrams are drawn by the page's own script
  (`docs_diagrams.js`, under node), and the colours stay named, for the
  light and the dark theme.

A new guide needs a line in its `GUIDES` list (its file name and the first of
its ids: the next is 3600), and its colour classes in `ROLES`.

The guides' typefaces are bundled in `app/assets/fonts/`, all under the SIL
Open Font License: Golos Text, Bitter, and JetBrains Mono (from
github.com/google/fonts). `DocSymbols.ttf` and `DocMath.ttf` hold the few
glyphs none of the three has (✓ ✗ and ⊘ ↔ ≠), cut from Noto Sans Symbols 2
and Noto Sans Math:

```bash
python3 -m fontTools.subset NotoSansSymbols2-Regular.ttf --unicodes=U+2713,U+2717 --output-file=DocSymbols.ttf
python3 -m fontTools.subset NotoSansMath-Regular.ttf --unicodes=U+2298,U+2194,U+2260 --output-file=DocMath.ttf
```

If a guide gains a character none of them has, add it to one of these.

### 5b. Course corrections

- **Practice sentences (Russian prompt, English tiles, or both):** add an entry
  to `content_pipeline/practice_fixes.json` (the fields are listed in
  `course_practice.py`), then run it, a report first:

  ```bash
  python3 content_pipeline/course_practice.py            # what it would change
  python3 content_pipeline/course_practice.py --write
  ```

  It stops if an entry matches no sentence, and a second run changes nothing.
  A corrected Russian prompt takes its Polish translation with it.
- **Polish lessons:** add `{lesson, old, new, why}` to
  `content_pipeline/course_pl/html_fixes.json`. Lessons 12, 16, 20, 24, 28 and
  32 repeat earlier lessons word for word, so a fix usually belongs to both;
  the build says so when the text a fix looked for is still on another page.
  Add `"elsewhere": "<why>"` where those same words are right there.
- **Polish practice sentences:** edit `content_pipeline/course_pl/prompts.json`
  (keyed by the Russian prompt).
- **Polish string table:** `course_pl/translations.json`, or
  `course_pl/overrides.json` for one lesson only.

Then:

```bash
python3 content_pipeline/course_pl/build.py
```

It writes `app/assets/pl/` and stops if a fix in `html_fixes.json` no longer
matches, so nothing is dropped quietly, and warns when a fix's text is still
standing in another lesson.

Then check the Polish prompts it wrote. The rules a machine can hold — spelling
and punctuation, two Russian sentences collapsing into one Polish prompt,
subject-verb agreement, the genitive after `nie`, the case a preposition takes,
an imperfective verb for a continuous answer — are checked at once, and nothing
found means all six passed:

```bash
vocab_pipeline/.venv/bin/python content_pipeline/course_pl/check.py
vocab_pipeline/.venv/bin/python content_pipeline/course_pl/check.py --self-test
```

It needs Morfeusz2, hence the venv. `--self-test` feeds each check a sentence
with its own mistake in it, because a check that says nothing may be broken
rather than satisfied.

Re-importing the course from the «1st English» database
(`~/Documents/Claude/eng1stApp/desktop/assets/content.db`) replaces the whole
course section. The English pages and their Russian glosses then have to be
rebuilt, in this order:

```bash
python3 content_pipeline/import_course.py
python3 content_pipeline/course_practice.py --write
python3 content_pipeline/fix_dark_tables.py
python3 content_pipeline/course_en/apply.py
python3 content_pipeline/keep_russian_glosses.py
python3 content_pipeline/course_pl/build.py
```

Check `git diff app/assets/content.json` afterwards.

### 5c. New dictionary exports

Put the new `wordso.ready.json` (Cambridge), `wordsp.ready.json` (diki),
`wordh.ready.json` (WooordHunt) or `wordy.ready.json` (Yandex Dictionary) in
`vocab_pipeline/`, then run the matching script:

```bash
cd ~/Documents/Claude/_git-backups/apps/words
python3 vocab_pipeline/build_cambridge.py       # → app/assets/cambridge/    (256 files)
python3 vocab_pipeline/build_diki.py            # → app/assets/diki/         (256 files)
python3 vocab_pipeline/build_wooordhunt.py      # → app/assets/wooordhunt/   (256 files)
python3 vocab_pipeline/build_yadictionary.py    # → app/assets/yadictionary/ (256 files)

# words the exports have and the vocabulary does not
vocab_pipeline/.venv/bin/python vocab_pipeline/add_dictionary_words.py \
    --kaikki vocab_pipeline/sources/kaikki_app.jsonl \
    --freedict-rus vocab_pipeline/sources/eng-rus/eng-rus.tei

# clean-up, each a report first
cd vocab_pipeline
.venv/bin/python clean_named_entities.py        # then --write
.venv/bin/python clean_case_clashes.py          # then --write (run after the one above)
cd ..
python3 vocab_pipeline/audit_forms.py           # word forms; then --write
python3 vocab_pipeline/fix_freedict.py          # then --write
python3 vocab_pipeline/fix_russian_words.py     # then --write

# what a dictionary export brings that is not a learner's word
python3 vocab_pipeline/remove_words.py          # then --write
vocab_pipeline/.venv/bin/python vocab_pipeline/add_countries.py   # then --write
python3 content_pipeline/course_pl/build.py     # the Polish word list follows
```

The vocabulary is single words: `vocab_pipeline/removed_words.json` lists, each
with its reason, what came in that is not - the phrases of a legal dictionary
("law school", "mens rea") and organisation acronyms (APB, CIA, FBI; the
everyday CD, ID, OK, TV, VIP and USA stay). `remove_words.py` takes them out
of every file keyed by a word, so a new export that brings them back is undone
by running it again. A country's name is one name even with a space in it:
`add_countries.py` keeps every country and continent in, all at A2 (the
sources the other words are graded by do not grade names), with Wiktionary's
current definition, Russian and Polish.

Both build scripts read the files back and compare them with the source word by
word. They split words by the hash in `vocab_pipeline/shard_name.py`, which must
match `app/lib/dictionary_shards.dart`; `test/dictionary_shards_test.dart`
checks that it does.

### 5d. Russian translations (DeepL)

The key goes in `vocab_pipeline/ru/deepl_key.txt` (git-ignored), or in the
`DEEPL_API_KEY` environment variable. The scripts read it themselves; never
paste it into a file that is committed.

```bash
cd ~/Documents/Claude/_git-backups/apps/words/vocab_pipeline
.venv/bin/python ru/translate_deepl.py --limit 20   # examples and definitions: a quick test
.venv/bin/python ru/translate_deepl.py              # everything still missing (cached, resumable)
.venv/bin/python ru/translate_words.py              # words with no Russian at all
.venv/bin/python ru/translate_words.py --hand       # only the hand-written table, no DeepL
```

Results land in `app/assets/examples_ru.json`, `definitions_ru.json` and
`word_ru.json`. A wrong word translation is corrected in the `HAND` table in
`ru/translate_words.py`.

After any content update, run the tests (section 4) and rebuild the app so the
new assets are bundled.

---

## 6. Practice settings in JSON (no code changes)

The `config` block at the top of `app/assets/content.json` sets how the practices
appear:

```json
"config": {
  "practices": {
    "sentence": {"label": "Build the phrase", "order": 0, "icon": "reorder", "subtitle": "…"},
    "reverse":  {"label": "Build the phrase in reverse", "order": 1, "icon": "translate", "subtitle": "…"}
  },
  "levels": {"1": "A1 · Beginner", "2": "A2 · Elementary", "…": "…"}
}
```

- **`label` / `subtitle` / `icon` / `order`**: how each practice is shown.
  Interface translations of the labels are in `app/lib/strings.dart`
  (`p_sentence`, `p_reverse`) and `app/assets/pl/ui_pl.json`.
- **`levels`**: the level headings.
- **The goal per lesson** (correct answers to finish, 70 by default) is
  `practices.sentence.goal` on each course lesson.

Edit, then rebuild the app.

---

## Common issues

- **`flutter: command not found`:** open a new terminal, or
  `export PATH="$HOME/flutter/bin:$PATH"`.
- **Android build can't find the SDK:** set `ANDROID_SDK_ROOT` (section 0), or
  `flutter config --android-sdk ~/Android/sdk`.
- **Two copies of the app on the phone:** the app id changed at some point;
  uninstall the old copy. The current id is `com.englishtrainer.app`.
- **A word page says a dictionary "could not be loaded":** a file failed to load
  (usually a phone short of memory). *Try again* reloads it.
- **`git push` warns that `wordsp.ready.json` is over 50 MB:** only a warning.
  GitHub's hard limit is 100 MB; the raw `wordso.json` / `wordsp.json` exports
  are over it and git-ignored.
- **A test hangs on the word page:** a test that opens many words must keep
  their files loaded (`DictionaryShards.keep`), as `word_page_test.dart` does.
