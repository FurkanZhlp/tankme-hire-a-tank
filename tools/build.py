"""Builds the addon the way players get it: python tools/build.py [--install <AddOns folder>]. GPL-3.0-only (see LICENSE).

Writes dist/TankMeHire-<version>.zip. With --install it also puts the addon into a WoW AddOns folder,
replacing the TankMeHire folder there. Releases are built by the BigWigs packager in GitHub Actions;
both read what to leave out from .pkgmeta. Files that git ignores are left out too.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def settings():
    """The package's name and the paths to leave out, from .pkgmeta."""
    name, ignore, key = None, [], None
    with open(os.path.join(ROOT, ".pkgmeta"), encoding="utf-8") as f:
        for line in f:
            if re.match(r"\S+:", line):
                key, _, value = line.partition(":")
                if key == "package-as":
                    name = value.strip()
            elif key == "ignore" and line.strip().startswith("- "):
                ignore.append(line.strip()[2:].strip())
    return name, ignore


def all_files():
    """What git knows, and new files it does not ignore. Everything in the folder when this is no git checkout."""
    if os.path.exists(os.path.join(ROOT, ".git")):
        try:
            listed = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
            return [path for path in listed.decode("utf-8").split("\0") if path and os.path.isfile(os.path.join(ROOT, path))]
        except (OSError, subprocess.CalledProcessError):
            print("git does not answer: taking every file in the folder")
    return [os.path.relpath(os.path.join(folder, name), ROOT).replace("\\", "/") for folder, _, files in os.walk(ROOT) for name in files]


def addon_files(ignore):
    for path in sorted(all_files()):
        parts = path.split("/")
        starts = ["/".join(parts[:i + 1]) for i in range(len(parts))]
        if not any(part.startswith(".") for part in parts) and not any(start in ignore for start in starts):
            yield path


def install(package, addons, name):
    """Puts the addon into the game. The old one stays until the new one is complete."""
    if os.path.basename(os.path.normpath(addons)).lower() != "addons" or not os.path.isdir(addons):
        sys.exit(f"{addons} is not an existing AddOns folder")
    target = os.path.join(addons, name)
    if os.path.exists(os.path.join(target, ".git")):
        sys.exit(f"{target} is a git checkout; it is left alone")
    # beside the real AddOns folder, so that a rename is enough. (A temporary folder of Python's would keep its private access rights.)
    work = os.path.join(os.path.dirname(os.path.realpath(addons)), f"{name}-{os.getpid()}")
    os.mkdir(work)
    try:
        with zipfile.ZipFile(package) as z:
            z.extractall(work)
        old = os.path.join(work, "old")
        try:
            if os.path.isdir(target):
                os.rename(target, old)
        except OSError as problem:
            sys.exit(f"{target} is in use ({problem.strerror}). Nothing was changed: close the game and try again")
        try:
            os.rename(os.path.join(work, name), target)
        except OSError:
            if os.path.isdir(old):
                os.rename(old, target)
            raise
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print("installed in", target)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--install", metavar="ADDONS", help="the game's Interface/AddOns folder")
    args = parser.parse_args()
    name, ignore = settings()
    files = list(addon_files(ignore))
    with open(os.path.join(ROOT, name + ".toc"), encoding="utf-8") as f:
        version = re.search(r"^## Version: (\S+)", f.read(), re.M)[1]

    os.makedirs(os.path.join(ROOT, "dist"), exist_ok=True)
    package = os.path.join(ROOT, "dist", f"{name}-{version}.zip")
    with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for path in files:
            z.write(os.path.join(ROOT, path), f"{name}/{path}")
    print(f"{package}: {len(files)} files, {os.path.getsize(package) / 1e6:.1f} MB")

    if args.install:
        install(package, args.install, name)


if __name__ == "__main__":
    main()
