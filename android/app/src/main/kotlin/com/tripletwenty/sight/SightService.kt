package com.tripletwenty.sight

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.app.KeyguardManager
import com.tripletwenty.sight.core.ActivitySample
import com.tripletwenty.sight.core.BreakClock
import com.tripletwenty.sight.core.ClockEvent
import com.tripletwenty.sight.core.ClockPhase
import kotlin.math.ceil

/**
 * Runs while Sight is on. Counts only time the screen is on and unlocked,
 * treats 20 s or more of screen off / locked as a break, waits during calls,
 * and shows the break overlay (or a notification if overlays aren't allowed).
 */
class SightService : Service() {

    companion object {
        private const val STATUS_ID = 1
        private const val BREAK_ID = 2
        private const val STATUS_CHANNEL = "status"
        private const val BREAK_CHANNEL = "breaks"
        private const val TICK_MS = 5000L

        const val ACTION_BREAK_NOW = "com.tripletwenty.sight.BREAK_NOW"
        const val ACTION_PAUSE_HOUR = "com.tripletwenty.sight.PAUSE_HOUR"
        const val ACTION_RESUME = "com.tripletwenty.sight.RESUME"
        const val ACTION_SETTINGS_CHANGED = "com.tripletwenty.sight.SETTINGS_CHANGED"

        /** The running service, for the settings screen to read its status. */
        @Volatile var current: SightService? = null
            private set

        fun start(context: Context, action: String? = null) {
            val intent = Intent(context, SightService::class.java).setAction(action)
            context.startForegroundService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, SightService::class.java))
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var clock: BreakClock
    private lateinit var overlay: Overlay
    private var lastTick = 0L
    private var awaySince: Long? = null
    private var lastStatusText = ""
    private var inCall = false

    // MARK: Lifecycle

