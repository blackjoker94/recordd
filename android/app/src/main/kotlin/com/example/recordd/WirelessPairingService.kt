package com.example.recordd

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.RemoteInput
import java.util.concurrent.Executors

/**
 * Short-lived foreground service (`shortService`) that discovers Android's
 * `_adb-tls-pairing._tcp` loopback endpoint via [LocalAdbMdns] and accepts
 * the 6-digit Wireless Debugging pairing code directly via notification `RemoteInput`.
 */
class WirelessPairingService : Service() {

    companion object {
        private const val TAG = "RecorddPairing"

        const val ACTION_START_PAIRING = "com.example.recordd.action.START_WIRELESS_PAIRING"
        const val ACTION_SUBMIT_CODE = "com.example.recordd.action.SUBMIT_PAIRING_CODE"
        const val ACTION_STOP_PAIRING = "com.example.recordd.action.STOP_WIRELESS_PAIRING"

        private const val CHANNEL_PAIRING = "recordd_pairing_channel"
        private const val NOTIFICATION_ID = 9003
        private const val RESULT_NOTIFICATION_ID = 9004
        private const val KEY_PAIRING_CODE = "key_pairing_code"
        private const val EXTRA_PAIRING_PORT = "extra_pairing_port"
        private const val LOOPBACK_HOST = "127.0.0.1"

        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var mdns: LocalAdbMdns? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    @Volatile
    private var discoveredPort: Int = -1

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START_PAIRING -> handleStartPairing()
            ACTION_SUBMIT_CODE -> handleSubmitCode(intent)
            ACTION_STOP_PAIRING -> handleStopPairing()
            else -> {
                if (!isRunning) {
                    stopSelf()
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(TAG, "WirelessPairingService reached shortService timeout")
        val msg = NativeStrings.pairingTimeoutMsg(this)
        cleanupAndStop(
            notificationMessage = msg,
            eventErrorMessage = msg,
        )
    }

    private fun handleStartPairing() {
        createChannel()
        isRunning = true
        discoveredPort = -1
        promoteForeground(buildSearchingNotification())
        WirelessAudioEngineManager.notifyStatusChanged(this)

        acquireMulticastLock()
        startMdnsDiscovery()
    }

    private fun handleSubmitCode(intent: Intent) {
        val rawInput = RemoteInput.getResultsFromIntent(intent)
            ?.getCharSequence(KEY_PAIRING_CODE)
            ?.toString()
            .orEmpty()
        val code = NativeStrings.normalizeDigits(rawInput)
            .replace(Regex("[\\s-]+"), "")

        val port = intent.getIntExtra(EXTRA_PAIRING_PORT, discoveredPort)
        isRunning = true

        if (code.isEmpty()) {
            promoteForeground(buildCodeEntryNotification(port, NativeStrings.pairingCodeEmptyMsg(this)))
            return
        }
        if (code.length != 6 || !code.all { it in '0'..'9' }) {
            promoteForeground(buildCodeEntryNotification(port, NativeStrings.errInvalidPortOrCode(this)))
            return
        }
        if (port !in 1..65535) {
            promoteForeground(buildSearchingNotification())
            return
        }
        discoveredPort = port

        promoteForeground(
            NotificationCompat.Builder(this, CHANNEL_PAIRING)
                .setSmallIcon(android.R.drawable.ic_menu_manage)
                .setContentTitle(NativeStrings.pairingVerifyingTitle(this))
                .setContentText(NativeStrings.pairingVerifyingBody(this))
                .setOngoing(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()
        )

        executor.execute {
            when (val pairResult = RecorddAdbManager.pairDevice(this, LOOPBACK_HOST, port, code)) {
                is RecorddAdbManager.PairResult.Failed -> {
                    updateNotification(buildCodeEntryNotification(port, pairResult.message))
                }
                is RecorddAdbManager.PairResult.Success -> {
                    var outcome = WirelessAudioEngineManager.startDaemon(this)
                    if (outcome is WirelessAudioEngineManager.StartDaemonOutcome.WirelessDebuggingOff) {
                        try {
                            Thread.sleep(650L)
                        } catch (_: InterruptedException) {
                        }
                        outcome = WirelessAudioEngineManager.startDaemon(this)
                    }
                    val notificationMsg = when (outcome) {
                        is WirelessAudioEngineManager.StartDaemonOutcome.Started -> {
                            RecorderPreferences(this).wasArmedBeforeReboot = false
                            NativeStrings.pairingSuccessActive(this)
                        }
                        else ->
                            NativeStrings.pairingSuccessManualStart(this)
                    }
                    // Pass eventErrorMessage = null on success so Flutter emits its localized
                    // WirelessEngineStartedBanner / WirelessPairedNotStartedBanner instead of
                    // overwriting it with an unlocalized English error banner.
                    cleanupAndStop(
                        notificationMessage = notificationMsg,
                        eventErrorMessage = null,
                    )
                }
            }
        }
    }

    private fun handleStopPairing() {
        cleanupAndStop(notificationMessage = null, eventErrorMessage = null)
    }

    private fun startMdnsDiscovery() {
        stopMdnsDiscovery()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            val msg = NativeStrings.pairingUnsupportedMsg(this)
            cleanupAndStop(
                notificationMessage = msg,
                eventErrorMessage = msg,
            )
            return
        }

        try {
            mdns = LocalAdbMdns(this, LocalAdbMdns.TLS_PAIRING) { port ->
                if (!isRunning) return@LocalAdbMdns
                if (port in 1..65535) {
                    discoveredPort = port
                    updateNotification(
                        buildCodeEntryNotification(
                            port = port,
                            message = NativeStrings.pairingCodeFoundMsg(this),
                        )
                    )
                }
            }.apply {
                start()
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to start mDNS pairing discovery: ${e.message}")
            val msg = NativeStrings.pairingDiscoveryFailedMsg(this)
            cleanupAndStop(
                notificationMessage = msg,
                eventErrorMessage = msg,
            )
        }
    }

    private fun stopMdnsDiscovery() {
        try {
            mdns?.stop()
        } catch (_: Exception) {
        }
        mdns = null
    }

    private fun acquireMulticastLock() {
        try {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            multicastLock = wifiManager?.createMulticastLock("recordd_pairing_mdns")?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        } catch (_: Exception) {
        }
        multicastLock = null
    }

    private fun cleanupAndStop(
        notificationMessage: String?,
        eventErrorMessage: String?,
    ) {
        stopMdnsDiscovery()
        releaseMulticastLock()
        isRunning = false
        WirelessAudioEngineManager.notifyStatusChanged(this, eventErrorMessage)

        if (!notificationMessage.isNullOrBlank()) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val openAppIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = PendingIntent.getActivity(
                this,
                0,
                openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val doneNotification = NotificationCompat.Builder(this, CHANNEL_PAIRING)
                .setSmallIcon(android.R.drawable.ic_menu_info_details)
                .setContentTitle(NativeStrings.pairingResultTitle(this))
                .setContentText(notificationMessage)
                .setAutoCancel(true)
                .setContentIntent(openPending)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()
            nm.notify(RESULT_NOTIFICATION_ID, doneNotification)
        }

        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        stopSelf()
    }

    private fun promoteForeground(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start pairing foreground service: ${e.message}")
            cleanupAndStop(notificationMessage = null, eventErrorMessage = null)
        }
    }

    private fun updateNotification(notification: Notification) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, notification)
    }

