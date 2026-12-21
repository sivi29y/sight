package com.tripletwenty.sight.wear

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.google.android.gms.wearable.Wearable

/** The watch app's only screen: what Sight does here, whether the phone is connected, and a test. */
class MainActivity : Activity() {
    private lateinit var status: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (resources.displayMetrics.density * 16).toInt()
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(pad, pad * 2, pad, pad * 2)
        }
        column.addView(TextView(this).apply { text = "Sight"; textSize = 18f; gravity = Gravity.CENTER })
        column.addView(TextView(this).apply {
            text = "When your phone says it's time for a break, Sight taps your wrist here."
            textSize = 13f; gravity = Gravity.CENTER; alpha = 0.8f
        })
        status = TextView(this).apply { textSize = 12f; gravity = Gravity.CENTER; alpha = 0.6f; setPadding(0, pad / 2, 0, pad / 2) }
        column.addView(status)
        column.addView(Button(this).apply {
            text = "Try a break in 5 s"
            gravity = Gravity.CENTER
            setOnClickListener {
                status.text = "Lower your wrist…"
                Handler(Looper.getMainLooper()).postDelayed({ BreakAlert.start(applicationContext, 20) }, 5000)
            }
        })
        setContentView(ScrollView(this).apply { addView(column) })

        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onResume() {
        super.onResume()
        if (BreakAlert.endsAt != null) {
            startActivity(Intent(this, BreakActivity::class.java))
            return
        }
        status.text = "Looking for your phone…"
        Wearable.getNodeClient(this).connectedNodes
            .addOnSuccessListener { nodes ->
                status.text = if (nodes.isEmpty()) "Phone not connected" else "Connected to ${nodes.first().displayName}"
            }
            .addOnFailureListener { status.text = "Phone not connected" }
    }
}
