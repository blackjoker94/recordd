package com.example.recordd

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.example.recordd/call_state"
        private const val EVENT_CHANNEL = "com.example.recordd/call_state_events"

        private const val REQ_CORE_PERMISSIONS = 1001
        private const val REQ_OEM_FOLDER = 2001

        const val EXTRA_LAUNCH_ACTION = "com.example.recordd.extra.LAUNCH_ACTION"
        const val LAUNCH_ACTION_RESUME_AFTER_REBOOT = "resume_after_reboot"
        const val LAUNCH_ACTION_QUICK_ARM = "quick_arm"
    }

    private lateinit var prefs: RecorderPreferences
    private var audioManager: AudioManager? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionsResult: MethodChannel.Result? = null
    private var pendingOemFolderResult: MethodChannel.Result? = null
    private var pendingLaunchAction: String? = null
    private val bgExecutor = Executors.newFixedThreadPool(3)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchAction(intent)
    }

    private fun captureLaunchAction(intent: Intent?) {
        val action = intent?.getStringExtra(EXTRA_LAUNCH_ACTION) ?: return
        if (action.isBlank()) return
        intent.removeExtra(EXTRA_LAUNCH_ACTION)
        val sink = eventSink
        if (sink != null) {
            runOnUiThread {
                sink.success(mapOf("type" to "launch_action", "action" to action))
            }
        } else {
            pendingLaunchAction = action
        }
    }

    private val serviceStateListener: (Map<String, Any?>) -> Unit = { payload ->
        runOnUiThread {
            eventSink?.success(payload)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        prefs = RecorderPreferences(this)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler(::handleMethodCall)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    RecordingService.onStateEvent = serviceStateListener
                    WirelessAudioEngineManager.onStatusChanged = serviceStateListener
                    // Immediately push current snapshot on subscribe.
                    events?.success(RecordingService.buildSnapshotMap(this@MainActivity))
                }

                override fun onCancel(arguments: Any?) {
                    if (RecordingService.onStateEvent === serviceStateListener) {
                        RecordingService.onStateEvent = null
                    }
                    if (WirelessAudioEngineManager.onStatusChanged === serviceStateListener) {
                        WirelessAudioEngineManager.onStatusChanged = null
                    }
                    eventSink = null
                }
            })
    }

    override fun onResume() {
        super.onResume()
        eventSink?.success(RecordingService.buildSnapshotMap(this))
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDiagnostics" -> {
                if (bgExecutor.isShutdown) {
                    result.error("ACTIVITY_CLOSING", "Activity is closing.", null)
                    return
                }
                bgExecutor.execute {
                    val diag = DeviceDiagnosticsHelper.getDiagnostics(this)
                    runOnUiThread {
                        result.success(diag)
                    }
                }
            }
            "getSettings" -> {
                result.success(prefs.getSettingsMap())
            }
            "updateSettings" -> {
                val args = call.arguments as? Map<*, *>
                if (args != null) {
                    prefs.updateSettingsFromMap(args)
                    if (RecordingService.isArmed || RecordingService.isRecording) {
                        sendServiceAction(RecordingService.ACTION_REFRESH_SETTINGS)
                    }
                }
                result.success(prefs.getSettingsMap())
            }
            "requestCorePermissions" -> {
                requestCorePermissions(result)
            }
            "armService" -> {
                if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_PHONE_STATE) ||
                    !DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.RECORD_AUDIO)
                ) {
                    result.error(
                        "PERMISSION_DENIED",
                        NativeStrings.errPhoneMicRequired(this),
                        null
                    )
                    return
                }
                sendServiceAction(RecordingService.ACTION_ARM)
                result.success(true)
            }
            "disarmService" -> {
                sendServiceAction(RecordingService.ACTION_DISARM)
                result.success(true)
            }
            "startRecordingNow" -> {
                if (!DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.RECORD_AUDIO)) {
                    result.error("PERMISSION_DENIED", NativeStrings.errMicRequired(this), null)
                    return
                }
                sendServiceAction(RecordingService.ACTION_START_RECORDING)
                result.success(true)
            }
            "stopRecordingNow" -> {
                sendServiceAction(RecordingService.ACTION_STOP_RECORDING)
                result.success(true)
            }
            "setSpeakerphoneOn" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                if (RecordingService.isArmed || RecordingService.isRecording) {
                    val intent = Intent(this, RecordingService::class.java).apply {
                        action = RecordingService.ACTION_SET_SPEAKER
                        putExtra(RecordingService.EXTRA_SPEAKER_ENABLED, enabled)
                    }
                    startService(intent)
                } else {
                    setSpeakerphone(enabled)
                }
                result.success(true)
            }
            "isSpeakerphoneOn" -> {
                result.success(isSpeakerActive())
            }
            "openAppInfoSettings" -> {
                try {
                    DeviceDiagnosticsHelper.openAppInfoSettings(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open App Info settings.", null)
                }
            }
            "openAccessibilitySettings" -> {
                try {
                    DeviceDiagnosticsHelper.openAccessibilitySettings(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open Accessibility settings.", null)
                }
            }
            "requestIgnoreBatteryOptimizations" -> {
                try {
                    DeviceDiagnosticsHelper.requestIgnoreBatteryOptimizations(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open battery settings.", null)
                }
            }
            "startWirelessPairing" -> {
                if (!WirelessAudioEngineManager.isWirelessDebuggingSupported()) {
                    result.error(
                        "WIRELESS_UNSUPPORTED",
                        NativeStrings.errWirelessAndroid11(this),
                        null
                    )
                    return
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    !DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                ) {
                    result.error(
                        "PERMISSION_DENIED",
                        NativeStrings.errNotifRequiredForPairing(this),
                        null
                    )
                    return
                }
                try {
                    val intent = Intent(this, WirelessPairingService::class.java).apply {
                        action = WirelessPairingService.ACTION_START_PAIRING
                    }
                    ContextCompat.startForegroundService(this, intent)
                    DeviceDiagnosticsHelper.openDeveloperOptions(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error(
                        "WIRELESS_PAIRING_FAILED",
                        e.message ?: "Unable to start wireless pairing.",
                        null
                    )
                }
            }
            "stopWirelessPairing" -> {
                try {
                    val intent = Intent(this, WirelessPairingService::class.java).apply {
                        action = WirelessPairingService.ACTION_STOP_PAIRING
                    }
                    startService(intent)
                } catch (_: Exception) {
                }
                result.success(true)
            }
            "pairWirelessManual" -> {
                if (!WirelessAudioEngineManager.isWirelessDebuggingSupported()) {
                    result.error(
                        "WIRELESS_UNSUPPORTED",
                        NativeStrings.errWirelessAndroid11(this),
                        null
                    )
                    return
                }
                val port = call.argument<Number>("port")?.toInt() ?: -1
                val rawCode = call.argument<String>("pairingCode").orEmpty()
                val code = NativeStrings.normalizeDigits(rawCode)
                    .replace(Regex("[\\s-]+"), "")
                if (port !in 1..65535 || code.length != 6 || !code.all { it in '0'..'9' }) {
                    result.error(
                        "WIRELESS_PAIRING_FAILED",
                        NativeStrings.errInvalidPortOrCode(this),
                        null
                    )
                    return
                }
                if (bgExecutor.isShutdown) {
                    result.error("WIRELESS_PAIRING_FAILED", "Activity is closing.", null)
                    return
                }
                bgExecutor.execute {
                    when (val pairResult = RecorddAdbManager.pairDevice(this, "127.0.0.1", port, code)) {
                        is RecorddAdbManager.PairResult.Failed -> {
                            runOnUiThread {
                                result.error("WIRELESS_PAIRING_FAILED", pairResult.message, null)
                            }
                        }
                        is RecorddAdbManager.PairResult.Success -> {
                            val outcome = WirelessAudioEngineManager.startDaemon(this)
                            val started = outcome is WirelessAudioEngineManager.StartDaemonOutcome.Started
                            if (started) {
                                prefs.wasArmedBeforeReboot = false
                            }
                            runOnUiThread {
                                result.success(started)
                            }
                        }
                    }
                }
            }
            "startWirelessEngine" -> {
                if (!WirelessAudioEngineManager.isWirelessDebuggingSupported()) {
                    result.error(
                        "WIRELESS_UNSUPPORTED",
                        NativeStrings.errWirelessAndroid11(this),
                        null
                    )
                    return
                }
                if (bgExecutor.isShutdown) {
                    result.error("WIRELESS_START_FAILED", "Activity is closing.", null)
                    return
                }
                val manualPort = call.argument<Number>("port")?.toInt()
                bgExecutor.execute {
                    when (val outcome = WirelessAudioEngineManager.startDaemon(this, manualPort)) {
                        is WirelessAudioEngineManager.StartDaemonOutcome.Started -> {
                            prefs.wasArmedBeforeReboot = false
                            runOnUiThread { result.success(true) }
                        }
                        is WirelessAudioEngineManager.StartDaemonOutcome.PairingRequired -> {
                            runOnUiThread {
                                result.error(
                                    "WIRELESS_PAIRING_REQUIRED",
                                    NativeStrings.errPairingRequiredFirst(this),
                                    null
                                )
                            }
                        }
                        is WirelessAudioEngineManager.StartDaemonOutcome.WirelessDebuggingOff -> {
                            runOnUiThread {
                                result.error(
                                    "WIRELESS_DEBUGGING_OFF",
                                    NativeStrings.errEnableWirelessDebugging(this),
                                    null
                                )
                            }
                        }
                        is WirelessAudioEngineManager.StartDaemonOutcome.Failed -> {
                            runOnUiThread {
                                result.error("WIRELESS_START_FAILED", outcome.reason, null)
                            }
                        }
                    }
                }
            }
            "stopWirelessEngine" -> {
                if (bgExecutor.isShutdown) {
                    result.success(true)
                    return
                }
                bgExecutor.execute {
                    WirelessAudioEngineManager.stopDaemon(this)
                    runOnUiThread {
                        result.success(true)
                    }
                }
            }
            "openDeveloperOptions" -> {
                try {
                    DeviceDiagnosticsHelper.openDeveloperOptions(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open Developer Options.", null)
                }
            }
            "openWifiSettings" -> {
                try {
                    DeviceDiagnosticsHelper.openWifiSettings(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open Wi-Fi settings.", null)
                }
            }
            "openAboutPhoneSettings" -> {
                try {
                    DeviceDiagnosticsHelper.openAboutPhoneSettings(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ACTIVITY_NOT_FOUND", e.message ?: "Unable to open About Phone settings.", null)
                }
            }
            "setAppLanguage" -> {
                val lang = call.argument<String>("language")
                prefs.appLanguage = if (lang == "ar") "ar" else "en"
                if (RecordingService.isArmed || RecordingService.isRecording) {
                    sendServiceAction(RecordingService.ACTION_REFRESH_SETTINGS)
                }
                RecorddQuickSettingsTileService.requestTileUpdate(this)
                result.success(true)
            }
            "consumePendingLaunchAction" -> {
                val action = pendingLaunchAction
                pendingLaunchAction = null
                result.success(action)
            }
            "clearRebootReminder" -> {
                prefs.wasArmedBeforeReboot = false
                result.success(true)
            }
            "pickOemFolder" -> {
                if (pendingOemFolderResult != null) {
                    result.error("OEM_IMPORT_FAILED", "Folder picker is already open.", null)
                    return
                }
                try {
                    pendingOemFolderResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(
                        OemRecordingImporter.buildFolderPickerIntent(),
                        REQ_OEM_FOLDER
                    )
                } catch (e: Exception) {
                    pendingOemFolderResult = null
                    result.error("OEM_IMPORT_FAILED", e.message ?: "Unable to open folder picker.", null)
                }
            }
            "clearOemFolder" -> {
                OemRecordingImporter.clearFolderUri(this)
                result.success(true)
            }
            "syncOemRecordingsNow" -> {
                if (prefs.oemFolderUri == null) {
                    result.success(emptyList<Map<String, Any?>>())
                    return
                }
                if (bgExecutor.isShutdown) {
                    result.error("OEM_IMPORT_FAILED", "Activity is closing.", null)
                    return
                }
                bgExecutor.execute {
                    try {
                        val imported = OemRecordingImporter.syncNewRecordings(this)
                        runOnUiThread {
                            result.success(imported)
                        }
                    } catch (e: Exception) {
                        runOnUiThread {
                            result.error(
                                "OEM_IMPORT_FAILED",
                                e.message ?: "Failed to sync OEM recordings.",
                                null
                            )
                        }
                    }
                }
            }
            "drainCompletedRecordings" -> {
                result.success(prefs.drainCompletedRecordings())
            }
            "deleteRecording" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("INVALID_PATH", "No file path provided.", null)
                } else {
                    try {
                        val recordingsDir = File(getExternalFilesDir(null), "recordings").canonicalFile
                        val target = File(path).canonicalFile
                        if (!target.path.startsWith(recordingsDir.path + File.separator)) {
                            result.error("INVALID_PATH", "Path must be inside the app recordings directory.", null)
                        } else {
                            val deleted = target.exists() && target.delete()
                            result.success(deleted)
                        }
                    } catch (e: Exception) {
                        result.error("INVALID_PATH", e.message ?: "Invalid recording file path.", null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun sendServiceAction(action: String) {
        val intent = Intent(this, RecordingService::class.java).apply {
            this.action = action
        }
        if (action == RecordingService.ACTION_ARM || action == RecordingService.ACTION_START_RECORDING) {
            ContextCompat.startForegroundService(this, intent)
        } else {
            if (!RecordingService.isArmed && !RecordingService.isRecording) {
                if (action == RecordingService.ACTION_DISARM) {
                    prefs.isArmed = false
                    prefs.shouldStayArmed = false
                    prefs.wasArmedBeforeReboot = false
                    RecorddQuickSettingsTileService.requestTileUpdate(this)
                }
                return
            }
            try {
                startService(intent)
            } catch (_: IllegalStateException) {
            }
        }
    }

    private fun requestCorePermissions(result: MethodChannel.Result) {
        val required = buildList {
            add(Manifest.permission.READ_PHONE_STATE)
            add(Manifest.permission.RECORD_AUDIO)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
            add(Manifest.permission.READ_CALL_LOG)
            add(Manifest.permission.READ_CONTACTS)
        }

        val missing = required.filter { !DeviceDiagnosticsHelper.hasPermission(this, it) }
        if (missing.isEmpty()) {
            result.success(buildPermissionSummary())
            return
        }

        if (pendingPermissionsResult != null) {
            result.error(
                "PERMISSIONS_PENDING",
                "Permission dialog is already open.",
                null
            )
            return
        }

        pendingPermissionsResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQ_CORE_PERMISSIONS)
    }

    private fun buildPermissionSummary(): Map<String, Boolean> {
        return mapOf(
            "hasPhonePermission" to DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_PHONE_STATE),
            "hasAudioPermission" to DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.RECORD_AUDIO),
            "hasNotificationPermission" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.POST_NOTIFICATIONS)
            } else {
                true
            },
            "hasCallLogPermission" to DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_CALL_LOG),
            "hasContactsPermission" to DeviceDiagnosticsHelper.hasPermission(this, Manifest.permission.READ_CONTACTS),
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_CORE_PERMISSIONS) {
            val summary = buildPermissionSummary()
            pendingPermissionsResult?.success(summary)
            pendingPermissionsResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_OEM_FOLDER) return

        val pending = pendingOemFolderResult
        pendingOemFolderResult = null
        if (pending == null) return

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending.success(null)
            return
        }

        try {
            val label = OemRecordingImporter.persistFolderUri(this, uri)
            pending.success(
                mapOf(
                    "uri" to uri.toString(),
                    "label" to label,
                )
            )
        } catch (e: Exception) {
            pending.error("OEM_IMPORT_FAILED", e.message ?: "Failed to save folder access.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun setSpeakerphone(enabled: Boolean) {
        val am = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (enabled) {
                    val speaker = am.availableCommunicationDevices
                        .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                    if (speaker != null) {
                        am.setCommunicationDevice(speaker)
                    } else {
                        am.isSpeakerphoneOn = true
                    }
                } else {
                    am.clearCommunicationDevice()
                    if (am.isSpeakerphoneOn) {
                        am.isSpeakerphoneOn = false
                    }
                }
            } else {
                am.isSpeakerphoneOn = enabled
            }
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun isSpeakerActive(): Boolean {
        val am = audioManager ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.communicationDevice?.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER ||
                am.isSpeakerphoneOn
        } else {
            am.isSpeakerphoneOn
        }
    }

    override fun onDestroy() {
        // Keep RecordingService alive across Activity restarts/closures.
        if (RecordingService.onStateEvent === serviceStateListener) {
            RecordingService.onStateEvent = null
        }
        if (WirelessAudioEngineManager.onStatusChanged === serviceStateListener) {
            WirelessAudioEngineManager.onStatusChanged = null
        }
        pendingPermissionsResult = null
        pendingOemFolderResult = null
        bgExecutor.shutdown()
        super.onDestroy()
    }
}
