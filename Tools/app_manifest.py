#!/usr/bin/env python3 -I
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""Prints a manifest of a built Cardinal.app, one line per file, "SHA-256  path", or checks
that two builds are the same app.

Two builds of the same source with the same Xcode give the same manifest, whether or not one
of them is signed, except for the app icons. The manifest leaves out only what signing adds and
what Apple's asset compiler randomizes:

- The signature: _CodeSignature/, embedded.mobileprovision, and in each executable the
  LC_CODE_SIGNATURE load command, the signature data and the __LINKEDIT size that grows to
  hold it.
- The byte layout of binary plists, which exporting for the App Store rewrites. Their content
  is compared.
- In Assets.car: the build time, the order of its appearance table, and the random temporary
  names that the asset compiler gives the app icon images it renders. The catalog is compared
  by its contents as `assetutil --info` lists them. Each app icon image gets its own line, the
  SHA-256 of its stored bytes without the name (Tools/car_renditions.swift).

The app icons are rendered from Icon Composer files while the app builds, and two renders of
the same icon can come out a level or two apart in some pixels, on different Macs and now and
then within one build on CI. --compare therefore requires every
line to match exactly except the app icon images (the ones in Assets.car and the icon files
the Info.plist names), which must match pixel by pixel to within ICON_LEVELS levels of 255 in
each color channel (Tools/compare_icons.swift). An icon is not code, so this leaves nothing that
runs unchecked.

Compare on one Mac: reading Assets.car goes through macOS, so another macOS version can list
the same file differently.

Usage: Tools/app_manifest.py Cardinal.app             print the manifest
       Tools/app_manifest.py --compare A.app B.app    check that two builds are the same app
"""

import hashlib
import json
import os
import plistlib
import re
import struct
import subprocess
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_CODE_SIGNATURE = 0x1D
SIGNATURE_FILES = {"embedded.mobileprovision"}
SIGNATURE_DIRS = {"_CodeSignature"}
# The most two renders of the same app icon may differ by, in levels of 255 per color channel.
ICON_LEVELS = 2
# AppIcon1024x1024_UIAppearanceAny_C618A96F-12C4-4E85-9F10-6A52CC480512-41515-00001D3B14D578C7.png
RANDOM_NAME = re.compile(r"_[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}-\d+-[0-9A-F]{16}(\.png)$")
HERE = os.path.dirname(os.path.abspath(__file__))


def macho_digest(data: bytes) -> str:
    """The executable without its signature, as if it had never been signed."""
    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from(
        "<8I", data
    )
    if magic != MH_MAGIC_64:
        sys.exit("app_manifest: only thin 64-bit executables are supported")
    kept, end, offset = [], len(data), 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<2I", data, offset)
        command = bytearray(data[offset : offset + size])
        if cmd == LC_CODE_SIGNATURE:
            end = struct.unpack_from("<I", command, 8)[0]
        else:
            if cmd == LC_SEGMENT_64 and command[8:24].rstrip(b"\0") == b"__LINKEDIT":
                command[32:40] = bytes(8)  # vmsize
                command[48:56] = bytes(8)  # filesize
            kept.append(bytes(command))
        offset += size
    commands = b"".join(kept)
    header = struct.pack("<8I", magic, cputype, cpusubtype, filetype, len(kept), len(commands), flags, reserved)
    # Signing puts LC_CODE_SIGNATURE in the zero padding after the load commands and aligns the
    # signature with zeros, so both are padding once the signature is gone.
    body = header + commands + bytes(sizeofcmds - len(commands)) + data[32 + sizeofcmds : end]
    return hashlib.sha256(body.rstrip(b"\0")).hexdigest()


def car_lines(path: str, rel: str) -> list[tuple[str, str, tuple | None]]:
    """The asset catalog without the build time and the random icon names, and a line per app
    icon image."""
    info = json.loads(subprocess.run(["xcrun", "assetutil", "--info", path], capture_output=True, check=True).stdout)
    icons = set()
    for entry in info:
        entry.pop("Timestamp", None)
        entry["RenditionName"] = RANDOM_NAME.sub(r"\1", entry.get("RenditionName", ""))
        if entry.get("AssetType") == "Icon Image":
            entry.pop("SHA1Digest", None)
            entry.pop("SizeOnDisk", None)
            icons.add(entry["Name"])
    lines = [(hashlib.sha256(json.dumps(info, sort_keys=True).encode()).hexdigest(), rel, None)]
    if icons:
        renditions = subprocess.run(
            ["xcrun", "swift", os.path.join(HERE, "car_renditions.swift"), path, *sorted(icons)],
            capture_output=True, check=True, text=True,
        ).stdout
        for line in renditions.splitlines():
            digest, image = line.split("  ", 1)
            lines.append((digest, f"{rel}: {image}", ("car", rel, image.split(" ", 1)[0])))
    if len({label for _, label, _ in lines}) != len(lines):
        sys.exit(f"app_manifest: {rel} holds two app icon images that look alike; they can't be told apart")
    return lines


def icon_files(app: str) -> set[str]:
    """The app icon files the Info.plist names, such as AppIcon60x60@2x.png."""
    with open(os.path.join(app, "Info.plist"), "rb") as f:
        info = plistlib.load(f)
    prefixes = set()
    for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
        icons = info.get(key, {})
        for icon in [icons.get("CFBundlePrimaryIcon", {}), *icons.get("CFBundleAlternateIcons", {}).values()]:
            prefixes.update(icon.get("CFBundleIconFiles", []))
    return {name for name in os.listdir(app) if name.endswith(".png") and name.startswith(tuple(prefixes))} if prefixes else set()


def file_digest(path: str) -> str:
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] == struct.pack("<I", MH_MAGIC_64):
        return macho_digest(data)
    if data.startswith(b"bplist00"):
        # Exporting for the App Store rewrites binary plists with the same content.
        return hashlib.sha256(plistlib.dumps(plistlib.loads(data), sort_keys=True)).hexdigest()
    return hashlib.sha256(data).hexdigest()


def manifest(app: str) -> list[tuple[str, str, tuple | None]]:
    """(SHA-256, path, how to compare its pixels if it is an app icon) for each file."""
    lines, icons = [], icon_files(app)
    for root, dirs, files in os.walk(app):
        dirs[:] = sorted(d for d in dirs if d not in SIGNATURE_DIRS)
        for name in sorted(files):
            path = os.path.join(root, name)
            rel = os.path.relpath(path, app)
            if rel in SIGNATURE_FILES:
                continue
            if name.endswith(".car"):
                lines += car_lines(path, rel)
            else:
                lines.append((file_digest(path), rel, ("file", rel, None) if rel in icons else None))
    return lines


def icon_differences(a: str, b: str, icons: list[tuple]) -> dict[str, tuple[int, int]]:
    """Levels and pixels by which each differing app icon image of A differs from B's."""
    found, catalogs = {}, {}
    for kind, rel, name in icons:
        if kind == "file":
            found[rel] = pixel_lines(os.path.join(a, rel), os.path.join(b, rel))[(rel.rsplit("/", 1)[-1])]
        else:
            catalogs.setdefault(rel, set()).add(name)
    for rel, names in catalogs.items():
        for image, d in pixel_lines(os.path.join(a, rel), os.path.join(b, rel), *sorted(names)).items():
            found[f"{rel}: {image}"] = d
    return found


