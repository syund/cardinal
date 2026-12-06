#!/bin/sh
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

# Helpers for .github/workflows/ci.yml. Usage: Tools/ci.sh COMMAND
#
#   xcodegen   Install the pinned XcodeGen release into $RUNNER_TEMP, checked against its SHA-256,
#              and add it to the job's PATH.
#   simulator [IOS]
#              Print an xcodebuild destination for an iPhone simulator: the newest iOS, or the
#              newest runtime whose version starts with IOS, such as 18.6.
set -eu

xcodegen_version=2.48.0
xcodegen_sha256=620c9f0dc10849f94728ab5df52d225ebab8187439dd6fee1925e59e80dff892

die() { echo "error: $*" >&2; exit 1; }

cmd_xcodegen() {
  dir="${RUNNER_TEMP:?run this in GitHub Actions}"
  curl -fsSL -o "$dir/xcodegen.zip" \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$xcodegen_version/xcodegen.zip"
  echo "$xcodegen_sha256  $dir/xcodegen.zip" | shasum -a 256 -c - >/dev/null \
    || die "xcodegen.zip does not match the pinned checksum"
  unzip -q -o "$dir/xcodegen.zip" -d "$dir"
  echo "$dir/xcodegen/bin" >> "${GITHUB_PATH:?run this in GitHub Actions}"
}

# The runner's simulator names change with each Xcode, so pick by kind, not by name.
cmd_simulator() {
  id="$(xcrun simctl list devices available -j | python3 -I -c '
import json, re, sys
runtimes = json.load(sys.stdin)["devices"]
# "com.apple.CoreSimulator.SimRuntime.iOS-27-2". A runtime with a device suffix, such as
# "iOS-27-2-iPhone19-4", serves one special device (the iPhone Duo); the UI tests need a plain one.
standard = re.compile(r"\.iOS-(\d+(?:-\d+)*)$")
version = lambda r: [int(n) for n in standard.search(r).group(1).split("-")]
want = sys.argv[1].split(".") if len(sys.argv) > 1 and sys.argv[1] else []
ios = sorted((r for r in runtimes if standard.search(r) and [str(n) for n in version(r)][:len(want)] == want), key=version)
phones = [d for r in reversed(ios) for d in runtimes[r] if d["name"].startswith("iPhone")]
print(phones[0]["udid"] if phones else "")' "${1:-}")"
  [ -n "$id" ] || die "no iPhone simulator for iOS ${1:-(any)} is available"
  echo "platform=iOS Simulator,id=$id"
}

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: Tools/ci.sh xcodegen | simulator [IOS]"
case "$1" in
  xcodegen) cmd_xcodegen ;;
  simulator) cmd_simulator "${2:-}" ;;
  *) die "unknown command $1" ;;
esac
