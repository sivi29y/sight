package com.tripletwenty.sight.wear

import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.WindowManager
import kotlin.math.ceil
import kotlin.math.min

/** The break countdown, filling the watch screen. Tap to close it early. */
class BreakActivity : Activity() {
    companion object {
        @Volatile var current: BreakActivity? = null
            private set
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var ring: RingView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        ring = RingView(this)
        ring.setOnClickListener { finish() }
        setContentView(ring)
    }

    override fun onResume() {
        super.onResume()
        current = this
        show()
    }

    override fun onPause() {
        if (current === this) current = null
        handler.removeCallbacksAndMessages(null)
        super.onPause()
    }

    /** Start or restart the countdown from the current break. */
    fun show() {
        handler.removeCallbacksAndMessages(null)
        val ends = BreakAlert.endsAt
        if (ends == null || ends <= System.currentTimeMillis()) { finish(); return }
        ring.total = BreakAlert.totalSeconds
        ring.endsAt = ends
        ring.done = false
        tick()
    }

    private fun tick() {
        ring.invalidate()
        val ends = ring.endsAt
        if (ends != null && System.currentTimeMillis() >= ends) { BreakAlert.done(this); return }
        handler.postDelayed({ tick() }, 200)
    }

    /** Show "Done" for a moment, then close. */
    fun finishDone() {
        handler.removeCallbacksAndMessages(null)
        ring.done = true
        ring.invalidate()
        handler.postDelayed({ finish() }, 1500)
    }
}

class RingView(context: Context) : View(context) {
    var endsAt: Long? = null
    var total = 0
    var done = false

    private val density = resources.displayMetrics.density
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = 6 * density; color = Color.argb(40, 255, 255, 255)
    }
    private val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = 6 * density; strokeCap = Paint.Cap.ROUND
        color = Color.argb(220, 255, 255, 255)
    }
    private val big = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textAlign = Paint.Align.CENTER; textSize = 44 * density
    }
    private val small = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(200, 255, 255, 255); textAlign = Paint.Align.CENTER; textSize = 14 * density
    }
    private val box = RectF()

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(Color.rgb(13, 23, 36))
        val cx = width / 2f
        val cy = height / 2f
        if (done) {
            canvas.drawText("Done", cx, cy + big.textSize / 3, big)
            return
        }
        val left = endsAt?.let { ceil((it - System.currentTimeMillis()) / 1000.0).toInt().coerceAtLeast(0) } ?: 0
        val r = min(width, height) * 0.30f
        val ringY = cy + 10 * density
        box.set(cx - r, ringY - r, cx + r, ringY + r)
        canvas.drawCircle(cx, ringY, r, track)
        canvas.drawArc(box, -90f, 360f * left / total.coerceAtLeast(1), false, arc)
        canvas.drawText("$left", cx, ringY + big.textSize / 3, big)
        canvas.drawText("Look about 6 m away", cx, ringY - r - 12 * density, small)
    }
}
