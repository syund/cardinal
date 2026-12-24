# Contributing to Cardinal

Bug reports, fixes and small improvements are welcome. For anything larger, open an issue
first so the approach can be agreed before you write it.

Report security problems privately; see [SECURITY.md](SECURITY.md).

## Set up

You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

    brew install xcodegen
    xcodegen generate
    open Cardinal.xcodeproj

`project.yml` is the source of truth for the Xcode project. The `.xcodeproj` and
`App/Info.plist` are generated and git-ignored, so re-run `xcodegen generate` after editing
`project.yml` or adding files. To run on your own iPhone, copy `Config/Local.xcconfig.example`
to `Config/Local.xcconfig` (git ignores it) and set your `DEVELOPMENT_TEAM`, and change the
`io.yund.cardinal` bundle identifiers in `project.yml` to your own. Do not include the
bundle identifier change in a pull request.

[.agents/workflows.md](.agents/workflows.md) has the commands for tests, icons
and the map check. [.agents/project-context.md](.agents/project-context.md) explains the
decisions that are not obvious from the code.

## Test

    cd Packages/CardinalCore && swift test

The package holds the logic: catalog, logbook and merge, levels, planner, import plan and
the backup format. Add or update a test there for any change to that logic. The app tests
(`Tests/`, `UITests/`) run in the simulator; the command is in
[.agents/workflows.md](.agents/workflows.md).
Unit tests use Swift Testing; UI tests use XCTest. Give each test its own state: a fixed
date (`t0` and `at(_:)` in the package), and in the app a `Scratch` for settings storage and
folders, never `UserDefaults.standard`. Check a thrown error by its case, not just that
something was thrown. Prefer one test case per input (`@Test(arguments:)`) to a loop, so a
failure names the input.

## Rules that protect pilots' logbooks

The maintainer does not merge a change that breaks one of these.

- **Nothing from the logbook leaves the device unless the user sends it.** No server, no
  accounts, no analytics. Cardinal makes no network request except two: iCloud sync, which is
  off until the user turns it on and stays in that user's private iCloud database, and the
  forecast wind read, which the user starts by setting a departure and carries places, altitudes
  and hours, nothing from the logbook. Update [PRIVACY.md](PRIVACY.md) and
  `App/PrivacyInfo.xcprivacy` with any change to what is stored or where it goes.
- **No third-party dependencies.**
- **A stamp is never lost or brought back by a merge.** Every stamp keeps its own
  `updatedAt`, and a removal leaves a dated tombstone. `Logbook.merged(with:)` stays
  commutative and idempotent; `MergeTests` checks it.
- **Import never changes the logbook before the user chooses.** A backup is validated
  against the schema and previewed first.
- **The backup format changes in one place.** `Archive`, `Logbook` and
  `Packages/CardinalCore/Schema/cardinal-backup.schema.json` change together;
  `SchemaTests` fails when they drift.
- **Airport positions come from the FAA.** Run `Tools/check_catalog.py` instead of editing
  positions by hand. Display-only nudges for the map go in `MapOffsets`. The same goes for the
  home fields (`Tools/extract_homes.py`), the airspace (`Tools/extract_airspace.py`) and the
  outline of Virginia (`Tools/extract_virginia.py`): run the script, read the diff, and do not
  edit `homes.json`, `airspace.json`, `frz.json` or `virginia.json` by hand.
- **The planner matches the recorded plans** in `Fixtures/plans.json` when it plans with no
  airspace and no wind, which is how the tests run it. If a catalog change makes the planner
  tests fail, say so in the pull request; the maintainer re-records the plans.

## Code style

- Format Swift with `swift format format -i -r App Tests UITests Packages/CardinalCore`, which
  ships with Xcode and reads `.swift-format`. CI runs `swift format lint --strict`.
- Match the code around your change: naming, structure and how much it comments. Give
  variables and functions names that say what they hold or do.
- Comments explain why the code is the way it is. They should make sense to someone
  reading the file a year from now, so leave out how the change came about, what the code
  used to do, and anything about a particular device or debugging session.
- Every source file and script starts with the license header used in the other files.
- After any color change, run `Tools/check_contrast.py`; CI runs it too.
- Keep `README.md` and `.agents/` in step with what you change.

## Commits and pull requests

- One purpose per commit. The subject says what changes in the imperative ("Add the tip
  jar…"); the body says why, if it is not obvious.
- Keep pull requests small enough to review in one sitting, and make sure `swift test`
  passes and the app builds.

## Licensing of contributions

You keep the copyright in what you contribute. By submitting a contribution you:

1. license it under the same terms as the project: the Mozilla Public License 2.0 with the
   Commons Clause, including the clarification in [NOTICE.md](NOTICE.md);
2. grant the project's licensor, Samuel Yund, a perpetual, worldwide, royalty-free,
   irrevocable licence to use, modify, distribute and sublicense your contribution under
   these or any other terms, including through app stores; and
3. confirm that you wrote it or otherwise have the right to submit it on these terms.
