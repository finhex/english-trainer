# English Trainer — Build & Run Guide (Modular Python Desktop UI, GitHub Actions, CachyOS / Arch Linux, Windows & Android)

> **IMPORTANT BEFORE EXTRACTING A NEW ZIP:**
> Always extract **`english-trainer-updated.zip`** into a **brand-new empty folder** (or delete your previous `english-trainer/app/lib` and `english-trainer/studio_app` folders first). Extracting over an older folder leaves stale files behind.

---

## Architecture: Clean Flutter App + Modular Native Python Desktop Editor

- **Main Flutter App (`app/`)**: Clean 4-tab learning app (**Lessons**, **Vocabulary**, unified **Books**, **Settings**) with **NO built-in editor UI**. It automatically reads all JSON files and `app/assets/studio_prefs.json` edited by the Python program.
- **Modular Native Python Desktop Editor (`studio_ui.py` + `studio_app/`)**: Real desktop GUI window built with Python Tkinter/ttk (NO browser, NO web server), split cleanly into small per-feature modules inside `studio_app/` (`constants.py`, `helpers.py`, `store.py`, `ui_base.py`, `view_books.py`, `view_lessons.py`, `view_vocab.py`, `view_dictionaries.py`, `guide.py`, `app.py`).
- **Complete Python Studio Guide (`STUDIO_UI_GUIDE.md`)**: Step-by-step instructions, copy-paste examples for books/lessons/all 6 practice types/custom dictionaries, and a module map for editing each part.

---

## Option 1: Run the Native Python Desktop Editor (`studio_ui.py`)

`studio_ui.py` and `studio_app/` are right inside the root of your `english-trainer/` folder (next to `app/`, `STUDIO_UI_GUIDE.md`, and `BUILD_AND_RUN.md`).

On **CachyOS / Arch Linux** (make sure `tk` is installed once):
```bash
sudo pacman -S --needed python tk
cd english-trainer
python3 studio_ui.py
```

On **Ubuntu / Debian**:
```bash
sudo apt install python3-tk
cd english-trainer
python3 studio_ui.py
```

On **Windows**: Tkinter is included with Python from python.org:
```powershell
cd english-trainer
python studio_ui.py
```

- Opens a native desktop window (no browser!) with Dark/Light mode, `A-` / `A+` Text Scale (`80%–200%`), `Guide & Examples`, one-click `Fill Example` buttons, live `Edit / Split View / Markdown View`, full `▲ Up / ▼ Down / Pos #` ordering, and 50-item pagination.
- Writes directly to `app/assets/*.json` and `app/assets/studio_prefs.json`, so every edit immediately carries into Flutter & GitHub Actions builds!

---

## Option 2: Local Build on CachyOS / Arch Linux (Flutter Desktop)

### 1. Install Required System Packages (CachyOS / Arch)

```bash
sudo pacman -S --needed clang cmake ninja pkgconf gtk3 xz base-devel git python tk espeak-ng speech-dispatcher
```

### 2. Run or Build Release Locally

Keep the folder on your Linux home partition (`~/Projects/english-trainer` on `btrfs`/`ext4` — avoid NTFS/exFAT external drives because they block Flutter plugin symlinks):

```bash
cd ~/Projects/english-trainer/app
flutter clean
flutter pub get
flutter run -d linux
```

Build a standalone Linux release binary:

```bash
flutter build linux --release
# Output binary:
./build/linux/x64/release/bundle/english_trainer
```

---

## Option 3: Build Automatically in the Cloud with GitHub Actions (No Local Flutter SDK Needed!)

Four ready-to-use workflows are included in `.github/workflows/`:
- `.github/workflows/release-version.yml` → **Permanent separate versioned Releases** (`v0.2.10`, `v0.3.0`, `v0.3.1`, ...) containing Windows + Android + Linux builds without ever deleting old versions!
- `.github/workflows/linux-build.yml` → `EnglishTrainer-Linux.tar.gz` (`linux-latest` rolling release)
- `.github/workflows/windows-build.yml` → `EnglishTrainer-Windows.zip` (`windows-latest` rolling release)
- `.github/workflows/android-build.yml` → `EnglishTrainer-Android.apk` (`android-latest` rolling release)

To publish a permanent versioned release (or recover an older version like `0.2.10` from commit `fada58e`), open **GitHub → Actions → Build Versioned Release → Run workflow**, enter the tag (e.g. `v0.2.10` with ref `fada58e`, or `v0.3.0` with ref `main`), and click **Run workflow**.

---

## Option 4: Local Windows & Android Builds

- **Windows**: Install Flutter SDK + Visual Studio 2022 (*Desktop development with C++*) + enable Developer Mode, then run `cd app && flutter pub get && flutter run -d windows` (or `flutter build windows --release`).
- **Android**: Run `cd app && flutter pub get && flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk`.

---

## Shortcuts Quick Reference

- **Flutter App**: `Ctrl+F` (Find in Books/Docs), `Ctrl+T` (Toggle Always-on-Top window pin)
- **Python Desktop Editor (`studio_ui.py`)**: `Ctrl+F` (Focus filter), `Ctrl+S` (Save in open editor), `Esc` (Close dialog), `Ctrl+=` / `Ctrl+-` / `Ctrl+0` (Text scale)
