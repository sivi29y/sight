# Sight

A free 20-20-20 eye break reminder. After 20 minutes of **real screen time**, it asks you to look about 6 metres away for 20 seconds. Looking away on your own counts as a break, so you aren't nagged.

This repository holds the Mac menu bar app and the iPhone app.

## Mac app

- A menu bar countdown (for example `14m`), with Take a Break Now, Pause for 1 Hour, Pause Until Tomorrow, Skip Next Break and Settings.
- It counts only active time, using how long since your last keyboard or mouse input.
- 20 seconds or more with no input counts as a break. So do locking the screen, the display going to sleep and the Mac going to sleep.
- Video that keeps the display awake still counts as screen time.
- A due break waits while the camera or microphone is in use (a call) or while video plays fullscreen.
- The break is a dimmed, blurred overlay on every display with a 20-second countdown and a Skip button. The overlay never takes keyboard focus, so typing still reaches your app. A skipped break comes back after 2 minutes. A gentle sound plays when the break ends.
- Work hours default to Sunday to Thursday, 09:00–18:00. You can change them in Settings.
- It opens at login once installed in an Applications folder. You can turn this off in Settings.

## Try it

Requires macOS 13 or later and Xcode command line tools.

```sh
scripts/build-app.sh --install   # builds, copies to ~/Applications, opens it
```

Or run `scripts/build-app.sh` and open `build/Sight.app`. To test quickly, set the break interval to 1 minute in Settings, or use **Take a Break Now**.

Debug log of each tick (idle, call, video, phase):

```sh
defaults write com.tripletwenty.sight.mac debugLog -bool true
log stream --predicate 'process == "Sight"' | grep "Sight tick"
```

## iPhone app

- A Start and Stop button. Work hours and break settings are the same as on the Mac.
- Two alerts per cycle: "Look about 6 m away" at 20 minutes, then "Break over" when the break ends. They're planned ahead as local notifications, so they fire with Sight closed. When your phone is locked, they reach your Apple Watch.
- iOS keeps at most 64 waiting notifications, so Sight plans about 10 hours ahead. It tops up whenever you open it and when iOS gives it background time.
- While Sight is open, a break shows the same soft overlay as on the Mac, with a countdown and Skip.
- "I just took a break" restarts the 20 minutes from now.

### Try it in the simulator

Open `iOS/Sight.xcodeproj` in Xcode, pick an iPhone simulator and press Run. Tap Start and allow notifications. To see a break quickly, set the interval to 1 minute and turn off work hours.

Debug launch arguments (Edit Scheme › Run › Arguments): `-demoStart` starts reminders at launch, and `-demoOverlay` shows the break screen at once.

### On your iPhone

In Xcode, choose the Sight target › Signing & Capabilities, select your team, then run on your phone. The bundle ID `com.tripletwenty.sight.ios` can be changed there.

## Layout

- `Sources/SightCore`: the shared rules. `BreakClock` is the Mac's active-time clock. `ReminderPlanner` makes the iPhone's schedule. `WorkHours`, `SightSettings` and `SharedBreakState` (the slot for iCloud sync) are shared by both.
- `Tests/SightCoreTests`: unit tests, run with `swift test`.
- `Sources/SightMac`: the menu bar app (system signals, overlay, settings).
- `scripts/build-app.sh`: bundles and ad-hoc signs the Mac `Sight.app`.
- `iOS/`: the iPhone app's Xcode project. It uses SightCore from this package.

## Not done yet

- **Screen-sharing detection**: macOS has no public API for it. Calls are caught through the camera and microphone.
- **iCloud sync** of settings, last break time and "Mac is active": this needs your developer team and the iCloud capability on both apps. `SharedBreakState` and the iPhone's "quiet while the Mac is active" planning are ready for it.
- **Time-sensitive alerts** on iPhone (they break through Focus): this needs a signed entitlement.
- Signed and notarized Mac releases, Focus filter, Live Activity.

## Licence

MIT. See [LICENSE](LICENSE).
