package com.tripletwenty.sight.core

import java.util.Calendar

/**
 * Sight's timer rules, ported from SightCore (Swift) so all apps behave the same.
 * Pure Kotlin: no Android types, so it's covered by plain unit tests.
 */
data class SightSettings(
    val intervalSeconds: Int = 20 * 60,
    val breakSeconds: Int = 20,
    val snoozeSeconds: Int = 2 * 60,
    val soundEnabled: Boolean = true,
    /** Tap the wrist on a paired Wear OS watch with Sight installed. The phone never vibrates. */
    val watchTap: Boolean = true,
    val workHours: WorkHours = WorkHours(),
) {
    fun sanitized(): SightSettings {
        val interval = intervalSeconds.coerceIn(60, 4 * 60 * 60)
        return copy(
            intervalSeconds = interval,
            breakSeconds = breakSeconds.coerceIn(5, 5 * 60),
            snoozeSeconds = snoozeSeconds.coerceIn(30, interval),
        )
    }
}

/** Off by default: Sight is on whenever the screen is. Days use Calendar numbers, 1 = Sunday. */
data class WorkHours(
    val enabled: Boolean = false,
    val days: Set<Int> = setOf(1, 2, 3, 4, 5),
    val startMinute: Int = 9 * 60,
    val endMinute: Int = 18 * 60,
) {
    fun contains(timeMillis: Long, calendar: Calendar = Calendar.getInstance()): Boolean {
        if (!enabled) return true
        calendar.timeInMillis = timeMillis
        val weekday = calendar.get(Calendar.DAY_OF_WEEK)
        val now = calendar.get(Calendar.HOUR_OF_DAY) * 60 + calendar.get(Calendar.MINUTE)
        if (startMinute == endMinute) return weekday in days
        if (startMinute < endMinute) return weekday in days && now >= startMinute && now < endMinute
        if (now >= startMinute) return weekday in days
        if (now < endMinute) return (if (weekday == 1) 7 else weekday - 1) in days
        return false
    }
}

/** What the app observed since the last tick. */
data class ActivitySample(
    /** Seconds the screen has been off or locked (0 while in use). */
    val restSeconds: Double,
    /** A call is going on: a due break waits. */
    val mustWait: Boolean = false,
    val withinWorkHours: Boolean = true,
    /** Screen off or locked: nothing counts. */
    val isAway: Boolean = false,
)

sealed class ClockPhase {
    object Counting : ClockPhase()
    object Waiting : ClockPhase()
    object Due : ClockPhase()
    data class OnBreak(val endsAtMillis: Long) : ClockPhase()
    data class Paused(val untilMillis: Long) : ClockPhase()
    object OffHours : ClockPhase()
    override fun toString(): String = this::class.simpleName ?: "?"
}

enum class ClockEvent { BreakDue, RestedNaturally, SkippedByRequest, Resumed }

class BreakClock(settings: SightSettings = SightSettings()) {
    var settings: SightSettings = settings.sanitized()
        private set
    var activeSeconds = 0.0
        private set
    var targetSeconds = this.settings.intervalSeconds.toDouble()
        private set
    var lastBreakMillis: Long? = null
        private set
    var phase: ClockPhase = ClockPhase.Counting
        private set
    var skipNext = false
    /** Longest gap between ticks still counted (longer means the app was stalled). */
    var maxTickGap = 15.0

    private var restCredited = false

    val remainingSeconds: Double get() = maxOf(0.0, targetSeconds - activeSeconds)
    val isPaused: Boolean get() = phase is ClockPhase.Paused
    val isOnBreak: Boolean get() = phase is ClockPhase.OnBreak

    fun tick(nowMillis: Long, elapsedSeconds: Double, sample: ActivitySample): List<ClockEvent> {
        val events = mutableListOf<ClockEvent>()
        (phase as? ClockPhase.Paused)?.let {
            if (nowMillis < it.untilMillis) return events
            phase = ClockPhase.Counting
            resetCount(nowMillis)
            events += ClockEvent.Resumed
        }
        if (isOnBreak) return events

        if (sample.restSeconds >= settings.breakSeconds) {
            if (!restCredited) {
                restCredited = true
                resetCount(nowMillis)
                events += ClockEvent.RestedNaturally
            }
            phase = if (sample.withinWorkHours) ClockPhase.Counting else ClockPhase.OffHours
            return events
        }
        restCredited = false
        if (sample.isAway) return events

        if (!sample.withinWorkHours) {
            phase = ClockPhase.OffHours
            return events
        }
        if (phase == ClockPhase.OffHours) phase = ClockPhase.Counting
        if (phase == ClockPhase.Due) return events

        activeSeconds += elapsedSeconds.coerceIn(0.0, maxTickGap)
        if (activeSeconds >= targetSeconds) {
            when {
                sample.mustWait -> phase = ClockPhase.Waiting
                skipNext -> {
                    skipNext = false
                    resetCount(null)
                    phase = ClockPhase.Counting
                    events += ClockEvent.SkippedByRequest
                }
                else -> {
                    phase = ClockPhase.Due
                    events += ClockEvent.BreakDue
                }
            }
        }
        return events
    }

    /** The screen was off or locked for [seconds] with no ticks. */
    fun noteAway(seconds: Double, nowMillis: Long): List<ClockEvent> {
        if (seconds < settings.breakSeconds || isOnBreak || isPaused) return emptyList()
        resetCount(nowMillis)
        restCredited = false
        if (phase != ClockPhase.OffHours) phase = ClockPhase.Counting
        return listOf(ClockEvent.RestedNaturally)
    }

    fun startBreak(nowMillis: Long) {
        phase = ClockPhase.OnBreak(nowMillis + settings.breakSeconds * 1000L)
    }

    fun finishBreak(nowMillis: Long) {
        resetCount(nowMillis)
        restCredited = true
        phase = ClockPhase.Counting
    }

    /** Skip pressed: the break comes back after [SightSettings.snoozeSeconds] of use. */
    fun skipBreak() {
        targetSeconds = activeSeconds + settings.snoozeSeconds
        phase = ClockPhase.Counting
    }

    fun pause(untilMillis: Long) {
        if (!isOnBreak) phase = ClockPhase.Paused(untilMillis)
    }

    fun resume(nowMillis: Long) {
        if (!isPaused) return
        phase = ClockPhase.Counting
        resetCount(nowMillis)
    }

    fun update(newSettings: SightSettings) {
        val oldInterval = settings.intervalSeconds.toDouble()
        settings = newSettings.sanitized()
        if (targetSeconds == oldInterval) targetSeconds = settings.intervalSeconds.toDouble()
    }

    private fun resetCount(nowMillis: Long?) {
        activeSeconds = 0.0
        targetSeconds = settings.intervalSeconds.toDouble()
        if (nowMillis != null) lastBreakMillis = nowMillis
    }
}
