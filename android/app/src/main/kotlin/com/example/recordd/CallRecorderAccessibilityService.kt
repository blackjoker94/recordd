package com.example.recordd

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityEvent

/**
 * Minimal AccessibilityService used solely to preserve microphone capture
 * eligibility during active cellular calls on non-rooted Android 10–15+
 * devices. Does not retrieve or inspect any window content.
 */
class CallRecorderAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "RecorddA11y"

        @Volatile
        var isConnected: Boolean = false
            private set

        fun isEnabledInSettings(context: Context): Boolean {
            if (isConnected) return true
            val enabledServices = try {
                Settings.Secure.getString(
                    context.contentResolver,
                    Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
                )
            } catch (_: Exception) {
                null
            } ?: return false

            val fullName = "${context.packageName}/${CallRecorderAccessibilityService::class.java.name}"
            val shortName = "${context.packageName}/.${CallRecorderAccessibilityService::class.java.simpleName}"
            return enabledServices
                .split(':')
                .any { entry ->
                    entry.equals(fullName, ignoreCase = true) ||
                        entry.equals(shortName, ignoreCase = true)
                }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isConnected = true
        Log.i(TAG, "Call audio helper AccessibilityService connected")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Intentionally no-op: we do not read, store, or transmit screen content.
    }

    override fun onInterrupt() {
        // No-op.
    }

    override fun onUnbind(intent: Intent?): Boolean {
        isConnected = false
        Log.i(TAG, "Call audio helper AccessibilityService unbound")
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        isConnected = false
        super.onDestroy()
    }
}
