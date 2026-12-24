# Project context

- Cardinal is an on-device iOS stamp log for the Virginia Aviation Ambassadors Program, with
  optional iCloud sync.
- Logic lives in `Packages/CardinalCore` (pure Swift, tested on the Mac). The app target is UI only.
- The logbook is one JSON `Archive` file in Application Support, in the same format as an
  exported backup.
- Every stamp carries `updatedAt`; removed stamps are tombstones. Removed pilots are not kept:
  `Logbook.pilots` is the roster and a pilot on either side of a merge stays. Backup format is
  version 2; only the v1 reader in `Archive.swift` knows pilots once had `removed`.
  A file names the app version that wrote it, so one that won't open asks for an update if a newer
  Cardinal wrote it and is called damaged otherwise.
  `Logbook.merged(with:)` is commutative and idempotent; keep it that way (see `MergeTests`).
- The catalog (`catalog.json`) is owned here and has FAA-corrected airport positions
  (`Tools/check_catalog.py`). The catalog was copied once from the reference web tracker, a
  separate project, and is not copied again.
- Planner output must match the recorded reference plans (`Fixtures/plans.json`) when it plans
  with no airspace and no wind, which is how the tests run it: `Planner` takes `airspace` and
  `winds` as optional arguments, and the app always passes the airspace. With the airspace in,
  a default plan no longer equals the reference.
- Airspace: `Airspace.swift`, `Router.swift`. `airspace.json` is the FAA's MOAs, restricted and
  prohibited areas (outer ring only, exclusions dropped, AGL floors read as MSL, times of use
  ignored), made by `Tools/extract_airspace.py`; `frz.json` is the Washington FRZ from 14 CFR 93.335
  with its NOTAM exits, the 93.343(e) arrival fields and the SFRA radius. Its corners are given as
  radials of the Washington VOR, which read 9° more than true bearings, so 9° comes off each. `Router` finds the shortest path around the areas a leg crosses, on their
  convex-hull corners pushed out by half a mile or by five and a half, on a gnomonic map of the leg, where
  the great circle a GPS flies is a straight line. A leg with no way around takes the least restrictive
  way through and names what it crosses (`Leg.crosses`).
  `Planner` and `PlanReport` both read `Router` through `Planner.flight`. Prohibited areas are always avoided, and the FRZ unless a leg starts or ends inside it; the two switches in
  `PlanOptions` (`avoidRestricted`, `avoidMOAs`, default on) and `cruise` (`CruiseAltitudes`, from
  `eastAltitudeFeet` and `westAltitudeFeet`; one left blank takes the other's, and with both blank
  every area counts) choose the rest. An area open anywhere from the lower altitude to the higher is
  avoided both ways, which is what the switches' second lines say. A leg's wind is read at the
  altitude for its magnetic course, taken as 10° more than the true one, as in Virginia. The 5 nm
  buffer is a cost, not a wall: a mile inside it counts as
  two to three miles flown, so a path squeezes past only to reach a field or save a long way around
  (`Leg.near` says how close). The FRZ has none. A field inside an area is exempt from that area, and each leg to or
  from it names the area and its floor (`Leg.under`, `Airspace.overhead`). A home field
  inside the FRZ (College Park, Potomac Airfield) leaves by its exit, a stretch of the FRZ edge
  that `Router` picks a point on, and comes back by its arrival field (Freeway, Maryland Airport),
  so its legs are cached by direction. The SFRA is a circle (`FlightRestrictedZone.sfraContains`)
  that plans fly through; each leg carries `frz` and `sfra` (`AirspacePassage`: leaves, enters,
  crosses) and the plan says so in plain secondary text, not as a caution. The route
  a day card lists has fields only (`DayReport.route`); the copied and ForeFlight routes add the
  detour waypoints (`DayReport.flownRoute`), which each leg also shows. Each day's map shades
  the avoided areas that touch Virginia (`Virginia.outline`, `virginia.json` from the Census
  Bureau, `Tools/extract_virginia.py`), the same on every map: `Airspace.blocked(_:inVirginia:)`,
  each outline once. Outlines thin out as the map takes in more (`DayMap.outlineWidth`). MapKit
  draws a dashed stroke as a scaled picture, thick and soft, so a MOA's dashes are short solid
  `MapPolyline`s made in screen points for the map's scale (`DayMapPlan.dashes`), each edge
  starting from its western end so shared borders line up. Each `MapZone.id` comes from the area's name and
  outline, so a switch that removes areas removes them from the map. The SFRA is a light `inkSecondary` tint inside a
  broad band (`MapSFRA`), with the FRZ cut out; the key (`DayMapPlan.key(in:)`) lists only the kinds
  of airspace in view and names the solid entry for what it marks: "Restricted", "FRZ" (the
  prohibited areas near Washington lie inside it) or both. The FAA airspace date is in About, beside the version.
