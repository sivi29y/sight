import XCTest
@testable import SightCore

final class BreakClockTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let active = ActivitySample(restSeconds: 1)

    /// Tick in 5-second steps for `seconds`, returning all events.
    @discardableResult
    func run(_ clock: inout BreakClock, from start: Date, seconds: Int, sample: ActivitySample) -> [ClockEvent] {
        var events: [ClockEvent] = []
        var t = start
        for _ in 0..<(seconds / 5) {
            t = t.addingTimeInterval(5)
            events += clock.tick(now: t, elapsed: 5, sample: sample)
        }
        return events
    }

    func testBreakIsDueAfterTwentyActiveMinutes() {
        var clock = BreakClock()
        let early = run(&clock, from: t0, seconds: 19 * 60 + 55, sample: active)
        XCTAssertEqual(early, [])
        XCTAssertEqual(clock.remainingSeconds, 5)
        let due = clock.tick(now: t0.addingTimeInterval(1200), elapsed: 5, sample: active)
        XCTAssertEqual(due, [.breakDue])
        XCTAssertEqual(clock.phase, .due)
    }

    func testShortPausesStillCountAsActive() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 600, sample: ActivitySample(restSeconds: 15))
        XCTAssertEqual(clock.activeSeconds, 600)
    }

    func testReadingWithoutTouchingAnythingStillCounts() {
        var clock = BreakClock()
        // Four minutes without input, screen on: reading, not a break.
        let events = run(&clock, from: t0, seconds: 240, sample: ActivitySample(restSeconds: 200))
        XCTAssertEqual(events, [])
        XCTAssertEqual(clock.activeSeconds, 240)
    }

    func testLookingAwayResetsTheCountOnce() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 600, sample: active)
        let events = run(&clock, from: t0.addingTimeInterval(600), seconds: 60, sample: ActivitySample(restSeconds: 300))
        XCTAssertEqual(events, [.restedNaturally])
        XCTAssertEqual(clock.activeSeconds, 0)
        XCTAssertEqual(clock.remainingSeconds, 1200)
        XCTAssertNotNil(clock.lastBreak)
    }

    func testVideoKeepsCountingWithoutInput() {
        var clock = BreakClock()
        let video = ActivitySample(restSeconds: 300, displayKeptAwake: true)
        let events = run(&clock, from: t0, seconds: 600, sample: video)
        XCTAssertEqual(events, [])
        XCTAssertEqual(clock.activeSeconds, 600)
    }

    func testDueBreakWaitsDuringCallThenStarts() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 1195, sample: active)
        let onCall = ActivitySample(restSeconds: 1, mustWait: true)
        let during = run(&clock, from: t0.addingTimeInterval(1195), seconds: 300, sample: onCall)
        XCTAssertEqual(during, [])
        XCTAssertEqual(clock.phase, .waiting)
        let after = clock.tick(now: t0.addingTimeInterval(1500), elapsed: 5, sample: active)
        XCTAssertEqual(after, [.breakDue])
    }

    func testRestartCountsTheFullIntervalAgain() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 600, sample: active)
        let now = t0.addingTimeInterval(600)
        clock.restart(now: now)
        XCTAssertEqual(clock.remainingSeconds, 1200)
        XCTAssertEqual(clock.lastBreak, now)
        XCTAssertEqual(run(&clock, from: now, seconds: 1195, sample: active), [])
        XCTAssertEqual(clock.tick(now: now.addingTimeInterval(1200), elapsed: 5, sample: active), [.breakDue])
    }

    func testRestartClearsASnoozeAndAWaitingBreak() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 1200, sample: active)
        clock.startBreak(now: t0)
        clock.skipBreak()
        clock.restart(now: t0)
        XCTAssertEqual(clock.remainingSeconds, 1200)

        run(&clock, from: t0, seconds: 1200, sample: ActivitySample(restSeconds: 1, mustWait: true))
        XCTAssertEqual(clock.phase, .waiting)
        clock.restart(now: t0)
        XCTAssertEqual(clock.phase, .counting)
        XCTAssertEqual(clock.remainingSeconds, 1200)
    }

    func testRestartLeavesAPauseOrABreakAlone() {
        var clock = BreakClock()
        clock.pause(until: t0.addingTimeInterval(3600))
        clock.restart(now: t0)
        XCTAssertTrue(clock.isPaused)
        clock.resume(now: t0)
        clock.startBreak(now: t0)
        clock.restart(now: t0)
        XCTAssertTrue(clock.isOnBreak)
    }

    func testFinishingABreakStartsANewCount() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 1200, sample: active)
        let breakStart = t0.addingTimeInterval(1200)
        clock.startBreak(now: breakStart)
        XCTAssertTrue(clock.isOnBreak)
        // Ticks during the break are ignored, and idle at its end doesn't count twice.
        XCTAssertEqual(clock.tick(now: breakStart.addingTimeInterval(5), elapsed: 5, sample: ActivitySample(restSeconds: 25)), [])
        clock.finishBreak(now: breakStart.addingTimeInterval(20))
        XCTAssertEqual(clock.phase, .counting)
        XCTAssertEqual(clock.remainingSeconds, 1200)
        XCTAssertEqual(clock.tick(now: breakStart.addingTimeInterval(25), elapsed: 5, sample: ActivitySample(restSeconds: 30)), [])
    }

    func testSkippedBreakComesBackAfterTwoMinutes() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 1200, sample: active)
        clock.startBreak(now: t0)
        clock.skipBreak()
        XCTAssertEqual(clock.remainingSeconds, 120)
        let events = run(&clock, from: t0.addingTimeInterval(1200), seconds: 120, sample: active)
        XCTAssertEqual(events, [.breakDue])
    }

    func testSkipNextBreakSkipsSilently() {
        var clock = BreakClock()
        clock.setSkipNext(true)
        let events = run(&clock, from: t0, seconds: 1200, sample: active)
        XCTAssertEqual(events, [.skippedByRequest])
        XCTAssertFalse(clock.skipNext)
        XCTAssertEqual(clock.remainingSeconds, 1200)
    }

    func testPauseStopsCountingAndResumesFresh() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 600, sample: active)
        clock.pause(until: t0.addingTimeInterval(3600))
        run(&clock, from: t0.addingTimeInterval(600), seconds: 2000, sample: active)
        XCTAssertEqual(clock.activeSeconds, 600)
        let events = clock.tick(now: t0.addingTimeInterval(3605), elapsed: 5, sample: active)
        XCTAssertEqual(events, [.resumed])
        XCTAssertEqual(clock.activeSeconds, 5)
    }

    func testOffHoursDoesNotCount() {
        var clock = BreakClock()
        let off = ActivitySample(restSeconds: 1, withinWorkHours: false)
        let events = run(&clock, from: t0, seconds: 3000, sample: off)
        XCTAssertEqual(events, [])
        XCTAssertEqual(clock.phase, .offHours)
        XCTAssertEqual(clock.activeSeconds, 0)
    }

    func testSleepGapIsNotCountedAsActive() {
        var clock = BreakClock()
        clock.tick(now: t0.addingTimeInterval(3600), elapsed: 3600, sample: active)
        XCTAssertEqual(clock.activeSeconds, 15)
    }

    func testBeingAwayCountsAsABreak() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 900, sample: active)
        XCTAssertEqual(clock.noteAway(seconds: 10, now: t0), [])
        XCTAssertEqual(clock.activeSeconds, 900)
        XCTAssertEqual(clock.noteAway(seconds: 300, now: t0), [.restedNaturally])
        XCTAssertEqual(clock.activeSeconds, 0)
    }

    func testBreakFromAnotherDeviceOnlyIfNewer() {
        var clock = BreakClock()
        run(&clock, from: t0, seconds: 600, sample: active)
        clock.recordBreak(at: t0.addingTimeInterval(500), now: t0.addingTimeInterval(500))
        XCTAssertEqual(clock.activeSeconds, 0)
        run(&clock, from: t0.addingTimeInterval(600), seconds: 100, sample: active)
        clock.recordBreak(at: t0.addingTimeInterval(400), now: t0.addingTimeInterval(500))
        XCTAssertEqual(clock.activeSeconds, 100)
    }

    func testChangingIntervalApplies() {
        var clock = BreakClock()
        var s = SightSettings.default
        s.intervalSeconds = 600
        clock.update(settings: s)
        XCTAssertEqual(clock.remainingSeconds, 600)
    }
}

