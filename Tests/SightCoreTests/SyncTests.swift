import XCTest
@testable import SightCore

/// The Mac and iPhone follow each other's breaks through iCloud (SharedBreakState).
final class SyncTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let active = ActivitySample(restSeconds: 1)

    /// A Mac that has counted `seconds` of active time, starting at t0.
    func mac(after seconds: Int, sample: ActivitySample? = nil) -> BreakClock {
        var clock = BreakClock()
        for i in 1...(seconds / 5) { clock.tick(now: t0.addingTimeInterval(Double(i * 5)), elapsed: 5, sample: sample ?? active) }
        return clock
    }

    func testBothDevicesPlanTheSameNextBreakAfterAPhoneBreak() {
        var clock = mac(after: 900)
        let phoneBreak = t0.addingTimeInterval(600)
        let now = t0.addingTimeInterval(900)   // the news took 5 minutes
        let cloud = SharedBreakState(macActiveAt: t0).merged(with: SharedBreakState(lastBreak: phoneBreak))
        clock.recordBreak(at: cloud.lastBreak!, now: now)

        let phone = ReminderPlanner.plan(settings: .default, anchor: cloud.lastBreak!, now: now)
        XCTAssertEqual(now.addingTimeInterval(clock.remainingSeconds), phoneBreak.addingTimeInterval(1200))
        XCTAssertEqual(phone.first?.date, phoneBreak.addingTimeInterval(1200))
    }

    func testAMacBreakOrRestartMovesThePhone() {
        var clock = mac(after: 600)
        let now = t0.addingTimeInterval(600)
        clock.restart(now: now)
        let cloud = SharedBreakState(lastBreak: t0).merged(with: SharedBreakState(lastBreak: clock.lastBreak))
        let phone = ReminderPlanner.plan(settings: .default, anchor: cloud.lastBreak!, now: now)
        XCTAssertEqual(phone.first?.date, now.addingTimeInterval(clock.remainingSeconds))
    }

    func testOlderNewsIsIgnored() {
        var clock = mac(after: 600)
        clock.restart(now: t0.addingTimeInterval(600))
        clock.tick(now: t0.addingTimeInterval(605), elapsed: 5, sample: active)
        let before = clock
        clock.recordBreak(at: t0.addingTimeInterval(300), now: t0.addingTimeInterval(605))
        XCTAssertEqual(clock, before)
    }

    func testAPhoneBreakEndsAWaitingMacBreak() {
        var clock = mac(after: 1200, sample: ActivitySample(restSeconds: 1, mustWait: true))
        XCTAssertEqual(clock.phase, .waiting)
        let now = t0.addingTimeInterval(1200)
        clock.recordBreak(at: now, now: now)
        XCTAssertEqual(clock.phase, .counting)
        XCTAssertEqual(clock.remainingSeconds, 1200)
    }

    func testAPhoneClockRunningAheadDoesNotDelayTheMac() {
        var clock = mac(after: 600)
        let now = t0.addingTimeInterval(600)
        clock.recordBreak(at: now.addingTimeInterval(40), now: now)
        XCTAssertEqual(clock.remainingSeconds, 1200)
        XCTAssertEqual(clock.lastBreak, now)
    }

    func testARepeatingAlertIsKeptAfterItsOwnBreakButNotAfterOneAtTheMac() {
        func onTime(_ breakEnd: TimeInterval) -> Bool {
            ReminderPlanner.repeatingAlertIsOnTime(repeatStart: t0, cycle: 1220, interval: 1200, anchor: t0.addingTimeInterval(breakEnd))
        }
        XCTAssertTrue(onTime(1220 + 20))        // first alert at 1220 s, break taken then
        XCTAssertTrue(onTime(3 * 1220 + 20))
        XCTAssertFalse(onTime(600))             // a break at the Mac mid-cycle
    }
}
