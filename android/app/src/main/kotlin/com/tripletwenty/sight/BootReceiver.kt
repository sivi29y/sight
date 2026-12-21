package com.tripletwenty.sight

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Starts Sight again after the phone restarts or the app is updated, if it was on. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (Prefs.isRunning(context)) SightService.start(context)
    }
}
