package com.example.recordd

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.util.Log
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.example.recordd/call_state"
        private const val EVENT_CHANNEL = "com.example.recordd/call_state_events"
        private const val PHONE_PERMISSION_REQUEST_CODE = 1001
        private const val AUDIO_PERMISSION_REQUEST_CODE = 1002
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 1003
        private const val CALL_LOG_PERMISSION_REQUEST_CODE = 1004
        private const val CONTACTS_PERMISSION_REQUEST_CODE = 1005
    }

    private var telephonyManager: TelephonyManager? = null
    private var audioManager: AudioManager? = null
    private var eventSink: EventChannel.EventSink? = null

    // For API 31+ (Android 12+)
    private var telephonyCallback: TelephonyCallback? = null

    // For pre-API 31
    @Suppress("DEPRECATION")
    private var phoneStateListener: PhoneStateListener? = null

    // Broadcast receiver for extracting incoming phone number (requires READ_CALL_LOG)
    private var phoneStateReceiver: BroadcastReceiver? = null
    
    // Extracted metadata
    private var lastKnownNumber: String? = null
    private var lastKnownName: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        telephonyManager = getSystemService(TELEPHONY_SERVICE) as TelephonyManager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager

        // MethodChannel: for one-shot queries (current state, permission requests)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCurrentCallState" -> {
                        if (!hasPhonePermission()) {
                            result.error(
                                "PERMISSION_DENIED",
                                "READ_PHONE_STATE permission not granted",
                                null
                            )
                        } else {
                            val state = telephonyManager?.callState ?: TelephonyManager.CALL_STATE_IDLE
                            result.success(callStateToString(state))
                        }
                    }
                    "requestPhonePermission" -> {
                        if (hasPhonePermission()) {
                            result.success(true)
                        } else {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_PHONE_STATE),
                                PHONE_PERMISSION_REQUEST_CODE
                            )
                            // Will be resolved via onRequestPermissionsResult
                            pendingPermissionResult = result
                        }
                    }
                    "hasPhonePermission" -> {
                        result.success(hasPhonePermission())
                    }
                    "setSpeakerphoneOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setSpeakerphone(enabled)
                        result.success(true)
                    }
                    "isSpeakerphoneOn" -> {
                        result.success(audioManager?.isSpeakerphoneOn ?: false)
                    }
                    // ── Audio recording (via foreground service) ───────────
                    "startRecording" -> {
                        if (!hasAudioPermission()) {
                            result.error(
                                "PERMISSION_DENIED",
                                "RECORD_AUDIO permission not granted",
                                null
                            )
                        } else {
                            try {
                                val fileName = call.argument<String>("fileName")
                                val path = startRecordingService(fileName)
                                result.success(path)
                            } catch (e: Exception) {
                                result.error(
                                    "RECORDING_FAILED",
                                    e.message ?: "Failed to start recording service",
                                    null
                                )
                            }
                        }
                    }
                    "stopRecording" -> {
                        try {
                            val path = stopRecordingService()
                            result.success(path)
                        } catch (e: Exception) {
                            result.error(
                                "STOP_FAILED",
                                e.message ?: "Failed to stop recording service",
                                null
                            )
                        }
                    }
                    "isRecording" -> {
                        result.success(RecordingService.isRunning)
                    }
                    "requestAudioPermission" -> {
                        if (hasAudioPermission()) {
                            result.success(true)
                        } else {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                AUDIO_PERMISSION_REQUEST_CODE
                            )
                            pendingPermissionResult = result
                        }
                    }
                    "hasAudioPermission" -> {
                        result.success(hasAudioPermission())
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            if (ContextCompat.checkSelfPermission(
                                    this, Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                            ) {
                                result.success(true)
                            } else {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    NOTIFICATION_PERMISSION_REQUEST_CODE
                                )
                                pendingPermissionResult = result
                            }
                        } else {
                            // Pre-API 33 does not require this permission.
                            result.success(true)
                        }
                    }
                    "deleteRecording" -> {
                        val path = call.argument<String>("path")
                        if (path != null) {
                            val file = java.io.File(path)
                            val deleted = file.exists() && file.delete()
                            result.success(deleted)
                        } else {
                            result.error("INVALID_PATH", "No path provided", null)
                        }
                    }
                    "requestCallLogPermission" -> {
                        if (hasCallLogPermission()) {
                            result.success(true)
                        } else {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CALL_LOG),
                                CALL_LOG_PERMISSION_REQUEST_CODE
                            )
                            pendingPermissionResult = result
                        }
                    }
                    "hasCallLogPermission" -> {
                        result.success(hasCallLogPermission())
                    }
                    "requestContactsPermission" -> {
                        if (hasContactsPermission()) {
                            result.success(true)
                        } else {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CONTACTS),
                                CONTACTS_PERMISSION_REQUEST_CODE
                            )
                            pendingPermissionResult = result
                        }
                    }
                    "hasContactsPermission" -> {
                        result.success(hasContactsPermission())
                    }
                    else -> result.notImplemented()
                }
            }

        // EventChannel: streams call state changes in real-time
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    startListeningToCallState()
                }

                override fun onCancel(arguments: Any?) {
                    stopListeningToCallState()
                    eventSink = null
                }
            })
    }

    private var pendingPermissionResult: io.flutter.plugin.common.MethodChannel.Result? = null

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode in listOf(
                PHONE_PERMISSION_REQUEST_CODE,
                AUDIO_PERMISSION_REQUEST_CODE,
                NOTIFICATION_PERMISSION_REQUEST_CODE,
                CALL_LOG_PERMISSION_REQUEST_CODE,
                CONTACTS_PERMISSION_REQUEST_CODE
            )) {
            val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun hasPhonePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this, Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasCallLogPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this, Manifest.permission.READ_CALL_LOG
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasContactsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this, Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun startListeningToCallState() {
        if (!hasPhonePermission()) {
            eventSink?.error(
                "PERMISSION_DENIED",
                "READ_PHONE_STATE permission not granted. Call requestPhonePermission first.",
                null
            )
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // API 31+ : Use TelephonyCallback (CallStateListener)
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) {
                    handleCallStateChanged(state)
                }
            }
            telephonyCallback = callback
            telephonyManager?.registerTelephonyCallback(mainExecutor, callback)
        } else {
            // Pre-API 31: Use deprecated PhoneStateListener
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in API 31")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    handleCallStateChanged(state)
                }
            }
            phoneStateListener = listener
            @Suppress("DEPRECATION")
            telephonyManager?.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        }

        // Register broadcast receiver to catch the incoming number
        if (hasCallLogPermission()) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action == TelephonyManager.ACTION_PHONE_STATE_CHANGED) {
                        val number = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER)
                        if (!number.isNullOrEmpty()) {
                            lastKnownNumber = number
                            lastKnownName = resolveContactName(number)
                            // Re-emit state with the new metadata
                            val state = telephonyManager?.callState ?: TelephonyManager.CALL_STATE_IDLE
                            handleCallStateChanged(state)
                        } else if (telephonyManager?.callState == TelephonyManager.CALL_STATE_IDLE) {
                            // Clear metadata when call ends
                            lastKnownNumber = null
                            lastKnownName = null
                        }
                    }
                }
            }
            phoneStateReceiver = receiver
            registerReceiver(receiver, IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED))
        }
    }

    private fun stopListeningToCallState() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            telephonyCallback?.let {
                telephonyManager?.unregisterTelephonyCallback(it)
            }
            telephonyCallback = null
        } else {
            @Suppress("DEPRECATION")
            phoneStateListener?.let {
                telephonyManager?.listen(it, PhoneStateListener.LISTEN_NONE)
            }
            phoneStateListener = null
        }
        
        phoneStateReceiver?.let {
            unregisterReceiver(it)
            phoneStateReceiver = null
        }
    }

    private fun handleCallStateChanged(state: Int) {
        if (state == TelephonyManager.CALL_STATE_IDLE) {
            lastKnownNumber = null
            lastKnownName = null
        }
        
        val stateStr = callStateToString(state)
        val data = mutableMapOf<String, Any>(
            "state" to stateStr,
            "stateCode" to state
        )
        lastKnownNumber?.let { data["callerNumber"] = it }
        lastKnownName?.let { data["callerName"] = it }

        runOnUiThread {
            eventSink?.success(data)
        }
    }

    private fun callStateToString(state: Int): String {
        return when (state) {
            TelephonyManager.CALL_STATE_IDLE -> "IDLE"
            TelephonyManager.CALL_STATE_RINGING -> "RINGING"
            TelephonyManager.CALL_STATE_OFFHOOK -> "OFFHOOK"
            else -> "UNKNOWN"
        }
    }

    private fun resolveContactName(phoneNumber: String): String? {
        if (!hasContactsPermission()) return null

        val uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(phoneNumber))
        val projection = arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME)
        
        var name: String? = null
        contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIndex = cursor.getColumnIndex(ContactsContract.PhoneLookup.DISPLAY_NAME)
                if (nameIndex >= 0) {
                    name = cursor.getString(nameIndex)
                }
            }
        }
        return name
    }

    @Suppress("DEPRECATION")
    private fun setSpeakerphone(enabled: Boolean) {
        audioManager?.let { am ->
            Log.d("Recordd", "setSpeakerphone($enabled) — API ${Build.VERSION.SDK_INT}")

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // API 31+: Use setCommunicationDevice (the deprecated
                // setSpeakerphoneOn is a no-op on many Samsung devices).
                try {
                    if (enabled) {
                        val devices = am.availableCommunicationDevices
                        val speaker = devices.firstOrNull {
                            it.type == android.media.AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                        }
                        if (speaker != null) {
                            val ok = am.setCommunicationDevice(speaker)
                            Log.d("Recordd", "setCommunicationDevice(speaker) → $ok")
                        } else {
                            Log.w("Recordd", "No TYPE_BUILTIN_SPEAKER found, falling back")
                            am.isSpeakerphoneOn = true
                        }
                    } else {
                        am.clearCommunicationDevice()
                        Log.d("Recordd", "clearCommunicationDevice()")
                    }
                } catch (e: Exception) {
                    Log.w("Recordd", "setCommunicationDevice failed, falling back: ${e.message}")
                    am.isSpeakerphoneOn = enabled
                }
            } else {
                // Pre-API 31: use the legacy API.
                // Do NOT change the audio mode — the telephony stack owns
                // the mode during calls and will revert any changes.
                am.isSpeakerphoneOn = enabled
                Log.d("Recordd", "Legacy isSpeakerphoneOn = $enabled")
            }

            Log.d("Recordd", "Speakerphone is now: ${am.isSpeakerphoneOn}")
        }
    }

    // ── Audio permission ─────────────────────────────────────────────────────

    private fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ── Recording service helpers ───────────────────────────────────────────

    /**
     * Starts [RecordingService] as a foreground service.
     *
     * The service creates the [MediaRecorder], promotes itself to foreground
     * with a persistent notification, and begins writing to the output file.
     *
     * @return the absolute path of the .m4a file being written.
     */
    private fun startRecordingService(customFileName: String?): String {
        val dir = java.io.File(getExternalFilesDir(null), "recordings")
        if (!dir.exists()) dir.mkdirs()
        
        val finalFileName = if (customFileName != null) {
            customFileName
        } else {
            val timestamp = java.text.SimpleDateFormat(
                "yyyyMMdd_HHmmss", java.util.Locale.US
            ).format(java.util.Date())
            "call_$timestamp.m4a"
        }
        val path = java.io.File(dir, finalFileName).absolutePath

        val intent = Intent(this, RecordingService::class.java).apply {
            action = RecordingService.ACTION_START
            putExtra(RecordingService.EXTRA_OUTPUT_PATH, path)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }

        return path
    }

    /**
     * Stops [RecordingService].
     *
     * @return the file path of the finished recording, or `null` if nothing
     *         was recording.
     */
    private fun stopRecordingService(): String? {
        val path = RecordingService.currentPath
        val intent = Intent(this, RecordingService::class.java).apply {
            action = RecordingService.ACTION_STOP
        }
        startService(intent)   // sends the STOP action; the service will stopSelf()
        return path
    }

    override fun onDestroy() {
        // Don't stop the recording service here — it should survive
        // activity restarts. Only stop the telephony listener.
        stopListeningToCallState()
        super.onDestroy()
    }
}
