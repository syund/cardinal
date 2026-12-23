# Privacy

Last updated: 2026-12-22

Cardinal keeps your logbook on your device. It has no server, no account, no analytics, no
advertising, no tracking and no third-party code. The developer collects no data about you.
Your logbook never leaves the device unless you send it.

- **What it stores.** Pilot names, the airports and museums you stamp with their dates, and your
  trip-planner settings. They live in one file in the app's private storage. Beside it Cardinal
  keeps this device's choices, such as the theme, the units and your departure time, and copies of
  its trip map pictures and the last wind forecast, which iOS can clear. Three more files can hold
  parts of your logbook: a copy of what iCloud sync last exchanged, if you have used sync, a
  logbook file Cardinal could not read and set aside, and the last backup you sent, which iOS can
  clear.
- **Where it goes.** Nowhere, unless you send it or turn on iCloud sync below. iOS may include the
  file and the choices in your own iCloud or computer backup of the device. Exporting a backup or
  CSV sends the file only where you choose in the share sheet.
- **iCloud sync, only if you turn it on.** The *Sync pilots and stamps* switch in Settings is off
  by default and set separately on each device. It stores your pilots (names, stamps with their
  dates, seminar and fly-in counts) and your trip-planner settings in Cardinal's private area of
  your own iCloud. Only your Apple Account can read this data. We run no server and cannot see it.
  Turning the switch off stops syncing on that device and leaves what is already in iCloud. If you
  sign out of iCloud or sign in with another Apple Account, the switch turns off. Your pilots and
  stamps stay on the device, and what had synced stays in the first iCloud account. They go to
  another account only if you turn the switch on again.
- **Forecast winds, only if you ask for them.** When you set a departure and a cruising altitude
  on the Trips tab, Cardinal asks Open-Meteo (open-meteo.com) for NOAA's forecast wind. The request
  holds a grid of points, each on a whole degree of latitude and longitude, that covers your trip's
  area, the altitudes around yours, and the hours from your departure to the end of the forecast. It
  holds no name, no pilot, no stamp and no device identifier. It says that it comes from Cardinal,
  and which version. Open-Meteo and the network between us see your device's IP address, as any
  website does, and Open-Meteo keeps its server logs for 90 days. Cardinal keeps the answer on the
  device and uses it for three hours. It asks again when that has passed, or when you change the
  trip to a place, altitude or time the answer doesn't cover. When a request fails, it waits 15
  minutes before asking again, unless you tap Try Again or reopen Cardinal. With no departure, it asks for nothing.
- **What it asks for.** The camera, only when you scan a paper passport. Cardinal reads the
  photos on the device with Apple's text recognition and Apple Intelligence's on-device model
  (never Private Cloud Compute), keeps the stamps you choose and discards
  the photos. Photos you pick from your library are read the same way; Cardinal sees only the
  ones you pick. Nothing from a scan leaves the device. Cardinal does not read your location.
- **Apple services.** The maps are Apple Maps, which downloads map images from Apple for the areas
  Cardinal shows. The tip jar asks the App Store for its prices. iCloud sync uses Apple's CloudKit.
  Apple's privacy policy covers these. Cardinal sends none of them your logbook, except iCloud
  sync when you turn it on.
- **ForeFlight.** "ForeFlight" on a trip day opens a link to the ForeFlight app with the route.
  Cardinal sends ForeFlight nothing else.
- **Tips.** The optional tip jar in Settings is a normal App Store purchase. Apple processes the
  payment and Cardinal receives nothing, not even whether you tipped. Tips unlock nothing.

## Keeping and deleting your data

Your logbook stays on the device until you remove pilots in Cardinal or delete the app. Deleting
the app deletes the logbook from that device, but not from iCloud, your device backups, or
backup files you exported.

To delete Cardinal's iCloud data, open the iOS Settings app, tap your name, then iCloud, Manage
Storage (or Storage), Cardinal, and delete the data. Cardinal on your other devices then stops
syncing and keeps its own copy.

## Contact

Questions about privacy: privacy@yund.io. If this policy changes, the new version is published
here with a new date.
