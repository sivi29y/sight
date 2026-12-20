import XCTest
@testable import SightCore

final class ReminderPlanTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 2026-12-20 is a Sunday.
    func date(day: Int, hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    var alwaysOn: SightSettings {
        var s = SightSettings.default
        s.workHours.enabled = false
        return s
    }

    func testTwoAlertsPerCycle() {
        let start = date(day: 20, hour: 10)
        let plan = ReminderPlanner.plan(settings: alwaysOn, anchor: start, now: start, horizon: 3600, calendar: calendar)
        XCTAssertEqual(plan.map(\.kind), [.lookAway, .breakOver, .lookAway, .breakOver])
        XCTAssertEqual(plan[0].date, date(day: 20, hour: 10, minute: 20))
        XCTAssertEqual(plan[1].date, date(day: 20, hour: 10, minute: 20, second: 20))
        // Next cycle counts from the end of the break.
        XCTAssertEqual(plan[2].date, date(day: 20, hour: 10, minute: 40, second: 20))
    }

    func testStaysUnderTheIOSLimit() {
        let start = date(day: 20, hour: 0)
        let plan = ReminderPlanner.plan(settings: alwaysOn, anchor: start, now: start, horizon: 48 * 3600, calendar: calendar)
        XCTAssertLessThanOrEqual(plan.count, ReminderPlanner.maxPending)
        XCTAssertEqual(plan.count % 2, 0)
    }

    func testSkipsOutsideWorkHoursAndRestartsAtWorkStart() {
        // Sun–Thu 09:00–18:00. Thursday 17:50 → next is Sunday 09:20.
        var s = SightSettings.default
        s.workHours = .default
        let start = date(day: 24, hour: 17, minute: 50)
        let plan = ReminderPlanner.plan(settings: s, anchor: start, now: start, horizon: 4 * 24 * 3600, calendar: calendar)
        XCTAssertEqual(plan.first?.date, date(day: 27, hour: 9, minute: 20))
        XCTAssertTrue(plan.allSatisfy { $0.kind == .breakOver || s.workHours.contains($0.date, calendar: calendar) })
    }

    func testOnlyFutureAlertsAreReturned() {
        let start = date(day: 20, hour: 10)
        let now = date(day: 20, hour: 10, minute: 20, second: 10)   // mid-break
        let plan = ReminderPlanner.plan(settings: alwaysOn, anchor: start, now: now, horizon: 1800, calendar: calendar)
        XCTAssertEqual(plan.first?.kind, .breakOver)
        XCTAssertTrue(plan.allSatisfy { $0.date > now })
    }

    func testQuietWhileMacIsActive() {
        let start = date(day: 20, hour: 10)
        let quiet = date(day: 20, hour: 11)
        let plan = ReminderPlanner.plan(settings: alwaysOn, anchor: start, now: start, horizon: 7200, quietUntil: quiet, calendar: calendar)
        XCTAssertEqual(plan.first?.date, quiet)
    }

    func testNoDaysSelectedPlansNothing() {
        var s = SightSettings.default
        s.workHours = .default
        s.workHours.days = []
        let start = date(day: 20, hour: 10)
        XCTAssertEqual(ReminderPlanner.plan(settings: s, anchor: start, now: start, calendar: calendar), [])
    }

    func testSharedStateMergeAndMacActive() {
        let a = SharedBreakState(lastBreak: date(day: 20, hour: 10), macActiveAt: nil)
        let b = SharedBreakState(lastBreak: date(day: 20, hour: 9), macActiveAt: date(day: 20, hour: 10, minute: 5))
        let m = a.merged(with: b)
        XCTAssertEqual(m.lastBreak, date(day: 20, hour: 10))
        XCTAssertTrue(m.macIsActive(at: date(day: 20, hour: 10, minute: 6)))
        XCTAssertFalse(m.macIsActive(at: date(day: 20, hour: 10, minute: 9)))
    }

    func testNextWorkStart() {
        let wh = WorkHours.default
        XCTAssertEqual(wh.nextStart(atOrAfter: date(day: 20, hour: 7), calendar: calendar), date(day: 20, hour: 9))
        XCTAssertEqual(wh.nextStart(atOrAfter: date(day: 20, hour: 12), calendar: calendar), date(day: 20, hour: 12))
        XCTAssertEqual(wh.nextStart(atOrAfter: date(day: 25, hour: 12), calendar: calendar), date(day: 27, hour: 9))
    }
}
