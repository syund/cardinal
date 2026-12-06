# Project context

- Product: Cardinal, an on-device iOS stamp log for the Virginia Aviation Ambassadors Program,
  with optional iCloud sync.
- Logic lives in `Packages/CardinalCore` (pure Swift, tested on the Mac). The app target is UI only.
- Storage: one JSON `Archive` file in Application Support. Same format as an exported backup.
- Every stamp carries `updatedAt`; removed stamps are tombstones. Removed pilots are not kept:
  `Logbook.pilots` is the roster and a pilot on either side of a merge stays. Backup format is
  version 2; only the v1 reader in `Archive.swift` knows pilots once had `removed`.
  `Logbook.merged(with:)` is commutative and idempotent; keep it that way (see `MergeTests`).
- The catalog (`catalog.json`) is owned here and has FAA-corrected airport positions
  (`Tools/check_catalog.py`). The catalog was copied once from the reference web tracker, a
  separate project, and is not copied again.
- Planner output must match the recorded reference plans (`Fixtures/plans.json`).
- No analytics, no third-party dependencies, English only for now.
- Swift 6 language mode everywhere. CardinalCore's public value types are `Sendable`; app code that
  touches UIKit, CloudKit or XCUIApplication is `@MainActor`.
- Import state lives in `AppModel` (`pendingImport`, `importFailure`); the choices themselves are `ImportPlan` in CardinalCore so `onOpenURL` works from any tab.
- iCloud sync is opt-in, per device, off by default. Logbook: `LogbookSync` (CKSyncEngine, private
  database, zone `Logbook`, one record per pilot plus `settings`); every decision is a `SyncReplica`
  call in CardinalCore (`Sync.swift`), tested on the Mac. Deletion wins over a concurrent edit.
  An iCloud sign-out or account switch turns sync off and deletes the sync state; the device's
  logbook stays and reaches another account only when the user turns sync on again, which merges
  the whole logbook into that account. A missing zone (`zoneNotFound`) is made again and everything is re-sent
  (`SyncReplica.zoneWasLost`); a zone the user deleted in iOS Settings turns sync off.
  Container `iCloud.io.yund.cardinal`; entitlements come from `project.yml`. Two-device sync needs signed-in iCloud accounts and cannot run in a simulator test.
- Not built: widget.
