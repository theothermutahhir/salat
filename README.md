# Salat with ADHD

A prayer tracker for iPhone, iPad and Apple Watch, built for people who lose track of time. The day is drawn to scale: each prayer window is as tall as it is long, and a marker shows the present, so you can see how much room is left. One card says which prayer is open, how long remains, and has one button to mark it done.

- **Prayer times** for a city you choose, with six calculation methods (including Jaʿfari and Tehran), Standard or Hanafi Asr, high-latitude rules and three Isha cutoffs.
- **Reminders** when a window starts and when it is about to end, each switched on separately.
- **Checkmarks, streaks and the Prayer Tower.** Five prayers make a streak day. Every prayer adds a brick to a tower that climbs past real landmarks.
- **Family and friends.** Start a circle, send the link, and see each other's checkmarks and streaks for the day.
- **Ayah of the day**, in Arabic and English.
- **Widgets** for the Home Screen, and an Apple Watch app that shows the day and marks prayers done.

## How it is put together

- `core/` is the prayer-time and reminder calculation, written in [Odin](https://odin-lang.org) behind a small C interface (`core/salat.h`). It is linked into the iPhone and iPad app.
- `ios/Shared` is Swift used by every target: the model, the stored state and the theme.
- `ios/Salat` is the iPhone and iPad app, `ios/Widget` the widgets, `ios/Watch` the Watch app.
- The Xcode project is generated from `ios/project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

Settings, checkmarks and the computed schedule are kept on the device and mirrored through iCloud key-value storage, which is how they reach your other devices and the Watch. The Watch and the widgets show a schedule the app computed for the next two weeks, so open the app now and then.

A circle is one shared iCloud (CloudKit) zone owned by the person who made it. Each member writes a single record there: the name they chose, today's five checkmarks, their streak and their brick total. There is no server other than iCloud.

## Build and run

On a Mac with Xcode 16 or later:

```sh
brew install odin xcodegen
cd ios && xcodegen && open Salat.xcodeproj
```

Pick the Salat scheme and a simulator. For a device, set your team and your own bundle id (`SALAT_BUNDLE_ID` in `ios/project.yml`); the App Group and iCloud container names follow from it.

On Linux, `./scripts/test-linux.sh` tests the Odin core and its C interface. It needs Odin and a C compiler.

## TestFlight from GitHub Actions

1. In App Store Connect, create an API key with the Admin role (Users and Access, Integrations), and choose a bundle id you own, such as `com.example.salat`.
2. From a checkout, with the GitHub CLI signed in, run `scripts/signing-setup.sh AuthKey_XXXX.p8 KEY_ID ISSUER_ID TEAM_ID BUNDLE_ID`. It makes one distribution certificate and stores it with the key as secrets of the repository's `testflight` environment. Every build reuses that certificate.
3. Run the **testflight** workflow once with **register** ticked and **upload** unticked. Xcode registers the App IDs, the App Group and the iCloud container, and the run checks that the app signs.
4. In App Store Connect, create the app record and pick the bundle id that step 3 registered.
5. Run the **testflight** workflow again with the defaults. The build appears in TestFlight.
6. Circles need the CloudKit schema in the production environment: in the CloudKit Console, open the container, import `ios/cloudkit-schema.ckdb` into Development, then choose Deploy Schema Changes.

The **ci** workflow builds the app for the simulator on every push, and **iOS simulator preview** uploads a screenshot and the simulator app.

## Credits

- Prayer time conventions follow [PrayTimes](https://praytimes.org/docs/methods).
- Quran text: [Tanzil Project](https://tanzil.net), Uthmani text, CC BY 3.0.
- English translation by Talal Itani, [ClearQuran.com](https://clearquran.com), CC BY-ND 4.0.
- Landmark photos are CC0 or public domain; see [the list](ios/Tower/Tower.xcassets/TowerLandmarks.dataset/landmarks.json).
