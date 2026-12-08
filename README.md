# Salat for ADHD

Salat for ADHD is a SwiftUI app for iOS 17 and later. Choose a city to see today's five prayer windows, the next prayer, and its countdown. Settings cover calculation methods, including Jaʿfari and Tehran, the Asr convention, high-latitude adjustments, and the Isha cutoff.

Preferences are saved on the iPhone. The suggested cities work offline. Searching other cities uses Apple's geocoder. Once a city is saved, the Odin core calculates the schedule on the device.

Start and end reminders are independently configurable. An end reminder can fire at the cutoff or a few minutes before it. The app queues up to 60 reminders, about six days when both alerts are on. iOS delivers queued reminders while the app is closed. Open Salat to refill the queue. The Reminders section shows the last scheduled date.

## Test on Linux

Run `./scripts/test-linux.sh` with Odin and a C compiler installed. This tests the same Odin calculations and reminder planner shipped on iPhone, then exercises the public interface used by Swift.

## Run on iPhone

On a Mac with Xcode 15 or later and a recent Odin compiler, open `ios/Salat.xcodeproj`. Select the Salat scheme, choose a simulator, and run. For a physical iPhone, select your signing team in the Salat target. The build locates Odin through `PATH`, including the standard Homebrew locations, and compiles the core for the selected destination.

The project was checked with Odin `dev-2026-09:a2fb372b7`. The core cross-compiles on Linux for iPhone and both simulator architectures. City lookup, permission prompts, and notification delivery require iOS to test end to end.

Calculation conventions follow [PrayTimes](https://praytimes.org/docs/methods). Where a solar boundary is unavailable under the selected rule, the schedule shows a dash and skips that alert.

## Preview from GitHub Actions

Run the **iOS simulator preview** workflow from the repository's Actions tab. It builds Salat on an Apple Silicon runner, launches it on an iPhone 16 simulator, and uploads a screenshot and the simulator app as the `salat-ios-preview` artifact. The app archive inside the artifact can be uploaded to Appetize for an interactive browser session.

## Interactive Linux preview

Run `python preview/serve.py` and open [localhost:8765](http://127.0.0.1:8765). The browser prototype uses the Odin core for prayer times and saves test settings in browser storage. City selection uses four sample cities. The SwiftUI screens, live geocoding, and notification delivery run on iOS.

## Completion and Prayer Tower

Tap any prayer on the daily schedule to mark it done or undo it. A streak counts consecutive days with all five checked. Today's incomplete checklist leaves yesterday's streak intact until local midnight. Each checkmark adds one brick to the lifetime Prayer Tower. The landmark thresholds are illustrative milestones.

Add the **Prayer Tower** widget from the iPhone's Home Screen widget gallery after opening the app. It shows today's count, the lifetime total, and the current and next landmarks. For a signed device build, the app and widget targets must use the same signing team and App Group. The sample group ID is `group.dev.salat.app`.

The landmark photos are bundled under CC0 or public-domain terms. See the [photo credits and sources](ios/Salat/Assets.xcassets/TowerLandmarks.dataset/landmarks.json).
