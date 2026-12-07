# Workflows

- Core tests: `cd Packages/CardinalCore && swift test`
- App tests: `xcodegen generate && xcodebuild -scheme Cardinal -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO test`
- Format: `swift format format -i -r App Tests UITests Packages/CardinalCore` (settings in `.swift-format`); CI runs `swift format lint --strict`.
- Palette contrast (run after any color change): `Tools/check_contrast.py`
- Launch arguments (UserDefaults): `-uiTesting YES` (a fresh logbook each launch), `-demoData YES`, `-demoICloud YES` (Debug),
  `-appearanceMode single -theme blueRidgeDusk`, `-initialTab trips`
- Map dot check (Debug): launch with `-mapAudit YES` (optionally `-mapAuditOnly KFYJ,8W2 -mapAuditMeters 900`);
  it writes `tmp/map-audit.png` in the app container, every dot over satellite imagery. Display-only
  nudges live in `MapOffsets` (`App/Map/StampMap.swift`); planning keeps the FAA positions.
- Icons: every icon, the default `App/AppIcon.icon` and each `App/AppIcon-*.icon` alternate, is a
  layered Icon Composer file (iOS 26 glass in light, dark, tinted and clear; Xcode flattens it for
  older iOS). Preview one with `ictool` from Icon Composer (`.../Icon Composer.app/Contents/Executables/ictool App/AppIcon.icon
  --export-image --platform iOS --rendition Dark ...`).
- CI: `.github/workflows/ci.yml`. Run the tests on your Mac before pushing; CI minutes are limited. Tests run on each iOS version Apple still updates: iOS 27 on `xcode-27`, and once the repository is public, iOS 26 on `macos-26` and iOS 18 on `macos-15` (`Tools/ci.sh simulator 18.6` picks a simulator by version). Each job builds the app for testing once and runs the app unit tests from that build; pushes to main also run the UI tests from it. The iOS 27 job also runs the format lint, the package tests and the theme contrast check. Pushes to main also build the release app on `xcode-27`. Each job boots its simulator after the checks, while the app builds; each stops the simulated iPhone's first-boot background jobs (posters, widgets, search, Siri, Health and the like), which otherwise swamp the 3-core runner for the rest of the job (`Tools/ci.sh boot` and `quiet`; the local tests boot the same way). A change to Markdown, `docs/` or `.agents/` alone runs no CI.
- Test plan: `Cardinal.xctestplan` runs the app tests in random order with code coverage of the app. Unit tests run in an empty test host (`TestHost` in `App/CardinalApp.swift`), not the real app, and each test gets its own settings storage and temporary folder (`Tests/TestSupport.swift`); no test uses `UserDefaults.standard`. New unit tests use Swift Testing.
- UI tests check that screens are wired up, one journey per test with as few launches as it needs. Rules belong in the unit and package tests. In UI-test mode the app runs without animations. See `UITests/UITestSupport.swift`.
- Older iOS: the app supports iOS 18 and later. Before a release, run the app tests on the iOS versions CI uses: iOS 27, 26.5 and 18.6. Add a missing simulator in Xcode > Settings > Components; `xcodebuild -downloadPlatform` refuses iOS 18.
- Reproducible release build: `Tools/reproduce.sh OUT` builds the committed source unsigned with Xcode 27.2 and writes `OUT/manifest.txt`, the SHA-256 of each file. On the same macOS build as CI's runner, `Tools/app_manifest.py --compare OUT/Cardinal.app CI.app` finds it the same app as CI's, and the App Store build is CI's app, signed. `Tools/app_manifest.py` says what a manifest leaves out: the signature, and names, a timestamp and a table order that Apple's asset compiler randomizes. The app icons, rendered from Icon Composer files during the build, can come out up to 2 levels apart in some pixels, even within one CI build, so `--compare` checks them by pixels.