- Home fields: `homes.json` (`Tools/extract_homes.py`) is every public-use airport and seaplane
  base in the FAA's data. `Catalog.homeField` finds a catalog field first, then one of these; a
  field outside the catalog is a home only. Backup validation accepts any of them.
- Planning runs off the main thread, since a far-off home field takes seconds. `AppModel.planReport`
  is the last plan made and `isPlanning` says that the settings have changed since;
  `preparePlan()` makes the plan for them, once however many callers wait for it.
- Winds: `Wind.swift` is the wind triangle, `WindField` (a grid of GFS winds at pressure levels,
  read at a point, hour and altitude) and `WindRequest` (the Open-Meteo address and its parse).
  `AppModel.updateWinds` is the only caller of the network (`App/Weather/WindFetcher.swift`): once
  for a departure and altitudes, kept three hours in the Caches folder, no automatic retry for 15
  minutes after a failure, unless Cardinal is reopened. A long leg's wind is read every 50 nm. TripsView calls it when a setting it depends on changes and when the app
  comes back to the foreground. It waits half a second before asking, so picking a departure sends one
  request; only the latest call changes the winds, and a cancelled one is not a failure. The order of stops is chosen by distance; wind changes times, fuel and
  how many stops fit in a day. The forecast reaches 72 hours; later days plan with no wind. The
  departure is in `UserDefaults`, not the logbook. The old FB winds tables ended on 2026-11-03.
- Units: `UnitSettings` (App) keeps four choices in `UserDefaults`, per device. The logbook,
  backup and planner stay in nm, kt, US gallons and feet; only the screen converts.
- Cardinal has no analytics and no third-party dependencies, and is in English only for now. It
  makes two kinds of network request: iCloud sync and the forecast wind read above.
- Swift 6 language mode everywhere. CardinalCore's public value types are `Sendable`; app code that
  touches UIKit, CloudKit or XCUIApplication is `@MainActor`.
- The Passport tab holds everything a level takes. `LevelCard` shows the airports and museums and
  counts the seminar and the fly-in; `PassportView` lists the airports or the museums below it, on
  one `StampScreen`. `StampPlace` is either kind, since a search goes through both. The map shows the
  kind picked, or both during a search, and picking a dot the search faded ends the search and
  switches to the list that has the place.
- Stamping: only the circle in a `StampRow` (a 44 pt target, identifier `stamp-<kind>-<id>`)
  stamps; on a stamped place it opens the date. The rest of the row (identifier `<kind>-<id>`)
  calls `StampList.tapped`: it picks the place beside a map, and opens the date of a stamped one.
  On a phone with no map the rest of an unstamped row does nothing.
- Palette colors: `warning` (cautions such as "no way around") and `error`
  (a name already used, an import problem) are text colors in every theme and in its Increase
  Contrast set, checked by `Tools/check_contrast.py`. `secondary` stays for good news: stamp
  numbers and dates, "by car".
- Crew: the "Me" badge marks whose device it is; "This Is Me" in a pilot's menu sets it. The
  import screen keeps its own circle.
