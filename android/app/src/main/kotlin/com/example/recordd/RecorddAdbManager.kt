package com.example.recordd

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.util.Log
import io.github.muntashirakon.adb.AbsAdbConnectionManager
import io.github.muntashirakon.adb.AdbAuthenticationFailedException
import io.github.muntashirakon.adb.AdbPairingRequiredException
import io.github.muntashirakon.adb.AdbStream
import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.math.BigInteger
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.cert.Certificate
import java.security.cert.CertificateFactory
import java.security.spec.PKCS8EncodedKeySpec
import java.util.Date
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.SSLException

/**
 * Thread-safe wrapper around [AbsAdbConnectionManager] for loopback
 * Wireless Debugging pairing (Android 11+) and launching the self-hosted
 * UID-2000 [ShellAudioDaemon] process without requiring any second app.
 *
 * IMPORTANT:
 * - In `libadb-android:3.1.1`, `AbsAdbConnectionManager.disconnect()` calls
 *   `AdbConnection.close()`, which invokes `mPrivateKey.destroy()`. Therefore
 *   [RecorddConnectionManager] stores raw PKCS#8 DER bytes and returns a fresh
 *   [PrivateKey] instance on every `getPrivateKey()` call.
 * - Always call `manager.disconnect()`, never `manager.close()`.
 */
object RecorddAdbManager {

    private const val TAG = "RecorddAdb"
    private const val LOOPBACK_HOST = "127.0.0.1"
    private const val KEY_DIR_NAME = "adb_keys"
    private const val PRIVATE_KEY_FILE = "adb_private.pk8"
    private const val CERT_FILE = "adb_cert.der"
    private const val DEVICE_NAME = "Recordd"
    private const val CERT_VALIDITY_MS = 25L * 365L * 24L * 60L * 60L * 1000L

    sealed class PairResult {
        data object Success : PairResult()
        data class Failed(val message: String) : PairResult()
    }

    sealed class ShellExecResult {
        data class Output(val stdout: String) : ShellExecResult()
        data object PairingRequired : ShellExecResult()
        data object WirelessDebuggingOff : ShellExecResult()
        data class Error(val message: String) : ShellExecResult()
    }

    private val lock = Any()

    @Volatile
    private var instance: RecorddConnectionManager? = null

    private fun getOrCreateManager(context: Context): RecorddConnectionManager {
        instance?.let { return it }
        synchronized(lock) {
            instance?.let { return it }
            val appContext = context.applicationContext
            val (privateKeyPkcs8, cert) = loadOrGenerateKeys(appContext)
            return RecorddConnectionManager(privateKeyPkcs8, cert).also {
                instance = it
            }
        }
    }

    private fun loadOrGenerateKeys(context: Context): Pair<ByteArray, Certificate> {
        val dir = File(context.filesDir, KEY_DIR_NAME).apply {
            if (!exists()) mkdirs()
            setReadable(false, false)
            setReadable(true, true)
            setWritable(false, false)
            setWritable(true, true)
            setExecutable(false, false)
            setExecutable(true, true)
        }
        val keyFile = File(dir, PRIVATE_KEY_FILE)
        val certFile = File(dir, CERT_FILE)

        if (keyFile.exists() && certFile.exists()) {
            try {
                val keyBytes = keyFile.readBytes()
                val certBytes = certFile.readBytes()
                val keyFactory = KeyFactory.getInstance("RSA")
                // Validate PKCS#8 bytes eagerly before trusting them.
                keyFactory.generatePrivate(PKCS8EncodedKeySpec(keyBytes))
                val certFactory = CertificateFactory.getInstance("X.509")
                val cert = certFactory.generateCertificate(ByteArrayInputStream(certBytes))
                return keyBytes to cert
            } catch (e: Exception) {
                Log.w(TAG, "Stored ADB keys invalid (${e.message}); regenerating")
                keyFile.delete()
                certFile.delete()
            }
        }

        val generator = KeyPairGenerator.getInstance("RSA")
        generator.initialize(2048, SecureRandom())
        val keyPair = generator.generateKeyPair()

        val subject = X500Name("CN=$DEVICE_NAME")
        val now = System.currentTimeMillis()
        val notBefore = Date(now - 60_000L)
        val notAfter = Date(now + CERT_VALIDITY_MS)
        val serial = BigInteger(128, SecureRandom()).abs().max(BigInteger.ONE)

        val certBuilder = JcaX509v3CertificateBuilder(
            subject,
            serial,
            notBefore,
            notAfter,
            subject,
            keyPair.public,
        )
        val signer = JcaContentSignerBuilder("SHA256withRSA").build(keyPair.private)
        val holder = certBuilder.build(signer)
        val certFactory = CertificateFactory.getInstance("X.509")
        val cert = certFactory.generateCertificate(ByteArrayInputStream(holder.encoded))

        val privateKeyPkcs8 = keyPair.private.encoded
        writeOwnerOnly(keyFile, privateKeyPkcs8)
        writeOwnerOnly(certFile, holder.encoded)

        return privateKeyPkcs8 to cert
    }

