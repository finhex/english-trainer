"""English Trainer — Modular Native Desktop Content Editor (studio_app)."""

from .constants import (
    DEFAULT_LEVEL_NAMES,
    DEFAULT_POS_LIST,
    HTML_LESSON_EXAMPLE,
    PAGE_SIZE,
    PRACTICE_EXAMPLES,
    PRACTICE_TYPES,
    THEMES,
)
from .helpers import (
    atomic_write_json,
    extract_subchapters,
    find_assets_dir,
    insert_subchapter_into_md,
    read_json,
    slugify,
)
from .store import ContentDataStore

__all__ = [
    "ContentDataStore",
    "DEFAULT_LEVEL_NAMES",
    "DEFAULT_POS_LIST",
    "HTML_LESSON_EXAMPLE",
    "PAGE_SIZE",
    "PRACTICE_EXAMPLES",
    "PRACTICE_TYPES",
    "THEMES",
    "atomic_write_json",
    "extract_subchapters",
    "find_assets_dir",
    "insert_subchapter_into_md",
    "read_json",
    "slugify",
]
