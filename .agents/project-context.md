# Project context

- Cardinal is an on-device iOS stamp log for the Virginia Aviation Ambassadors Program, with
  optional iCloud sync.
- Logic lives in `Packages/CardinalCore` (pure Swift, tested on the Mac). The app target is UI only.
- The logbook is one JSON `Archive` file in Application Support, in the same format as an
  exported backup.
- Every stamp carries `updatedAt`; removed stamps are tombstones. Removed pilots are not kept:
  `Logbook.pilots` is the roster and a pilot on either side of a merge stays. Backup format is
  version 2; only the v1 reader in `Archive.swift` knows pilots once had `removed`.
  `Logbook.merged(with:)` is commutative and idempotent; keep it that way (see `MergeTests`).
- The catalog (`catalog.json`) is owned here and has FAA-corrected airport positions
  (`Tools/check_catalog.py`). The catalog was copied once from the reference web tracker, a
  separate project, and is not copied again.
- Planner output must match the recorded reference plans (`Fixtures/plans.json`).
- Cardinal has no analytics and no third-party dependencies, and is in English only for now.
- Swift 6 language mode everywhere. CardinalCore's public value types are `Sendable`; app code that
  touches UIKit, CloudKit or XCUIApplication is `@MainActor`.
- Import state lives in `AppModel` (`pendingImport`, `importFailure`). The choices themselves are
  `ImportPlan` in CardinalCore, so `onOpenURL` works from any tab.
- iCloud sync is opt-in, set per device and off by default. `LogbookSync` syncs the logbook with
  CKSyncEngine in the private database, zone `Logbook`, with one record per pilot and one
  `settings` record. Every sync decision is a `SyncReplica` call in CardinalCore (`Sync.swift`),
  tested on the Mac. Deletion wins over a concurrent edit.
- An iCloud sign-out or account switch turns sync off and deletes the sync state. The device keeps
  its logbook, which reaches another account only when the user turns sync on again; that merges
  the whole logbook into the new account.
- When the zone is missing (`zoneNotFound`), Cardinal makes it again and re-sends everything
  (`SyncReplica.zoneWasLost`). When the user deletes the zone in iOS Settings, sync turns off.
- The container is `iCloud.io.yund.cardinal`, and the entitlements come from `project.yml`.
  Two-device sync needs signed-in iCloud accounts, so no simulator test covers it.
- The widget is not built yet.