final class SuppressionAndSettingsTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testSuppressedStopsCountingAndStartsFreshAfter() {
        var clock = BreakClock()
        var t = t0
        for _ in 0..<200 { t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1)) }   // 1000 s
        for _ in 0..<720 {   // an hour in Logic Pro
            t += 5
            XCTAssertEqual(clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1, suppressed: true)), [])
        }
        XCTAssertEqual(clock.phase, .suppressed)
        t += 5
        clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1))
        XCTAssertEqual(clock.phase, .counting)
        XCTAssertEqual(clock.activeSeconds, 5)
    }

    func testSuppressionBeatsADueBreak() {
        var clock = BreakClock()
        var t = t0
        for _ in 0..<239 { t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1)) }
        t += 5
        XCTAssertEqual(clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1, suppressed: true)), [])
    }

    func testAlwaysOnByDefault() {
        XCTAssertFalse(SightSettings.default.workHours.enabled)
        XCTAssertTrue(SightSettings.default.workHours.contains(Date(timeIntervalSince1970: 1_800_000_000 + 3 * 3600)))
    }

    func testPauseAppMatching() {
        let s = SightSettings.default
        XCTAssertTrue(s.isPauseApp(named: "Logic Pro"))
        XCTAssertTrue(s.isPauseApp(named: "Logic Pro X"))
        XCTAssertTrue(s.isPauseApp(named: "Final Cut Pro"))
        XCTAssertTrue(s.isPauseApp(named: "Cubase 14"))
        XCTAssertTrue(s.isPauseApp(named: "reaper"))
        XCTAssertFalse(s.isPauseApp(named: "Safari"))
        XCTAssertFalse(s.isPauseApp(named: "My Logic Pro Helper"))
        var empty = s
        empty.pauseApps = ["  "]
        XCTAssertFalse(empty.isPauseApp(named: "Logic Pro"))
    }

    func testOldSavedSettingsStillLoad() throws {
        let old = #"{"intervalSeconds":600,"breakSeconds":30,"snoozeSeconds":120,"soundEnabled":false,"workHours":{"enabled":true,"days":[1,2],"startMinute":540,"endMinute":1080}}"#
        let s = try JSONDecoder().decode(SightSettings.self, from: Data(old.utf8))
        XCTAssertEqual(s.intervalSeconds, 600)
        XCTAssertTrue(s.workHours.enabled)
        XCTAssertEqual(s.pauseApps, SightSettings.defaultPauseApps)
        XCTAssertTrue(s.pauseForYouTube)
    }
}

