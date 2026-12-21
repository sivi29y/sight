package com.tripletwenty.sight.wear

import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService

/** Receives break messages from the Sight phone app (see the phone's WatchLink). */
class BreakListener : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            "/sight/break/start" -> {
                val seconds = String(event.data).toIntOrNull()?.coerceIn(5, 300) ?: 20
                BreakAlert.start(this, seconds)
            }
            "/sight/break/done" -> BreakAlert.done(this)
            "/sight/break/cancel" -> BreakAlert.cancel(this)
        }
    }
}
