import XCTest
@testable import SightCore

final class ReminderStateTests: XCTestCase {
    func testOnlyOneDeviceAlerts() {
        var s = ReminderState(running: true, device: .iPhone)
        XCTAssertTrue(s.alertsHere(on: .iPhone, watchAvailable: true))
        XCTAssertFalse(s.alertsHere(on: .watch, watchAvailable: true))
        s.device = .watch
        XCTAssertFalse(s.alertsHere(on: .iPhone, watchAvailable: true))
        XCTAssertTrue(s.alertsHere(on: .watch, watchAvailable: true))
    }

    func testPhoneTakesOverWhenWatchIsGone() {
        let s = ReminderState(running: true, device: .watch)
        XCTAssertTrue(s.alertsHere(on: .iPhone, watchAvailable: false))
    }

    func testStoppedAlertsNowhere() {
        let s = ReminderState(running: false, device: .watch)
        XCTAssertFalse(s.alertsHere(on: .iPhone, watchAvailable: false))
        XCTAssertFalse(s.alertsHere(on: .watch, watchAvailable: true))
    }

    func testNewerWinsAndMessageRoundTrips() {
        let old = ReminderState(running: true, changedAt: Date(timeIntervalSince1970: 100))
        var new = old
        new.running = false
        new.settings.intervalSeconds = 30 * 60
        new.changedAt = Date(timeIntervalSince1970: 200)
        XCTAssertEqual(old.newest(new), new)
        XCTAssertEqual(new.newest(old), new)
        XCTAssertEqual(ReminderState(message: new.message), new)
        XCTAssertNil(ReminderState(message: ["other": 1]))
    }
}
