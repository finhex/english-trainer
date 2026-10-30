# English Trainer

An **offline** app for learning English grammar and vocabulary, in **English,
Русский and Polski**. No account, no internet, no ads: everything is bundled.

Built with Flutter. Runs on **Android**, **Windows** and **Linux**.
From a phone to a 4K monitor: on a big screen every page keeps a readable
column, centred, wider with a larger text size. The text size goes up to
200% on a phone and 400% on a computer (as far as the window's width
allows), and the titles, tabs and icons grow with it. It opens at once, on
a screen that shows its loading: a line filling up, the per cent, and what
is being loaded.

> **This repo is private, and builds are for personal use only.** It bundles
> the Cambridge dictionaries, the diki.pl, WooordHunt and Yandex Dictionary
> data and a third-party course, none of which is licensed to this project.
> See [Content sources](#content-sources).

---

## What's inside

The app has five tabs: **Lessons**, **Vocabulary**, **Book**, **Docs** and
**Settings**.

### 🎓 Course: 32 lessons, 11,504 practice sentences
A guided course by the makers of the «1st English» app (not original to this
project, see [Content sources](#content-sources)). Each lesson has:

- the original lesson pages, styled for the light and dark themes, in
  Russian, English or Polish
- **Build the phrase**: pick the right word for each slot, from a prompt in
  your language
- **Build the phrase in reverse**: the same sentences reversed, building your
  language's sentence from its words

The prompts are in Russian (10,126 distinct sentences) or Polish. Every
sentence was read through by hand in all three languages, and about 1,500 were
corrected (`content_pipeline/practice_fixes.json`, each with its reason): a
finished action in the perfective («Они сделали», not «Они делали»), ё written
out, and English tiles that were wrong or accepted wrong alternatives.

### 📚 Book: 324 chapters and 15 appendices
A grammar and phonetics reference to read, not to drill, in **English and
Russian** (Polish learners read it in English):

- **263 grammar chapters**, A1 → C2
- **61 reference chapters**: phonetics, spelling, punctuation, parsing, common
  mistakes, listening, words with many meanings
- **15 appendices**, A to O

### 📄 Docs: five illustrated guides
*The Sentence Blueprint*, *The English Timeline*, *The Passive Turn*, *The
Preposition Map* and *The Conjunction Handbook*: 83 Parts in **English and
Russian**, listed and searched like the book's chapters. Each is drawn as its
page looks - diagrams, timelines, tables and cards, light and dark - or as
plain text in the book's reader, at any size.

### 🔤 Vocabulary: 18,390 words
CEFR-levelled: A1 1,501 · A2 2,357 · B1 3,162 · B2 4,448 · C1 4,629 · C2 2,293.

Browse by level or the *Essential words* list, search, hide the words you
know, sort (A–Z, Z–A, common first, easy first), show one part of speech or
one level, or page through **random words**. The search and filters stay at
the top of the list; turned off in Settings, they are the top of its page,
scrolled away with it. Each word page has:

- **Russian translation** for every word, and **Polish** for 11,921 of them
- **IPA**, British and American, for 17,540 words, and **pronunciation** by
  text-to-speech
- word forms, irregular verbs, etymology, synonyms and common pairings
- **related words**, a row of each kind with how many: *Same meaning*,
  *Opposite*, *Word family*, *Same topic*, *Goes with*. A row opens its
  words to scroll, search, sort and filter the same way, and a word there
  opens its own page, with its own rows; Back goes to the word it started
  from
- **six dictionaries**, all available on every page:

| Dictionary | Words | What it gives |
|---|---|---|
| **Cambridge** | 18,123 | Advanced Learner's, Academic Content and Business English dictionaries: senses, CEFR levels, grammar, examples, word family, collocations |
| **Diki** | 18,383 | the diki.pl English-Polish dictionary: translations, collocations, conjugation, example sentences |
| **WordNet** | 18,235 | 49,043 senses, with Russian for 37,324 definitions and 21,038 examples |
| **WooordHunt** | 18,368 | English-Russian: meanings by part of speech with examples, 119k translated phrases, example sentences, idioms, phrasal verbs, word forms, frequency rank, UK and US IPA, and WordNet's English meanings |
| **YaDictionary** | 18,166 | Yandex Dictionary, English-Russian: translations with their English synonyms, 90k example sentences with their sources (books, films, the UN), synonyms, antonyms, related words, conjugation and declension tables |
| **FreeDict** | 18,406 | Wiktionary-based entries: senses, Russian, synonyms, forms, etymology |

A dictionary that does not have the word says so. Loading is instant: each
dictionary is split into 256 small files, and in random mode the next word
is loaded before you press *Next word*.

### 🔊 Listening
Nothing is read out by itself - only what you ask to hear. In Vocabulary, the
speaker beside a word and beside each example; in the practices, the speaker
after the correct answer once a sentence is checked (your own sentence when it
was right, the right one when not; in the reverse practice the answer in its
own language) and, in the reverse practice, the speaker beside the English
question while it is asked; and **Listen** next to Copy on any
text you select, in a lesson, a practice, a word's page, the book or a guide,
read in the voice of its language (English, Russian or Polish). The voices
are the system's own: Android's, Windows', and on Linux speech-dispatcher's or
espeak-ng's (`pacman -S speech-dispatcher espeak-ng`, `apt install
speech-dispatcher espeak-ng`); without them it is silent.

### ⚙️ Settings
Interface language (English, Русский, Polski), theme (dark by default, light
or system), text size (from 80% up to 200% on a phone and 400% on a computer, typed
or stepped), speech volume (from silent to the voice's full loudness, and a
speaker to hear it), Listen next to Copy (on, or turned off), and
resetting grammar progress or learned words (asks first). *About* shows the
version and the licences page: everything the app holds that is not its own
(`app/lib/licenses.dart`).

---

## Get it

Builds are not in the repo (`dist/` is git-ignored); make them as below.

| Platform | Build | Run |
|---|---|---|
| **Android** | `flutter build apk --release` | install `dist/english_trainer.apk` (≈142 MB) |
| **Linux** | `flutter build linux --release` | `app/build/linux/x64/release/bundle/english_trainer`, or unzip `dist/english_trainer-linux.zip` |
| **Windows** | GitHub Actions, on every push to `main` | download `EnglishTrainer-Windows.zip` from the **windows-latest** release, unzip, double-click `english_trainer.exe` (portable) |

```bash
cd app
flutter pub get
flutter build apk     --release   # → build/app/outputs/flutter-apk/app-release.apk
flutter build linux   --release   # → build/linux/x64/release/bundle/
flutter build windows --release   # Windows only (needs Visual Studio)
```

The workflow is `.github/workflows/windows-build.yml`; it can also be started
by hand from the Actions tab. Tool versions and environment setup are in
[BUILD.md](BUILD.md).

**iOS:** the code would build, but Apple needs a Mac with Xcode and a paid
developer account. Not provided.

### Tests

```bash
cd app
flutter analyze
flutter test                       # 57 tests, about 3 minutes
CAMBRIDGE_ALL=1 DIKI_ALL=1 flutter test test/cambridge_entry_test.dart test/diki_entry_test.dart
WOOORDHUNT_ALL=1 YADICTIONARY_ALL=1 flutter test test/wooordhunt_entry_test.dart test/yadictionary_entry_test.dart
```

The tests render the real pages from the real data:

- every string of the Cambridge, diki, WooordHunt and Yandex Dictionary data
  appears on screen
- every dictionary is offered on the word page, in all three languages
- every word sits in the dictionary file the app looks in
- word forms stay correct, and the settings dialog works
- the reverse practice offers real alternatives

The `*_ALL=1` runs check every word instead of a sample.

---

## Project layout

```
app/                        the Flutter app
  lib/
    app_loader.dart         the start: the loading screen, the files read in the background
    asset_json.dart         the files read as bytes and decoded on threads of their own, two at a time
    json_index.dart         the word page's dictionaries indexed at the start, an entry decoded when asked
    screens/                lessons, practice, book, words, word page, settings
    widgets/                exercises, and the Cambridge, diki, WooordHunt and Yandex Dictionary entries
    dictionary_shards.dart  loads a word's file of a split dictionary on demand
    reverse_practice.dart   "Build the phrase in reverse" from the course sentences
    strings.dart            interface text (en, ru; Polish in assets/pl/)
  assets/
    content.json            the book (EN + RU) and the course (RU + EN pages)
    words.json              the vocabulary: levels, parts of speech, WordNet senses, Russian
    word_full.json          FreeDict entries        word_ru.json   extra Russian
    definitions_ru.json     Russian definitions     examples_ru.json  Russian examples
    ipa.json  pairings.json  top3000.json  irregular_verbs.json  parts_ru.json
    cambridge/ 00…ff.json   Cambridge, 256 files by a hash of the word (30 MB)
    diki/      00…ff.json   diki.pl, 256 files by a hash of the word (64 MB)
    wooordhunt/ 00…ff.json  WooordHunt, 256 files by a hash of the word (66 MB)
    yadictionary/ 00…ff.json  Yandex Dictionary, 256 files by a hash of the word (61 MB)
    pl/                     the Polish pack: interface, lessons, prompts, words
  test/
content_pipeline/           the book and the course → content.json, Polish, English
vocab_pipeline/             the vocabulary and dictionaries → words.json, cambridge/, diki/, wooordhunt/, yadictionary/
docs/                       stand-alone illustrated pages (tenses, passive, prepositions…), EN + RU
dist/                       local builds (git-ignored)
```

**The Polish pack is removable.** Delete `app/assets/pl/` and its line in
`pubspec.yaml`, and the app falls back to English. Nothing else depends on it.

---

## Regenerating content

The app reads only `app/assets/`; the pipelines write it. Each script's
docstring says what it does and why. Scripts marked *report* change nothing
without `--write`.

### Book and course: `content_pipeline/`

| Script | Does |
|---|---|
| `extract.py` | the grammar book (Markdown, EN + RU) → the book in `content.json` |
| `refresh_book.py` | re-syncs chapter text and Part names after the book is edited |
| `import_course.py` | the «1st English» database → the course: lesson pages and drills. Russian prompts go through `ru_prompt.py`, lesson pages through `course_typos.py` (letters from the wrong alphabet, misspellings) |
| `course_practice.py` | *report*. Corrections to the practice sentences from `practice_fixes.json`: the Russian prompt, the English tiles and their rows, the Polish; and one negative form ("won't") in lessons 3-8 |
| `course_en/apply.py` | English lesson pages from `course_en/translations.json`; `keep_russian_glosses.py` keeps the course's Russian glosses on them |
| `course_pl/build.py` | the Polish pack: lessons from `translations.json` + `html_fixes.json` (corrections applied in both themes; the build stops if one no longer applies), practice from `prompts.json` (keyed by the Russian prompt) |

### Vocabulary and dictionaries: `vocab_pipeline/`

| Script | Does |
|---|---|
| `build_vocab.py`, `add_graded.py`, `add_bnc.py`, `add_missing.py` | the word list and its CEFR levels |
| `add_dictionary_words.py` | adds the words Cambridge and diki have that the list did not (1,725) |
| `build_cambridge.py`, `build_diki.py` | `wordso.ready.json` / `wordsp.ready.json` → `assets/cambridge/`, `assets/diki/`, split by `shard_name.py` (the same hash as `dictionary_shards.dart`), read back and compared word by word |
| `build_wooordhunt.py`, `build_yadictionary.py` | `wordh.ready.json` / `wordy.ready.json` → `assets/wooordhunt/`, `assets/yadictionary/`, the same way (`dictionary_files.py`) |
| `rederive_senses.py`, `add_oewn_senses.py` | WordNet senses: a word's own senses with the right part of speech, and Open English WordNet for words NLTK's WordNet lacks |
| `clean_named_entities.py` → `clean_case_clashes.py` | *report*. Drop WordNet senses that are someone else's: named entities, and abbreviations or names spelled like a common word ("it" as IT, "me" as Maine) |
| `audit_forms.py` | *report*. Word forms checked against Cambridge and diki |
| `fix_freedict.py`, `fix_russian_words.py` | *report*. Mend FreeDict entries and Russian word lists |
| `gen_ipa.py` | British and American IPA from WikiPron, stressed with the CMU Pronouncing Dictionary |
| `build_related.py` | `assets/related.json`, each word's related words, and `assets/frequency.json` (the words, most common first). Votes from Open English WordNet, Wiktionary (meanings' synonyms, antonyms, derived terms, topic categories), the four dictionaries, MorphyNet, ConceptNet, CEFR-J's topics, the Small World of Words association norms (what people say first for a word - used with the project's permission) and the Datamuse API's harvest (adjective-noun pairs, words met together - with Datamuse's permission); forms folded into their words, look-alikes kept out of families, one dictionary's say-so not enough, a word's own rare meanings kept out of its own rows ("heel": cad) - and those of a part of speech it is seldom, by the frequency list's counts ("heel", to list), or a meaning never met in SemCor's tagged text ("bear", to nurse), a symbol or a letter written like a word kept from it ("A", the ampere, from "a"), grammar words without topics, and topics only from a word's own meanings and close groups, not from a field's or a subject's hundreds, nor a part of speech SemCor never met it in ("go": spaceship, watch; "see": pope), nor a Wiktionary group it is in for a meaning aside (a group's words are those the other sources link to its others: "late" is not of Death) or a group of no subject (a number's, a sex's); a thin Same meaning filled from one dictionary only where Datamuse's "means like" agrees; Goes with a word's own associations and pairs first, before what it was said for in another's (Datamuse's adjective-noun pairs only of a word mostly that part of speech); people's associations kept from insults, stereotypes and bad words (LDNOOBW's list). Needs the OEWN JSON, the kaikki dumps, MorphyNet, ConceptNet, SWOW-EN18, the Datamuse harvest, WordNet 3.1's index.sense and the LDNOOBW list in `vocab_pipeline/sources/` (kept out of git); runs in about 2 minutes and under 4 GB |
| `harvest_datamuse.py` | Asks the Datamuse API once for each word's adjective-noun pairs, words met in the same text and "means like" (about 54,000 requests, at most 10 a second, under the 100,000 a day it allows without a key), into `vocab_pipeline/sources/datamuse/datamuse.jsonl` for `build_related.py`; resumes where it stopped |
| `ru/translate_deepl.py`, `ru/translate_words.py` | Russian for definitions, examples and words with DeepL; `translate_words.py --hand` applies only its hand-written table without calling DeepL |

Python needs `vocab_pipeline/.venv` (NLTK, Morfeusz2). The raw exports
`wordso.json`, `wordsp.json`, `wordh.json`, `wordy.json` (over 100 MB) are git-ignored; the `*.ready.json`
files hold everything the app uses.

**The DeepL key** goes in `vocab_pipeline/ru/deepl_key.txt`, or in the
`DEEPL_API_KEY` environment variable. The scripts read it themselves, and the
file is git-ignored along with every credential-shaped filename. Step-by-step
update instructions, and the scripts not to re-run, are in [BUILD.md](BUILD.md).

---

## Content sources

> **Third-party content: the 32-lesson course.** The course lesson pages and
> all 11,504 practice sentences are **not** original to this project. They were
> written by the team behind the Android app **«1st English — учим
> английский»** (v1.0.11, package `com.kirson.firstenglish`), developers from
> **Kyrgyzstan**, and taken from that app's own database. The app is no longer
> published.
>
> Full credit for that course belongs to them, and none of it is licensed to
> this project. It is reproduced here for personal study only. If you are one
> of its authors and would like it removed, open an issue and it will be taken
> down.

- **Course (32 lessons, 11,504 drills):** «1st English — учим английский», by
  its Kyrgyz developers (`content.db`, tables `grammar` / `drills` /
  `lesson_dict`). See the note above. The English and Polish lesson pages and
  the Polish prompts were translated for this project.
- **Book:** the English grammar and phonetics book (324 chapters, appendices
  A to O) and its full Russian edition, written for this project.
- **Docs:** the five illustrated guides in `docs/`, English and Russian,
  written for this project. Their typefaces - Golos Text, Bitter, JetBrains
  Mono and two Noto subsets - are under the SIL Open Font License.
- **Cambridge dictionaries:** the Cambridge Advanced Learner's Dictionary (4th
  ed.), the Cambridge Academic Content Dictionary and the Cambridge Business
  English Dictionary, © Cambridge University Press & Assessment
  (`vocab_pipeline/wordso.ready.json`). Not licensed to this project: this repo
  is private for that reason, and builds that include it are for personal use
  only.
- **diki.pl:** the English-Polish dictionary from [diki.pl](https://www.diki.pl/)
  (`vocab_pipeline/wordsp.ready.json`). Taken from the site, whose terms do not
  allow that or any reuse: for personal use only, like the Cambridge data.
- **WooordHunt:** the English-Russian dictionary from
  [wooordhunt.ru](https://wooordhunt.ru/) (`vocab_pipeline/wordh.ready.json`),
  whose English meanings it takes from WordNet and Wiktionary. Not licensed to
  this project: for personal use only.
- **Yandex Dictionary:** English-Russian entries and examples from Yandex
  Dictionary (`vocab_pipeline/wordy.ready.json`); the examples name their own
  sources. Not licensed to this project: for personal use only.
- **WordNet:** Princeton WordNet 3.0 (via NLTK) and
  [Open English WordNet](https://en-word.net/) 2025.
- **FreeDict:** [FreeDict](https://freedict.org/) eng-rus (2025.11.23, CC
  BY-SA 3.0) and eng-pol (0.2.1, GNU GPL 3). The app's FreeDict entries are
  English Wiktionary via [kaikki.org](https://kaikki.org/) (CC BY-SA) with
  eng-rus's Russian; the Polish word translations come from eng-pol.
- **Word list and levels:** the Maximax67 CEFR-J dataset, audited against
  [EFLLex](https://cental.uclouvain.be/cefrlex/efllex/) (CC BY-NC-SA), the
  [CEFR-J Vocabulary Profile](https://github.com/openlanguageprofiles/olp-en-cefrj),
  NGSL and the BNC/COCA frequency lists.
- **IPA:** [WikiPron](https://github.com/CUNY-CL/wikipron) (from Wiktionary) for
  British and American pronunciations, with stress from the CMU Pronouncing
  Dictionary (via NLTK).
- **Russian translations:** English and Russian Wiktionary, FreeDict eng-rus,
  MUSE, and the DeepL API.

The app's licences page (Settings → About) lists every one of these, with the
licences of WordNet, the CMU Pronouncing Dictionary and FreeDict as they ship
them (`app/assets/licenses/`).
