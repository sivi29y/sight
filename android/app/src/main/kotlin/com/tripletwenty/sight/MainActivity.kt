package com.tripletwenty.sight

import android.Manifest
import android.app.Activity
import android.app.TimePickerDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import com.tripletwenty.sight.core.SightSettings
import java.text.DateFormatSymbols

/** The one screen: on/off, permissions, and settings. */
class MainActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var content: LinearLayout
    private lateinit var status: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val scroll = ScrollView(this)
        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(16), dp(20), dp(32))
        }
        scroll.addView(content)
        // Android 15+ draws apps edge to edge: keep content clear of the system bars.
        scroll.setOnApplyWindowInsetsListener { v, insets ->
            val bars = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                insets.getInsets(android.view.WindowInsets.Type.systemBars()) else null
            if (bars != null) v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
        setContentView(scroll)
    }

    override fun onResume() {
        super.onResume()
        build()
        handler.post(refresher)
    }

    override fun onPause() {
        handler.removeCallbacks(refresher)
        super.onPause()
    }

    private val refresher = object : Runnable {
        override fun run() {
            status.text = statusText()
            handler.postDelayed(this, 1000)
        }
    }

    private fun statusText(): String = when {
        !Prefs.isRunning(this) -> "Sight is off."
        else -> SightService.current?.statusText() ?: "Starting…"
    }

    // MARK: Layout

    private fun build() {
        content.removeAllViews()
        val running = Prefs.isRunning(this)
        val s = Prefs.load(this)

        content.addView(TextView(this).apply {
            text = if (running) "On" else "Off"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
            typeface = Typeface.DEFAULT_BOLD
        })
        status = label(statusText(), 16f).apply { alpha = 0.7f }
        content.addView(status)

        if (running) {
            row(button("Take a break now") { SightService.start(this, SightService.ACTION_BREAK_NOW) },
                if (SightService.current?.isPaused == true)
                    button("Resume") { SightService.start(this, SightService.ACTION_RESUME) }
                else
                    button("Pause 1 hour") { SightService.start(this, SightService.ACTION_PAUSE_HOUR) })
            content.addView(button("Stop") {
                Prefs.setRunning(this, false)
                SightService.stop(this)
                build()
            })
        } else {
            content.addView(button("Start") {
                askForNotifications()
                Prefs.setRunning(this, true)
                SightService.start(this)
                handler.postDelayed({ build() }, 300)
            })
        }
        content.addView(label("Every ${s.intervalSeconds / 60} minutes of screen time, Sight asks you to look about " +
            "6 m away for ${s.breakSeconds} seconds. Only time the screen is on and unlocked counts; " +
            "20 seconds or more with it off counts as a break.", 14f).apply { alpha = 0.6f })

        // Permissions
        if (!Overlay.canShow(this)) {
            section("Permission needed")
            content.addView(label("Allow Sight to display over other apps, so the break can show on top of what you're using. " +
                "Without it, breaks come as notifications.", 14f))
            content.addView(button("Allow display over other apps") {
                startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
            })
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            section("Notifications are off")
            content.addView(button("Allow notifications") { askForNotifications() })
        }

        // Settings
        section("Breaks")
        stepper("Every ${s.intervalSeconds / 60} min", { save(s.copy(intervalSeconds = (s.intervalSeconds - 60).coerceAtLeast(60))) },
            { save(s.copy(intervalSeconds = (s.intervalSeconds + 60).coerceAtMost(120 * 60))) })
        stepper("Break length ${s.breakSeconds} s", { save(s.copy(breakSeconds = (s.breakSeconds - 5).coerceAtLeast(10))) },
            { save(s.copy(breakSeconds = (s.breakSeconds + 5).coerceAtMost(120))) })
        switch("Sound when a break ends", s.soundEnabled) { save(s.copy(soundEnabled = it)) }
        switch("Tap my wrist (Wear OS watch)", s.watchTap) { save(s.copy(watchTap = it)) }
        content.addView(label("Needs Sight installed on the watch. The phone itself never vibrates.", 14f).apply { alpha = 0.6f })

        section("Work hours")
        switch("Only during work hours", s.workHours.enabled) { save(s.copy(workHours = s.workHours.copy(enabled = it))) }
        if (s.workHours.enabled) {
            val names = DateFormatSymbols.getInstance().shortWeekdays   // index 1 = Sunday
            val days = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for (d in 1..7) {
                days.addView(CheckBox(this).apply {
                    text = names[d].take(2)
                    isChecked = d in s.workHours.days
                    setOnCheckedChangeListener { _, on ->
                        val set = if (on) s.workHours.days + d else s.workHours.days - d
                        save(s.copy(workHours = s.workHours.copy(days = set)))
                    }
                })
            }
            content.addView(days)
            content.addView(button("From ${hhmm(s.workHours.startMinute)}") {
                pickTime(s.workHours.startMinute) { save(s.copy(workHours = s.workHours.copy(startMinute = it))) }
            })
            content.addView(button("To ${hhmm(s.workHours.endMinute)}") {
                pickTime(s.workHours.endMinute) { save(s.copy(workHours = s.workHours.copy(endMinute = it))) }
            })
        }
    }

    private fun save(s: SightSettings) {
        Prefs.save(this, s)
        if (Prefs.isRunning(this)) SightService.start(this, SightService.ACTION_SETTINGS_CHANGED)
        build()
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        build()
    }

    private fun pickTime(minute: Int, done: (Int) -> Unit) {
        TimePickerDialog(this, { _, h, m -> done(h * 60 + m) }, minute / 60, minute % 60,
            android.text.format.DateFormat.is24HourFormat(this)).show()
    }

    // MARK: Small view helpers

    private fun hhmm(m: Int) = "%02d:%02d".format(m / 60, m % 60)

    private fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun label(s: String, sp: Float) = TextView(this).apply {
        text = s
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        setPadding(0, dp(6), 0, dp(6))
    }

    private fun section(title: String) {
        content.addView(TextView(this).apply {
            text = title
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            alpha = 0.6f
            setPadding(0, dp(24), 0, dp(4))
        })
    }

    private fun button(text: String, onClick: () -> Unit) = Button(this).apply {
        this.text = text
        isAllCaps = false
        setOnClickListener { onClick() }
    }

    private fun row(vararg views: View) {
        val r = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        for (v in views) r.addView(v, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        content.addView(r)
    }

    private fun stepper(text: String, minus: () -> Unit, plus: () -> Unit) {
        val r = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        r.addView(label(text, 16f), LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        r.addView(button("−", minus))
        r.addView(button("+", plus))
        content.addView(r)
    }

    @Suppress("DEPRECATION")
    private fun switch(text: String, on: Boolean, changed: (Boolean) -> Unit) {
        content.addView(Switch(this).apply {
            this.text = text
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            isChecked = on
            setPadding(0, dp(10), 0, dp(10))
            setOnCheckedChangeListener { _, value -> changed(value) }
        })
    }
}