    private fun buildSearchingNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_PAIRING)
            .setSmallIcon(android.R.drawable.ic_menu_manage)
            .setContentTitle(NativeStrings.pairingSearchingTitle(this))
            .setContentText(NativeStrings.pairingSearchingBody(this))
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .addAction(0, NativeStrings.actionCancel(this), buildCancelPendingIntent())
            .build()
    }

    private fun buildCodeEntryNotification(port: Int, message: String): Notification {
        val remoteInput = RemoteInput.Builder(KEY_PAIRING_CODE)
            .setLabel(NativeStrings.pairingCodeInputLabel(this))
            .build()

        val submitIntent = Intent(this, WirelessPairingService::class.java).apply {
            action = ACTION_SUBMIT_CODE
            putExtra(EXTRA_PAIRING_PORT, port)
        }
        val submitFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val submitPending = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            PendingIntent.getForegroundService(this, 10, submitIntent, submitFlags)
        } else {
            PendingIntent.getService(this, 10, submitIntent, submitFlags)
        }

        val replyAction = NotificationCompat.Action.Builder(
            android.R.drawable.ic_menu_send,
            NativeStrings.pairingCodeReplyBtn(this),
            submitPending,
        ).addRemoteInput(remoteInput)
            .setAllowGeneratedReplies(false)
            .build()

        return NotificationCompat.Builder(this, CHANNEL_PAIRING)
            .setSmallIcon(android.R.drawable.ic_menu_manage)
            .setContentTitle(NativeStrings.pairingEnterCodeTitle(this))
            .setContentText(message)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .addAction(replyAction)
            .addAction(0, NativeStrings.actionCancel(this), buildCancelPendingIntent())
            .build()
    }

    private fun buildCancelPendingIntent(): PendingIntent {
        val cancelIntent = Intent(this, WirelessPairingService::class.java).apply {
            action = ACTION_STOP_PAIRING
        }
        return PendingIntent.getService(
            this,
            11,
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_PAIRING,
            NativeStrings.pairingChannelName(this),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = NativeStrings.pairingChannelDesc(this@WirelessPairingService)
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        }
        nm.createNotificationChannel(channel)
    }

    override fun onDestroy() {
        stopMdnsDiscovery()
        releaseMulticastLock()
        isRunning = false
        executor.shutdown()
        super.onDestroy()
    }
}
