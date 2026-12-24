# Changelog

All notable changes to Cardinal are listed here, newest first. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the version numbers follow
[Semantic Versioning](https://semver.org/). Each section becomes the notes of the release page
for that version, so write it for the people who install the app.

## [1.1.0] - 2026-12-24

### Added

- Scan your paper passport. On Crew, tap Scan a Paper Passport, photograph each open spread or
  pick photos, and Cardinal reads the stamps and their handwritten dates on your device. Each box
  shows beside its photo, with the dates to check marked, before you add the stamps as a new pilot
  or to one you have. Needs Apple Intelligence and iOS 27 or later.
- Plan around airspace. Routes keep 5 nautical miles from avoided areas where they can, and a leg
  that cannot says how close it passes. "Avoid restricted areas" and "Avoid MOAs" are separate
  switches on Trips, both on to start. Prohibited areas are always avoided, and so is the
  Washington FRZ unless a leg starts or ends inside it.
- Cruising altitudes, one for eastbound legs and one for westbound. Leave both blank to avoid
  areas at all altitudes, or enter them to avoid only the areas between the two.
- Each leg that bends around an area names it and lists its waypoints, which the ForeFlight and Copy
  buttons include in the route. A leg to or from a field under an avoided area, such as KBKT under
  a MOA, names the area and the height to stay below. A leg with no way around an area says so, on
  the day as well as on the leg.
- Each leg says where it leaves, enters or crosses the Washington SFRA and FRZ. Plans fly through
  the SFRA; only the FRZ is avoided.
- Start a trip from any public-use airport in the US, found by its code, name or city. A field
  outside the program earns no stamp and is never a stop. Pilots based at College Park or Potomac
  Airfield leave the FRZ by their field's sector and come back by its arrival route: Freeway for
  College Park, Maryland Airport for Potomac Airfield.
- Forecast winds. Set a departure and your cruising altitudes, and each day shows its wind and each
  leg its headwind or tailwind and its time. The forecast reaches three days ahead; a day beyond it
  is planned with no wind and says so.
- Undo a stamp, a removed stamp, a changed date, a new, renamed or removed pilot, a scanned
  passport, or a seminar or fly-in count. Use the Undo button at the top of Passport and Crew,
  or shake the device. Each names what it takes back, such as "Undo Stamp KJYO".
- Units in Settings: nautical or statute miles or kilometers, knots, mph or km/h, US gallons or
  liters, and feet or meters. They start as the FAA's, are kept on each device, and are not in
  backups.

### Changed

- Airports and museums share the Passport tab. Its card shows everything a level needs, with the
  safety seminar and fly-in counted there. Switch between Airports and Museums below it. A search
  finds both.
- Each day in a Trips plan shows its airports and museums on a map, with its route, the Virginia
  airspace the plan avoids, the Washington SFRA, and the ForeFlight and Copy buttons. Tap the map to
  open it full screen. Its legs open with Show legs.
- Only the circle beside an airport or museum stamps it, so brushing a row by accident stamps
  nothing. Tapping the rest of a row opens the date of a stamp you have, or shows the place on the
  map where the map is beside or above the list.
- Before an import changes a pilot, it lists the stamps and counts it would remove and the dates it
  would change.
- To say which pilot is you, open the pilot's menu on Crew and choose This Is Me. The "Me" badge
  stays beside your name.
- The notice at first launch covers winds, airspace, NOTAMs and TFRs, and shows once more after this
  update. Its button comes after the last point. The notice is also in About, with the date of the
  FAA airspace data.
- The date sheet opens just tall enough for its contents, drags up to full height, and uses the
  theme's card color.
- Warnings and errors have their own colors in every theme, with a stronger set for Increase
  Contrast.
- Button, menu and alert titles use title case.
- At the largest text sizes, the trip number fields, the tip buttons and the seminar and fly-in
  counters stack, so values and prices are not cut off.
- With VoiceOver, the level progress says which levels and requirements are done, and each row in
  the passport has a Stamp action.

### Fixed

- When a backup needs a newer version of Cardinal, Cardinal asks you to update instead of calling the
  backup damaged.
- When a backup or CSV can't be saved to Files, Cardinal says so and why.
- Two devices that sync and each remove a different pilot keep a pilot between them.
- Pilots stay in iCloud when one device can't read or save its logbook.
- Stamps that arrive from iCloud while an import is open are kept.
- On an iPad or an unfolded iPhone Duo, titles, search fields and the map stay still as you scroll,
  and the two columns on Trips and their scroll bars stay level.
- Screen titles, search fields and buttons at the top stay readable after your device switches
  between light and dark mode.

## [1.0.1] - 2026-12-13

### Changed

- Add as many pilots as you fly with.
- The Sectional theme's header now looks like a real chart, with terrain, a finer grid and
  airspace rings.

### Fixed

- Backups sent through Signal or other messengers keep their `.cardinal` name, and Cardinal shows
  up when you share them.
- You can import a backup that a messenger renamed to `.json`.

## [1.0.0] - 2026-12-06

### Added

- A passport of 66 Virginia airports and 9 museums, with the date of each stamp, and the safety
  seminar and fly-in.
- Bronze, Silver and Gold progress for each pilot.
- Up to sixteen pilots on one device, with one marked as you.
- A map of every airport and museum, stamped or not.
- A trip builder that plans day loops from home or an overnight tour split into days. Each day
  opens in ForeFlight, when it is installed, or copies its route.
- Backups as `.cardinal` files that you send, save, and import. Tapping one in Files, Mail or
  Messages opens it in Cardinal. When a pilot in the backup is already on the device, you choose
  to merge (keep your stamps and add the backup's) or overwrite (make the pilot match the
  backup). Importing never removes a pilot you have.
- A CSV of every stamp, for Numbers or Excel.
- Four themes, each with a matching app icon, that can follow light and dark mode. With Increase
  Contrast on, every theme uses stronger text, outline and divider colors.
- Optional iCloud sync of pilots and stamps, off by default and set on each device. A pilot you
  remove on one device is removed everywhere. A new device that turns on sync joins your
  logbook without adding an empty pilot to it.
- Signing out of iCloud, or signing in with another Apple Account, turns sync off and keeps your
  pilots and stamps on the device. They sync with another account only when you turn sync on.
- An optional tip jar in Settings. Tips are handled by Apple and unlock nothing.
- About Cardinal, with the privacy policy, help and feedback, the source code, and the version and
  build number.