- The first-launch notice (`UseNotice`) puts "I Understand" in the last list row, so the button
  is reached by scrolling to the end. Raise the version in `UseNotice.acknowledgedKey` when the notice says
  something new, so everyone sees it once more. Button, menu and alert titles that are short phrases use
  title case; messages and field labels use sentence case.
- Undo: `RootView` hands the window's `UndoManager` to `AppModel.undoManager` (and holds an invisible first responder, `UndoResponder`, since UIKit offers Undo on a shake only to a window with one; its blank `inputView` keeps iOS 26 from bringing the keyboard up over an open menu), so a shake, or the Undo button in a tab's toolbar (`UndoMenu`), undoes
  stamps, removals, date changes, seminar and fly-in counts, and adding, renaming, removing and
  starting over a pilot. Taking a change back is a new change dated after the one it undoes
  (`AppModel.time(after:)`; `Pilot.rewritten(at:)` for a pilot brought back), never an older record
  restored, so `Logbook.merged(with:)` treats it like any edit. It takes back only its own change: a
  stamp, count or name that another device changed again since stays. Action names ("Stamp KJYO") are
  localized strings. Settings, trip options and imports are not undoable, and an import ends the undos
  from before it.
- Import state lives in `AppModel` (`pendingImport`, `importFailure`). The choices themselves are
  `ImportPlan` in CardinalCore, so `onOpenURL` works from any tab.
- iCloud sync is opt-in, set per device and off by default. `LogbookSync` syncs the logbook with
  CKSyncEngine in the private database, zone `Logbook`, with one record per pilot and one
  `settings` record. Every sync decision is a `SyncReplica` call in CardinalCore (`Sync.swift`),
  tested on the Mac. Deletion wins over a concurrent edit, except that the last pilot stays: two
  devices that each remove a different pilot would otherwise have none. Version 1.0 sends settings
  without the airspace and altitude options, so a payload without `avoidRestricted` leaves this
  device's as they are, and a device updated from 1.0 leaves them out until someone sets one there.
  At launch a device offers its options again when iCloud's copy has none. What iCloud then can't
  tell is which options are newer: with a 1.0 device and two newer ones, or after sync was turned
  off and on, an option changed or cleared on one device can go back to another's.
  The sync state is written only once the logbook it matches is saved, and is
  dropped when the logbook starts over: sync takes a pilot it knows and the logbook lacks for a
  removed one.
- An iCloud sign-out or account switch turns sync off and deletes the sync state. The device keeps
  its logbook, which reaches another account only when the user turns sync on again; that merges
  the whole logbook into the new account.
- When the zone is missing (`zoneNotFound`), Cardinal makes it again and re-sends everything
  (`SyncReplica.zoneWasLost`). When the user deletes the zone in iOS Settings, sync turns off.
- The container is `iCloud.io.yund.cardinal`, and the entitlements come from `project.yml`.
  Two-device sync needs signed-in iCloud accounts, so no simulator test covers it.
- On Trips each flying day is a card: totals, a map of its fields and museums (`DayMapPlan`, filled
  once everyone flying has the stamp), its route and the ForeFlight and Copy buttons. A tap on the
  map opens it full screen as `DayMapScreen`, the only live map: in the list the map is a picture
  (`DayMapSnapshots`, an `MKMapSnapshotter` image kept per region, size and appearance, in memory
  and in the Caches folder) with the airspace, route and pins drawn over it in the theme's colors,
  since a live `Map` in every card is too heavy for a list to scroll past. A picture that arrives
  after its card shows as a flash, so the pictures are made before Trips opens: `DayMapPrewarm`,
  behind the tab view (a navigation stack of its own inside a tab would push that tab's title a row
  too low on an iPad), lays out an invisible copy of the plan list with one empty card to read the
  map's size (and, on an iPad, the size on its side), and makes every day's picture at it, then at
  every card size seen on the device before (the other half of an iPhone Duo), then in the other
  appearance. Until a card's own picture is ready a blurred one (`StandIn`: the same map at another
  size, else the closest saved view that covers the day, else a map of the whole state made at
  launch and never dropped) lies under the airspace, route, pins and key, which `MapPlacing` already
  puts where the finished picture will, and fades away when it arrives. There is no spinner: the
  wait is about a second, so one would only blink. The legs are folded until the pilot taps Show
  legs; the screen keeps which days are open. The map sits beside the text when the card is 620 pt
  wide or more, otherwise under the totals (`DayCardLayout`, decided in the pass that sizes the
  card, so the map never changes size after it first shows).
