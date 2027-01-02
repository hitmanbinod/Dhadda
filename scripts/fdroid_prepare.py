#!/usr/bin/env python3
"""Makes this checkout build the F-Droid APK: run after `flutter pub get`.

F-Droid's build server and our own CI (job `fdroid`) both run it, so their APKs
can be the same file (docs/FDROID.md). Never commit what it changes.

1. SQLite is compiled from the official source. Without this, package:sqlite3
   downloads a ready-made library from GitHub, which F-Droid does not accept.
2. The jni package's library gets no build ID: it would differ per computer.

Usage: fdroid_prepare.py [sqlite-amalgamation.zip]   (default: download it)
"""
import glob
import hashlib
import io
import os
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The SQLite version that the sqlite3 package in pubspec.lock brings itself
# (its CHANGELOG.md says which). Change all three together when it moves on.
PACKAGE = "3.5.2"
URL = "https://sqlite.org/2026/sqlite-amalgamation-3530400.zip"
SHA256 = "1e71ddf93849c6a6ecf58b827c0692073d2dd7ee40196158068f7b29f422e87d"

HOOKS = """
hooks:
  user_defines:
    sqlite3:
      source: source
      path: .sqlite/sqlite3.c
      additional_flags:
        - -Wl,--build-id=none
"""


def read(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def sqlite_source(archive):
    lock = read(os.path.join(ROOT, "pubspec.lock")).replace("\r\n", "\n")
    package = lock.split("\n  sqlite3:\n", 1)[1].split('version: "', 1)[1]
    if package.split('"', 1)[0] != PACKAGE:
        sys.exit("pubspec.lock has another sqlite3 version: update this script")
    if archive:
        with open(archive, "rb") as f:
            data = f.read()
    else:
        with urllib.request.urlopen(URL, timeout=120) as r:
            data = r.read()
    if hashlib.sha256(data).hexdigest() != SHA256:
        sys.exit("The SQLite source is not the expected file")
    folder = os.path.join(ROOT, ".sqlite")
    os.makedirs(folder, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for name in z.namelist():
            if name.endswith(("/sqlite3.c", "/sqlite3.h")):
                with open(os.path.join(folder, name.split("/")[-1]), "wb") as f:
                    f.write(z.read(name))
    pubspec = os.path.join(ROOT, "pubspec.yaml")
    text = read(pubspec)
    if "\nhooks:" not in text:
        write(pubspec, text.rstrip() + "\n" + HOOKS)


def jni_build_id():
    # Only a package cache inside this checkout: never the computer's own.
    cache = os.path.abspath(os.environ.get("PUB_CACHE", ""))
    if not cache.startswith(ROOT + os.sep):
        sys.exit("Set PUB_CACHE to a folder in this checkout (.pub-cache)")
    found = glob.glob(os.path.join(cache, "hosted", "*", "jni-*", "src", "CMakeLists.txt"))
    if not found:
        sys.exit("The jni package is missing: run `flutter pub get` first")
    for path in found:
        text = read(path)
        if "--build-id=none" not in text:
            write(path, text.replace("-Wl,", "-Wl,--build-id=none,"))


if __name__ == "__main__":
    sqlite_source(sys.argv[1] if len(sys.argv) > 1 else None)
    jni_build_id()
    print("Ready for the F-Droid build")
