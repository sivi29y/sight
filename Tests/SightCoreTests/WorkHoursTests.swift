import XCTest
@testable import SightCore

final class WorkHoursTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 2026-12-20 is a Sunday.
    func date(day: Int, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testDefaultIsSundayToThursdayNineToSix() {
        let wh = WorkHours.default
        XCTAssertTrue(wh.contains(date(day: 20, hour: 9), calendar: calendar))      // Sunday 09:00
        XCTAssertTrue(wh.contains(date(day: 24, hour: 17, minute: 59), calendar: calendar)) // Thursday
        XCTAssertFalse(wh.contains(date(day: 24, hour: 18), calendar: calendar))    // Thursday 18:00
        XCTAssertFalse(wh.contains(date(day: 20, hour: 8, minute: 59), calendar: calendar))
        XCTAssertFalse(wh.contains(date(day: 25, hour: 12), calendar: calendar))    // Friday
        XCTAssertFalse(wh.contains(date(day: 26, hour: 12), calendar: calendar))    // Saturday
    }

    func testDisabledMeansAlways() {
        var wh = WorkHours.default
        wh.enabled = false
        XCTAssertTrue(wh.contains(date(day: 26, hour: 3), calendar: calendar))
    }

    func testHoursCrossingMidnight() {
        let wh = WorkHours(enabled: true, days: [1], startMinute: 22 * 60, endMinute: 2 * 60)
        XCTAssertTrue(wh.contains(date(day: 20, hour: 23), calendar: calendar))   // Sunday late
        XCTAssertTrue(wh.contains(date(day: 21, hour: 1), calendar: calendar))    // Monday early, Sunday's shift
        XCTAssertFalse(wh.contains(date(day: 21, hour: 23), calendar: calendar))  // Monday late
        XCTAssertFalse(wh.contains(date(day: 20, hour: 1), calendar: calendar))   // Sunday early, Saturday's shift
    }

    func testSettingsAreClamped() {
        let s = SightSettings(intervalSeconds: 5, breakSeconds: 1, snoozeSeconds: 99999).sanitized
        XCTAssertEqual(s.intervalSeconds, 60)
        XCTAssertEqual(s.breakSeconds, 5)
        XCTAssertEqual(s.snoozeSeconds, 60)
    }
}
