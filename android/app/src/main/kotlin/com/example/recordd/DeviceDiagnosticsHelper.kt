package com.example.recordd

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat

object DeviceDiagnosticsHelper {

    fun getDiagnostics(context: Context): Map<String, Any?> {
        val prefs = RecorderPreferences(context)
        val suggestion = OemRecordingImporter.getSuggestedOemFolder()
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager

        val isBatteryIgnored = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            powerManager.isIgnoringBatteryOptimizations(context.packageName)
        } else {
            true
        }

        val hasPhone = hasPermission(context, Manifest.permission.READ_PHONE_STATE)
        val hasAudio = hasPermission(context, Manifest.permission.RECORD_AUDIO)
        val hasNotification = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            hasPermission(context, Manifest.permission.POST_NOTIFICATIONS)
        } else {
            true
        }
        val hasCallLog = hasPermission(context, Manifest.permission.READ_CALL_LOG)
        val hasContacts = hasPermission(context, Manifest.permission.READ_CONTACTS)

        if (!RecordingService.isArmed && !RecordingService.isRecording && prefs.isArmed) {
            prefs.isArmed = false
        }

        return mapOf(
            "manufacturer" to (Build.MANUFACTURER ?: "Unknown"),
            "brand" to (Build.BRAND ?: "Unknown"),
            "model" to (Build.MODEL ?: "Unknown"),
            "sdkInt" to Build.VERSION.SDK_INT,
            "androidRelease" to (Build.VERSION.RELEASE ?: "Unknown"),
            "isAccessibilityEnabled" to CallRecorderAccessibilityService.isEnabledInSettings(context),
            "isBatteryOptimizationIgnored" to isBatteryIgnored,
            "isWirelessEngineSupported" to WirelessAudioEngineManager.isWirelessDebuggingSupported(),
            "isWirelessPaired" to WirelessAudioEngineManager.isPaired(context),
            "isWirelessPairingActive" to WirelessPairingService.isRunning,
            "isWirelessEngineRunning" to WirelessAudioEngineManager.isDaemonAlive(context),
            "isWifiConnected" to isWifiConnected(context),
            "isDeveloperOptionsEnabled" to isDeveloperOptionsEnabled(context),
            "wasArmedBeforeReboot" to prefs.wasArmedBeforeReboot,
            "hasPhonePermission" to hasPhone,
            "hasAudioPermission" to hasAudio,
            "hasNotificationPermission" to hasNotification,
            "hasCallLogPermission" to hasCallLog,
            "hasContactsPermission" to hasContacts,
            "suggestedOemFolderPath" to suggestion.displayPath,
            "suggestedOemBrandLabel" to suggestion.brandLabel,
            "oemFolderUri" to prefs.oemFolderUri,
            "oemFolderLabel" to prefs.oemFolderLabel,
            "isServiceArmed" to RecordingService.isArmed,
            "isRecording" to RecordingService.isRecording,
            "activeAudioSource" to RecordingService.activeAudioSource,
            "isAudioSilenced" to RecordingService.isAudioSilenced,
        )
    }

    fun hasPermission(context: Context, permission: String): Boolean {
        return ContextCompat.checkSelfPermission(context, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun openAppInfoSettings(activity: Activity) {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.fromParts("package", activity.packageName, null)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
    }

    fun openAccessibilitySettings(activity: Activity) {
        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
    }

    fun isWifiConnected(context: Context): Boolean {
        return try {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
            val network = cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(network) ?: return false
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
        } catch (_: Exception) {
            false
        }
    }

    fun isDeveloperOptionsEnabled(context: Context): Boolean {
        return try {
            Settings.Global.getInt(
                context.contentResolver,
                Settings.Global.DEVELOPMENT_SETTINGS_ENABLED,
                0,
            ) == 1
        } catch (_: Exception) {
            false
        }
    }

    fun openWifiSettings(activity: Activity) {
        val candidates = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(Intent(Settings.Panel.ACTION_WIFI))
            }
            add(Intent(Settings.ACTION_WIFI_SETTINGS))
            add(Intent(Settings.ACTION_SETTINGS))
        }
        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                activity.startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
    }

    fun openAboutPhoneSettings(activity: Activity) {
        val candidates = listOf(
            Intent(Settings.ACTION_DEVICE_INFO_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                activity.startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
    }

    fun openDeveloperOptions(activity: Activity) {
        val candidates = listOf(
            Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS),
            Intent(Settings.ACTION_DEVICE_INFO_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                activity.startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
    }

    @SuppressLint("BatteryLife")
    fun requestIgnoreBatteryOptimizations(activity: Activity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val pm = activity.getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(activity.packageName)) return

        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${activity.packageName}")
            }
            activity.startActivity(intent)
        } catch (_: Exception) {
            val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(fallback)
        }
    }
}
