#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-XGC-NonCommercial-1.0
"""Build the flat Gazebo scene catalog from sibling files."""
from pathlib import Path
import os
import re
import sys


def populate(worlds, target):
    if target.is_symlink():
        raise ValueError("catalog must be a real directory")
    target.mkdir(parents=True, exist_ok=True)
    names = set()
    for scene in sorted(worlds.iterdir()):
        if not scene.is_dir() or scene.name == "catalog":
            continue
        if scene.is_symlink() or not re.fullmatch("[a-zA-Z0-9_-]+", scene.name):
            raise ValueError("invalid scene directory")
        for ext, name in (("world", scene.name + ".world"), ("md", "README.md"), ("png", "preview.png")):
            source = scene / name
            if ext == "png" and not source.exists():
                continue
            if not source.is_file() or source.is_symlink():
                raise ValueError("invalid scene file " + str(source))
            link = target / (scene.name + "." + ext)
            relative = Path("..") / scene.name / name
            if not link.is_symlink():
                link.symlink_to(relative)
            if Path(os.readlink(str(link))) != relative:
                raise ValueError("incorrect catalog link " + str(link))
            names.add(link.name)
    if not names or names != {f.name for f in target.iterdir()}:
        raise ValueError("empty or stale catalog")


if __name__ == "__main__":
    populate(Path(__file__).resolve().parents[1] / "worlds", Path(sys.argv[1]))