final class LockTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testNothingCountsFromTheMomentTheScreenLocks() {
        var clock = BreakClock()
        var t = t0
        for _ in 0..<120 { t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1)) }   // 600 s
        // Just locked: rest is still short, but nothing is added.
        for r in stride(from: 0.0, to: 20.0, by: 5.0) {
            t += 5
            XCTAssertEqual(clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: r, isAway: true)), [])
        }
        XCTAssertEqual(clock.activeSeconds, 600)
        // Locked long enough: counts as a break, once.
        t += 5
        XCTAssertEqual(clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 25, isAway: true)), [.restedNaturally])
        t += 5
        XCTAssertEqual(clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 30, isAway: true)), [])
        XCTAssertEqual(clock.activeSeconds, 0)
        // Back at the screen: counting starts again from zero.
        t += 5
        clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1))
        XCTAssertEqual(clock.activeSeconds, 5)
    }

    func testAShortLockDoesNotResetTheCount() {
        var clock = BreakClock()
        var t = t0
        for _ in 0..<120 { t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1)) }
        t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 5, isAway: true))
        XCTAssertEqual(clock.noteAway(seconds: 8, now: t), [])
        t += 5; clock.tick(now: t, elapsed: 5, sample: ActivitySample(restSeconds: 1))
        XCTAssertEqual(clock.activeSeconds, 605)
    }
}
