import XCTest
@testable import SightCore

final class VideoCallsTests: XCTestCase {

    func testCallApps() {
        XCTAssertEqual(VideoCalls.appName(bundleID: "us.zoom.xos", name: "zoom.us"), "Zoom")
        XCTAssertEqual(VideoCalls.appName(bundleID: "com.microsoft.teams2", name: "Microsoft Teams"), "Teams")
        XCTAssertEqual(VideoCalls.appName(bundleID: "com.apple.FaceTime", name: "FaceTime"), "FaceTime")
        XCTAssertEqual(VideoCalls.appName(bundleID: "com.hnc.Discord", name: "Discord"), "Discord")
        // Meet saved as a web app from Chrome: its bundle ID varies, its name doesn't.
        XCTAssertEqual(VideoCalls.appName(bundleID: "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan", name: "Google Meet"), "Google Meet")
        XCTAssertNil(VideoCalls.appName(bundleID: "com.apple.Safari", name: "Safari"))
        XCTAssertNil(VideoCalls.appName(bundleID: "com.apple.logic10", name: "Logic Pro"))
    }

    func testMeetingAddresses() {
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://meet.google.com/abc-defg-hij"), "Google Meet")
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://meet.google.com/abc-defg-hij?authuser=1"), "Google Meet")
        XCTAssertNil(VideoCalls.meetingName(forURL: "https://meet.google.com/"))          // home page, no call
        XCTAssertNil(VideoCalls.meetingName(forURL: "https://meet.google.com/landing"))
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://app.zoom.us/wc/123456789/join"), "Zoom")
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://us02web.zoom.us/j/123456789"), "Zoom")
        XCTAssertNil(VideoCalls.meetingName(forURL: "https://zoom.us/pricing"))
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://teams.microsoft.com/v2/"), "Teams")
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://whereby.com/team-room"), "Whereby")
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://meet.jit.si/MyRoom"), "Jitsi")
        XCTAssertEqual(VideoCalls.meetingName(forURL: "https://app.slack.com/huddle/T1/C1"), "Slack")
        XCTAssertNil(VideoCalls.meetingName(forURL: "https://www.youtube.com/watch?v=x"))
        XCTAssertNil(VideoCalls.meetingName(forURL: "not a url"))
    }

    func testYouTubeAddresses() {
        XCTAssertTrue(VideoCalls.isYouTube("https://www.youtube.com/watch?v=abc"))
        XCTAssertTrue(VideoCalls.isYouTube("https://m.youtube.com/watch?v=abc"))
        XCTAssertTrue(VideoCalls.isYouTube("https://music.youtube.com/"))
        XCTAssertTrue(VideoCalls.isYouTube("https://youtu.be/abc"))
        XCTAssertFalse(VideoCalls.isYouTube("https://www.google.com/search?q=youtube.com/"))
        XCTAssertFalse(VideoCalls.isYouTube("https://notyoutube.com/"))
    }

    func testTabOutput() {
        let tabs = BrowserTab.parse("A https://www.youtube.com/watch?v=1\n- https://meet.google.com/abc-defg-hij\n? https://example.com\n\n")
        XCTAssertEqual(tabs, [
            BrowserTab(url: "https://www.youtube.com/watch?v=1", showing: true),
            BrowserTab(url: "https://meet.google.com/abc-defg-hij", showing: false),
            BrowserTab(url: "https://example.com", showing: true),
        ])
    }

    /// A paused or background YouTube tab must not count; only one that's showing.
    func testOnlyAShowingYouTubeTabCounts() {
        let background = BrowserTab.parse("A https://docs.google.com/\n- https://www.youtube.com/watch?v=1")
        XCTAssertFalse(background.contains { $0.showing && VideoCalls.isYouTube($0.url) })
        let front = BrowserTab.parse("- https://docs.google.com/\nA https://www.youtube.com/watch?v=1")
        XCTAssertTrue(front.contains { $0.showing && VideoCalls.isYouTube($0.url) })
    }

    func testOldSettingsGetCallPausingOn() throws {
        let old = #"{"intervalSeconds":1200,"pauseForYouTube":false}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(SightSettings.self, from: old)
        XCTAssertTrue(s.pauseForCalls)
        XCTAssertFalse(s.pauseForYouTube)
    }
}
