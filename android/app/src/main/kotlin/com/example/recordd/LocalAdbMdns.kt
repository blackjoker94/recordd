package com.example.recordd

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.util.Log
import androidx.annotation.RequiresApi
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.util.ArrayDeque
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/**
 * Reliable loopback mDNS discovery for Android Wireless Debugging (`adbd`).
 *
 * Avoids three bugs in `libadb-android`'s built-in `AdbMdns`:
 * 1. Serializes `NsdManager.resolveService` calls so concurrent discoveries on
 *    Android 11–13 do not fail with `FAILURE_ALREADY_ACTIVE`.
 * 2. Strips IPv6 zone-ID suffixes (e.g. `%wlan0`) before comparing local interface
 *    addresses.
 * 3. Returns only verified local loopback ports so callers always connect to
 *    `127.0.0.1` instead of a LAN IP affected by VPNs or AP isolation.
 */
@RequiresApi(Build.VERSION_CODES.R)
class LocalAdbMdns(
    context: Context,
    private val serviceType: String,
    private val onPortFound: (Int) -> Unit,
) {

    companion object {
        private const val TAG = "RecorddMdns"

        const val TLS_PAIRING = "_adb-tls-pairing._tcp"
        const val TLS_CONNECT = "_adb-tls-connect._tcp"
        const val TCP_CONNECT = "_adb._tcp"

        /**
         * Blocks up to [timeoutMs] waiting for the first matching local ADB port.
         * Returns `-1` on timeout or error. Must be called off the main thread.
         */
        fun discoverPort(
            context: Context,
            serviceType: String,
            timeoutMs: Long,
        ): Int {
            val foundPort = AtomicInteger(-1)
            val latch = CountDownLatch(1)
            val mdns = LocalAdbMdns(context, serviceType) { port ->
                if (port in 1..65535 && foundPort.compareAndSet(-1, port)) {
                    latch.countDown()
                }
            }
            return try {
                mdns.start()
                latch.await(timeoutMs, TimeUnit.MILLISECONDS)
                foundPort.get()
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                foundPort.get()
            } finally {
                mdns.stop()
            }
        }
    }

    private val nsdManager = context.applicationContext.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val queueLock = Any()
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()

    @Volatile
    private var running = false

    @Volatile
    private var registered = false

    @Volatile
    private var resolving = false

    private val discoveryListener = object : NsdManager.DiscoveryListener {
        override fun onDiscoveryStarted(serviceType: String) {
            registered = true
        }

        override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
            Log.w(TAG, "onStartDiscoveryFailed($serviceType): $errorCode")
            registered = false
            running = false
        }

        override fun onDiscoveryStopped(serviceType: String) {
            registered = false
        }

        override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
            Log.w(TAG, "onStopDiscoveryFailed($serviceType): $errorCode")
            registered = false
        }

        override fun onServiceFound(serviceInfo: NsdServiceInfo) {
            if (!running) return
            enqueueResolve(serviceInfo)
        }

        override fun onServiceLost(serviceInfo: NsdServiceInfo) {
            // Do not abort active pairing/discovery on transient service-lost events.
        }
    }

    fun start() {
        if (running) return
        running = true
        if (!registered) {
            try {
                nsdManager.discoverServices(serviceType, NsdManager.PROTOCOL_DNS_SD, discoveryListener)
            } catch (e: Exception) {
                Log.w(TAG, "discoverServices($serviceType) failed: ${e.message}")
                running = false
            }
        }
    }

    fun stop() {
        running = false
        synchronized(queueLock) {
            resolveQueue.clear()
            resolving = false
        }
        if (registered) {
            try {
                nsdManager.stopServiceDiscovery(discoveryListener)
            } catch (e: Exception) {
                Log.w(TAG, "stopServiceDiscovery($serviceType) failed: ${e.message}")
            } finally {
                registered = false
            }
        }
    }

    private fun enqueueResolve(serviceInfo: NsdServiceInfo) {
        synchronized(queueLock) {
            resolveQueue.addLast(serviceInfo)
            if (resolving) return
            resolving = true
        }
        resolveNext()
    }

    private fun resolveNext() {
        val next: NsdServiceInfo? = synchronized(queueLock) {
            if (!running || resolveQueue.isEmpty()) {
                resolving = false
                null
            } else {
                resolveQueue.removeFirst()
            }
        }
        if (next == null) return

        try {
            @Suppress("DEPRECATION")
            nsdManager.resolveService(next, object : NsdManager.ResolveListener {
                override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                    Log.d(TAG, "onResolveFailed(${serviceInfo.serviceName}): $errorCode")
                    resolveNext()
                }

                override fun onServiceResolved(serviceInfo: NsdServiceInfo) {
                    handleResolved(serviceInfo)
                    resolveNext()
                }
            })
        } catch (e: Exception) {
            Log.d(TAG, "resolveService threw: ${e.message}")
            resolveNext()
        }
    }

    private fun handleResolved(serviceInfo: NsdServiceInfo) {
        if (!running) return
        val port = serviceInfo.port
        if (port !in 1..65535) return
        @Suppress("DEPRECATION")
        val host = serviceInfo.host ?: return
        if (belongsToThisDevice(host) && isPortBoundOnLoopback(port)) {
            onPortFound(port)
        }
    }

    private fun belongsToThisDevice(host: InetAddress): Boolean {
        if (host.isLoopbackAddress) return true
        val target = host.hostAddress?.substringBefore('%') ?: return false
        return try {
            val interfaces = NetworkInterface.getNetworkInterfaces() ?: return false
            for (iface in interfaces) {
                val addrs = iface.inetAddresses ?: continue
                for (addr in addrs) {
                    val local = addr.hostAddress?.substringBefore('%')
                    if (local == target) return true
                }
            }
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun isPortBoundOnLoopback(port: Int): Boolean {
        return try {
            ServerSocket().use { socket ->
                socket.bind(InetSocketAddress("127.0.0.1", port), 1)
                false
            }
        } catch (_: IOException) {
            true
        }
    }
}
