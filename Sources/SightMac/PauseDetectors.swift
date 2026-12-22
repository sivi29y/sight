import AppKit
import IOKit.pwr_mgt
import SightCore

/// Finds things that turn breaks off: an editor app that's open, a video call, or YouTube playing.
@MainActor
enum PauseDetectors {

    // MARK: Editor apps

    /// The first open app from the user's list, if any.
    static func openPauseApp(settings: SightSettings) -> String? {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let name = app.localizedName, settings.isPauseApp(named: name) { return name }
        }
        return nil
    }

    // MARK: Video calls

    /// The call app or meeting site in use, if a call is live: the camera or microphone
    /// is on and it's a known call app (Zoom, Teams, FaceTime…) or a browser with a
    /// meeting open (Google Meet, Zoom or Teams on the web…). Nil for other uses of the
    /// microphone, such as dictation; then a due break only waits.
    static func liveCall(cameraOn: Bool, micOn: Bool) -> String? {
        guard cameraOn || micOn else { return nil }
        var candidates: [NSRunningApplication] = []
        var webKitRecording = false
        if micOn, let pids = SystemSignals.processesUsingMicrophone() {
            // macOS 14+: exactly which apps are recording.
            for pid in pids {
                if let app = owningApp(pid: pid) { candidates.append(app) }
                else if processPath(pid: pid)?.contains("WebKit") == true { webKitRecording = true }
            }
        }
        if candidates.isEmpty && !webKitRecording {
            // Camera only, or an older macOS: any open call app or browser.
            candidates = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        }
        if webKitRecording, let safari = NSRunningApplication.runningApplications(withBundleIdentifier: Browser.safari.rawValue).first {
            candidates.append(safari)
        }

        for app in candidates {
            if let name = VideoCalls.appName(bundleID: app.bundleIdentifier, name: app.localizedName) { return name }
        }
        for app in candidates {
            guard let id = app.bundleIdentifier, let browser = Browser(bundleID: id),
                  let tabs = tabs(browser) else { continue }
            // Any tab: you can switch tabs during a Meet call and it goes on.
            if let name = tabs.lazy.compactMap({ VideoCalls.meetingName(forURL: $0.url) }).first { return name }
        }
        return nil
    }

    // MARK: YouTube

    /// How YouTube playback is detected:
    ///
    /// 1. Playing video keeps the display awake. macOS lists which process holds
    ///    that "display sleep" assertion and, for helper processes, which app it
    ///    acts for. No permission is needed for this.
    /// 2. If that app is a YouTube app (a web app saved from Safari or Chrome), it's YouTube.
    /// 3. If it's a browser, Sight asks the browser for its tabs (Apple Events), and it's
    ///    YouTube only if a YouTube tab is the one showing in a window that isn't
    ///    minimized. A paused or background YouTube tab doesn't count. macOS asks once
    ///    per browser for permission ("Sight wants to control Safari").
    /// 4. Firefox and Zen can't be asked: any video playing in them counts as YouTube.
    ///    A browser that refused permission isn't counted at all.
    ///
    /// Not covered: YouTube audio with no video showing (no display assertion is held).
    static func youTubePlaying() -> Bool {
        let holders = displaySleepHolders()
        guard !holders.isEmpty || holdersIncludeWebKitMediaProcess else { return false }

        for app in holders {
            let name = app.localizedName ?? ""
            if name.localizedCaseInsensitiveContains("YouTube") { return true }
            if let id = app.bundleIdentifier, let browser = Browser(bundleID: id), showingYouTube(browser) {
                return true
            }
        }
        // WebKit's media process doesn't say which app it plays for: check Safari if it's open.
        if holdersIncludeWebKitMediaProcess,
           NSRunningApplication.runningApplications(withBundleIdentifier: Browser.safari.rawValue).first != nil {
            return showingYouTube(.safari)
        }
        return false
    }

    private static func showingYouTube(_ browser: Browser) -> Bool {
        guard browser.scriptable else { return true }   // can't ask: any video counts
        return tabs(browser)?.contains { $0.showing && VideoCalls.isYouTube($0.url) } ?? false
    }

    enum Browser: String, CaseIterable {
        case safari = "com.apple.Safari"
        case safariTechPreview = "com.apple.SafariTechnologyPreview"
        case chrome = "com.google.Chrome"
        case arc = "company.thebrowser.Browser"
        case brave = "com.brave.Browser"
        case edge = "com.microsoft.edgemac"
        case vivaldi = "com.vivaldi.Vivaldi"
        case opera = "com.operasoftware.Opera"
        case firefox = "org.mozilla.firefox"
        case zen = "app.zen-browser.zen"

        init?(bundleID: String) { self.init(rawValue: bundleID) }

        var scriptable: Bool { self != .firefox && self != .zen }
    }

    // MARK: Display-sleep assertion holders

    private static var holdersIncludeWebKitMediaProcess = false

    /// Apps holding (or having a helper hold) an assertion that keeps the display awake.
    private static func displaySleepHolders() -> [NSRunningApplication] {
        holdersIncludeWebKitMediaProcess = false
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let byProcess = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }

        var apps: [NSRunningApplication] = []
        for (ownerPID, assertions) in byProcess {
            for a in assertions {
                let type = a["AssertType"] as? String ?? ""
                guard type == "PreventUserIdleDisplaySleep" || type == "NoDisplaySleepAssertion" else { continue }
                let level = a["AssertLevel"] as? Int ?? 255
                guard level > 0 else { continue }
                let pid = (a["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value ?? ownerPID.int32Value
                if let app = owningApp(pid: pid) {
                    apps.append(app)
                } else if processPath(pid: pid)?.contains("WebKit") == true {
                    holdersIncludeWebKitMediaProcess = true
                }
            }
        }
        return apps
    }

    /// The app a process belongs to, including helper processes inside an app bundle.
    static func owningApp(pid: pid_t) -> NSRunningApplication? {
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { return app }
        guard let path = processPath(pid: pid), let range = path.range(of: ".app/") else { return nil }
        let bundlePath = String(path[..<range.lowerBound]) + ".app"
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == bundlePath }
    }

    static func processPath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    // MARK: Browser tabs

    private static var tabCache: [Browser: (at: Date, tabs: [BrowserTab]?)] = [:]

    /// The browser's tabs, marking the one showing in each window. Nil if the browser
    /// can't be asked. Cached for 15 seconds, so a browser is asked at most that often.
    static func tabs(_ browser: Browser) -> [BrowserTab]? {
        guard browser.scriptable else { return nil }
        if let cached = tabCache[browser], Date().timeIntervalSince(cached.at) < 15 { return cached.tabs }
        let result = readTabs(browser)
        tabCache[browser] = (Date(), result)
        return result
    }

    private static func readTabs(_ browser: Browser) -> [BrowserTab]? {
        let safariLike = browser == .safari || browser == .safariTechPreview
        let front = safariLike ? "index of current tab of w" : "active tab index of w"
        let hidden = safariLike ? "miniaturized of w" : "minimized of w"
        let source = """
        tell application id "\(browser.rawValue)"
            set out to ""
            repeat with w in windows
                try
                    set fi to \(front)
                    set hid to \(hidden)
                    set i to 0
                    repeat with t in tabs of w
                        set i to i + 1
                        try
                            if i = fi and not hid then
                                set out to out & "A " & (URL of t) & linefeed
                            else
                                set out to out & "- " & (URL of t) & linefeed
                            end if
                        end try
                    end repeat
                on error
                    -- This browser can't say which tab is in front: list them as unknown.
                    try
                        repeat with t in tabs of w
                            set out to out & "? " & (URL of t) & linefeed
                        end repeat
                    end try
                end try
            end repeat
            return out
        end tell
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let output = script.executeAndReturnError(&error)
        if let error {
            NSLog("Sight: couldn't read %@ tabs: %@", browser.rawValue, error)
            return nil
        }
        return BrowserTab.parse(output.stringValue ?? "")
    }
}
