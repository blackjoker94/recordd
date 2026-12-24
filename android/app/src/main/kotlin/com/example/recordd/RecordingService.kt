package com.example.recordd

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.CallLog
import android.provider.ContactsContract
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/**
 * Persistent foreground service owning call-state detection, speakerphone
 * fallback routing, [SmartAudioCaptureEngine] capture, and post-call OEM
 * native recording auto-import.
 *
 * On Android 14+ (API 34+), [ACTION_ARM] MUST be started while the Activity
 * is visible; the service immediately promotes itself to foreground with
 * `FOREGROUND_SERVICE_TYPE_MICROPHONE` so it can legitimately start
 * [android.media.AudioRecord] later when a call connects in the background.
 */
class RecordingService : Service(), SmartCaptureListener {

    companion object {
        private const val TAG = "RecorddService"

        const val ACTION_ARM = "com.example.recordd.action.ARM"
        const val ACTION_DISARM = "com.example.recordd.action.DISARM"
        const val ACTION_START_RECORDING = "com.example.recordd.action.START_RECORDING"
        const val ACTION_STOP_RECORDING = "com.example.recordd.action.STOP_RECORDING"
        const val ACTION_TOGGLE_SPEAKER = "com.example.recordd.action.TOGGLE_SPEAKER"
        const val ACTION_SET_SPEAKER = "com.example.recordd.action.SET_SPEAKER"
        const val ACTION_REFRESH_SETTINGS = "com.example.recordd.action.REFRESH_SETTINGS"
        const val EXTRA_SPEAKER_ENABLED = "com.example.recordd.extra.SPEAKER_ENABLED"

        private const val STATUS_NOTIFICATION_ID = 9001
        private const val PROMPT_NOTIFICATION_ID = 9002
        private const val CHANNEL_STATUS = "recordd_status_channel"
        private const val CHANNEL_PROMPT = "recordd_prompt_channel"

        @Volatile
        var isArmed: Boolean = false
            private set

        @Volatile
        var isRecording: Boolean = false
            private set

        @Volatile
        var currentCallState: String = "IDLE"
            private set

        @Volatile
        var activeAudioSource: String? = null
            private set

        @Volatile
        var isAudioSilenced: Boolean = false
            private set

        @Volatile
        var recordingStartedAtMs: Long = 0L
            private set

        @Volatile
        var lastCallerNumber: String? = null
            private set

        @Volatile
        var lastCallerName: String? = null
            private set

        @Volatile
        var lastWarningMessage: String? = null
            private set

        @Volatile
        private var pendingSpeakerState: Boolean? = null

        @Volatile
        private var pendingSpeakerUntilMs: Long = 0L

        @Volatile
        var onStateEvent: ((Map<String, Any?>) -> Unit)? = null

        fun buildSnapshotMap(context: Context): Map<String, Any?> {
            val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            val engineStatus = when {
                isRecording -> "recording"
                isArmed -> "armed"
                else -> "idle"
            }
            return mapOf(
                "type" to "snapshot",
                "callState" to currentCallState,
                "engineStatus" to engineStatus,
                "callerNumber" to lastCallerNumber,
                "callerName" to lastCallerName,
                "activeAudioSource" to activeAudioSource,
                "isSilenced" to isAudioSilenced,
                "isSpeakerphoneOn" to isSpeakerActive(audioManager),
                "recordingStartedAtMs" to if (isRecording) recordingStartedAtMs else null,
                "warningMessage" to lastWarningMessage,
            )
        }

        @Suppress("DEPRECATION")
        private fun isSpeakerActive(am: AudioManager?): Boolean {
            val overrideState = pendingSpeakerState
            if (overrideState != null && System.currentTimeMillis() < pendingSpeakerUntilMs) {
                return overrideState
            }
            if (am == null) return false
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                am.communicationDevice?.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER ||
                    am.isSpeakerphoneOn
            } else {
                am.isSpeakerphoneOn
            }
        }
    }

    private lateinit var prefs: RecorderPreferences
    private lateinit var telephonyManager: TelephonyManager
    private lateinit var audioManager: AudioManager
    private lateinit var captureEngine: SmartAudioCaptureEngine

    private val mainHandler = Handler(Looper.getMainLooper())
    private val captureExecutor = Executors.newSingleThreadExecutor()
    private val postProcessExecutor = Executors.newSingleThreadExecutor()
    private val captureGeneration = AtomicLong(0L)
    private val resultIdSeq = AtomicLong(0L)
    private var speakerVerifyRunnable: Runnable? = null

    private var telephonyCallback: TelephonyCallback? = null

    @Suppress("DEPRECATION")
    private var phoneStateListener: PhoneStateListener? = null
    private var phoneStateReceiver: BroadcastReceiver? = null
    private var isListeningToCalls = false

    @Volatile
    private var speakerWasOnBeforeCall = false

    @Volatile
    private var weEnabledSpeaker = false

    @Volatile
    private var speakerFallbackAttemptedThisCall = false
    private var callStartedAtMs = 0L
    private var pendingStartRunnable: Runnable? = null

    @Volatile
    private var usingShizukuCapture = false

    // ── Lifecycle ────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        prefs = RecorderPreferences(this)
        telephonyManager = getSystemService(TELEPHONY_SERVICE) as TelephonyManager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        captureEngine = SmartAudioCaptureEngine(this, this)
        createNotificationChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_ARM -> handleArm()
            ACTION_DISARM -> handleDisarm()
            ACTION_START_RECORDING -> handleStartRecordingNow()
            ACTION_STOP_RECORDING -> handleStopRecordingNow(callEnded = false)
            ACTION_TOGGLE_SPEAKER -> handleToggleSpeaker()
            ACTION_SET_SPEAKER -> {
                val enabled = intent.getBooleanExtra(EXTRA_SPEAKER_ENABLED, false)
                handleSetSpeaker(enabled)
            }
            ACTION_REFRESH_SETTINGS -> {
                if (isArmed) {
                    if (!isRecording && prefs.useShizukuEngine && ShizukuCaptureManager.hasPermission()) {
                        captureExecutor.execute { ShizukuCaptureManager.ensureService(this) }
                    }
                    updateStatusNotification()
                    emitSnapshot()
                }
            }
            else -> {
                if (!isArmed && !isRecording) {
                    stopSelf()
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        captureGeneration.incrementAndGet()
        pendingStartRunnable?.let { mainHandler.removeCallbacks(it) }
        speakerVerifyRunnable?.let { mainHandler.removeCallbacks(it) }
        speakerVerifyRunnable = null
        if (isRecording) {
            if (usingShizukuCapture) {
                ShizukuCaptureManager.stopCapture()
            } else {
                captureEngine.stop()
            }
            usingShizukuCapture = false
            isRecording = false
        }
        ShizukuCaptureManager.unbind(remove = true)
        restoreSpeakerphoneIfNeeded()
        stopListeningToCallState()
        isArmed = false
        prefs.isArmed = false
        captureExecutor.shutdown()
        postProcessExecutor.shutdown()
        super.onDestroy()
    }

    // ── Actions ──────────────────────────────────────────────────────────────

    private fun handleArm() {
        lastWarningMessage = null
        // CRITICAL (Android 14+): promote to foreground FIRST before any AudioRecord call.
        if (!promoteToForeground(isRecordingNow = isRecording)) {
            lastWarningMessage = "Could not start background microphone service. Open the app and grant permissions."
            emitSnapshot()
            stopSelf()
            return
        }

        isArmed = true
        prefs.isArmed = true
        startListeningToCallState()
        updateStatusNotification()

        if (prefs.useShizukuEngine && ShizukuCaptureManager.hasPermission()) {
            captureExecutor.execute {
                ShizukuCaptureManager.ensureService(this)
            }
        }

        // Query current call state immediately in case the user armed mid-call.
        val state = readCurrentCallState()
        currentCallState = callStateToString(state)
        emitSnapshot()

        if (state == TelephonyManager.CALL_STATE_OFFHOOK) {
            if (callStartedAtMs == 0L) callStartedAtMs = System.currentTimeMillis()
            if (prefs.recordingStrategy != "oem_only" && !isRecording) {
                if (prefs.autoRecordOnConnect) {
                    scheduleRecordingStart(delayMs = 250)
                } else {
                    showCallConfirmNotification()
                }
            }
        }
    }

    private fun handleDisarm() {
        captureGeneration.incrementAndGet()
        pendingStartRunnable?.let { mainHandler.removeCallbacks(it) }
        pendingStartRunnable = null
        cancelPromptNotification()

        stopListeningToCallState()
        isArmed = false
        prefs.isArmed = false
        lastWarningMessage = null

        val capturedNumber = lastCallerNumber
        val capturedName = lastCallerName
        lastCallerNumber = null
        lastCallerName = null
        callStartedAtMs = 0L
        speakerFallbackAttemptedThisCall = false

        captureExecutor.execute {
            val result = if (isRecording) {
                val res = if (usingShizukuCapture) {
                    ShizukuCaptureManager.stopCapture()
                } else {
                    captureEngine.stop()
                }
                usingShizukuCapture = false
                isRecording = false
                activeAudioSource = null
                isAudioSilenced = false
                recordingStartedAtMs = 0L
                restoreSpeakerphoneIfNeeded()
                res
            } else {
                captureEngine.stop()
                ShizukuCaptureManager.stopCapture()
                null
            }

            if (result != null) {
                enqueueOnDeviceResult(result, capturedNumber, capturedName)
            }
            ShizukuCaptureManager.unbind(remove = true)

            mainHandler.post {
                emitSnapshot()
                if (!isArmed && !isRecording) {
                    stopForegroundAndSelf()
                }
            }
        }
    }

    private fun handleStartRecordingNow() {
        cancelPromptNotification()
        if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.RECORD_AUDIO)) {
            lastWarningMessage = "Microphone permission is required to record calls."
            emitSnapshot()
            return
        }
        if (!promoteToForeground(isRecordingNow = isRecording)) {
            lastWarningMessage = "Open Recordd and tap Arm Recorder first (Android 14+ rule)."
            emitSnapshot()
            return
        }
        if (DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_PHONE_STATE) &&
            !isListeningToCalls
        ) {
            startListeningToCallState()
        }
        startCaptureAsync()
    }

    private fun handleStopRecordingNow(callEnded: Boolean) {
        captureGeneration.incrementAndGet()
        pendingStartRunnable?.let { mainHandler.removeCallbacks(it) }
        pendingStartRunnable = null
        cancelPromptNotification()

        val capturedNumber = lastCallerNumber
        val capturedName = lastCallerName
        val callStart = callStartedAtMs
        val strategy = prefs.recordingStrategy
        val shouldSyncOem = callEnded &&
            prefs.oemFolderUri != null &&
            strategy != "on_device_only"

        captureExecutor.execute {
            val result = if (isRecording) {
                val res = if (usingShizukuCapture) {
                    ShizukuCaptureManager.stopCapture()
                } else {
                    captureEngine.stop()
                }
                usingShizukuCapture = false
                isRecording = false
                activeAudioSource = null
                isAudioSilenced = false
                recordingStartedAtMs = 0L
                restoreSpeakerphoneIfNeeded()
                res
            } else {
                null
            }

            mainHandler.post {
                if (isArmed) {
                    updateStatusNotification()
                }
                emitSnapshot()
            }

            if (result != null || shouldSyncOem) {
                postProcessExecutor.execute {
                    try {
                        var resolvedNumber = capturedNumber
                        var resolvedName = capturedName

                        if (callEnded &&
                            resolvedNumber == null &&
                            DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_CALL_LOG)
                        ) {
                            try {
                                Thread.sleep(1_200)
                            } catch (_: InterruptedException) {
                            }
                            var callLogInfo = queryLatestCallLogEntry(callStart)
                            if (callLogInfo == null) {
                                try {
                                    Thread.sleep(800)
                                } catch (_: InterruptedException) {
                                }
                                callLogInfo = queryLatestCallLogEntry(callStart)
                            }
                            if (callLogInfo != null) {
                                resolvedNumber = callLogInfo.first
                                resolvedName = callLogInfo.second ?: resolveContactName(callLogInfo.first)
                            }
                        } else if (resolvedNumber != null && resolvedName == null) {
                            resolvedName = resolveContactName(resolvedNumber)
                        }

                        val windowMs = if (callStart > 0L) {
                            (System.currentTimeMillis() - callStart + 60_000L)
                                .coerceIn(180_000L, 6 * 3_600_000L)
                        } else {
                            180_000L
                        }

                        val deferSilencedHybrid = shouldSyncOem &&
                            strategy == "hybrid" &&
                            result != null &&
                            result.wasSilenced

                        if (deferSilencedHybrid) {
                            val imported = syncPostCallOemWithRetry(
                                windowMs = windowMs,
                                fallbackNumber = resolvedNumber,
                                fallbackName = resolvedName,
                            )
                            if (imported.isNotEmpty()) {
                                // Safe Hybrid upgrade: drop the silenced on-device file before it ever hits Hive.
                                val onDeviceFile = File(result.filePath)
                                if (onDeviceFile.exists()) {
                                    onDeviceFile.delete()
                                }
                                imported.forEach { enqueueAndEmitCompleted(it) }
                            } else {
                                enqueueOnDeviceResult(result, resolvedNumber, resolvedName)
                            }
                        } else {
                            if (result != null) {
                                enqueueOnDeviceResult(result, resolvedNumber, resolvedName)
                            }

                            if (shouldSyncOem) {
                                val imported = syncPostCallOemWithRetry(
                                    windowMs = windowMs,
                                    fallbackNumber = resolvedNumber,
                                    fallbackName = resolvedName,
                                )
                                imported.forEach { enqueueAndEmitCompleted(it) }
                            }
                        }
                    } finally {
                        mainHandler.post {
                            if (!isArmed && !isRecording) {
                                stopForegroundAndSelf()
                            }
                        }
                    }
                }
            } else {
                mainHandler.post {
                    if (!isArmed && !isRecording) {
                        stopForegroundAndSelf()
                    }
                }
            }
        }
    }

    private fun handleToggleSpeaker() {
        val next = !isSpeakerActive(audioManager)
        handleSetSpeaker(next)
    }

    private fun handleSetSpeaker(enabled: Boolean) {
        pendingSpeakerState = enabled
        pendingSpeakerUntilMs = System.currentTimeMillis() + 350L
        setSpeakerphone(enabled)
        weEnabledSpeaker = enabled
        if (enabled && !isAudioSilenced) {
            lastWarningMessage = null
        }
        if (isArmed || isRecording) {
            updateStatusNotification()
        }
        emitSnapshot()

        speakerVerifyRunnable?.let { mainHandler.removeCallbacks(it) }
        val verifyTask = Runnable {
            pendingSpeakerState = null
            if (isArmed || isRecording) {
                updateStatusNotification()
            }
            emitSnapshot()
        }
        speakerVerifyRunnable = verifyTask
        mainHandler.postDelayed(verifyTask, 360L)
    }

    private fun syncPostCallOemWithRetry(
        windowMs: Long,
        fallbackNumber: String?,
        fallbackName: String?,
    ): List<Map<String, Any?>> {
        try {
            Thread.sleep(2_000L)
        } catch (_: InterruptedException) {
            return emptyList()
        }
        var imported = OemRecordingImporter.syncNewRecordings(
            context = this,
            recentCallWindowMs = windowMs,
            fallbackNumber = fallbackNumber,
            fallbackName = fallbackName,
        )
        if (imported.isEmpty() && prefs.oemFolderUri != null) {
            try {
                Thread.sleep(2_500L)
            } catch (_: InterruptedException) {
                return emptyList()
            }
            imported = OemRecordingImporter.syncNewRecordings(
                context = this,
                recentCallWindowMs = windowMs,
                fallbackNumber = fallbackNumber,
                fallbackName = fallbackName,
            )
        }
        return imported
    }

    // ── Capture startup ──────────────────────────────────────────────────────

    private fun scheduleRecordingStart(delayMs: Long) {
        pendingStartRunnable?.let { mainHandler.removeCallbacks(it) }
        val task = Runnable {
            if (isArmed && !isRecording && currentCallState == "OFFHOOK") {
                startCaptureAsync()
            }
        }
        pendingStartRunnable = task
        mainHandler.postDelayed(task, delayMs)
    }

    private fun startCaptureAsync() {
        if (isRecording) return
        if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.RECORD_AUDIO)) {
            lastWarningMessage = "RECORD_AUDIO permission missing."
            emitSnapshot()
            return
        }

        speakerFallbackAttemptedThisCall = false
        lastWarningMessage = null

        val shouldForceSpeakerFirst = prefs.speakerFallbackMode == "always" &&
            !isExternalAudioDeviceConnected()
        val gen = captureGeneration.incrementAndGet()

        captureExecutor.execute {
            try {
                if (captureGeneration.get() != gen) return@execute

                val basePath = generateOutputBasePath(lastCallerName, lastCallerNumber)
                val config = CaptureConfig(
                    outputBasePathWithoutExt = basePath,
                    sourceMode = prefs.audioSourceMode,
                    accessibilityActive = CallRecorderAccessibilityService.isEnabledInSettings(this),
                    autoGainEnabled = prefs.autoGainEnabled,
                    gainLevel = prefs.gainLevel,
                )

                // Tier 1: Shizuku UID-2000 digital two-way telephony capture (no speakerphone needed).
                if (prefs.useShizukuEngine && ShizukuCaptureManager.hasPermission()) {
                    if (captureGeneration.get() != gen) return@execute
                    usingShizukuCapture = true
                    val started = ShizukuCaptureManager.startCapture(this, config, this)
                    if (started) {
                        if (captureGeneration.get() != gen) {
                            val aborted = ShizukuCaptureManager.stopCapture()
                            aborted?.filePath?.let { path ->
                                try {
                                    File(path).delete()
                                } catch (_: Exception) {
                                }
                            }
                            usingShizukuCapture = false
                            isRecording = false
                            activeAudioSource = null
                            isAudioSilenced = false
                            recordingStartedAtMs = 0L
                            restoreSpeakerphoneIfNeeded()
                            mainHandler.post {
                                if (isArmed) updateStatusNotification()
                                emitSnapshot()
                            }
                        }
                        return@execute
                    }
                    usingShizukuCapture = false
                    Log.w(TAG, "Shizuku digital capture unavailable; falling back to SmartAudioCaptureEngine")
                }

                if (captureGeneration.get() != gen) return@execute

                // Tier 2/3: On-device AudioRecord fallback (with optional speakerphone routing).
                if (shouldForceSpeakerFirst) {
                    speakerWasOnBeforeCall = isSpeakerActive(audioManager)
                    if (!speakerWasOnBeforeCall) {
                        setSpeakerphone(true)
                        weEnabledSpeaker = true
                        try {
                            Thread.sleep(600)
                        } catch (_: InterruptedException) {
                        }
                    }
                }

                if (captureGeneration.get() != gen) {
                    restoreSpeakerphoneIfNeeded()
                    return@execute
                }

                val started = captureEngine.start(config)
                if (started && captureGeneration.get() != gen) {
                    val aborted = captureEngine.stop()
                    aborted?.filePath?.let { path ->
                        try {
                            File(path).delete()
                        } catch (_: Exception) {
                        }
                    }
                    usingShizukuCapture = false
                    isRecording = false
                    activeAudioSource = null
                    isAudioSilenced = false
                    recordingStartedAtMs = 0L
                    restoreSpeakerphoneIfNeeded()
                    mainHandler.post {
                        if (isArmed) updateStatusNotification()
                        emitSnapshot()
                    }
                }
            } catch (t: Throwable) {
                Log.e(TAG, "Unexpected capture startup error: ${t.message}", t)
                onError("Could not start recording: ${t.message ?: "unknown error"}")
            }
        }
    }

    // ── SmartCaptureListener ─────────────────────────────────────────────────

    override fun onStarted(audioSourceName: String, wasSilenced: Boolean) {
        isRecording = true
        activeAudioSource = audioSourceName
        isAudioSilenced = wasSilenced
        recordingStartedAtMs = System.currentTimeMillis()
        lastWarningMessage = when {
            wasSilenced -> "OS muted mic capture. Start Shizuku or enable speakerphone."
            !usingShizukuCapture && !isSpeakerActive(audioManager) ->
                "Mic-only capture (start Shizuku or turn on speaker for both voices)."
            else -> null
        }
        mainHandler.post {
            updateStatusNotification()
            emitSnapshot()
        }
    }

    override fun onSilenceStateChanged(isSilenced: Boolean) {
        isAudioSilenced = isSilenced
        if (isSilenced &&
            prefs.speakerFallbackMode == "when_silenced" &&
            !speakerFallbackAttemptedThisCall &&
            !isExternalAudioDeviceConnected()
        ) {
            speakerFallbackAttemptedThisCall = true
            speakerWasOnBeforeCall = isSpeakerActive(audioManager)
            if (!speakerWasOnBeforeCall) {
                setSpeakerphone(true)
                weEnabledSpeaker = true
                lastWarningMessage = "Switched to speakerphone because Android muted mic."
                Log.w(TAG, "Auto-switched to speakerphone due to isClientSilenced=true")
            } else {
                lastWarningMessage = "Android muted mic capture on this device."
            }
        } else if (isSilenced && isExternalAudioDeviceConnected()) {
            lastWarningMessage = "Headset/Bluetooth detected: non-root Android blocks remote audio."
        } else if (!isSilenced) {
            lastWarningMessage = null
        }

        mainHandler.post {
            updateStatusNotification()
            emitSnapshot()
        }
    }

    override fun onError(message: String) {
        lastWarningMessage = message
        usingShizukuCapture = false
        isRecording = false
        activeAudioSource = null
        isAudioSilenced = false
        recordingStartedAtMs = 0L
        restoreSpeakerphoneIfNeeded()
        mainHandler.post {
            if (isArmed) {
                updateStatusNotification()
            }
            emitSnapshot()
            if (!isArmed && !isRecording) {
                stopForegroundAndSelf()
            }
        }
    }

    override fun onUnexpectedStop(result: CaptureResult?, reason: String) {
        val capturedNumber = lastCallerNumber
        val capturedName = lastCallerName
        usingShizukuCapture = false
        isRecording = false
        activeAudioSource = null
        isAudioSilenced = false
        recordingStartedAtMs = 0L
        lastWarningMessage = reason
        restoreSpeakerphoneIfNeeded()
        if (result != null) {
            postProcessExecutor.execute {
                enqueueOnDeviceResult(result, capturedNumber, capturedName)
            }
        }
        mainHandler.post {
            if (isArmed) {
                updateStatusNotification()
            }
            emitSnapshot()
            if (!isArmed && !isRecording) {
                stopForegroundAndSelf()
            }
        }
    }

    // ── Call-state listening ─────────────────────────────────────────────────

    @SuppressLint("MissingPermission")
    private fun startListeningToCallState() {
        if (isListeningToCalls) return
        if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_PHONE_STATE)) {
            lastWarningMessage = "READ_PHONE_STATE permission is missing."
            return
        }

        isListeningToCalls = true

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) {
                    handleCallStateTransition(state)
                }
            }
            telephonyCallback = callback
            telephonyManager.registerTelephonyCallback(mainExecutor, callback)
        } else {
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in API 31")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    if (!phoneNumber.isNullOrEmpty() && (!isRecording || lastCallerNumber.isNullOrEmpty())) {
                        lastCallerNumber = phoneNumber
                        lastCallerName = resolveContactName(phoneNumber)
                    }
                    handleCallStateTransition(state)
                }
            }
            phoneStateListener = listener
            @Suppress("DEPRECATION")
            telephonyManager.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        }

        if (DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_CALL_LOG)) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action != TelephonyManager.ACTION_PHONE_STATE_CHANGED) return
                    val stateExtra = intent.getStringExtra(TelephonyManager.EXTRA_STATE)
                    if (stateExtra == TelephonyManager.EXTRA_STATE_IDLE) return
                    @Suppress("DEPRECATION")
                    val number = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER)
                    if (!number.isNullOrEmpty() && (!isRecording || lastCallerNumber.isNullOrEmpty())) {
                        lastCallerNumber = number
                        lastCallerName = resolveContactName(number)
                        emitSnapshot()
                    }
                }
            }
            phoneStateReceiver = receiver
            // Android 14+ requires explicit RECEIVER_EXPORTED / RECEIVER_NOT_EXPORTED flag.
            ContextCompat.registerReceiver(
                this,
                receiver,
                IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED),
                ContextCompat.RECEIVER_EXPORTED
            )
        }
    }

    private fun stopListeningToCallState() {
        if (!isListeningToCalls) return
        isListeningToCalls = false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            telephonyCallback?.let {
                try {
                    telephonyManager.unregisterTelephonyCallback(it)
                } catch (_: Exception) {
                }
            }
            telephonyCallback = null
        } else {
            @Suppress("DEPRECATION")
            phoneStateListener?.let {
                try {
                    telephonyManager.listen(it, PhoneStateListener.LISTEN_NONE)
                } catch (_: Exception) {
                }
            }
            phoneStateListener = null
        }

        phoneStateReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
            phoneStateReceiver = null
        }
    }

    private fun handleCallStateTransition(state: Int) {
        val prev = currentCallState
        val next = callStateToString(state)
        currentCallState = next
        Log.d(TAG, "Call state transition: $prev -> $next (armed=$isArmed, rec=$isRecording)")

        when (state) {
            TelephonyManager.CALL_STATE_RINGING -> {
                if (!isRecording && callStartedAtMs == 0L) {
                    callStartedAtMs = System.currentTimeMillis()
                }
                emitSnapshot()
            }
            TelephonyManager.CALL_STATE_OFFHOOK -> {
                if (callStartedAtMs == 0L) callStartedAtMs = System.currentTimeMillis()
                if (isArmed && !isRecording && prefs.recordingStrategy != "oem_only") {
                    if (prefs.autoRecordOnConnect) {
                        scheduleRecordingStart(delayMs = 300)
                    } else {
                        showCallConfirmNotification()
                    }
                }
                emitSnapshot()
            }
            TelephonyManager.CALL_STATE_IDLE -> {
                cancelPromptNotification()
                val hadActiveCall = prev == "OFFHOOK" || isRecording
                if (hadActiveCall) {
                    handleStopRecordingNow(callEnded = true)
                } else {
                    emitSnapshot()
                }
                lastCallerNumber = null
                lastCallerName = null
                callStartedAtMs = 0L
                speakerFallbackAttemptedThisCall = false
            }
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun enqueueOnDeviceResult(
        result: CaptureResult,
        callerNumber: String?,
        callerName: String?,
    ): String {
        val now = System.currentTimeMillis()
        val id = "rec_${now}_${resultIdSeq.incrementAndGet()}"
        val entry = mapOf<String, Any?>(
            "id" to id,
            "filePath" to result.filePath,
            "timestampMs" to now,
            "durationMs" to result.durationMs,
            "callerNumber" to callerNumber,
            "callerName" to callerName,
            "source" to "on_device",
            "audioSourceUsed" to result.audioSourceName,
            "wasSilenced" to result.wasSilenced,
        )
        enqueueAndEmitCompleted(entry)
        return id
    }

    private fun enqueueAndEmitCompleted(entry: Map<String, Any?>) {
        prefs.enqueueCompletedRecording(entry)
        val event = entry.toMutableMap().apply {
            put("type", "recording_completed")
        }
        mainHandler.post {
            onStateEvent?.invoke(event)
        }
    }

    private fun emitSnapshot() {
        val snapshot = buildSnapshotMap(this)
        mainHandler.post {
            onStateEvent?.invoke(snapshot)
        }
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun readCurrentCallState(): Int {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                telephonyManager.callStateForSubscription
            } else {
                telephonyManager.callState
            }
        } catch (_: Exception) {
            TelephonyManager.CALL_STATE_IDLE
        }
    }

    private fun callStateToString(state: Int): String = when (state) {
        TelephonyManager.CALL_STATE_IDLE -> "IDLE"
        TelephonyManager.CALL_STATE_RINGING -> "RINGING"
        TelephonyManager.CALL_STATE_OFFHOOK -> "OFFHOOK"
        else -> "UNKNOWN"
    }

    private fun resolveContactName(phoneNumber: String?): String? {
        if (phoneNumber.isNullOrBlank()) return null
        if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_CONTACTS)) {
            return null
        }
        val uri = Uri.withAppendedPath(
            ContactsContract.PhoneLookup.CONTENT_FILTER_URI,
            Uri.encode(phoneNumber)
        )
        return try {
            contentResolver.query(
                uri,
                arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(ContactsContract.PhoneLookup.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    @SuppressLint("MissingPermission")
    private fun queryLatestCallLogEntry(callStartMs: Long): Pair<String, String?>? {
        return try {
            contentResolver.query(
                CallLog.Calls.CONTENT_URI,
                arrayOf(
                    CallLog.Calls.NUMBER,
                    CallLog.Calls.CACHED_NAME,
                    CallLog.Calls.DATE,
                ),
                null,
                null,
                "${CallLog.Calls.DATE} DESC"
            )?.use { cursor ->
                if (!cursor.moveToFirst()) return null
                val numIdx = cursor.getColumnIndex(CallLog.Calls.NUMBER)
                val nameIdx = cursor.getColumnIndex(CallLog.Calls.CACHED_NAME)
                val dateIdx = cursor.getColumnIndex(CallLog.Calls.DATE)
                val date = if (dateIdx >= 0) cursor.getLong(dateIdx) else 0L
                val threshold = if (callStartMs > 0L) callStartMs - 15_000L else System.currentTimeMillis() - 60_000L
                if (date < threshold) return null

                val number = if (numIdx >= 0) cursor.getString(numIdx) else null
                if (number.isNullOrBlank()) return null
                val cachedName = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                number to cachedName
            }
        } catch (e: Exception) {
            Log.w(TAG, "CallLog query failed: ${e.message}")
            null
        }
    }

    private fun isExternalAudioDeviceConnected(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            when (audioManager.communicationDevice?.type) {
                AudioDeviceInfo.TYPE_BUILTIN_EARPIECE,
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> return false
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLE_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET -> return true
                else -> {}
            }
        }
        val outputs = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return outputs.any { device ->
            when (device.type) {
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET -> true
                else -> Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    device.type == AudioDeviceInfo.TYPE_BLE_HEADSET
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun setSpeakerphone(enabled: Boolean) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (enabled) {
                    val speaker = audioManager.availableCommunicationDevices
                        .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                    if (speaker != null) {
                        audioManager.setCommunicationDevice(speaker)
                    } else {
                        audioManager.isSpeakerphoneOn = true
                    }
                } else {
                    audioManager.clearCommunicationDevice()
                    if (audioManager.isSpeakerphoneOn) {
                        audioManager.isSpeakerphoneOn = false
                    }
                }
            } else {
                audioManager.isSpeakerphoneOn = enabled
            }
        } catch (e: Exception) {
            Log.w(TAG, "setSpeakerphone($enabled) failed: ${e.message}")
        }
    }

    private fun restoreSpeakerphoneIfNeeded() {
        pendingSpeakerState = null
        if (weEnabledSpeaker) {
            if (!speakerWasOnBeforeCall) {
                setSpeakerphone(false)
            }
            weEnabledSpeaker = false
        }
    }

    private fun generateOutputBasePath(callerName: String?, callerNumber: String?): String {
        val dir = File(getExternalFilesDir(null), "recordings")
        if (!dir.exists()) dir.mkdirs()

        fun sanitize(raw: String?): String {
            if (raw.isNullOrBlank()) return ""
            return raw
                .replace(Regex("[^a-zA-Z0-9._-]"), "_")
                .replace(Regex("_+"), "_")
                .trim('_')
                .take(36)
        }

        val cleanName = sanitize(callerName)
        val cleanNumber = sanitize(callerNumber)
        val identifier = when {
            cleanName.any { it.isLetterOrDigit() } -> cleanName
            cleanNumber.any { it.isLetterOrDigit() } -> cleanNumber
            else -> "Unknown"
        }
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(Date())
        return File(dir, "${identifier}_$stamp").absolutePath
    }

    // ── Notifications ────────────────────────────────────────────────────────

    private fun stopForegroundAndSelf() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun promoteToForeground(isRecordingNow: Boolean): Boolean {
        val notification = buildStatusNotification(isRecordingNow)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    STATUS_NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                )
            } else {
                startForeground(STATUS_NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed: ${e.message}", e)
            false
        }
    }

    private fun updateStatusNotification() {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.notify(STATUS_NOTIFICATION_ID, buildStatusNotification(isRecording))
    }

    private fun tapMainActivityPendingIntent(): PendingIntent {
        return PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun buildStatusNotification(isRecordingNow: Boolean): Notification {
        val tapPending = tapMainActivityPendingIntent()

        val builder = NotificationCompat.Builder(this, CHANNEL_STATUS)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setOngoing(true)
            .setContentIntent(tapPending)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)

        if (isRecordingNow) {
            val sourceTag = activeAudioSource ?: "MIC"
            val text = when {
                isAudioSilenced -> "Warning: mic muted by Android ($sourceTag)"
                sourceTag.startsWith("SHIZUKU") -> "Capturing both sides ($sourceTag)"
                else -> "Capturing via $sourceTag"
            }
            val stopPending = serviceActionPendingIntent(2, ACTION_STOP_RECORDING)
            val speakerPending = serviceActionPendingIntent(3, ACTION_TOGGLE_SPEAKER)
            val speakerLabel = if (isSpeakerActive(audioManager)) "Speaker Off" else "Speaker On"

            builder
                .setContentTitle("Recordd — Recording call")
                .setContentText(text)
                .setUsesChronometer(true)
                .setWhen(if (recordingStartedAtMs > 0L) recordingStartedAtMs else System.currentTimeMillis())
                .addAction(android.R.drawable.ic_media_pause, "Stop", stopPending)
                .addAction(android.R.drawable.ic_lock_silent_mode_off, speakerLabel, speakerPending)
        } else {
            val strategyLabel = when (prefs.recordingStrategy) {
                "oem_only" -> "OEM auto-import ready"
                "on_device_only" -> "On-device armed"
                else -> "Hybrid mode armed"
            }
            val disarmPending = serviceActionPendingIntent(1, ACTION_DISARM)
            builder
                .setContentTitle("Recordd — Ready for calls")
                .setContentText(strategyLabel)
                .setUsesChronometer(false)
                .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Disarm", disarmPending)
        }

        return builder.build()
    }

    private fun showCallConfirmNotification() {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val startPending = serviceActionPendingIntent(10, ACTION_START_RECORDING)
        val callerLabel = lastCallerName ?: lastCallerNumber ?: "Active call"

        val notification = NotificationCompat.Builder(this, CHANNEL_PROMPT)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Record call with $callerLabel?")
            .setContentText("Tap Record to capture both sides (ensure consent).")
            .setContentIntent(tapMainActivityPendingIntent())
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setAutoCancel(true)
            .addAction(android.R.drawable.ic_btn_speak_now, "Record Call", startPending)
            .build()

        manager.notify(PROMPT_NOTIFICATION_ID, notification)
    }

    private fun cancelPromptNotification() {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.cancel(PROMPT_NOTIFICATION_ID)
    }

    private fun serviceActionPendingIntent(requestCode: Int, action: String): PendingIntent {
        val intent = Intent(this, RecordingService::class.java).apply {
            this.action = action
        }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return

        val statusChannel = NotificationChannel(
            CHANNEL_STATUS,
            "Call Recording Status",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Shows when Recordd is armed or actively recording a call"
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        val promptChannel = NotificationChannel(
            CHANNEL_PROMPT,
            "Call Recording Prompts",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Lets you start recording right from the dialer when a call connects"
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        manager.createNotificationChannel(statusChannel)
        manager.createNotificationChannel(promptChannel)
    }
}
