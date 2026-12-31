# Sight

A free 20-20-20 eye break reminder. After 20 minutes of **real screen time**, it asks you to look about 6 metres away for 20 seconds. Looking away on your own counts as a break, so you aren't nagged.

<p align="center"><img src="docs/images/break.gif" width="720" alt="A break: the screen dims and blurs, a 20-second countdown runs, and the work underneath comes back"></p>

It's free, open source (MIT), and runs on Mac, Windows, Linux, iPhone with Apple Watch, and Android with Wear OS.

**Download 0.1.0:** [Mac](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-mac.dmg) · [Windows](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-windows-x64-setup.exe) · [Linux](#download) · [Android (APK)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-android.apk) · [Wear OS (APK)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-wearos.apk)

- **Counts real use.** On computers and Android, only time you're actually at the screen counts.
- **Stays out of the way.** On computers and Android, breaks pause or wait during calls. On computers they also pause for YouTube and audio or video editors.
- **Never takes your keyboard.** On computers and Android, typing keeps going to the app you were in, and you can always skip.
- **Already looked away?** On computers, choose **Restart Timer** and the 20 minutes start again.

## Does 20-20-20 work?

Probably a little, for eye strain, while you keep doing it. In a small study, eye strain and dry eye symptoms fell during two weeks of break reminders, and most of the gain faded within a week of stopping. Another study found no benefit from 20-second breaks, and we found none showing that the rule prevents nearsightedness.

**[Read the research and recommendations →](docs/EVIDENCE.md)**

## Download

These links download version 0.1.0 directly. All files, and any newer version, are on the [latest release page](https://github.com/sivi29y/sight/releases/latest), under **Assets**.

| For | File |
|---|---|
| Mac (macOS 13 or later) | [Mac app (.dmg)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-mac.dmg): open it and drag Sight to Applications. Or `brew install sivi29y/sight/sight` |
| Windows 10 and 11 | [Installer (.exe)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-windows-x64-setup.exe), or the [portable .zip](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-windows-x64-portable.zip) |
| Ubuntu, Debian, Mint | .deb for [x64](https://github.com/sivi29y/sight/releases/download/v0.1.0/sight_0.1.0_amd64.deb) or [ARM](https://github.com/sivi29y/sight/releases/download/v0.1.0/sight_0.1.0_arm64.deb) |
| Other Linux | AppImage for [x64](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-linux-x64.AppImage) or [ARM](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-linux-arm64.AppImage): make it executable, then run it |
| Android 8 or later | [Android app (.apk)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-android.apk) |
| Wear OS 3 or later | [Watch app (.apk)](https://github.com/sivi29y/sight/releases/download/v0.1.0/Sight-0.1.0-wearos.apk) (optional) |
| iPhone and Apple Watch | No download yet: [build it with Xcode](#on-your-iphone) |

The Mac app is signed and notarized by Apple. The Windows files aren't code-signed yet, so SmartScreen warns on first run: choose **More info → Run anyway**. The Linux app is the least tested so far; [see what's been checked](#linux-app).

## Screenshots

| Mac menu | Mac settings |
|---|---|
| <img src="docs/images/mac-menu.png" width="330" alt="Mac menu with Take a Break Now, Restart Timer, Pause and Skip"> | <img src="docs/images/mac-settings.png" width="330" alt="Mac settings: break length, and what turns breaks off"> |

| iPhone | iPhone break |
|---|---|
| <img src="docs/images/iphone.png" width="240" alt="iPhone app showing the next break time"> | <img src="docs/images/iphone-break.png" width="240" alt="iPhone break screen with a countdown"> |

| Windows and Linux tray menu | Linux settings | Linux break |
|---|---|---|
| <img src="docs/images/tray-menu.png" width="260" alt="Tray menu with Restart timer"> | <img src="docs/images/linux-settings.png" width="220" alt="Linux settings"> | <img src="docs/images/linux-break.png" width="330" alt="Linux break screen"> |

<sub>How these were made: the iPhone pictures come from the simulator, and the settings and Linux break screens are drawn by the apps' own code. The two menus are illustrations with the apps' real items. The animation is the Mac app's break screen over a made-up desktop, with the countdown sped up.</sub>

## Privacy

Sight has no account, no analytics and no server, and makes no network requests of its own.

- **Browser tabs (Mac):** to notice meetings and YouTube, Sight asks your browser for its tab addresses, and only if you allow it. They're checked on your Mac, never saved and never sent anywhere.
- **Window titles (Windows and Linux):** read on your computer for the same reason, and never sent anywhere.
- **Camera and microphone:** Sight only checks whether they're in use. It never listens or watches.
- **iCloud (Mac, iPhone and Watch):** two times are shared through your own iCloud: your last break, and when you were last at the Mac.

## Mac app

- A menu bar countdown (for example `14m`), with Take a Break Now, Restart Timer (for when you already looked away), Pause for 1 Hour, Pause Until Tomorrow, Skip Next Break and Settings.
- It counts only active time, using how long since your last keyboard or mouse input.
- Locking the screen, the display going to sleep or the Mac going to sleep for 20 seconds or more counts as a break. With the screen on, it takes 5 minutes with no keyboard or mouse input, so reading or thinking still counts as screen time.
- Video that keeps the display awake still counts as screen time.
- A due break waits while the camera or microphone is in use (a call) or while video plays fullscreen.
- **No breaks while an audio or video editor is open**: Logic Pro, Final Cut Pro, GarageBand, Ableton Live, Pro Tools, Cubase, Nuendo, Studio One, REAPER, Bitwig Studio, FL Studio, Reason and Digital Performer. You can edit the list in Settings. Nothing is counted while one is open, and the 20 minutes start fresh after it closes.
- **No breaks during video calls.** While the camera or microphone is on in Zoom, Teams, Webex, FaceTime, Slack, Discord, Skype, WhatsApp, Loom or Gather, or in a browser with a meeting open (Google Meet, Zoom, Teams, Webex, Whereby, Jitsi or a Slack huddle on the web), breaks pause and start fresh after the call. On macOS 14 and later Sight sees exactly which app is using the microphone. Other microphone use, like dictation, only makes a due break wait.
- **No breaks while YouTube plays.** Playing video keeps the display awake. macOS reports which app is doing that, and no permission is needed for this part. If it's a YouTube web app, Sight pauses. If it's a browser (Safari, Chrome, Arc, Brave, Edge, Vivaldi or Opera), Sight checks that a YouTube tab is the one showing in a window that isn't minimized, so a paused or background YouTube tab doesn't count. macOS asks once per browser to allow this; if you refuse, YouTube in that browser isn't detected. In Firefox, any video playing pauses breaks. YouTube audio with no video showing isn't detected.
- The break is a dimmed, blurred overlay on every display with a 20-second countdown and two buttons, Skip and Reset. The overlay never takes keyboard focus, so typing still reaches your app. A skipped break comes back after 2 minutes; Reset closes the break and starts the full 20 minutes again. A gentle sound plays when the break ends.
- Sight is on whenever the Mac is on. A work-hours limit (preset Sunday to Thursday, 09:00–18:00) is off by default. You can turn it on in Settings.
- It opens at login once installed in an Applications folder. You can turn this off in Settings.

## Try it

Requires macOS 13 or later and Xcode command line tools.

```sh
scripts/build-app.sh --install   # builds, copies to ~/Applications, opens it
```

Or run `scripts/build-app.sh` and open `build/Sight.app`. Set `TEAM_ID` to sign with your Apple Development certificate for that team; otherwise it signs ad hoc, which is fine on your own Mac. To test quickly, set the break interval to 1 minute in Settings, or use **Take a Break Now**.

Debug log of each tick (idle, call, video, phase):

```sh
defaults write com.tripletwenty.sight.mac debugLog -bool true
log stream --predicate 'process == "Sight"' | grep "Sight tick"
```

## iPhone app

- A Start and Stop button. Work hours and break settings are the same as on the Mac.
- One alert per cycle: "Look about 6 m away" every 20 minutes 20 seconds, as a single repeating local notification, so it fires with Sight closed. Each one replaces the one before, so only the latest is ever showing. When your phone is locked, it reaches your Apple Watch. With "Apple Watch" chosen, the Watch app books its own alert the same way.
- The cycle starts again whenever the schedule changes: Start, "I just took a break", a settings change, or a break or activity reported by the Mac. With work hours on, the alerts have to skip the evenings, so Sight books them one by one about 10 hours ahead (iOS keeps at most 64), with a "Break over" alert after each. Those can pile up until you open Sight.
- While Sight is open, a break shows the same soft overlay as on the Mac, with a countdown and Skip.
- "I just took a break" restarts the 20 minutes from now.

### Try it in the simulator

Open `iOS/Sight.xcodeproj` in Xcode, pick an iPhone simulator and press Run. Tap Start and allow notifications. To see a break quickly, set the interval to 1 minute and turn off work hours.

Debug launch arguments (Edit Scheme › Run › Arguments): `-demoStart` starts reminders at launch, and `-demoOverlay` shows the break screen at once.

### On your iPhone

The project uses automatic signing with no team set, so pick your own team in Xcode (target › Signing & Capabilities) the first time.

1. In Xcode › Settings › Accounts, make sure your Apple ID for that team is signed in.
2. Connect the iPhone (or pair it over Wi-Fi). On the phone, turn on Settings › Privacy & Security › Developer Mode if asked.
3. Open `iOS/Sight.xcodeproj`, choose your iPhone as the run destination and press Run. Xcode creates the certificate and profile for `com.tripletwenty.sight.ios` the first time.

The Mac and iPhone each keep their own break clock and share breaks through iCloud (see below).

## Apple Watch app

It comes inside the iPhone app. On the iPhone, **Remind me on** chooses where alerts come from:

- **iPhone** (default): alerts come from the iPhone. They reach the Watch when the phone is locked.
- **Apple Watch**: the Watch gives the alerts every 20 minutes, even while you're using the iPhone. Each one taps your wrist and shows in full when you raise it. The iPhone stays quiet. While Sight is open on the Watch, a break shows a full-screen countdown.

The iPhone and Watch keep the same schedule and settings over the direct Watch link (Bluetooth or Wi-Fi), with no iCloud. Start, Stop, "I just took a break" and the switch work from either one. If the Watch is unpaired or Sight is removed from it, the iPhone gives the alerts again.

## Mac ↔ iPhone and Watch sync (iCloud)

While you're active at the Mac, the iPhone and Watch stay quiet, because the Mac reminds you. Breaks you take on any of them restart the 20 minutes on the others. They share two times through iCloud's key-value store: "last break" and "at the Mac". That's a few hundred bytes, and Apple doesn't count it against your iCloud storage.

- **It needs your developer team.** Put it in `iOS/Local.xcconfig` (git ignores this file) as `DEVELOPMENT_TEAM = XXXXXXXXXX`. Then build the Mac app from Xcode with the **Sight (Mac)** scheme, and the iPhone app with **Sight**. The first Run from Xcode registers your Mac (or iPhone) with your team, which Apple needs before it signs apps with iCloud.
- **The iPhone catches up when it gets the chance:** when Sight opens, when iOS gives it background time, or while it's running. iOS doesn't let it listen all the time, so an alert can still come while you're at the Mac if Sight hasn't been open on the iPhone for a while. The Mac listens all the time, so it follows iPhone breaks as soon as iCloud delivers them.
- **The clocks count differently:** the Mac counts active screen time and waits for calls to end; the iPhone can only count minutes. So after the same break their next alerts can still differ.
- **`scripts/build-app.sh` still works, without sync.** The Mac app runs exactly as before; it just keeps its breaks to itself.

## Android app

- Counts only time the screen is on and unlocked. The screen off or locked for 20 seconds or more counts as a break.
- Shows the same soft break screen over any app, with the countdown and Skip. Typing still reaches the app underneath. If "display over other apps" isn't allowed, breaks come as notifications instead.
- A due break waits while you're on a call.
- Never vibrates. Plays a sound when a break ends, which can be switched off.
- With a Wear OS watch, taps your wrist instead (see below). "Tap my wrist" switches that off.
- A small ongoing "Sight is on" notification shows the time to the next break, with Break now and Pause 1 hour buttons. Android needs this notification to keep Sight running.
- Starts again after the phone restarts, if it was on.

### Try it

Open `android/` in Android Studio and press Run. Or, from `android/`:

```sh
./gradlew assembleDebug        # app/build/outputs/apk/debug/app-debug.apk
./gradlew testDebugUnitTest    # timer rule tests
```

Needs Android 8 or later. It's built for Android 16 (API 36). Its only library is Google's Wear OS link (`play-services-wearable`), used to reach the watch.

## Wear OS watch app

- When the phone's break starts, the phone tells the watch app directly, not through a phone notification, so it works even on watches that hold back phone notifications while the phone is in use.
- The watch taps twice, with no sound, and shows "Look about 6 m away". Tapping it opens a full-screen countdown. One short tap when the break is over.
- Do Not Disturb, Theater and Bedtime modes keep it quiet.
- The watch times the end of the break itself, so the end tap is on time even if Bluetooth is slow.
- "Try a break in 5 s" on the watch tests it without the phone.
- Needs Wear OS 3 or later, and the same app ID and signing key as the phone app (Wear OS only links matching apps).

Build it from `android/` with `./gradlew :wear:assembleDebug` (`wear/build/outputs/apk/debug/wear-debug.apk`), or choose the `wear` configuration in Android Studio with a Wear OS emulator or watch.


## Windows app

- A tray app. Right-click the tray icon for Take a Break Now, Restart Timer, Pause for 1 Hour, Pause Until Tomorrow, Skip Next Break, Settings and Quit. Hovering shows the time to the next break.
- Counts only active time, from how long since your last keyboard or mouse input. Locking the screen or sleep for 20 seconds or more counts as a break; with the screen on, it takes 5 minutes with no input.
- A due break waits while the camera or microphone is in use. It reads the same record as Windows' privacy indicator.
- **No breaks while an editor is open**: Ableton Live, FL Studio, REAPER, Cubase, Nuendo, Studio One, Pro Tools, Bitwig Studio, Reason, Premiere Pro or DaVinci Resolve. You can edit the list in Settings. It's matched against the start of the program's process name.
- **No breaks while YouTube is open**: a browser window (not minimized) whose current tab is YouTube, or the YouTube app. Browsers put the tab's title in the window title, so no permission is needed. This means a YouTube tab that's showing, playing or not.
- The break screen covers every display with a countdown, Skip and Reset (starts the full 20 minutes again), and never takes focus from your app. A gentle sound plays at the end.
- Starts at sign-in. You can turn this off in Settings, which are saved in `%APPDATA%\Sight\settings.json`.

### Build

From `windows/` (works on a Mac too; the app only runs on Windows):

```sh
dotnet test SightCore.Tests                       # timer rule tests
dotnet publish Sight -c Release -r win-x64 --self-contained \
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true \
  -p:EnableCompressionInSingleFile=true -o publish/win-x64
```

This gives one `Sight.exe` (about 50 MB, with .NET included) that runs on Windows 10 and 11. Use `-r win-arm64` for ARM PCs. It isn't code-signed, so Windows shows "Windows protected your PC" until it's signed or comes from the Microsoft Store.

## Linux app

A tray app with the same rules as the Mac and Windows apps. It's C# with Avalonia, built on the Windows app's `SightCore`, so the timer rules are the same code and the same tests.

- Counts active screen time from keyboard and mouse input. Locking the screen or sleep for 20 seconds or more counts as a break; with the screen on, it takes 5 minutes with no input.
- The break screen covers every display, with the countdown, Skip and Reset (starts the full 20 minutes again). Typing still reaches the app underneath.
- **No breaks while**:
  - an audio or video editor is open (Ardour, REAPER, Bitwig, DaVinci Resolve, Kdenlive, Shotcut, Audacity and more; you can edit the list);
  - a video call is live: the camera or microphone is on in Zoom, Teams, Webex, Slack, Discord, Skype, Signal, Telegram or WhatsApp, or in a meeting window (Google Meet, Zoom, Teams, Jitsi, Whereby, Webex);
  - YouTube is the window in front and video is playing.
- A due break waits while the camera or microphone is on, or while a fullscreen video plays.
- Tray menu: status, Take a break now, Restart timer, Pause for 1 hour, Pause until tomorrow, Skip next break, Settings, Quit. Starting Sight again (or `sight --settings`) opens Settings.
- Settings live in `~/.config/sight/settings.json`. Start at login is an entry in `~/.config/autostart`, on by default.

What it reads, and where each comes from:

| Signal | X11 | Wayland |
| --- | --- | --- |
| Time since last input | X server (XScreenSaver) | GNOME (Mutter) or KDE (`org.freedesktop.ScreenSaver`). Other compositors: unknown, so only locking counts as a break |
| Screen locked | logind, GNOME or freedesktop screensaver | same |
| Video keeping the screen awake | GNOME session manager or freedesktop power management | same |
| Camera in use | which programs have `/dev/video*` open | same |
| Microphone in use, and by whom | PulseAudio or PipeWire (`pactl`); else ALSA, without knowing who | same |
| Window titles (meetings, YouTube), fullscreen | yes | no: Wayland doesn't show them to other apps |

So on Wayland a meeting in a browser counts as a call only while the browser uses the camera, and the YouTube pause doesn't apply. Call apps work everywhere.

The tray icon needs a desktop that shows tray icons: KDE, Cinnamon, XFCE, MATE and Budgie do; GNOME needs the AppIndicator extension (Ubuntu has it on). Without one, Sight still runs and reminds you; open Settings with `sight --settings`.

### Build and install

```sh
cd linux
dotnet publish Sight -c Release -r linux-x64 --self-contained \
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true \
  -p:EnableCompressionInSingleFile=true -o publish/linux-x64
./install.sh publish/linux-x64
```

Use `-r linux-arm64` for ARM computers. This gives one `sight` program with .NET included; `install.sh` puts it in `~/.local/bin`, adds a menu entry and the icon. `uninstall.sh` removes it all, settings included. Building works on Linux, Mac or Windows; running needs `busctl` (systemd) and, for microphone details, `pactl`.

Debug: `SIGHT_DEBUG=1 sight` prints each tick (idle, lock, camera, microphone, pause reason, phase); `SIGHT_BREAK_AFTER=5 sight` shows a break after 5 seconds.

**Tested so far** (unit tests, plus the ARM build in a Debian container with a virtual X11 display and the Openbox window manager):
- The break screen covers the display, keeps keyboard focus on your app, closes after the countdown, and Skip works. A break comes due after the set screen time.
- X11: idle time from the X server, the front window's title, meeting and YouTube windows.
- GNOME's D-Bus interfaces (idle time, screen lock, video keeping the screen awake), against stand-in services as on Wayland.
- Calls through `pactl` (a stand-in): a Zoom app or a browser with a Meet window pauses breaks; voice typing or a level meter doesn't.
- An editor being open, a second launch opening Settings, and Settings on a short screen.

**Not yet tested**: a real GNOME or KDE desktop, KDE's interfaces, the tray icon, logind's lock flag, a real camera and microphone, multiple displays, x64 machines, and sound.

## Releases

`.github/workflows/release.yml` builds the downloads. Push a version tag (`git tag v0.2.0 && git push origin v0.2.0`) and it makes a **draft** release with all the files attached. Nothing is public until someone presses Publish on the release page. Running it by hand from the Actions tab builds the same files as artifacts only.

| Platform | Files |
|---|---|
| Windows | `Sight-<v>-windows-x64-setup.exe`: an Inno Setup installer (`windows/installer/Sight.iss`), for the current user only, no admin needed. Plus a portable `.zip` |
| Linux | `.deb` and `.AppImage` for x64 and arm64, plus a `.tar.gz` for `install.sh` (`linux/packaging/package.sh`) |
| All | `SHA256SUMS.txt` |

Each run tests the timer rules, starts the x64 AppImage on a virtual display to check that a break shows, and installs the `.deb`.

The Windows files aren't code-signed, so SmartScreen warns on first run. The Mac DMG and the Android APKs are built on this Mac, not by the workflow, and attached to the draft by hand: the Mac app is archived and notarized with Xcode (Developer ID), and the APKs are signed with a key kept outside the repo.

After publishing, update the version in this README's download links (the line at the top and the Download table).

### Homebrew (Mac)

`packaging/homebrew/sight.rb` is the cask, published in the tap repo `sivi29y/homebrew-sight`. After a release's Mac DMG is attached, run `scripts/update-cask.sh <version>` to point the cask at it and push it to the tap. People install with `brew install sivi29y/sight/sight`.

## Layout

- `Sources/SightCore`: the shared rules. `BreakClock` is the Mac's active-time clock. `ReminderPlanner` makes the iPhone's schedule. `WorkHours` and `SightSettings` are shared by both. Each device keeps its own clock.
- `Tests/SightCoreTests`: unit tests, run with `swift test`.
- `Sources/SightMac`: the menu bar app (system signals, overlay, settings).
- `scripts/build-app.sh`: bundles and ad-hoc signs the Mac `Sight.app`.
- `iOS/`: the Xcode project for the iPhone app (`Sight/`) and the Watch app (`SightWatch/`). Both use SightCore from this package.
- `windows/`: the Windows tray app (C#, WinForms). `SightCore/` holds the timer rules shared with Linux, which run and are tested on any OS (`dotnet test windows/SightCore.Tests`).
- `android/`: the Android app (Kotlin). `core/BreakClock.kt` is SightCore's timer rules ported to Kotlin, with its own tests.
- `android/wear/`: the Wear OS watch app.
- `linux/`: the Linux tray app (C#, Avalonia). It uses `windows/SightCore` for the timer rules. `packaging/package.sh` makes the `.deb`, AppImage and archive.
- `.github/workflows/`: `ci.yml` tests and builds the Mac, Android, Windows and Linux apps on every push and pull request (not the iPhone app); `release.yml` makes the release downloads.

## Not done yet

- **Screen-sharing detection**: macOS has no public API for it. Calls are caught through the camera and microphone.
- **Time-sensitive alerts** on iPhone (they break through Focus): to add once the app is on the phone.
- Focus filter, Live Activity.

## Contributing

Bug reports, fixes and forks are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) says how to build and test each app.

## Licence

MIT. See [LICENSE](LICENSE).
