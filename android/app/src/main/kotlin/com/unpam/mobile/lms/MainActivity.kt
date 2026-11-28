package com.unpam.mobile.lms

import android.os.Build
import android.os.Bundle
import android.view.Display
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        enableHighRefreshRate()
    }

    private fun enableHighRefreshRate() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val window = window ?: return
            val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                window.windowManager?.defaultDisplay
            } ?: return

            val currentMode = display.mode
            val modes = display.supportedModes
            var bestMode: Display.Mode = currentMode
            var maxRate = currentMode.refreshRate

            for (mode in modes) {
                val sameResolution =
                    mode.physicalWidth == currentMode.physicalWidth &&
                        mode.physicalHeight == currentMode.physicalHeight
                if (sameResolution && mode.refreshRate > maxRate) {
                    maxRate = mode.refreshRate
                    bestMode = mode
                }
            }

            val params = window.attributes
            params.preferredDisplayModeId = bestMode.modeId
            params.preferredRefreshRate = maxRate
            window.attributes = params
        }
    }
}
