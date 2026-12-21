package com.tripletwenty.sight.wear

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.VibratorManager

/**
 * A break on the watch: a tap on the wrist with no sound, an alert that opens the
 * countdown, and one short tap when the break is over. Do Not Disturb, Theater
 * and Bedtime modes are respected.
 */
object BreakAlert {
    private const val CHANNEL = "breaks"
    private const val ID = 1

    /** When the current break ends, or null when there is none. */
    @Volatile var endsAt: Long? = null
        private set

    /** The current break's length in seconds. */
    @Volatile var totalSeconds = 20
        private set

    private val handler = Handler(Looper.getMainLooper())

    fun start(context: Context, seconds: Int) {
        val app = context.applicationContext
        handler.removeCallbacksAndMessages(null)
        endsAt = System.currentTimeMillis() + seconds * 1000L
        totalSeconds = seconds
        // The watch times the end itself, so the end tap comes on time even if the
        // phone's message is late. The phone's own "done" then changes nothing.
        handler.postDelayed({ done(app) }, seconds * 1000L)
        val nm = context.getSystemService(NotificationManager::class.java)
        createChannel(nm)
        val open = PendingIntent.getActivity(context, 0,
            Intent(context, BreakActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Look about 6 m away")
            .setContentText("For $seconds seconds. Tap for the countdown.")
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(open)
            .setAutoCancel(true)
            .setTimeoutAfter(seconds * 1000L)
            .build()
        nm.notify(ID, n)
        BreakActivity.current?.show()
    }

    fun done(context: Context) {
        handler.removeCallbacksAndMessages(null)
        if (endsAt == null) return
        endsAt = null
        context.getSystemService(NotificationManager::class.java).cancel(ID)
        BreakActivity.current?.finishDone()
        tap(context)
    }

    fun cancel(context: Context) {
        handler.removeCallbacksAndMessages(null)
        endsAt = null
        context.getSystemService(NotificationManager::class.java).cancel(ID)
        BreakActivity.current?.finish()
    }

    /** One short tap, unless the watch is in a quiet mode. */
    private fun tap(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL) return
        context.getSystemService(VibratorManager::class.java).defaultVibrator
            .vibrate(VibrationEffect.createOneShot(180, VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private fun createChannel(nm: NotificationManager) {
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Breaks", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "A tap on the wrist when it's time to look away."
            setSound(null, null)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 160, 120, 160)
        })
    }
}