    private fun writeOwnerOnly(file: File, bytes: ByteArray) {
        file.writeBytes(bytes)
        file.setReadable(false, false)
        file.setReadable(true, true)
        file.setWritable(false, false)
        file.setWritable(true, true)
        file.setExecutable(false, false)
    }

    /**
     * Pairs Recordd with Android's on-device Wireless Debugging daemon.
     * Must be called on a worker thread. Never logs [pairingCode].
     */
    fun pairDevice(
        context: Context,
        host: String,
        port: Int,
        pairingCode: String,
    ): PairResult {
        val cleanCode = NativeStrings.normalizeDigits(pairingCode)
            .replace(Regex("[\\s-]+"), "")
        if (port !in 1..65535) {
            return PairResult.Failed(NativeStrings.errInvalidPort(context))
        }
        if (cleanCode.isEmpty()) {
            return PairResult.Failed(NativeStrings.pairingCodeEmptyMsg(context))
        }

        return synchronized(lock) {
            try {
                val manager = getOrCreateManager(context)
                val paired = manager.pair(host, port, cleanCode)
                if (paired) {
                    RecorderPreferences(context).isWirelessPaired = true
                    Log.i(TAG, "Wireless Debugging pairing succeeded on port $port")
                    PairResult.Success
                } else {
                    PairResult.Failed(NativeStrings.errPairingRejected(context))
                }
            } catch (e: Exception) {
                Log.w(TAG, "Wireless Debugging pairing failed: ${e.javaClass.simpleName}: ${e.message}")
                PairResult.Failed(
                    e.message?.takeIf { it.isNotBlank() }
                        ?: NativeStrings.errPairingFailedCheckCode(context)
                )
            }
        }
    }

