package com.example.recordd

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import java.util.concurrent.Executors

/**
 * Reminds the user to reactivate call recording after a phone reboot or app update.
 * Uses only `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED` (never Direct Boot).
 */
class BootCompletedReceiver : BroadcastReceiver() {

    companion object {
        private const val CHANNEL_RECOVERY = "recordd_recovery_channel"
        private const val RECOVERY_NOTIFICATION_ID = 9005
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        val isBoot = action == Intent.ACTION_BOOT_COMPLETED
        val isUpdate = action == Intent.ACTION_MY_PACKAGE_REPLACED
        if (!isBoot && !isUpdate) {
            return
        }

        val prefs = RecorderPreferences(context)
        prefs.isArmed = false

        val wantsWireless = prefs.isWirelessPaired &&
            prefs.useWirelessEngine &&
            prefs.recordingStrategy != "oem_only"

        if (isBoot) {
            // On reboot, the UID-2000 daemon and foreground service have definitely stopped.
            prefs.daemonPort = -1
            prefs.daemonToken = null

            val shouldRemind = prefs.shouldStayArmed || wantsWireless
            if (shouldRemind) {
                prefs.wasArmedBeforeReboot = true
                postRecoveryNotification(
                    context = context,
                    isUpdate = false,
                    needsWireless = wantsWireless,
                )
            }
            RecorddQuickSettingsTileService.requestTileUpdate(context)
            return
        }

        // MY_PACKAGE_REPLACED: the UID-2000 ShellAudioDaemon runs under `shell` UID and
        // may still be alive across an app update. Check off the main thread.
        val appContext = context.applicationContext
        val pendingResult = goAsync()
        val executor = Executors.newSingleThreadExecutor()
        executor.execute {
            try {
                val daemonAlive = if (wantsWireless) {
                    WirelessAudioEngineManager.isDaemonAlive(appContext)
                } else {
                    false
                }
                val needsWireless = wantsWireless && !daemonAlive
                if (!daemonAlive && prefs.daemonPort != -1) {
                    prefs.daemonPort = -1
                    prefs.daemonToken = null
                }
                val shouldRemind = prefs.shouldStayArmed || needsWireless
                if (shouldRemind) {
                    prefs.wasArmedBeforeReboot = true
                    postRecoveryNotification(
                        context = appContext,
                        isUpdate = true,
                        needsWireless = needsWireless,
                    )
                }
                RecorddQuickSettingsTileService.requestTileUpdate(appContext)
            } finally {
                executor.shutdown()
                pendingResult.finish()
            }
        }
    }

    private fun postRecoveryNotification(
        context: Context,
        isUpdate: Boolean,
        needsWireless: Boolean,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !DeviceDiagnosticsHelper.hasPermission(context, Manifest.permission.POST_NOTIFICATIONS)
        ) {
            return
        }

        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_RECOVERY,
                NativeStrings.recoveryChannelName(context),
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = NativeStrings.recoveryChannelDesc(context)
                setShowBadge(true)
            }
            nm.createNotificationChannel(channel)
        }

        val launchAction = if (needsWireless) {
            MainActivity.LAUNCH_ACTION_RESUME_AFTER_REBOOT
        } else {
            MainActivity.LAUNCH_ACTION_QUICK_ARM
        }
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_LAUNCH_ACTION, launchAction)
        }
        val pending = PendingIntent.getActivity(
            context,
            9005,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val title = if (isUpdate) {
            NativeStrings.recoveryTitleUpdate(context)
        } else {
            NativeStrings.recoveryTitle(context)
        }
        val body = if (needsWireless) {
            NativeStrings.recoveryBodyWireless(context)
        } else {
            NativeStrings.recoveryBodyStandard(context)
        }

        val notification = NotificationCompat.Builder(context, CHANNEL_RECOVERY)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()

        nm.notify(RECOVERY_NOTIFICATION_ID, notification)
    }
}