def pixel_lines(*arguments: str) -> dict[str, tuple[int, int]]:
    out = subprocess.run(
        ["xcrun", "swift", os.path.join(HERE, "compare_icons.swift"), *arguments],
        capture_output=True, check=True, text=True,
    ).stdout
    found = {}
    for line in out.splitlines():
        levels, pixels, label = line.split(" ", 2)
        found[label] = (int(levels), int(pixels))
    return found


def compare(a: str, b: str) -> bool:
    ma = {rel: (digest, icon) for digest, rel, icon in manifest(a)}
    mb = {rel: (digest, icon) for digest, rel, icon in manifest(b)}
    same = True
    for rel in sorted(ma.keys() ^ mb.keys()):
        print(f"only in {a if rel in ma else b}: {rel}")
        same = False
    differ = [rel for rel in sorted(ma.keys() & mb.keys()) if ma[rel][0] != mb[rel][0]]
    for rel in differ:
        if ma[rel][1] is None:
            print(f"differs: {rel}")
            same = False
    icons = [ma[rel][1] for rel in differ if ma[rel][1] is not None]
    if icons:
        found = icon_differences(a, b, icons)
        for label in sorted(rel for rel in differ if ma[rel][1] is not None):
            levels, pixels = found[label]
            verdict = "within" if levels <= ICON_LEVELS else "MORE than"
            print(f"app icon {label}: {pixels} pixels differ by up to {levels} levels, {verdict} {ICON_LEVELS}")
            same = same and levels <= ICON_LEVELS
    exact = len(ma) - len(differ)
    print(f"{'Same app' if same else 'Different apps'}: {exact} of {len(ma)} lines identical"
          + (f", {len(icons)} app icon images compared by pixels" if icons else ""))
    return same


def main() -> None:
    if len(sys.argv) == 4 and sys.argv[1] == "--compare" and all(map(os.path.isdir, sys.argv[2:])):
        sys.exit(0 if compare(sys.argv[2], sys.argv[3]) else 1)
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        sys.exit("usage: Tools/app_manifest.py Cardinal.app | --compare A.app B.app")
    for digest, rel, _ in manifest(sys.argv[1]):
        print(f"{digest}  {rel}")


main()
