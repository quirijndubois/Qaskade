#!/usr/bin/env python3
"""Index ~/wallpapers, including subfolders.

Wallpapers are identified by their path relative to ~/wallpapers
("nature/forest.jpg"). Every folder a wallpaper sits in becomes one of its
tags ("nature"), merged with the tags stored in ~/wallpapers/.tags (written by
auto-tag-wallpaper.py). Folder tags are derived on every run and never stored,
so moving a file between folders retags it. Hidden files and folders (.thumbs,
…) are skipped.

Usage:
  wallpaper_index.py              JSON: {"files": [...], "tags": {file: [tag, ...]}}
  wallpaper_index.py --list       one relative path per line
  wallpaper_index.py --tag TAG    relative paths of wallpapers carrying TAG

auto-tag-wallpaper.py imports list_wallpapers() and folder_tags() from here.
"""

import json
import os
import sys

WP_DIR = os.path.expanduser("~/wallpapers")
TAGS_FILE = os.path.join(WP_DIR, ".tags")
EXTS = {".jpg", ".jpeg", ".png", ".webp", ".gif"}


def list_wallpapers(root=WP_DIR):
    """Sorted relative paths of every image under root, following symlinks."""
    files, seen = [], set()
    for dirpath, dirnames, filenames in os.walk(root, followlinks=True):
        real = os.path.realpath(dirpath)
        if real in seen:  # symlink loop
            dirnames[:] = []
            continue
        seen.add(real)
        dirnames[:] = [d for d in dirnames if not d.startswith(".")]
        for name in filenames:
            if not name.startswith(".") and os.path.splitext(name)[1].lower() in EXTS:
                files.append(os.path.relpath(os.path.join(dirpath, name), root))
    return sorted(files, key=lambda f: f.lower())


def folder_tags(rel):
    """Tags derived from the folders a wallpaper sits in."""
    parts = os.path.dirname(rel).split(os.sep)
    return list(dict.fromkeys(p.strip().lower() for p in parts if p.strip()))


def load_stored_tags():
    try:
        with open(TAGS_FILE) as f:
            tags = json.load(f)
        return tags if isinstance(tags, dict) else {}
    except Exception:
        return {}


def index():
    files = list_wallpapers()
    stored = load_stored_tags()
    tags = {}
    for f in files:
        merged = list(dict.fromkeys(folder_tags(f) + list(stored.get(f, []))))
        if merged:
            tags[f] = merged
    return {"files": files, "tags": tags}


def main():
    args = sys.argv[1:]
    if not os.path.isdir(WP_DIR):
        if not args:
            print('{"files": [], "tags": {}}')
        return
    if args[:1] == ["--list"]:
        lines = list_wallpapers()
    elif args[:1] == ["--tag"] and len(args) == 2:
        idx = index()
        lines = [f for f in idx["files"] if args[1] in idx["tags"].get(f, [])]
    elif not args:
        print(json.dumps(index()))
        return
    else:
        sys.exit(__doc__)
    # No output at all (not a blank line) when nothing matches
    for line in lines:
        print(line)


if __name__ == "__main__":
    main()
