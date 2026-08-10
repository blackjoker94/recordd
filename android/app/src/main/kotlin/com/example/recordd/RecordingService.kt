package com.example.recordd

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.MediaRecorder
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import android.widget.Chronometer
import androidx.core.app.NotificationCompat
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * A foreground service that owns the [MediaRecorder] and shows a persistent
 * notification while recording is active.
 *
 * On Android 14+ (API 34), a foreground service that uses the microphone **must**
 * declare `foregroundServiceType="microphone"` and hold the `RECORD_AUDIO`
 * permission at runtime — otherwise the system kills the service.
 *
 * The persistent notification doubles as the "ongoing visible indicator" required
 * by consent-based recording: the user can always see that recording is active
 * and tap the notification to return to the app.
 *
 * ## Lifecycle
 *
 * - **Start**: Activity sends an intent with [ACTION_START] and an extra
 *   [EXTRA_OUTPUT_PATH] (optional — the service will generate one if absent).
 * - **Stop**: Activity sends an intent with [ACTION_STOP], or the service is
 *   stopped directly via [Context.stopService].
 *
 * The service exposes recording state via a [companion object] so the
 * Activity's platform-channel handler can query it synchronously.
 */
class RecordingService : Service() {

    companion object {
        private const val TAG = "Recordd"

        const val ACTION_START = "com.example.recordd.action.START_RECORDING"
        const val ACTION_STOP  = "com.example.recordd.action.STOP_RECORDING"
        const val EXTRA_OUTPUT_PATH = "output_path"

        private const val NOTIFICATION_ID = 9001
        private const val CHANNEL_ID = "recordd_recording_channel"

        // ── Static state readable from MainActivity ────────────────────────
        @Volatile var isRunning = false
            private set

        @Volatile var currentPath: String? = null
            private set
    }

    private var mediaRecorder: MediaRecorder? = null

    // ── Service lifecycle ────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val path = intent.getStringExtra(EXTRA_OUTPUT_PATH)
                    ?: generateOutputPath()
                startRecording(path)
            }
            ACTION_STOP -> {
                stopRecording()
                stopSelf()
            }
            else -> {
                // Unknown action — just stop.
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        stopRecording()
        super.onDestroy()
    }

    // ── Recording ────────────────────────────────────────────────────────────

    /**
     * Audio sources to try, in order of likelihood to bypass Samsung's
     * call-audio muting policy.
     *
     * - CAMCORDER (5): Associated with video recording; many Samsung HALs
     *   do not apply telephony-call muting to this source.
     * - VOICE_COMMUNICATION (7): Designed for VoIP; Samsung sometimes
     *   exempts it from call restrictions.
     * - VOICE_RECOGNITION (6): Standard workaround; works on some devices.
     * - MIC (1): Raw mic; last resort, usually muted during calls on API 28+.
     */
    private val audioSourcesToTry = intArrayOf(
        MediaRecorder.AudioSource.CAMCORDER,             // 5
        MediaRecorder.AudioSource.VOICE_COMMUNICATION,   // 7
        MediaRecorder.AudioSource.VOICE_RECOGNITION,     // 6
        MediaRecorder.AudioSource.MIC,                   // 1
    )

    private fun startRecording(outputPath: String) {
        // If already recording, stop the previous one first.
        stopRecording()

        for (source in audioSourcesToTry) {
            try {
                Log.d(TAG, "Trying AudioSource=$source for recording...")
                val success = tryStartWithSource(source, outputPath)
                if (success) {
                    Log.i(TAG, "✓ Recording started with AudioSource=$source → $outputPath")
                    return
                }
            } catch (e: Exception) {
                Log.w(TAG, "✗ AudioSource=$source failed: ${e.message}")
                // Clean up the failed recorder and try the next source.
                mediaRecorder?.let {
                    try { it.reset() } catch (_: Exception) {}
                    try { it.release() } catch (_: Exception) {}
                }
                mediaRecorder = null
            }
        }

        Log.e(TAG, "All audio sources failed. Recording cannot start.")
    }

    @Suppress("DEPRECATION")
    private fun tryStartWithSource(source: Int, outputPath: String): Boolean {
        val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(this)
        } else {
            MediaRecorder()
        }

        recorder.apply {
            setAudioSource(source)
            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            setAudioEncodingBitRate(128_000)
            setAudioSamplingRate(44_100)
            setOutputFile(outputPath)
            prepare()
            start()
        }

        mediaRecorder = recorder
        currentPath = outputPath
        isRunning = true

        // Promote to foreground **after** the recorder has started so that the
        // notification accurately reflects "recording in progress".
        promoteToForeground()
        return true
    }

    private fun stopRecording() {
        mediaRecorder?.let {
            try { it.stop() } catch (_: RuntimeException) { /* no audio captured yet */ }
            it.reset()
            it.release()
        }
        mediaRecorder = null
        isRunning = false
        // Note: we intentionally do NOT clear currentPath so the caller can
        // still read the path of the file that was just finished.
    }

    // ── Foreground notification ──────────────────────────────────────────────

    private fun promoteToForeground() {
        val notification = buildNotification()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // API 34+ — must specify the foreground service type.
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        // Tapping the notification returns to the app.
        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val tapPending = PendingIntent.getActivity(
            this, 0, tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // "Stop" action button on the notification itself.
        val stopIntent = Intent(this, RecordingService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this, 1, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)  // built-in mic icon
            .setContentTitle("Recordd — Recording in progress")
            .setContentText("Tap to return to the app")
            .setSubText("Call recording active")
            .setOngoing(true)
            .setUsesChronometer(true)
            .setWhen(System.currentTimeMillis())
            .setContentIntent(tapPending)
            .addAction(
                android.R.drawable.ic_media_pause,
                "Stop recording",
                stopPending
            )
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Call Recording",
                NotificationManager.IMPORTANCE_LOW   // low = no sound, shows in tray
            ).apply {
                description = "Persistent notification shown while a call is being recorded"
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun generateOutputPath(): String {
        val dir = File(getExternalFilesDir(null), "recordings")
        if (!dir.exists()) dir.mkdirs()
        val timestamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        return File(dir, "call_$timestamp.m4a").absolutePath
    }
}
