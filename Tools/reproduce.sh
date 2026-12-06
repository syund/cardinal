#!/bin/sh
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

# Builds the release app so that anyone can check it, byte for byte. Usage:
#
#   Tools/reproduce.sh OUT [COMMIT]
#       Build COMMIT (default HEAD; a tree works too) unsigned into OUT/Cardinal.app, with its
#       debug symbols in OUT/dSYMs, its manifest in OUT/manifest.txt, and the commit, Xcode and
#       macOS it was built from in OUT/source.txt. CI publishes the same files for each push to
#       main, and the App Store build is CI's app, signed.
#
# To check a CI build, run this on its commit, download CI's Cardinal.app, and compare the two
# apps on this Mac: `Tools/app_manifest.py --compare OUT/Cardinal.app Cardinal.app`. The
# build must run on the macOS build CI's runner image had, which renders the app icons, with the
# Xcode and XcodeGen versions below; running the workflow in a fork gives that.
# Tools/app_manifest.py says what a manifest leaves out. Only committed files are built, from a
# fixed path; the linker writes it into the executable's UUID.
set -eu

xcode_version="Xcode 27.2"
xcode_build="27B52"
work=/tmp/cardinal-build
root="$(cd "$(dirname "$0")/.." && pwd)"
die() { echo "error: $*" >&2; exit 1; }

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: Tools/reproduce.sh OUT [COMMIT]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
tree="$(git -C "$root" rev-parse --verify "${2:-HEAD}^{tree}")"

[ "$(xcodebuild -version | tr '\n' ' ')" = "$xcode_version Build version $xcode_build " ] \
  || die "this needs $xcode_version ($xcode_build); xcode-select or DEVELOPER_DIR picks another"
xcodegen_version="$(sed -n 's/^xcodegen_version=//p' "$root/Tools/ci.sh")"
xcodegen --version | grep -qx "Version: $xcodegen_version" || die "this needs XcodeGen $xcodegen_version"

rm -rf "$work"
mkdir -p "$work/src"
git -C "$root" archive "$tree" | tar -x -C "$work/src"
cd "$work/src"
xcodegen generate --quiet

archive="$work/Cardinal.xcarchive"
# CARDINAL_UNSIGNED_NO is emptied so this compiles the same code as a signed build.
xcodebuild -project Cardinal.xcodeproj -scheme Cardinal -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$work/DerivedData" -archivePath "$archive" \
  CODE_SIGNING_ALLOWED=NO CARDINAL_UNSIGNED_NO= archive > "$work/build.log" 2>&1 \
  || { tail -20 "$work/build.log"; die "the build failed ($work/build.log)"; }

rm -rf "$out/Cardinal.app" "$out/dSYMs"
cp -R "$archive/Products/Applications/Cardinal.app" "$archive/dSYMs" "$out/"
python3 -I "$root/Tools/app_manifest.py" "$out/Cardinal.app" > "$out/manifest.txt"
# What was built, and with what: a build is reproducible on the same Xcode and macOS builds.
{
  echo "commit $(git -C "$root" rev-parse -q --verify "${2:-HEAD}^{commit}" || echo "none (built from a tree)")"
  echo "tree $tree"
  echo "xcode $xcode_version ($xcode_build)"
  echo "macos $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
} > "$out/source.txt"
echo "Built tree $(git -C "$root" rev-parse --short "$tree") into $out"
echo "Manifest SHA-256: $(shasum -a 256 "$out/manifest.txt" | cut -d' ' -f1)"
