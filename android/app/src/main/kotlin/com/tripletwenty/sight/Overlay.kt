package com.tripletwenty.sight

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.ceil

/**
 * The soft break screen, drawn over whatever app is open. It never takes
 * keyboard focus, so typing keeps going to the app underneath.
 */
class Overlay(private val context: Context) {
    private val windowManager = context.getSystemService(WindowManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private var root: View? = null
    private var endsAt = 0L
    private var total = 20
    private var onFinish: (() -> Unit)? = null
    private var onSkip: (() -> Unit)? = null
    private lateinit var number: TextView
    private lateinit var ring: RingView

    val isShowing get() = root != null

    companion object {
        fun canShow(context: Context) = Settings.canDrawOverlays(context)
    }

    fun show(seconds: Int, onFinish: () -> Unit, onSkip: () -> Unit): Boolean {
        if (isShowing) return true
        if (!canShow(context)) return false
        this.onFinish = onFinish
        this.onSkip = onSkip
        total = seconds
        endsAt = System.currentTimeMillis() + seconds * 1000L

        val view = buildView()
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && windowManager.isCrossWindowBlurEnabled) {
            params.flags = params.flags or WindowManager.LayoutParams.FLAG_BLUR_BEHIND
            params.blurBehindRadius = dp(28).toInt()
        }
        view.alpha = 0f
        try {
            windowManager.addView(view, params)
        } catch (e: Exception) {
            return false
        }
        root = view
        view.animate().alpha(1f).setDuration(700).start()
        handler.post(ticker)
        return true
    }

    private val ticker = object : Runnable {
        override fun run() {
            val left = ceil((endsAt - System.currentTimeMillis()) / 1000.0).toInt().coerceAtLeast(0)
            number.text = left.toString()
            ring.fraction = left.toFloat() / total.coerceAtLeast(1)
            if (left <= 0) {
                val done = onFinish
                close()
                done?.invoke()
            } else {
                handler.postDelayed(this, 250)
            }
        }
    }

    private fun skip() {
        val skipped = onSkip
        close()
        skipped?.invoke()
    }

    fun close() {
        handler.removeCallbacks(ticker)
        onFinish = null
        onSkip = null
        val view = root ?: return
        root = null
        view.animate().alpha(0f).setDuration(500).withEndAction {
            try { windowManager.removeView(view) } catch (_: Exception) {}
        }.start()
    }

    private fun buildView(): View {
        val frame = FrameLayout(context)
        frame.setBackgroundColor(Color.argb(200, 12, 22, 34))

        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(32).toInt(), 0, dp(32).toInt(), 0)
        }
        column.addView(ImageView(context).apply {
            setImageResource(R.drawable.ic_eye)
            alpha = 0.85f
        })
        column.addView(text("Look about 6 m away", 30f, Color.WHITE, top = 20))
        column.addView(text("Let your eyes rest on something far off.", 16f, Color.argb(180, 255, 255, 255), top = 10))

        val ringBox = FrameLayout(context)
        ring = RingView(context)
        ringBox.addView(ring, FrameLayout.LayoutParams(dp(120).toInt(), dp(120).toInt()))
        number = text("$total", 40f, Color.WHITE, top = 0).apply { gravity = Gravity.CENTER }
        ringBox.addView(number, FrameLayout.LayoutParams(dp(120).toInt(), dp(120).toInt()))
        column.addView(ringBox, LinearLayout.LayoutParams(dp(120).toInt(), dp(120).toInt()).apply {
            topMargin = dp(28).toInt()
        })

        column.addView(Button(context).apply {
            text = "Skip"
            isAllCaps = false
            setOnClickListener { skip() }
        }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
            topMargin = dp(28).toInt()
        })

        frame.addView(column, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        return frame
    }

    private fun text(s: String, sp: Float, color: Int, top: Int) = TextView(context).apply {
        text = s
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        setTextColor(color)
        gravity = Gravity.CENTER
        layoutParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(top).toInt() }
    }

    private fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), context.resources.displayMetrics)

    /** The countdown ring. */
    private class RingView(context: Context) : View(context) {
        var fraction = 1f
            set(value) { field = value; invalidate() }
        private val stroke = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 6f, context.resources.displayMetrics)
        private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = stroke; color = Color.argb(40, 255, 255, 255)
        }
        private val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = stroke; strokeCap = Paint.Cap.ROUND; color = Color.argb(220, 255, 255, 255)
        }

        override fun onDraw(canvas: Canvas) {
            val r = RectF(stroke, stroke, width - stroke, height - stroke)
            canvas.drawOval(r, track)
            canvas.drawArc(r, -90f, 360f * fraction, false, arc)
        }
    }
}
