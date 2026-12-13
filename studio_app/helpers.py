"""Pure-Python file I/O, slugification, ordering, and subchapter parsing helpers."""

from __future__ import annotations

import copy
import json
import os
import re
import tempfile
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

def slugify(text: str, fallback: str = "item") -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", (text or "").strip().lower()).strip("_")
    return s or fallback


def atomic_write_json(path: Path, data: Any, indent: Optional[int] = 2) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=str(path.parent), prefix=".tmp_", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            if indent is None:
                json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            else:
                json.dump(data, f, ensure_ascii=False, indent=indent)
                f.write("\n")
        os.replace(tmp_name, str(path))
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def read_json(path: Path, default: Any) -> Any:
    if not path.is_file():
        return copy.deepcopy(default)
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return copy.deepcopy(default)


def find_assets_dir(explicit: Optional[str] = None) -> Path:
    candidates: List[Path] = []
    if explicit:
        p = Path(explicit).expanduser().resolve()
        candidates.extend([p, p / "app" / "assets", p / "assets"])
    here = Path(__file__).resolve().parent
    cwd = Path.cwd().resolve()
    for base in (here, cwd, here.parent, cwd.parent):
        candidates.extend([base / "app" / "assets", base / "assets"])
    for c in candidates:
        if (c / "content.json").is_file() or (c / "words.json").is_file():
            return c
    fallback = here / "app" / "assets"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


def extract_subchapters(md_text: str) -> List[Tuple[int, str]]:
    """Return list of (1-based line number, heading text) for #..##### or HTML h1..h5 headings."""
    out: List[Tuple[int, str]] = []
    in_fence = False
    for line_no, line in enumerate((md_text or "").splitlines(), 1):
        s = line.strip()
        if s.startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        m = re.match(r"^(#{1,5})\s+(.+?)\s*#*$", s)
        if m:
            out.append((line_no, f"{m.group(1)} {m.group(2).strip()}"))
            continue
        hm = re.match(r"^<h([1-5])\b[^>]*>(.*?)</h\1>", s, re.I)
        if hm:
            lvl = int(hm.group(1))
            clean = re.sub(r"<[^>]+>", "", hm.group(2)).strip()
            if clean:
                out.append((line_no, f"{'#' * lvl} {clean}"))
    return out


def insert_subchapter_into_md(
    md_text: str, heading: str, body: str, position: str = "end"
) -> str:
    """Insert a ### subchapter block at start, end, before:<line>, or after:<line>."""
    block = f"### {heading.strip()}\n\n{body.strip()}\n" if body.strip() else f"### {heading.strip()}\n\n"
    lines = (md_text or "").splitlines()
    if not lines:
        return block

    if position == "start":
        return block + "\n" + "\n".join(lines)

    if position.startswith("before:") or position.startswith("after:"):
        kind, raw_ln = position.split(":", 1)
        try:
            target_ln = int(raw_ln)  # 1-based line number of target heading
        except ValueError:
            target_ln = len(lines) + 1

        if kind == "before":
            idx = max(0, min(len(lines), target_ln - 1))
        else:
            # Find the next heading after target_ln so we insert cleanly AFTER that subchapter
            subs = extract_subchapters("\n".join(lines))
            next_lns = [ln for ln, _ in subs if ln > target_ln]
            idx = (next_lns[0] - 1) if next_lns else len(lines)

        before = "\n".join(lines[:idx]).rstrip()
        after = "\n".join(lines[idx:]).lstrip("\n")
        parts = [p for p in (before, block.rstrip(), after) if p]
        return "\n\n".join(parts) + "\n"

    base = (md_text or "").rstrip()
    return (base + "\n\n" + block) if base else block


def _resolve_insert_index(
    items: List[Dict[str, Any]], position: str, id_key: str = "id"
) -> int:
    """Resolve 'start', 'end', 'before:<id>', 'after:<id>' to a 0-based list index."""
    if not position or position == "end":
        return len(items)
    if position == "start":
        return 0
    if position.startswith("before:") or position.startswith("after:"):
        kind, target = position.split(":", 1)
        for i, item in enumerate(items):
            if str(item.get(id_key)) == target:
                return i if kind == "before" else i + 1
    return len(items)
