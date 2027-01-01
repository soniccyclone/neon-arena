#!/usr/bin/env python3
"""Looks for this machine in files that are about to be published: the home path, the user name and the host name, as bytes, in
whatever case, also as Windows writes text (UTF-16), in every file, in every file inside a zip, and in their names.

    tools/release_scan.py --known FILE... -- FILE|FOLDER...

Exit code 1 and the name of the file on a hit. What is looked for comes from the system at run time and is never printed.
--known: published texts that may hold the same letters (Godot's own programs with its list of authors, the LICENSE). A hit is let
through only if it stands there with the same surroundings. What Godot packs compressed (scripts, imported pictures) is seen as it
lies there, packed: that nothing gets in is the container's doing, this is the second look.
"""
import argparse
import os
import pwd
import re
import socket
import sys
import zipfile
from pathlib import Path

AROUND = 12


def wanted() -> dict[str, list[bytes]]:
    host = socket.gethostname()
    terms = {
        "home path": {os.environ.get("HOME", ""), pwd.getpwuid(os.getuid()).pw_dir},
        "user name": {pwd.getpwuid(os.getuid()).pw_name, os.environ.get("USER", "")},
        "host name": {host, host.split(".")[0], os.environ.get("HOSTNAME", "")},
    }
    found = {}
    for kind, values in terms.items():
        values = {v for v in values if v and v != "/" and v != "localhost"}
        if not values:
            print(f"scan: this machine has no {kind} worth looking for")
        found[kind] = [v.encode(code) for v in sorted(values) for code in ("utf-8", "utf-16-le")]
    return found


def pieces(path: Path):
    yield str(path.name), path.name.encode()
    yield str(path.name), path.read_bytes()
    if zipfile.is_zipfile(path) and path.suffix == ".zip":
        with zipfile.ZipFile(path) as pack:
            for entry in pack.infolist():
                yield f"{path.name}: {entry.filename}", pack.read(entry)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--known", nargs="*", type=Path, default=[])
    parser.add_argument("files", nargs="+", type=Path)
    options = parser.parse_args()
    known = [path.read_bytes() for path in options.known]
    terms = wanted()
    files = [f for path in options.files for f in (sorted(p for p in path.rglob("*") if p.is_file()) if path.is_dir() else [path])]
    if not files:
        print("scan: nothing to look at")
        return 1
    looked = passed = size = 0
    hits = set()
    for file in files:
        for name, data in pieces(file):
            looked += 1
            size += len(data)
            for kind, values in terms.items():
                for value in values:
                    for match in re.finditer(re.escape(value), data, re.IGNORECASE):
                        around = data[max(0, match.start() - AROUND):match.end() + AROUND]
                        if any(around in text for text in known):
                            passed += 1
                        else:
                            hits.add((name, kind))
    for name, kind in sorted(hits):
        print(f"scan: REFUSED, the {kind} of this machine is in {name}")
    if not hits:
        print(f"scan: clean. {looked} names and contents, {size / 1e6:.0f} MB; {passed} places with the same letters are Godot's list of authors or the LICENSE")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
