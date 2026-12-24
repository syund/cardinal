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
#   simulator [IOS [NAME]]
#              Print an xcodebuild destination for a simulator whose name starts with NAME
#              ("iPhone" by default, never the iPhone Duo unless NAME names it): the newest iOS, or
#              the newest runtime whose version starts with IOS, such as 18.6. IOS may be empty:
#              `simulator "" iPad`.
#   boot ID    Boot simulator ID with its first-boot background jobs disabled, and return.
#   quiet ID   Wait for simulator ID to finish booting, then stop its first-boot background jobs.
#   log ID SINCE FILE
#              Write simulator ID's system log since SINCE ("YYYY-MM-DD HH:MM:SS", local time) to
#              FILE, gzip-compressed.
set -eu

xcodegen_version=2.48.0
xcodegen_sha256=620c9f0dc10849f94728ab5df52d225ebab8187439dd6fee1925e59e80dff892

die() { echo "error: $*" >&2; exit 1; }

# A warning, which GitHub also shows at the top of the run.
warn() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::warning::$*"; else echo "warning: $*"; fi; }

# The simulated iPhone's own background jobs that a first boot starts: lock-screen posters,
# widgets, photo and media analysis, search, Siri, Health, Mail, Home, weather, Apple Intelligence
# and the like. On a 3-core CI runner they hold the load in the hundreds for the rest of the job,
# and the build and the tests crawl beside them. Each iOS version runs its own mix, so the list
# covers iOS 18, 26 and 27, and `quiet` removes the ones running on the version at hand. Cardinal
# uses none of them. Never list a job the tests need: accessibility, testmanagerd, runningboardd,
# SpringBoard, lsd, installd, nsurlsessiond, mobileassetd, maps (geod) or sharing. Nor gamed: with
# it gone, XCTest waits 10 seconds for it each time a UI test launches the app.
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
com.apple.fitnesscoachingd com.apple.newsd com.apple.familycircled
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
want = sys.argv[1].split(".") if sys.argv[1] else []
ios = sorted((r for r in runtimes if standard.search(r) and [str(n) for n in version(r)][:len(want)] == want), key=version)
# From iOS 27.3 the iPhone Duo is in the standard runtime too. Its cover screen has layouts of its
# own, so a plain "iPhone" never picks it; ask for it by name.
name = sys.argv[2]
fits = lambda d: d["name"].startswith(name) and ("Duo" in name or "Duo" not in d["name"])
devices = [d for r in reversed(ios) for d in runtimes[r] if fits(d)]
print(devices[0]["udid"] if devices else "")' "${1:-}" "${2:-iPhone}")"
  [ -n "$id" ] || die "no ${2:-iPhone} simulator for iOS ${1:-(any)} is available"
  echo "platform=iOS Simulator,id=$id"
}

cmd_boot() {
  set --
  for job in $first_boot_jobs; do set -- "$@" "--disabledJob=$job"; done
  xcrun simctl boot "$id" "$@"
}

# The listed background jobs loaded on the simulator, one per line. Fails if it gives no answer.
loaded_jobs() {
  all="$(within 120 xcrun simctl spawn "$id" launchctl list | awk '{ print $3 }')"
  [ -n "$all" ] || return 1
  # shellcheck disable=SC2086
  printf '%s\n' $first_boot_jobs | grep -Fx "$all" || true
}

# Disabling a job at boot doesn't stop all of them, so once the device has booted, each listed job
# that is loaded on it is removed, a few at a time. Each command is the device's own launchctl: a
# simulator has no shell, and the Mac's can fail to start on one. iOS can start a removed job again.
cmd_quiet() {
  start=$(date +%s)
  within 900 xcrun simctl bootstatus "$id" -b > /dev/null || echo "the simulator still isn't booted after 15 minutes"
  echo "booted after $(($(date +%s) - start)) s"
  # Just after a first boot the device can be too busy to answer in time, so it asks again.
  jobs="$(loaded_jobs || loaded_jobs || loaded_jobs)" \
    || { warn "the simulator's background jobs could not be listed, so none was removed"; return 0; }
  [ -n "$jobs" ] || { echo "no background jobs to remove"; return 0; }
  # A job that ends by itself first can't be removed; what counts is which are loaded afterwards.
  echo "$jobs" | xargs -P 4 -I JOB perl -e 'alarm 60; exec @ARGV' \
    xcrun simctl spawn "$id" launchctl remove JOB 2> /dev/null || true
  left="$(loaded_jobs | tr '\n' ' ')"
  echo "removed the background jobs ($(echo "$jobs" | wc -l | tr -d ' ')) after $(($(date +%s) - start)) s"
  [ -z "$left" ] || warn "background jobs still on the simulator: $left"
}

# Writes the simulated device's system log from $since to now to $out, compressed. A screen
# recording shows that a tap did nothing; the log shows why: backboardd logs each touch, the app's
# UIKit where it sent the event, and SpringBoard whether a system gesture took it. It also has app
# launches, crashes and memory kills. Debug messages aren't kept, so this is all there is.
cmd_log() {
  within 300 xcrun simctl spawn "$id" log show --style compact --info --start "$since" | gzip -6 > "$out"
  echo "wrote $out ($(du -h "$out" | cut -f1)), the simulator's log since $since"
}

[ $# -ge 1 ] && [ $# -le 4 ] || die "usage: Tools/ci.sh xcodegen | simulator [IOS [NAME]] | boot ID | quiet ID | log ID SINCE FILE"
case "$1" in
  xcodegen) cmd_xcodegen ;;
  simulator) cmd_simulator "${2:-}" "${3:-}" ;;
  boot) id="${2:?usage: Tools/ci.sh boot ID}"; cmd_boot ;;
  quiet) id="${2:?usage: Tools/ci.sh quiet ID}"; cmd_quiet ;;
  log)
    id="${2:?usage: Tools/ci.sh log ID SINCE FILE}" since="${3:?usage: Tools/ci.sh log ID SINCE FILE}"
    out="${4:?usage: Tools/ci.sh log ID SINCE FILE}"
    cmd_log
    ;;
  *) die "unknown command $1" ;;
esac
