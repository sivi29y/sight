# Sight

A free 20-20-20 eye break reminder. After 20 minutes of **real screen time**, it asks you to look about 6 metres away for 20 seconds. Looking away on your own counts as a break, so you aren't nagged.

This repository holds the Mac menu bar app. The iPhone app comes next.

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

## Layout

- `Sources/SightCore`: the platform-free timer rules (`BreakClock`, `WorkHours`, `SightSettings`), shared with the future iPhone app.
- `Tests/SightCoreTests`: unit tests, run with `swift test`.
- `Sources/SightMac`: the menu bar app (system signals, overlay, settings).
- `scripts/build-app.sh`: bundles and ad-hoc signs `Sight.app`.

## Not done yet

- **Screen-sharing detection**: macOS has no public API for it. Calls are caught through the camera and microphone.
- **iCloud sync** of settings, last break time and "Mac is active": this needs an Xcode project with your developer team and the iCloud capability. It comes with the iPhone app.
- **iPhone app**, signed and notarized releases, Focus filter.

## Licence

MIT. See [LICENSE](LICENSE).
