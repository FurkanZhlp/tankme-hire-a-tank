"""Quick checks that need no game: python tests/lint.py [--write-globals]. GPL-3.0-only (see LICENSE).

- every file in the .toc exists with exactly that spelling, and every Lua file is in the .toc (tests/client.py checks the
  pictures the code shows)
- the version is the same in the .toc, in Core/Base.lua and at the top of CHANGELOG.md (and in the tag, on a release)
- every file is valid Lua 5.1, says where it comes from and creates no new globals
- every global it reads is in tests/globals.txt, so a typo or a new game function shows up in the diff
"""
import glob
import os
import re
import struct
import sys

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TOC = "TankMeHire.toc"
GLOBALS = os.path.join(HERE, "globals.txt")
MAY_SET = {"SLASH_TANKMEHIRE1", "SLASH_TANKMEHIRE2"}
NOT_THE_ADDON = {"tests", "tools", "docs", "dist"}

problems = []


def problem(text):
    problems.append(text)


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def exact(path):
    """True when there is a file with this exact spelling, also on Windows."""
    folder = ROOT
    for part in path.split("/"):
        if not os.path.isdir(folder) or part not in os.listdir(folder):
            return False
        folder = os.path.join(folder, part)
    return os.path.isfile(folder)


class Chunk:
    """The names a compiled Lua 5.1 function reads and sets as globals."""

    GETGLOBAL, SETGLOBAL = 5, 7

    def __init__(self, data):
        self.data, self.at = data, 12
        if data[:5] != b"\x1bLua\x51":
            raise ValueError("not Lua 5.1 bytecode")
        self.size_t = data[8]
        self.gets, self.sets = {}, {}
        self.function()

    def take(self, fmt):
        value = struct.unpack_from("<" + fmt, self.data, self.at)[0]
        self.at += struct.calcsize("<" + fmt)
        return value

    def string(self):
        size = self.take("Q" if self.size_t == 8 else "I")
        text = self.data[self.at:self.at + max(0, size - 1)]
        self.at += size
        return text.decode("utf-8", "replace")

    def function(self):
        self.string()
        self.at += 8 + 4  # first and last line; upvalues, parameters, vararg, stack
        code = [self.take("I") for _ in range(self.take("i"))]
        constants = []
        for _ in range(self.take("i")):
            kind = self.take("B")
            constants.append({0: lambda: None, 1: lambda: self.take("B"), 3: lambda: self.take("d"), 4: self.string}[kind]())
        for _ in range(self.take("i")):
            self.function()
        lines = [self.take("i") for _ in range(self.take("i"))]
        for _ in range(self.take("i")):
            self.string()
            self.at += 8
        for _ in range(self.take("i")):
            self.string()
        for i, op in enumerate(code):
            into = {self.GETGLOBAL: self.gets, self.SETGLOBAL: self.sets}.get(op & 0x3F)
            if into is not None:
                into.setdefault(constants[op >> 14], lines[i] if lines else 0)


def check_toc():
    listed = []
    for line in read(TOC).splitlines():
        line = line.strip()
        icon = re.match(r"## IconTexture: Interface\\AddOns\\TankMeHire\\(.+)", line)
        if icon and not exact(icon[1].replace("\\", "/") + ".tga"):
            problem(f"{TOC}: the icon {icon[1]} does not exist with this spelling")
        if line and not line.startswith("#"):
            listed.append(line.replace("\\", "/"))
    for path in listed:
        if not exact(path):
            problem(f"{TOC}: {path} does not exist with this spelling")
    for path in sorted({p for p in listed if listed.count(p) > 1}):
        problem(f"{TOC}: {path} is listed twice")
    for path in glob.glob("**/*.lua", root_dir=ROOT, recursive=True):
        path = path.replace("\\", "/")
        if path.split("/")[0] not in NOT_THE_ADDON and path not in listed:
            problem(f"{path} is not in {TOC}")
    return [p for p in listed if exact(p)]


def check_versions():
    found = {
        TOC: re.search(r"^## Version: (\S+)", read(TOC), re.M),
        "Core/Base.lua": re.search(r'^W\.VERSION = "([^"]+)"', read("Core/Base.lua"), re.M),
        "CHANGELOG.md": re.search(r"^## (\d\S*)", read("CHANGELOG.md"), re.M),
    }
    versions = {name: m and m[1] for name, m in found.items()}
    if os.environ.get("GITHUB_REF_TYPE") == "tag":
        versions["the tag"] = os.environ.get("GITHUB_REF_NAME")
    if len(set(versions.values())) != 1 or None in versions.values():
        problem("the versions differ: " + ", ".join(f"{k} {v}" for k, v in versions.items()))
    return versions[TOC]


def check_code(files, write):
    lua = lua51.LuaRuntime(encoding=None)
    dump = lua.eval(b"function(src, name) local f, e = loadstring(src, name) if not f then return nil, e end return string.dump(f) end")
    known = set()
    if os.path.exists(GLOBALS) and not write:
        with open(GLOBALS, encoding="utf-8") as f:
            known = {line.strip() for line in f if line.strip() and not line.startswith("#")}
    seen = set()
    for path in files:
        with open(os.path.join(ROOT, path), "rb") as f:
            source = f.read()
        if source.startswith(b"\xef\xbb\xbf"):
            problem(f"{path}: starts with a byte order mark; save it as UTF-8 without one")
            continue
        if not source.startswith(b"-- TankMe") or b"GPL-3.0-only" not in b"\n".join(source.split(b"\n", 5)[:5]):
            problem(f"{path}: the first lines must say what the file is, where it comes from and GPL-3.0-only")
        result = dump(source, b"@" + path.encode())
        if isinstance(result, tuple):
            problem(result[1].decode("utf-8", "backslashreplace"))
            continue
        chunk = Chunk(result)
        seen |= set(chunk.gets)
        for name, line in chunk.sets.items():
            if name not in MAY_SET:
                problem(f"{path}:{line}: sets the global {name}; is a 'local' missing?")
        for name, line in chunk.gets.items():
            if not write and name not in known:
                problem(f"{path}:{line}: reads the global {name}, which is not in tests/globals.txt")
    if write:
        with open(GLOBALS, "w", encoding="utf-8", newline="\n") as f:
            f.write("# Every global TankMe reads. After adding a game function: python tests/lint.py --write-globals\n")
            f.write("\n".join(sorted(seen)) + "\n")
    elif known - seen:
        problem("tests/globals.txt lists names nothing reads any more: " + ", ".join(sorted(known - seen)))
    return len(seen)


def main():
    write = "--write-globals" in sys.argv[1:]
    files = check_toc()
    version = check_versions()
    count = check_code(files, write)
    for text in problems:
        print("FAIL", text)
    print(f"lint: TankMe {version}, {len(files)} files, {count} globals read, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
