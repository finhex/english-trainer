#!/usr/bin/env python3
"""
English Trainer — Native Desktop Content Editor Launcher
========================================================
Run from the root of english-trainer/:
    python3 studio_ui.py
Or with an explicit assets path:
    python3 studio_ui.py --assets /path/to/english-trainer/app/assets

The editor is cleanly organized into modular files inside ./studio_app/:
    studio_app/constants.py         Themes, POS list, CEFR levels, practice examples
    studio_app/helpers.py           JSON I/O, slugify, subchapter parser/inserter
    studio_app/store.py             ContentDataStore (reads/writes app/assets/*.json)
    studio_app/ui_base.py           Shell, theming, zoom, dialogs, Markdown editor/preview
    studio_app/view_books.py        All Books, Main Book, Docs & Guides, Custom Books
    studio_app/view_lessons.py      Lesson Groups, MD/HTML Lessons, all 6 Practice builders
    studio_app/view_vocab.py        Vocabulary list, Edit Word (+ Custom Dicts), Categories
    studio_app/view_dictionaries.py Custom Dictionaries, tab order, entries, Bulk Import
    studio_app/guide.py             In-app 4-tab How-To Guide & Copy-Paste Examples
    studio_app/app.py               Main StudioApp composition & CLI entrypoint

See STUDIO_UI_GUIDE.md for the complete user & developer guide.
"""

from __future__ import annotations

import sys
from pathlib import Path

_ROOT = Path(__file__).resolve().parent
if str(_ROOT) not in sys.path:
    sys.path.insert(0, str(_ROOT))

# Re-export core data utilities for scripts/tests that import studio_ui directly
from studio_app.helpers import extract_subchapters, find_assets_dir, insert_subchapter_into_md  # noqa: E402,F401
from studio_app.store import ContentDataStore  # noqa: E402,F401
from studio_app.app import launch_desktop_gui, main  # noqa: E402,F401

if __name__ == "__main__":
    main()