    override fun onCreate() {
        super.onCreate()
        current = this
        clock = BreakClock(Prefs.load(this))
        overlay = Overlay(this)
        createChannels()
        startInForeground()
        registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        })
        lastTick = System.currentTimeMillis()
        if (!isScreenInUse()) awaySince = lastTick
        handler.post(tickRunnable)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startInForeground()
        when (intent?.action) {
            ACTION_BREAK_NOW -> breakNow()
            ACTION_PAUSE_HOUR -> clock.pause(System.currentTimeMillis() + 60 * 60 * 1000L)
            ACTION_RESUME -> clock.resume(System.currentTimeMillis())
            ACTION_SETTINGS_CHANGED -> clock.update(Prefs.load(this))
        }
        updateStatus(force = true)
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        try { unregisterReceiver(screenReceiver) } catch (_: Exception) {}
        overlay.close()
        current = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // MARK: Screen on / off

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    if (awaySince == null) awaySince = System.currentTimeMillis()
                    handler.removeCallbacks(tickRunnable)   // nothing to count while it's off
                }
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    handler.removeCallbacks(tickRunnable)
                    handler.post(tickRunnable)
                }
            }
        }
    }

    private fun isScreenInUse(): Boolean {
        val power = getSystemService(PowerManager::class.java)
        val keyguard = getSystemService(KeyguardManager::class.java)
        return power.isInteractive && !keyguard.isKeyguardLocked
    }

    // MARK: Tick

    private val tickRunnable = object : Runnable {
        override fun run() {
            tick()
            if (getSystemService(PowerManager::class.java).isInteractive) handler.postDelayed(this, TICK_MS)
        }
    }

    private fun tick() {
        val now = System.currentTimeMillis()
        val elapsed = (now - lastTick) / 1000.0
        lastTick = now

        val inUse = isScreenInUse()
        val returning = inUse && awaySince != null
        val events = mutableListOf<ClockEvent>()
        if (inUse) {
            awaySince?.let { since ->
                // Back at the screen: a long enough absence was a break.
                events += clock.noteAway((now - since) / 1000.0, now)
                awaySince = null
            }
        } else if (awaySince == null) {
            awaySince = now
        }

        val audio = getSystemService(AudioManager::class.java)
        inCall = audio.mode == AudioManager.MODE_IN_CALL || audio.mode == AudioManager.MODE_IN_COMMUNICATION

        val sample = ActivitySample(
            restSeconds = awaySince?.let { (now - it) / 1000.0 } ?: 0.0,
            mustWait = inCall,
            withinWorkHours = clock.settings.workHours.contains(now),
            isAway = !inUse,
        )
        // Just back from away: the gap since the last tick wasn't screen time.
        events += clock.tick(now, if (returning) 0.0 else elapsed, sample)
        if (ClockEvent.BreakDue in events) showBreak()
        updateStatus()
    }

    // MARK: Break

    private fun breakNow() {
        if (clock.isOnBreak) return
        if (clock.isPaused) clock.resume(System.currentTimeMillis())
        showBreak()
    }

    private fun showBreak() {
        if (clock.isOnBreak) return
        clock.startBreak(System.currentTimeMillis())
        buzz(longArrayOf(0, 120, 120, 120))
        val seconds = clock.settings.breakSeconds
        val shown = overlay.show(seconds, onFinish = { finishBreak() }, onSkip = {
            clock.skipBreak()
            updateStatus(force = true)
        })
        if (!shown) {
            // No permission to draw over apps: fall back to a notification and a timer.
            notifyBreak("Look about 6 m away", "For $seconds seconds. Let your eyes rest on something far off.")
            handler.postDelayed({ finishBreak() }, seconds * 1000L)
        }
        updateStatus(force = true)
    }

    private fun finishBreak() {
        if (!clock.isOnBreak) return
        clock.finishBreak(System.currentTimeMillis())
        val nm = getSystemService(NotificationManager::class.java)
        nm.cancel(BREAK_ID)
        if (clock.settings.soundEnabled) {
            try { RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))?.play() } catch (_: Exception) {}
        }
        buzz(longArrayOf(0, 250))
        updateStatus(force = true)
    }

    private fun buzz(pattern: LongArray) {
        if (!clock.settings.vibrate) return
        val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION") getSystemService(Vibrator::class.java)
        }
        vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
    }

    // MARK: Notifications

    private fun createChannels() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(STATUS_CHANNEL, "Sight is on", NotificationManager.IMPORTANCE_MIN).apply {
            description = "Shows the time to the next break. Android needs this to keep Sight running."
            setShowBadge(false)
        })
        nm.createNotificationChannel(NotificationChannel(BREAK_CHANNEL, "Breaks", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Break reminders when Sight can't draw over other apps."
        })
    }

    private fun startInForeground() {
        val n = statusNotification(statusText())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(STATUS_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(STATUS_ID, n)
        }
    }

    private fun openAppIntent() = PendingIntent.getActivity(
        this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)

    private fun actionIntent(action: String, code: Int) = PendingIntent.getService(
        this, code, Intent(this, SightService::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE)

    private fun statusNotification(text: String): Notification {
        val b = Notification.Builder(this, STATUS_CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(text)
            .setContentIntent(openAppIntent())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
        if (clock.isPaused) {
            b.addAction(Notification.Action.Builder(null, "Resume", actionIntent(ACTION_RESUME, 1)).build())
        } else {
            b.addAction(Notification.Action.Builder(null, "Break now", actionIntent(ACTION_BREAK_NOW, 2)).build())
            b.addAction(Notification.Action.Builder(null, "Pause 1 hour", actionIntent(ACTION_PAUSE_HOUR, 3)).build())
        }
        return b.build()
    }

    private fun notifyBreak(title: String, text: String) {
        val n = Notification.Builder(this, BREAK_CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(openAppIntent())
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .build()
        getSystemService(NotificationManager::class.java).notify(BREAK_ID, n)
    }

    fun statusText(): String = when (val p = clock.phase) {
        is ClockPhase.Paused -> "Paused until " + android.text.format.DateFormat.getTimeFormat(this).format(java.util.Date(p.untilMillis))
        ClockPhase.OffHours -> "Outside work hours"
        ClockPhase.Waiting -> "Break waiting for your call to end"
        ClockPhase.Due, is ClockPhase.OnBreak -> "Break time"
        ClockPhase.Counting -> {
            val minutes = ceil(clock.remainingSeconds / 60).toInt()
            if (clock.remainingSeconds < 60) "Next break in under a minute of screen time"
            else "Next break in $minutes min of screen time"
        }
    }

    private fun updateStatus(force: Boolean = false) {
        val text = statusText()
        if (!force && text == lastStatusText) return
        lastStatusText = text
        getSystemService(NotificationManager::class.java).notify(STATUS_ID, statusNotification(text))
    }

    val isPaused get() = clock.isPaused
}
