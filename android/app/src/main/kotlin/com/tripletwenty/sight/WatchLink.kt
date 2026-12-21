package com.tripletwenty.sight

import android.content.Context
import com.google.android.gms.wearable.Wearable

/**
 * Tells Sight on a paired Wear OS watch about breaks, straight to the watch app
 * (not as a phone notification, which many watches hold back while the phone is in use).
 * Does nothing when no watch is connected or Google Play services is missing.
 */
object WatchLink {
    const val START = "/sight/break/start"    // payload: break length in seconds, as text
    const val DONE = "/sight/break/done"      // break finished: one short tap
    const val CANCEL = "/sight/break/cancel"  // skipped or stopped: no tap

    fun breakStarted(context: Context, seconds: Int) = send(context, START, seconds.toString())
    fun breakDone(context: Context) = send(context, DONE)
    fun breakCancelled(context: Context) = send(context, CANCEL)

    private fun send(context: Context, path: String, text: String = "") {
        val app = context.applicationContext
        try {
            Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
                val messages = Wearable.getMessageClient(app)
                for (node in nodes) messages.sendMessage(node.id, path, text.toByteArray())
            }
        } catch (_: Exception) {
            // No Play services on this phone: there's no watch to tell.
        }
    }
}
