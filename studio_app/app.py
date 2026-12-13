"""Main application entry point combining all Studio UI mixins."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from .helpers import find_assets_dir
from .store import ContentDataStore


def _check_tkinter() -> None:
    try:
        import tkinter  # noqa: F401
        from tkinter import ttk  # noqa: F401
    except ImportError:
        print(
            "\nERROR: Python Tkinter ('tkinter') is not installed on this system.\n"
            "Install it with one command and re-run `python3 studio_ui.py`:\n"
            "  • CachyOS / Arch Linux : sudo pacman -S tk\n"
            "  • Ubuntu / Debian      : sudo apt install python3-tk\n"
            "  • Fedora               : sudo dnf install python3-tkinter\n"
            "  • Windows              : Included with official python.org installer (check 'tcl/tk')\n",
            file=sys.stderr,
        )
        sys.exit(1)


def build_studio_app_class():
    """Import UI mixins lazily after verifying Tkinter is installed."""
    from .guide import GuideMixin
    from .ui_base import UIBaseMixin
    from .view_books import BooksMixin
    from .view_dictionaries import DictionariesMixin
    from .view_lessons import LessonsMixin
    from .view_vocab import VocabMixin

    class StudioApp(
        UIBaseMixin,
        BooksMixin,
        LessonsMixin,
        VocabMixin,
        DictionariesMixin,
        GuideMixin,
    ):
        """Native desktop Tkinter Content Editor for English Trainer."""

    return StudioApp


def launch_desktop_gui(assets_dir: Path) -> None:
    _check_tkinter()
    import tkinter as tk

    StudioApp = build_studio_app_class()
    root = tk.Tk()
    store = ContentDataStore(assets_dir)
    StudioApp(root, store)
    root.mainloop()


def main() -> None:
    parser = argparse.ArgumentParser(
        description="English Trainer — Native Desktop Python Content Editor"
    )
    parser.add_argument(
        "--assets",
        help="Path to english-trainer/ or app/assets/ directory",
        default=None,
    )
    args = parser.parse_args()
    assets_dir = find_assets_dir(args.assets)
    launch_desktop_gui(assets_dir)


if __name__ == "__main__":
    main()
