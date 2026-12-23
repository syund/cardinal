# Cardinal

Cardinal is an iPhone and iPad app for pilots flying the Virginia Aviation Ambassadors Program.
It plans the flights to finish your passport, solo or with friends, and tracks your progress to
Bronze, Silver and Gold.

**[Get Cardinal on the App Store](https://apps.apple.com/app/id6839685550).** It's free on
iPhone and iPad.

<p align="center">
  <img src="docs/images/plan.png" width="250" alt="A Trips plan of five flying days and 31 stops, with what each pilot gains, the first day's route on a map, and buttons to open it in ForeFlight or copy it">
  <img src="docs/images/crew.png" width="250" alt="Trips with three pilots flying, their home field, and a plan for every field any of them needs">
  <img src="docs/images/levels.png" width="250" alt="The Passport with 44 of 66 airports stamped, Bronze reached, what Silver and Gold take, and an offer to scan a paper passport">
</p>

Cardinal is not affiliated with or endorsed by the Virginia Department of Aviation. Your
printed passport is the official record, and Cardinal is not a flight planning tool.

## What it does

- **Plan your stamp flights.** Pick your home field and who's flying. Cardinal finds the fields
  you still need and plans day trips that end at home, or an overnight tour split into days.
  Plan every field you have left, or just enough for your next level. Each day shows its
  fields on a map that opens full screen, with its flying time and fuel, its legs a tap away,
  and opens in ForeFlight or copies its route.
- **Plan around airspace and wind.** Routes go around prohibited and restricted areas, MOAs and the
  Washington FRZ. Add your eastbound and westbound altitudes to avoid only the areas between them,
  and a departure to plan with the forecast wind. Start from any public-use airport in the US.
  Every figure is an estimate and a plan is a rough guide for choosing stamps: plan the flight
  itself with the chart supplement or other approved sources.
- **Fly with friends.** Add each pilot you fly with, and mark one as you. Plan only the fields
  none of you has yet, or every field any of you needs. Each stop shows whose passport it counts
  for.
- **Track your progress.** See where each pilot stands on Bronze, Silver and Gold: airports, four
  museums, the safety seminar and the fly-in.
- **Keep the passport.** Tap the circle beside an airport or museum to stamp it, then tap the
  stamp to change its date. Log all 66 airports and 9 museums with the date of each stamp, and see
  them all on a map. Undo a stamp, a date, a count, a scan, or a pilot you added, renamed or
  removed with the Undo button, or shake the device. An import can't be undone.
- **Scan your paper passport.** Photograph each open spread, and Cardinal reads the stamps and
  their handwritten dates on your device, then shows each box beside its photo to check. Add them
  as a new pilot, or merge them into or over a pilot already here, with every change shown first.
  Scanning needs an iPhone or iPad with Apple Intelligence turned on, and iOS 27 or later.
- **Back up.** Save your logbook as a `.cardinal` file to send, keep or import, or export every
  stamp to a CSV.
- **Sync.** Turn on iCloud sync to use your logbook on all your devices. It's off until you do.
- **Themes.** Pick from four themes, each with its own app icon, in light and dark.

## Privacy

Cardinal has no account, no server, no ads, no analytics and no tracking. Your logbook stays on
your device, or in your own iCloud if you turn on sync. Setting a departure and an altitude asks a
public weather service for the forecast wind; the request holds an area, altitudes and hours, and no
pilot or stamp. A scanned passport is read on your device, and its photos are not kept. Details are in
[PRIVACY.md](PRIVACY.md).

## About this project

I built Cardinal as a tool for my own flying, and wrote it with heavy use of AI coding
assistants. I share it in case it helps other pilots in the program.

If you find it useful:

- **Help cover the cost.** Keeping an app on the App Store has a yearly fee. Sponsor the project
  on [GitHub Sponsors](https://github.com/sponsors/syund), or use the optional tip jar in
  Settings. Neither unlocks anything.
- **Improve it.** Bug reports, fixes and ideas are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).
- **Get help.** See [SUPPORT.md](SUPPORT.md), or email cardinal@yund.io.

## Build and test

You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig   # set DEVELOPMENT_TEAM
xcodegen generate
open Cardinal.xcodeproj
```

```sh
(cd Packages/CardinalCore && swift test)                  # logic: levels, merge, backups, planner
xcodebuild -scheme Cardinal -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO test                            # the app
```

- `App/` holds the SwiftUI app. `Screens/` has one file per tab or sheet, `Components/` the
  shared views, `Map/` the stamp map, `Theme/` palettes and icons, and `Store/` the logbook file
  and backups.
- `Packages/CardinalCore/` holds the logic, tested on the Mac: catalog, logbook and merge,
  levels, planner, import and the backup format.
- `Tests/` and `UITests/` hold the app tests. `Tools/` has the catalog and contrast checks, CI
  helpers and the reproducible build.
- [.agents/](.agents/) explains the decisions behind the code and lists the commands for
  everything else, for people and coding agents alike.

## Check a release

The App Store build is the app CI builds for the release commit, signed by Apple's tools. CI
publishes that app with its manifest, which lists every file in the app with its SHA-256. The
App Store build differs from it only in the signature. To check it, build the same commit with
the same Xcode and macOS build. You can run the workflow in a fork or use a Mac that has both.
Then compare your app with CI's:

```sh
Tools/reproduce.sh /tmp/cardinal-check
Tools/app_manifest.py --compare /tmp/cardinal-check/Cardinal.app Cardinal.app   # CI's app
```

Every file must match exactly, except that the app icons, which Xcode renders from Icon
Composer files on the Mac that builds, may differ by up to 2 levels of 255 in some pixels.
`Tools/reproduce.sh` names the Xcode it needs, and the CI log names the runner's macOS.
`Tools/app_manifest.py` describes the few things a manifest leaves out.

## License

Cardinal is licensed under the [Mozilla Public License 2.0 with the Commons Clause](LICENSE);
[NOTICE.md](NOTICE.md) summarizes it. You may use, copy, change and share it. If you
distribute it or part of it, the source of the files you used or changed must be available
under the same terms. You may not sell it or a product built from it. Because of that
condition, this is a source-available license, not an OSI-approved open source one.

Airport and airspace data comes from the FAA and is in the public domain. Forecast winds come from
Open-Meteo.com (CC BY 4.0). NOTICE.md has the details.
