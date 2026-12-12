#!/usr/bin/env python3
"""Assemble the player download and keep this deploy folder current.

Run it from anywhere; it always writes into snake-nest-download-root/download:

    python3 snake-nest-download-root/package_release.py

The version comes from mygame/app/release.rb (CLIENT_VERSION), so the archive
is named snake_nest_vNNNN.zip. Older archives are deleted: the folder holds
exactly one download, the newest one, and index.html always points at it.
"""
from __future__ import annotations

import os
import re
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
GAME = os.path.join(REPO, "snake-nest-game-root")
DOWNLOAD = os.path.join(HERE, "download")
INDEX = os.path.join(HERE, "index.html")
TOP = "Snake Nest"
KEEP = ".gitkeep"

DIRECTORIES = ["app", "fonts", "metadata", "sounds", "sprites"]
FILES = ["README.txt", "dragonruby.exe", "font.ttf", "tiny.ttf"]
# DragonRuby's template console is not part of the game.
SKIP = {"app/repl.rb"}


def client_version() -> str:
    source = open(os.path.join(GAME, "mygame", "app", "release.rb"), encoding="utf-8").read()
    match = re.search(r"CLIENT_VERSION\s*=\s*(\d+)", source)
    if not match:
        sys.exit("CLIENT_VERSION is missing from mygame/app/release.rb")
    return match.group(1).zfill(4)


def build(version: str) -> str:
    name = f"snake_nest_v{version}.zip"
    target = os.path.join(DOWNLOAD, name)
    os.makedirs(DOWNLOAD, exist_ok=True)
    written = 0
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for entry in FILES:
            path = os.path.join(GAME, entry)
            if not os.path.exists(path):
                sys.exit(f"missing {path}")
            archive.write(path, f"{TOP}/{os.path.basename(path)}")
            written += 1
        for directory in DIRECTORIES:
            root = os.path.join(GAME, "mygame", directory)
            for base, folders, files in os.walk(root):
                folders.sort()
                files.sort()
                for item in files:
                    full = os.path.join(base, item)
                    relative = os.path.relpath(full, GAME)
                    if os.path.relpath(full, os.path.join(GAME, "mygame")) in SKIP:
                        continue
                    archive.write(full, f"{TOP}/{relative}")
                    written += 1
    return name, written


def prune(keep: str) -> list[str]:
    removed = []
    for item in sorted(os.listdir(DOWNLOAD)):
        if not item.endswith(".zip") or item == keep:
            continue
        os.remove(os.path.join(DOWNLOAD, item))
        removed.append(item)
    return removed


def relink(name: str) -> None:
    page = open(INDEX, encoding="utf-8").read()
    page = re.sub(r'href="/download/[^"]+\.zip"', f'href="/download/{name}"', page)
    open(INDEX, "w", encoding="utf-8").write(page)


def main() -> None:
    version = client_version()
    name, written = build(version)
    removed = prune(name)
    relink(name)
    size = os.path.getsize(os.path.join(DOWNLOAD, name))
    print(f"{name}: {written} files, {size // (1024 * 1024)} MB")
    for item in removed:
        print(f"removed old archive {item}")


if __name__ == "__main__":
    main()
