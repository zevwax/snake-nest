#!/usr/bin/env python3
"""Assemble the player download and keep this deploy folder current.

Run it from anywhere; it always writes into snake-nest-download-root/download:

    python3 snake-nest-download-root/package_release.py

The version comes from mygame/app/release.rb (CLIENT_VERSION), so the archive
is named snake_nest_vNNNN.zip. Older archives are deleted: the folder holds
exactly one download, the newest one, and index.html always points at it.
"""
from __future__ import annotations

import hashlib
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


def build_id(version: str) -> str:
    """Version plus a fingerprint of the Ruby the archive actually ships.

    Written into the archive as app/build_id.rb and printed by the game at boot,
    so a log or a screenshot says which build is running. The fingerprint is
    content based: the same code gives the same id no matter when it is packed,
    and a folder holding different code gets a different id.
    """
    digest = hashlib.sha256()
    app = os.path.join(GAME, "mygame", "app")
    for name in sorted(os.listdir(app)):
        if not name.endswith(".rb") or name in ("build_id.rb", "repl.rb"):
            continue
        digest.update(name.encode())
        digest.update(open(os.path.join(app, name), "rb").read())
    return f"v{version} {digest.hexdigest()[:12]}"


def build(version: str) -> str:
    name = f"snake_nest_v{version}.zip"
    target = os.path.join(DOWNLOAD, name)
    os.makedirs(DOWNLOAD, exist_ok=True)
    written = 0
    identity = build_id(version)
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
                    if relative == os.path.join("mygame", "app", "build_id.rb"):
                        continue
                    archive.write(full, f"{TOP}/{relative}")
                    written += 1
        archive.writestr(
            f"{TOP}/mygame/app/build_id.rb",
            f"# Written by package_release.py: which build this archive is.\n"
            f"module SnakeNestBuild\n  ID = '{identity}'\nend\n",
        )
        written += 1
    print(f"build id: {identity}")
    return name, written


def prune(keep: str) -> list[str]:
    removed = []
    for item in sorted(os.listdir(DOWNLOAD)):
        if not item.endswith(".zip") or item == keep:
            continue
        os.remove(os.path.join(DOWNLOAD, item))
        removed.append(item)
    return removed


def relink(version: str) -> None:
    # The button downloads Snake_Nest.exe, placed in download/ by hand (a
    # renamed dragonruby-publish Windows build); the version in its label
    # always matches CLIENT_VERSION.
    page = open(INDEX, encoding="utf-8").read()
    page = re.sub(r'href="/download/[^"]+"', 'href="/download/Snake_Nest.exe"', page)
    page = re.sub(r'(<a class="landing-button" href="/download/Snake_Nest\.exe">)[^<]*(</a>)',
                  rf'\g<1>Download V{version} for Windows\g<2>', page)
    open(INDEX, "w", encoding="utf-8").write(page)


def main() -> None:
    version = client_version()
    name, written = build(version)
    removed = prune(name)
    relink(version)
    size = os.path.getsize(os.path.join(DOWNLOAD, name))
    print(f"{name}: {written} files, {size // (1024 * 1024)} MB")
    for item in removed:
        print(f"removed old archive {item}")


if __name__ == "__main__":
    main()
