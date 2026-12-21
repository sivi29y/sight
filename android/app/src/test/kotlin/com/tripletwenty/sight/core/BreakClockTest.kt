package com.tripletwenty.sight.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class BreakClockTest {
    private val t0 = 1_800_000_000_000L
    private val active = ActivitySample(restSeconds = 0.0)

    private fun run(clock: BreakClock, from: Long, seconds: Int, sample: ActivitySample): List<ClockEvent> {
        val events = mutableListOf<ClockEvent>()
        var t = from
        repeat(seconds / 5) { t += 5000; events += clock.tick(t, 5.0, sample) }
        return events
    }

    @Test fun breakDueAfterTwentyMinutesOfUse() {
        val clock = BreakClock()
        assertEquals(emptyList<ClockEvent>(), run(clock, t0, 1195, active))
        assertEquals(listOf(ClockEvent.BreakDue), clock.tick(t0 + 1_200_000, 5.0, active))
        assertEquals(ClockPhase.Due, clock.phase)
    }

    @Test fun nothingCountsWhileLocked() {
        val clock = BreakClock()
        run(clock, t0, 600, active)
        run(clock, t0 + 600_000, 15, ActivitySample(restSeconds = 10.0, isAway = true))
        assertEquals(600.0, clock.activeSeconds, 0.0)
    }

    @Test fun twentySecondsAwayIsABreak() {
        val clock = BreakClock()
        run(clock, t0, 600, active)
        val events = run(clock, t0 + 600_000, 60, ActivitySample(restSeconds = 25.0, isAway = true))
        assertEquals(listOf(ClockEvent.RestedNaturally), events)
        assertEquals(0.0, clock.activeSeconds, 0.0)
        run(clock, t0 + 700_000, 10, active)
        assertEquals(10.0, clock.activeSeconds, 0.0)
    }

    @Test fun screenOffWithNoTicksCountsWhenLongEnough() {
        val clock = BreakClock()
        run(clock, t0, 900, active)
        assertEquals(emptyList<ClockEvent>(), clock.noteAway(8.0, t0))
        assertEquals(listOf(ClockEvent.RestedNaturally), clock.noteAway(300.0, t0))
        assertEquals(0.0, clock.activeSeconds, 0.0)
    }

    @Test fun dueBreakWaitsDuringACall() {
        val clock = BreakClock()
        run(clock, t0, 1195, active)
        assertEquals(emptyList<ClockEvent>(), run(clock, t0 + 1_195_000, 300, ActivitySample(0.0, mustWait = true)))
        assertEquals(ClockPhase.Waiting, clock.phase)
        assertEquals(listOf(ClockEvent.BreakDue), clock.tick(t0 + 1_500_000, 5.0, active))
    }

    @Test fun skipComesBackAfterTwoMinutes() {
        val clock = BreakClock()
        run(clock, t0, 1200, active)
        clock.startBreak(t0)
        clock.skipBreak()
        assertEquals(120.0, clock.remainingSeconds, 0.0)
        assertEquals(listOf(ClockEvent.BreakDue), run(clock, t0 + 1_200_000, 120, active))
    }

    @Test fun finishingStartsFreshAndIdleAtEndIsNotCountedTwice() {
        val clock = BreakClock()
        run(clock, t0, 1200, active)
        clock.startBreak(t0)
        clock.finishBreak(t0 + 20_000)
        assertEquals(1200.0, clock.remainingSeconds, 0.0)
        assertEquals(emptyList<ClockEvent>(), clock.tick(t0 + 25_000, 5.0, ActivitySample(30.0, isAway = true)))
    }

    @Test fun pauseAndResume() {
        val clock = BreakClock()
        run(clock, t0, 600, active)
        clock.pause(t0 + 3_600_000)
        run(clock, t0 + 600_000, 2000, active)
        assertEquals(600.0, clock.activeSeconds, 0.0)
        assertEquals(listOf(ClockEvent.Resumed), clock.tick(t0 + 3_605_000, 5.0, active))
        assertEquals(5.0, clock.activeSeconds, 0.0)
    }

    @Test fun sleepGapIsCapped() {
        val clock = BreakClock()
        clock.tick(t0 + 3_600_000, 3600.0, active)
        assertEquals(15.0, clock.activeSeconds, 0.0)
    }

    @Test fun workHoursOffByDefaultAndChecksDays() {
        assertFalse(SightSettings().workHours.enabled)
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        cal.clear(); cal.set(2026, Calendar.DECEMBER, 20, 10, 0)    // Sunday 10:00
        val sunday = cal.timeInMillis
        val wh = WorkHours(enabled = true)
        assertTrue(wh.contains(sunday, Calendar.getInstance(TimeZone.getTimeZone("UTC"))))
        cal.set(2026, Calendar.DECEMBER, 25, 10, 0)                 // Friday
        assertFalse(wh.contains(cal.timeInMillis, Calendar.getInstance(TimeZone.getTimeZone("UTC"))))
    }

    @Test fun settingsAreClamped() {
        val s = SightSettings(intervalSeconds = 5, breakSeconds = 1, snoozeSeconds = 99999).sanitized()
        assertEquals(60, s.intervalSeconds)
        assertEquals(5, s.breakSeconds)
        assertEquals(60, s.snoozeSeconds)
    }
}
