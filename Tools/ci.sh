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
#   boot ID    Boot simulator ID with its first-boot background jobs disabled, and return.
#   quiet ID   Wait for simulator ID to finish booting, then stop its first-boot background jobs.
set -eu

xcodegen_version=2.48.0
xcodegen_sha256=620c9f0dc10849f94728ab5df52d225ebab8187439dd6fee1925e59e80dff892

die() { echo "error: $*" >&2; exit 1; }

# The simulated iPhone's own background jobs that a first boot starts: lock-screen posters,
# widgets, photo and media analysis, search, Siri, Health, Mail, Home, weather, Apple Intelligence
# and the like. On a 3-core CI runner they hold the load in the hundreds for the rest of the job,
# and the build and the tests crawl beside them. Each iOS version runs its own mix, so the list
# covers iOS 18, 26 and 27, and `quiet` removes the ones running on the version at hand. Cardinal
# uses none of them. Never list a job the tests need: accessibility, testmanagerd, runningboardd,
# SpringBoard, lsd, installd, nsurlsessiond, mobileassetd, maps (geod) or sharing.
first_boot_jobs="
com.apple.PosterBoard com.apple.chronod com.apple.knowledgeconstructiond com.apple.amsengagementd
com.apple.mediaanalysisd com.apple.mediaanalysisd.service com.apple.photoanalysisd
com.apple.searchd com.apple.corespotlightservice com.apple.spotlightknowledged
com.apple.spotlightknowledged.updater com.apple.hybridsearchd com.apple.siriactionsd
com.apple.siriknowledged com.apple.siriinferenced com.apple.sirittsd com.apple.siri.context.service
com.apple.assistantd com.apple.intelligenceplatformd com.apple.intelligenceflowd
com.apple.modelmanagerd com.apple.contacts.postersyncd com.apple.assetsd com.apple.assetsd.nebulad
com.apple.cloudphotod com.apple.managedassetsd com.apple.homed com.apple.weatherd com.apple.triald
com.apple.icloudmailagent com.apple.email.maild com.apple.ScreenTimeAgent
com.apple.ManagedSettingsAgent com.apple.healthd com.apple.healthappd com.apple.fitcore
com.apple.fitnesscoachingd com.apple.gamed com.apple.newsd com.apple.familycircled
com.apple.findmy.findmylocated com.apple.remindd com.apple.passd com.apple.financed
com.apple.SafariBookmarksSyncAgent com.apple.WebBookmarks.webbookmarksd com.apple.itunescloudd
com.apple.AssetCacheLocatorService com.apple.businessservicesd com.apple.SetStoreUpdateService
com.apple.apsd
"

# Runs a command, stopped after $1 seconds.
within() { seconds="$1"; shift; perl -e 'alarm shift; exec @ARGV or die "$!\n"' "$seconds" "$@"; }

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

cmd_boot() {
  set --
  for job in $first_boot_jobs; do set -- "$@" "--disabledJob=$job"; done
  xcrun simctl boot "$id" "$@"
}

# Disabling a job at boot doesn't stop all of them, so once the device has booted, each listed job
# that is loaded on it is removed. Each call is bounded; a job that doesn't go is logged and left.
cmd_quiet() {
  start=$(date +%s)
  within 900 xcrun simctl bootstatus "$id" -b > /dev/null || echo "the simulator still isn't booted after 15 minutes"
  echo "booted after $(($(date +%s) - start)) s"
  loaded=" $(within 60 xcrun simctl spawn "$id" launchctl list 2>/dev/null | awk 'NR > 1 { print $3 }' | tr '\n' ' ') "
  removed="" left=""
  for job in $first_boot_jobs; do
    case "$loaded" in *" $job "*) ;; *) continue ;; esac
    if within 20 xcrun simctl spawn "$id" launchctl remove "$job" 2>/dev/null; then
      removed="$removed ${job#com.apple.}"
    else
      left="$left ${job#com.apple.}"
    fi
  done
  echo "removed$removed after $(($(date +%s) - start)) s${left:+; could not remove$left}"
}

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: Tools/ci.sh xcodegen | simulator [IOS] | boot ID | quiet ID"
case "$1" in
  xcodegen) cmd_xcodegen ;;
  simulator) cmd_simulator "${2:-}" ;;
  boot) id="${2:?usage: Tools/ci.sh boot ID}"; cmd_boot ;;
  quiet) id="${2:?usage: Tools/ci.sh quiet ID}"; cmd_quiet ;;
  *) die "unknown command $1" ;;
esac