    /**
     * Discovers a live local ADB port via [LocalAdbMdns] (or uses [manualPort]),
     * connects strictly to `127.0.0.1`, opens a `shell:` stream, writes [script]
     * in a single write, and reads until `RECORDD_READY:` or `RECORDD_ERROR:`
     * appears or [readTimeoutMs] expires.
     */
    fun connectAndRunShell(
        context: Context,
        script: String,
        manualPort: Int? = null,
        discoveryTimeoutMs: Long = 8_000L,
        readTimeoutMs: Long = 8_000L,
    ): ShellExecResult {
        val appContext = context.applicationContext
        val prefs = RecorderPreferences(appContext)
        val wifiManager = appContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val multicastLock = try {
            wifiManager?.createMulticastLock("recordd_adb_mdns")?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {
            null
        }

        return synchronized(lock) {
            val manager = try {
                getOrCreateManager(appContext)
            } catch (e: Exception) {
                return@synchronized ShellExecResult.Error("Failed to initialize ADB keys: ${e.message}")
            }

            try {
                try {
                    manager.disconnect()
                } catch (_: Exception) {
                }

                val targetPort: Int = when {
                    manualPort != null && manualPort in 1..65535 -> manualPort
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> {
                        val tlsPort = LocalAdbMdns.discoverPort(
                            context = appContext,
                            serviceType = LocalAdbMdns.TLS_CONNECT,
                            timeoutMs = discoveryTimeoutMs,
                        )
                        if (tlsPort in 1..65535) {
                            tlsPort
                        } else {
                            LocalAdbMdns.discoverPort(
                                context = appContext,
                                serviceType = LocalAdbMdns.TCP_CONNECT,
                                timeoutMs = 1_500L,
                            )
                        }
                    }
                    else -> -1
                }

                if (targetPort !in 1..65535) {
                    return@synchronized ShellExecResult.WirelessDebuggingOff
                }

                val connected = try {
                    manager.connect(LOOPBACK_HOST, targetPort)
                } catch (_: InterruptedException) {
                    return@synchronized ShellExecResult.WirelessDebuggingOff
                } catch (_: AdbPairingRequiredException) {
                    prefs.isWirelessPaired = false
                    return@synchronized ShellExecResult.PairingRequired
                } catch (_: AdbAuthenticationFailedException) {
                    prefs.isWirelessPaired = false
                    return@synchronized ShellExecResult.PairingRequired
                } catch (e: SSLException) {
                    Log.w(TAG, "Loopback TLS handshake failed: ${e.message}")
                    prefs.isWirelessPaired = false
                    return@synchronized ShellExecResult.PairingRequired
                } catch (e: IOException) {
                    // On Android 11+, AdbConnection.waitForConnection wraps rejected TLS client
                    // certificates from custom Conscrypt into a generic IOException("Connection failed").
                    Log.w(TAG, "Loopback ADB connect failed on port $targetPort: ${e.message}")
                    prefs.isWirelessPaired = false
                    return@synchronized ShellExecResult.PairingRequired
                }

                if (!connected) {
                    prefs.isWirelessPaired = false
                    return@synchronized ShellExecResult.PairingRequired
                }

                val stream: AdbStream = try {
                    manager.openStream("shell:")
                } catch (e: Exception) {
                    return@synchronized ShellExecResult.Error("Failed to open ADB shell: ${e.message}")
                }

                val timedOut = AtomicBoolean(false)
                val watchdog = Thread({
                    try {
                        Thread.sleep(readTimeoutMs)
                        timedOut.set(true)
                        try {
                            stream.close()
                        } catch (_: Exception) {
                        }
                    } catch (_: InterruptedException) {
                    }
                }, "RecorddAdbWatchdog").apply {
                    isDaemon = true
                    start()
                }

                val output = ByteArrayOutputStream()
                try {
                    val payload = script.toByteArray(Charsets.UTF_8)
                    val out = stream.openOutputStream()
                    out.write(payload)
                    out.flush()

                    val input = stream.openInputStream()
                    val buf = ByteArray(2048)
                    while (true) {
                        val read = input.read(buf)
                        if (read < 0) break
                        if (read == 0) continue
                        output.write(buf, 0, read)
                        val text = output.toString("UTF-8")
                        if (text.contains("RECORDD_READY:") || text.contains("RECORDD_ERROR:")) {
                            break
                        }
                        if (output.size() > 16_384) {
                            break
                        }
                    }
                } catch (e: IOException) {
                    // AdbStream.read() throws IOException("Stream closed.") on normal EOF.
                    val isNormalClose = e.message?.contains("Stream closed", ignoreCase = true) == true
                    if (!isNormalClose && !timedOut.get() && output.size() == 0) {
                        return@synchronized ShellExecResult.Error("Shell stream error: ${e.message}")
                    }
                } finally {
                    watchdog.interrupt()
                    try {
                        stream.close()
                    } catch (_: Exception) {
                    }
                }

                val stdout = output.toString("UTF-8")
                if (timedOut.get() && !stdout.contains("RECORDD_READY:") && !stdout.contains("RECORDD_ERROR:")) {
                    return@synchronized ShellExecResult.Error("Timed out waiting for audio daemon to start.")
                }
                ShellExecResult.Output(stdout)
            } catch (_: AdbPairingRequiredException) {
                prefs.isWirelessPaired = false
                ShellExecResult.PairingRequired
            } catch (_: AdbAuthenticationFailedException) {
                prefs.isWirelessPaired = false
                ShellExecResult.PairingRequired
            } catch (e: Exception) {
                Log.w(TAG, "ADB shell execution failed: ${e.javaClass.simpleName}: ${e.message}")
                ShellExecResult.Error(e.message ?: "ADB execution failed.")
            } finally {
                try {
                    manager.disconnect()
                } catch (_: Exception) {
                }
                try {
                    if (multicastLock?.isHeld == true) {
                        multicastLock.release()
                    }
                } catch (_: Exception) {
                }
            }
        }
    }

    private class RecorddConnectionManager(
        private val privateKeyPkcs8: ByteArray,
        private val certificate: Certificate,
    ) : AbsAdbConnectionManager() {

        init {
            setApi(Build.VERSION.SDK_INT)
            setTimeout(10L, TimeUnit.SECONDS)
            setThrowOnUnauthorised(true)
        }

        // Return a fresh PrivateKey every time because libadb's AdbConnection.close()
        // invokes mPrivateKey.destroy().
        override fun getPrivateKey(): PrivateKey {
            val keyFactory = KeyFactory.getInstance("RSA")
            return keyFactory.generatePrivate(PKCS8EncodedKeySpec(privateKeyPkcs8))
        }

        override fun getCertificate(): Certificate = certificate

        override fun getDeviceName(): String = DEVICE_NAME
    }
}
