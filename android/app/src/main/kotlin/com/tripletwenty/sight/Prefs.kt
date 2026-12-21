package com.tripletwenty.sight

import android.content.Context
import com.tripletwenty.sight.core.SightSettings
import com.tripletwenty.sight.core.WorkHours

/** Settings and the on/off switch, saved on this phone. */
object Prefs {
    private fun prefs(context: Context) = context.getSharedPreferences("sight", Context.MODE_PRIVATE)

    fun isRunning(context: Context) = prefs(context).getBoolean("running", false)

    fun setRunning(context: Context, running: Boolean) {
        prefs(context).edit().putBoolean("running", running).apply()
    }

    fun load(context: Context): SightSettings {
        val p = prefs(context)
        val d = SightSettings()
        return SightSettings(
            intervalSeconds = p.getInt("intervalSeconds", d.intervalSeconds),
            breakSeconds = p.getInt("breakSeconds", d.breakSeconds),
            snoozeSeconds = p.getInt("snoozeSeconds", d.snoozeSeconds),
            soundEnabled = p.getBoolean("soundEnabled", d.soundEnabled),
            watchTap = p.getBoolean("watchTap", d.watchTap),
            workHours = WorkHours(
                enabled = p.getBoolean("workHours.enabled", d.workHours.enabled),
                days = p.getStringSet("workHours.days", null)?.mapNotNull { it.toIntOrNull() }?.toSet()
                    ?: d.workHours.days,
                startMinute = p.getInt("workHours.start", d.workHours.startMinute),
                endMinute = p.getInt("workHours.end", d.workHours.endMinute),
            ),
        ).sanitized()
    }

    fun save(context: Context, s: SightSettings) {
        prefs(context).edit()
            .putInt("intervalSeconds", s.intervalSeconds)
            .putInt("breakSeconds", s.breakSeconds)
            .putInt("snoozeSeconds", s.snoozeSeconds)
            .putBoolean("soundEnabled", s.soundEnabled)
            .putBoolean("watchTap", s.watchTap)
            .putBoolean("workHours.enabled", s.workHours.enabled)
            .putStringSet("workHours.days", s.workHours.days.map { it.toString() }.toSet())
            .putInt("workHours.start", s.workHours.startMinute)
            .putInt("workHours.end", s.workHours.endMinute)
            .apply()
    }
}
