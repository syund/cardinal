# Cardinal

An iPhone and iPad app for pilots flying the Virginia Aviation Ambassadors Program. It keeps
your passport stamps, shows how close you are to Bronze, Silver and Gold, and suggests trips
to the fields you still need, for you alone or for a group flying together.

<p align="center">
  <img src="docs/images/passport.png" width="250" alt="Passport: 33 of 66 airports stamped, Bronze reached, and the airports of Northern Virginia with their stamp dates">
  <img src="docs/images/trips.png" width="250" alt="Trips, in the Blue Ridge Dusk theme: an overnight tour from Brookneal of 5 flying days, 32 stops and 1,076 nm">
  <img src="docs/images/settings.png" width="250" alt="Settings: the theme, and an app icon for each of the four themes">
</p>

Cardinal is not affiliated with or endorsed by the Virginia Department of Aviation. Your
printed passport is the program's record, and Cardinal is not a flight planning tool.

## What it does

- **Passport.** All 66 airports and 9 museums, the safety seminar and the fly-in, with the
  date of each stamp.
- **Progress.** Bronze, Silver and Gold for each pilot, and a map of every airport and museum,
  stamped or not.
- **Crew.** Up to 16 pilots on one device, with one marked as you.
- **Trips.** Day loops from your home field, or an overnight tour split into days. Pick who's
  flying, and the trip covers the fields each of them still needs. Each day opens in
  ForeFlight or copies its route.
- **Backups.** `.cardinal` files you can send, save and import, and a CSV of every stamp.
- **Sync.** Optional iCloud sync between your devices, off until you turn it on.
- **Themes.** Four themes, each with a matching app icon, in light and dark.

## Privacy

No account, no server, no ads, no analytics and no tracking. Your logbook stays on your
device, or in your own iCloud if you turn on sync. Details are in [PRIVACY.md](PRIVACY.md).

## About this project

I built Cardinal as a tool for my own flying, and wrote it with heavy use of AI coding
assistants. It is shared in case it helps other pilots in the program.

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

- `App/`: the SwiftUI app. `Screens/` has one file per tab or sheet, `Components/` the shared
  views, `Map/` the stamp map, `Theme/` palettes and icons, `Store/` the logbook file and backups.
- `Packages/CardinalCore/`: the logic, tested on the Mac: catalog, logbook and merge, levels,
  planner, import and the backup format.
- `Tests/` and `UITests/`: app tests. `Tools/`: the catalog and contrast checks, CI helpers and
  the reproducible build.
- [.agents/](.agents/): the decisions behind the code and the commands for everything else,
  written for people and coding agents alike.

## Check a release

The App Store build is the app CI builds for the release commit, signed by Apple's tools. CI
publishes that app with its manifest, a list of every file in the app with its SHA-256; the
signature is the only difference. To check it, build the same commit with the same Xcode and
macOS build, either by running the workflow in a fork or on a Mac that has them, and compare
your app with CI's:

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

Airport data comes from the FAA and is in the public domain; see NOTICE.md.
