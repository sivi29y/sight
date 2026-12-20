import AppKit
import IOKit.pwr_mgt
import SightCore

/// Finds things that turn breaks off: an editor app that's open, or YouTube playing.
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

    // MARK: YouTube

    /// How YouTube playback is detected:
    ///
    /// 1. Playing video keeps the display awake. macOS lists which process holds
    ///    that "display sleep" assertion and, for helper processes, which app it
    ///    acts for. No permission is needed for this.
    /// 2. If that app is a YouTube app (a web app saved from Safari or Chrome), it's YouTube.
    /// 3. If it's a browser, Sight asks the browser for its tabs' addresses (Apple Events),
    ///    and it's YouTube if a tab is on youtube.com. macOS asks once per browser for
    ///    permission ("Sight wants to control Safari").
    /// 4. If the browser can't be asked (permission refused, or Firefox, which has no
    ///    tab scripting), any video playing in that browser counts as YouTube.
    ///
    /// Not covered: YouTube audio with no video showing (no display assertion is held).
    static func youTubePlaying() -> Bool {
        let holders = displaySleepHolders()
        guard !holders.isEmpty else { lastTabCheck = nil; return false }

        for app in holders {
            let name = app.localizedName ?? ""
            if name.localizedCaseInsensitiveContains("YouTube") { return true }
            if let id = app.bundleIdentifier, let browser = Browser(bundleID: id) {
                return browserHasYouTubeTab(browser)
            }
        }
        // WebKit's media process doesn't say which app it plays for: check Safari if it's open.
        if holdersIncludeWebKitMediaProcess,
           NSRunningApplication.runningApplications(withBundleIdentifier: Browser.safari.rawValue).first != nil {
            return browserHasYouTubeTab(.safari)
        }
        return false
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
    private static func owningApp(pid: pid_t) -> NSRunningApplication? {
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { return app }
        guard let path = processPath(pid: pid), let range = path.range(of: ".app/") else { return nil }
        let bundlePath = String(path[..<range.lowerBound]) + ".app"
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == bundlePath }
    }

    private static func processPath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    // MARK: Browser tabs

    private static var lastTabCheck: (browser: Browser, at: Date, result: Bool)?

    /// Asks the browser whether any tab is on YouTube. Cached for 15 seconds.
    private static func browserHasYouTubeTab(_ browser: Browser) -> Bool {
        if let last = lastTabCheck, last.browser == browser, Date().timeIntervalSince(last.at) < 15 {
            return last.result
        }
        let result: Bool
        if let urls = tabURLs(browser) {
            result = urls.contains { $0.contains("youtube.com/") || $0.contains("youtu.be/") }
        } else {
            result = true   // can't ask this browser: any video in it counts
        }
        lastTabCheck = (browser, Date(), result)
        return result
    }

    /// Every tab's address, or nil if the browser can't be asked.
    private static func tabURLs(_ browser: Browser) -> [String]? {
        guard browser.scriptable else { return nil }
        let source = """
        tell application id "\(browser.rawValue)"
            set out to ""
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        set out to out & (URL of t) & linefeed
                    end try
                end repeat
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
        return (output.stringValue ?? "").split(separator: "\n").map(String.init)
    }
}
