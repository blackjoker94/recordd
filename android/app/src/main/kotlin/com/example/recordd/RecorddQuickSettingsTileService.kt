package com.example.recordd

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Android Quick Settings Tile for checking recording status and toggling
 * call recording in one swipe from the notification shade.
 */
class RecorddQuickSettingsTileService : TileService() {

    companion object {
        fun requestTileUpdate(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
            try {
                requestListeningState(
                    context.applicationContext,
                    ComponentName(context.applicationContext, RecorddQuickSettingsTileService::class.java),
                )
            } catch (_: Exception) {
            }
        }
    }

    override fun onStartListening() {
        super.onStartListening()
        syncTileState()
    }

    override fun onClick() {
        super.onClick()
        val tile = qsTile ?: return
        val currentlyActive = RecordingService.isArmed || RecordingService.isRecording
        if (currentlyActive) {
            val stopIntent = Intent(this, RecordingService::class.java).apply {
                action = RecordingService.ACTION_DISARM
            }
            try {
                startService(stopIntent)
            } catch (_: Exception) {
                RecorderPreferences(this).apply {
                    isArmed = false
                    shouldStayArmed = false
                    wasArmedBeforeReboot = false
                }
            }
            tile.state = Tile.STATE_INACTIVE
            tile.label = NativeStrings.tileLabel(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                tile.subtitle = NativeStrings.tileSubtitleOff(this)
            }
            tile.updateTile()
        } else {
            val launchIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_LAUNCH_ACTION, MainActivity.LAUNCH_ACTION_QUICK_ARM)
            }
            val launchRunnable = Runnable {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        val pending = PendingIntent.getActivity(
                            this,
                            9010,
                            launchIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                        )
                        startActivityAndCollapse(pending)
                    } else {
                        @Suppress("DEPRECATION")
                        startActivityAndCollapse(launchIntent)
                    }
                } catch (_: Exception) {
                }
            }
            if (isLocked) {
                unlockAndRun(launchRunnable)
            } else {
                launchRunnable.run()
            }
        }
    }

    private fun syncTileState() {
        val tile = qsTile ?: return
        val isRec = RecordingService.isRecording
        val isActive = isRec || RecordingService.isArmed
        tile.state = if (isActive) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = NativeStrings.tileLabel(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = when {
                isRec -> NativeStrings.tileSubtitleRecording(this)
                isActive -> NativeStrings.tileSubtitleReady(this)
                else -> NativeStrings.tileSubtitleOff(this)
            }
        }
        tile.updateTile()
    }
}
