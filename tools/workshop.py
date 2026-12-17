"""Chaos VI Workshop tools.

    python tools/workshop.py check [--base REF]   check every pack (and, with --base, that changed packs bumped their version)
    python tools/workshop.py index                write index.json, the list Chaos VI's Workshop page reads

Needs only Python 3.8+.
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
ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]{1,39}$")
FILE_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}\.lua$")
VERSION_RE = re.compile(r"^\d+(\.\d+){0,3}$")
LIMITS = {"name": 48, "author": 48, "description": 400, "version": 16, "link": 200}
MAX_FILE = 256 * 1024
MAX_PACK = 1024 * 1024
TYPES = {"instant", "short", "long", "meta"}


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


def read_pack(pid, errors):
    folder = os.path.join(PACKS, pid)
    where = f"packs/{pid}"
    if not ID_RE.match(pid):
        errors.append(f"{where}: the folder name must be 2-40 lower-case letters, digits or dashes")
    files, total, effects = [], 0, []
    names = sorted(os.listdir(folder))
    if "pack.json" not in names:
        errors.append(f"{where}: no pack.json")
        return None
    if not any(n.endswith(".lua") for n in names):
        errors.append(f"{where}: no .lua files")
    for n in names:
        path = os.path.join(folder, n)
        if os.path.isdir(path):
            errors.append(f"{where}/{n}: a pack can't have folders inside it")
            continue
        if n != "pack.json" and not FILE_RE.match(n):
            errors.append(f"{where}/{n}: only pack.json and .lua files (letters, digits, _ . -) are allowed")
            continue
        data = open(path, "rb").read()
        total += len(data)
        if len(data) > MAX_FILE:
            errors.append(f"{where}/{n}: bigger than 256 KB")
        if b"\0" in data or data.startswith(b"\x1bLua"):
            errors.append(f"{where}/{n}: must be plain text (no compiled Lua)")
            continue
        try:
            text = data.decode("utf-8-sig")
        except UnicodeDecodeError:
            errors.append(f"{where}/{n}: not UTF-8 text")
            continue
        files.append({"path": n, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        if n.endswith(".lua"):
            effects += effects_in(text)
    if total > MAX_PACK:
        errors.append(f"{where}: bigger than 1 MB in all")
    try:
        meta = json.load(open(os.path.join(folder, "pack.json"), encoding="utf-8-sig"))
    except ValueError as e:
        errors.append(f"{where}/pack.json: not valid JSON ({e})")
        return None
    if not isinstance(meta, dict):
        errors.append(f"{where}/pack.json: must be an object")
        return None
    for key, limit in LIMITS.items():
        v = meta.get(key)
        if not isinstance(v, str) or not v.strip():
            errors.append(f"{where}/pack.json: \"{key}\" is missing or empty")
        elif len(v) > limit:
            errors.append(f"{where}/pack.json: \"{key}\" is longer than {limit} characters")
    if isinstance(meta.get("version"), str) and not VERSION_RE.match(meta["version"]):
        errors.append(f"{where}/pack.json: \"version\" must look like 1.0.0")
    if isinstance(meta.get("link"), str) and not meta["link"].startswith("https://"):
        errors.append(f"{where}/pack.json: \"link\" must start with https://")
    if isinstance(meta.get("name"), str) and meta["name"].strip().lower() == "chaos vi":
        errors.append(f"{where}/pack.json: \"Chaos VI\" is the built-in effects' name")
    if not effects:
        errors.append(f"{where}: no chaos.effect{{...}} found in its .lua files")
    for fx in effects:
        if fx.get("type") and fx["type"] not in TYPES:
            errors.append(f"{where}: effect \"{fx['name']}\" has type \"{fx['type']}\" (use instant, short, long or meta)")
    updated = git("log", "-1", "--format=%cI", "--", f"packs/{pid}") or datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
    pack = {"id": pid}
    pack.update({k: str(meta.get(k, "")).strip() for k in LIMITS})
    pack.update({"updated": updated, "files": files, "effects": effects})
    return pack


def all_packs(errors):
    packs = []
    for pid in sorted(os.listdir(PACKS)):
        if os.path.isdir(os.path.join(PACKS, pid)):
            p = read_pack(pid, errors)
            if p:
                packs.append(p)
    seen_names, seen_fx = {}, {}
    for p in packs:
        key = p["name"].lower()
        if key in seen_names:
            errors.append(f"packs/{p['id']}: the name \"{p['name']}\" is already used by packs/{seen_names[key]}")
        seen_names[key] = p["id"]
        for fx in p["effects"]:
            k = fx["name"].lower()
            if k in seen_fx and seen_fx[k] != p["id"]:
                errors.append(f"packs/{p['id']}: the effect name \"{fx['name']}\" is already used by packs/{seen_fx[k]}")
            seen_fx.setdefault(k, p["id"])
    return packs


def check(base):
    errors = []
    packs = all_packs(errors)
    if base:
        changed = {line.split("/")[1] for line in git("diff", "--name-only", f"{base}...HEAD", "--", "packs").splitlines() if line.count("/") >= 2}
        for p in packs:
            if p["id"] not in changed:
                continue
            old = git("show", f"{base}:packs/{p['id']}/pack.json")
            if old:
                try:
                    if json.loads(old).get("version") == p["version"]:
                        errors.append(f"packs/{p['id']}: changed, so raise \"version\" in pack.json (it's still {p['version']})")
                except ValueError:
                    pass
    for e in errors:
        print("ERROR:", e)
    print(f"{len(packs)} pack(s), {sum(len(p['effects']) for p in packs)} effect(s), {len(errors)} problem(s)")
    return 1 if errors else 0


def index():
    errors = []
    packs = all_packs(errors)
    if errors:
        for e in errors:
            print("ERROR:", e)
        return 1
    out = {"format": 1, "raw": RAW, "packs": packs}
    with open(os.path.join(ROOT, "index.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(f"index.json: {len(packs)} pack(s)")
    return 0


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["check"]:
        sys.exit(check(args[2] if args[1:2] == ["--base"] and len(args) > 2 else ""))
    if args[:1] == ["index"]:
        sys.exit(index())
    print(__doc__)
    sys.exit(2)