- Passport scan (Crew, "Scan a Paper Passport"): photos from VisionKit's document camera or the
  photo picker are read on the device with Vision's `RecognizeTextRequest` (`App/Scan/PassportReader.swift`),
  then `PassportScan` (CardinalCore) finds each box by its printed name, never by the stamp's
  identifier (Luray's stamp reads W45, Udvar-Hazy's reads IAD). A box is stamped when the stamp's
  capital lettering or a handwritten date is read in it; a stamp seen through from the facing page
  reads backwards and does not count. Each date is read again from a close crop. Handwriting is
  often misread with full confidence, so iOS 27's on-device model reads each box too
  (`PassportDateChecker`, `SystemLanguageModel` only, never Private Cloud Compute, behind
  `#if compiler(>=6.4)` for CI's older Xcodes), and `PassportScan.confirm` accepts only a date both
  readers agree on; any other date says "Check the date". The scan is offered only where that
  model can read photos (`ScanPassportRow`): no row on a device that can't run it, and a disabled
  row saying why when Apple Intelligence is off or still getting ready (`-scanAvailability` sets
  the state in Debug). `PassportScanModel` reads the photos in one job, a page in memory at a time,
  and keeps only a compressed picture of each box. Nothing can be added while photos are
  being read, and Overwrite waits until every photo that could not be read, or that shows no
  passport page, is read or left out, since it removes what the photos don't show; a box the pilot has checked is not
  replaced by another photo; only Cancel closes a scan with work in it. Every box is shown beside its photo, and nothing reaches
  the logbook until the pilot adds it: as a new pilot, or merged into or over one already here with
  the backup import's words (`PassportScan.apply`: a merge removes nothing and can keep Cardinal's
  dates or take the passport's; an overwrite removes what the photos don't show; a box read with no
  date never clears one). `PassportScan.changes` compares the pilot before and after, so each row
  and the list of removals show exactly what adding does; undo takes it back. The pilot is picked first (a new pilot or one
  here), then Merge or Overwrite, so the menu has one entry per pilot. The Passport tab offers the
  scan as a TipKit tip (`ScanPassportTip`) from the first launch of a version that has it, for
  new and updating pilots alike; it stays through the first stamps by hand until the pilot closes
  it or adds a scan from anywhere, and names Crew, whose row stays for good. Its own style
  (`ScanTipStyle`) draws the button in `onAccent`, like the app's other filled buttons. A fresh
  install's empty pilot takes the scan, as with a backup. UI tests reset TipKit each launch and
  hide tips unless launched with `-showTips YES`. Both known passport editions' names are in
  `PassportScan.labels`; boxes for places no longer in the program map to nothing. The sheet opens
  just tall enough for its two ways in at any text size (the list's content height plus its bars)
  and goes full height when stamps are found. A sheet presented from the Crew screen keeps the
  height it opened at, whatever its detents become later, so the scan row presents it: from a list
  row it takes new heights. The row's text color comes with it, so the sheet's buttons set theirs.
- `themedBar()` keeps a screen's navigation bar in the theme's light or dark mode;
  `themedBackdrop()` includes it, and a screen without that backdrop adds it itself. iOS can leave
  a bar in light mode under a dark theme until the app is quit.
- The widget is not built yet.
