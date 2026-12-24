import Foundation

/// Which apps and web pages are video calls, and which pages are YouTube.
/// The Mac app pairs these with live signals (camera or microphone in use,
/// which tab is showing); the matching itself lives here so it can be tested.
public enum VideoCalls {

    /// Call apps, by bundle ID, with the name shown in the menu ("In a Zoom call").
    public static let apps: [String: String] = [
        "us.zoom.xos": "Zoom",
        "com.microsoft.teams2": "Teams",
        "com.microsoft.teams": "Teams",
        "com.cisco.webexmeetingsapp": "Webex",
        "Cisco-Systems.Spark": "Webex",
        "com.apple.FaceTime": "FaceTime",
        "com.tinyspeck.slackmacgap": "Slack",
        "com.hnc.Discord": "Discord",
        "com.skype.skype": "Skype",
        "net.whatsapp.WhatsApp": "WhatsApp",
        "desktop.WhatsApp": "WhatsApp",
        "com.loom.desktop": "Loom",
        "com.gather.Gather": "Gather",
    ]

    /// Call apps saved from a browser as web apps (their bundle IDs vary), by name.
    private static let webAppNames = ["Google Meet", "Meet", "Zoom", "Teams", "Microsoft Teams", "Whereby", "Webex"]

    /// The call app's name, if this app is one.
    public static func appName(bundleID: String?, name: String?) -> String? {
        if let id = bundleID, let match = apps[id] { return match }
        if let name, webAppNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            return name == "Meet" ? "Google Meet" : name
        }
        return nil
    }

    /// The service's name, if this address is an actual meeting (not the service's home page).
    public static func meetingName(forURL address: String) -> String? {
        guard let url = URL(string: address), let host = url.host?.lowercased() else { return nil }
        let path = url.path
        func under(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }

        if host == "meet.google.com" {
            // A meeting code like abc-defg-hij; the landing and lookup pages don't count.
            let code = path.split(separator: "/").first.map(String.init) ?? ""
            return code.range(of: #"^[a-z]{3,4}-[a-z]{3,4}-[a-z]{3,4}$"#, options: .regularExpression) != nil
                ? "Google Meet" : nil
        }
        if under("zoom.us") || under("zoom.com") {
            return path.hasPrefix("/wc/") || path.hasPrefix("/j/") || path.hasPrefix("/s/") ? "Zoom" : nil
        }
        if host == "teams.microsoft.com" || host == "teams.live.com" || host == "teams.cloud.microsoft" {
            return "Teams"
        }
        if under("webex.com") { return path.contains("/meet") || path.contains("/join") || path.contains("/wbxmjs") ? "Webex" : nil }
        if host == "whereby.com" { return path.count > 1 ? "Whereby" : nil }
        if host == "meet.jit.si" { return path.count > 1 ? "Jitsi" : nil }
        if host == "app.slack.com" { return path.contains("/huddle") ? "Slack" : nil }
        if host == "discord.com" { return path.hasPrefix("/channels/") ? "Discord" : nil }
        return nil
    }

    /// True for a YouTube video page (or YouTube Music), not for other google sites.
    public static func isYouTube(_ address: String) -> Bool {
        guard let host = URL(string: address)?.host?.lowercased() else { return false }
        return host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be"
    }

    /// A YouTube tab is the one showing; a paused or background tab doesn't count.
    public static func showsYouTube(_ tabs: [BrowserTab]) -> Bool {
        tabs.contains { $0.showing && isYouTube($0.url) }
    }

    /// The call going on among the apps that may be using the camera or microphone.
    /// Call apps come first; browsers are asked for their tabs only if none matched,
    /// because asking can make macOS show a permission prompt.
    public static func liveCall(among apps: [(bundleID: String?, name: String?)],
                                tabs: (_ browserID: String) -> [BrowserTab]?) -> String? {
        for app in apps {
            if let name = appName(bundleID: app.bundleID, name: app.name) { return name }
        }
        for app in apps {
            guard let id = app.bundleID, let open = tabs(id) else { continue }
            // Any tab: you can switch tabs during a Meet call and it goes on.
            if let name = open.lazy.compactMap({ meetingName(forURL: $0.url) }).first { return name }
        }
        return nil
    }
}

/// One browser tab, as the Mac app reads them through Apple Events.
public struct BrowserTab: Equatable, Sendable {
    public var url: String
    /// The tab showing in a window that isn't minimized. A tab whose window
    /// couldn't say which tab is in front also counts as showing.
    public var showing: Bool

    public init(url: String, showing: Bool) {
        self.url = url
        self.showing = showing
    }

    /// Reads the script's output: one tab per line, "A " for the tab showing,
    /// "- " for others, "? " when the browser couldn't say.
    public static func parse(_ output: String) -> [BrowserTab] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard line.count > 2 else { return nil }
            let mark = line.first
            let url = String(line.dropFirst(2))
            return BrowserTab(url: url, showing: mark != "-")
        }
    }
}
