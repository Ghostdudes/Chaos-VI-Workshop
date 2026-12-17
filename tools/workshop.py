"""Builds index.json, the list of packs Chaos VI's Workshop page reads.

    python tools/workshop.py index

Needs only Python 3.8+. It checks nothing: every folder in packs/ with a pack.json is listed, with its .lua and
sound files. Anything else in a pack folder is left out of the list.
"""
import datetime
import hashlib
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKS = os.path.join(ROOT, "packs")
RAW = "https://raw.githubusercontent.com/Ghostdudes/Chaos-VI-Workshop/main/packs/"
LISTED = re.compile(r"\.(lua|mp3|ogg|wav|flac)$", re.I)
KEYS = ("name", "author", "description", "version", "link")


def git(*args):
    try:
        return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def effects_in(text):
    """The effects a Lua file declares with chaos.effect{...}, read roughly: enough for the Workshop page and search."""
    out = []
    for chunk in text.split("chaos.effect")[1:]:
        fx = {}
        for key in ("name", "type", "category", "desc"):
            m = re.search(r"\b" + key + r"\s*=\s*\"((?:[^\"\\]|\\.)*)\"", chunk)
            if m:
                fx[key] = m.group(1).replace('\\"', '"')
        if fx.get("name"):
            out.append(fx)
    return out


def read_pack(pid):
    folder = os.path.join(PACKS, pid)
    try:
        meta = json.load(open(os.path.join(folder, "pack.json"), encoding="utf-8-sig"))
    except (OSError, ValueError) as e:
        print(f"skipped packs/{pid}: no readable pack.json ({e})")
        return None
    if not isinstance(meta, dict):
        print(f"skipped packs/{pid}: pack.json isn't an object")
        return None
    files, effects = [], []
    for n in sorted(os.listdir(folder)):
        path = os.path.join(folder, n)
        if os.path.isdir(path) or not (n == "pack.json" or LISTED.search(n)):
            continue
        data = open(path, "rb").read()
        files.append({"path": n, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        if n.lower().endswith(".lua"):
            effects += effects_in(data.decode("utf-8-sig", errors="replace"))
    updated = git("log", "-1", "--format=%cI", "--", f"packs/{pid}") or datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
    pack = {"id": pid}
    pack.update({k: str(meta.get(k, "")).strip() for k in KEYS})
    pack.update({"updated": updated, "files": files, "effects": effects})
    return pack


def index():
    packs = []
    for pid in sorted(os.listdir(PACKS)):
        if os.path.isdir(os.path.join(PACKS, pid)):
            p = read_pack(pid)
            if p:
                packs.append(p)
    out = {"format": 1, "raw": RAW, "packs": packs}
    with open(os.path.join(ROOT, "index.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(f"index.json: {len(packs)} pack(s)")
    return 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["index"]:
        sys.exit(index())
    print(__doc__)
    sys.exit(2)
