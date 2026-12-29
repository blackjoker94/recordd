package com.example.recordd

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

class RecorderPreferences(context: Context) {

    companion object {
        private const val PREFS_NAME = "recordd_prefs"

        private const val KEY_AUTO_RECORD = "auto_record_on_connect"
        private const val KEY_AUDIO_SOURCE_MODE = "audio_source_mode"
        private const val KEY_AUTO_GAIN_ENABLED = "auto_gain_enabled"
        private const val KEY_GAIN_LEVEL = "gain_level"
        private const val KEY_SPEAKER_FALLBACK_MODE = "speaker_fallback_mode"
        private const val KEY_RECORDING_STRATEGY = "recording_strategy"
        private const val KEY_ASK_CONSENT_BEFORE_ARMING = "ask_consent_before_arming"
        private const val KEY_USE_WIRELESS_ENGINE = "use_wireless_engine"
        private const val KEY_LEGACY_USE_SHIZUKU_ENGINE = "use_shizuku_engine"
        private const val KEY_WIRELESS_PAIRED = "wireless_adb_paired"
        private const val KEY_DAEMON_PORT = "wireless_daemon_port"
        private const val KEY_DAEMON_TOKEN = "wireless_daemon_token"
        private const val KEY_OEM_FOLDER_URI = "oem_folder_uri"
        private const val KEY_OEM_FOLDER_LABEL = "oem_folder_label"
        private const val KEY_IS_ARMED = "is_armed"
        private const val KEY_SHOULD_STAY_ARMED = "should_stay_armed"
        private const val KEY_WAS_ARMED_BEFORE_REBOOT = "was_armed_before_reboot"
        private const val KEY_APP_LANGUAGE = "app_language"
        private const val KEY_IMPORTED_OEM_IDS = "imported_oem_doc_ids"
        private const val KEY_PENDING_COMPLETED = "pending_completed_recordings"

        private val queueLock = Any()
    }

    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    var autoRecordOnConnect: Boolean
        get() = prefs.getBoolean(KEY_AUTO_RECORD, true)
        set(value) = prefs.edit().putBoolean(KEY_AUTO_RECORD, value).apply()

    var audioSourceMode: String
        get() = prefs.getString(KEY_AUDIO_SOURCE_MODE, "auto") ?: "auto"
        set(value) = prefs.edit().putString(KEY_AUDIO_SOURCE_MODE, value).apply()

    var autoGainEnabled: Boolean
        get() = prefs.getBoolean(KEY_AUTO_GAIN_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_AUTO_GAIN_ENABLED, value).apply()

    var gainLevel: Float
        get() = prefs.getFloat(KEY_GAIN_LEVEL, 2.5f).coerceIn(1.0f, 6.0f)
        set(value) = prefs.edit().putFloat(KEY_GAIN_LEVEL, value.coerceIn(1.0f, 6.0f)).apply()

    var speakerFallbackMode: String
        get() = prefs.getString(KEY_SPEAKER_FALLBACK_MODE, "when_silenced") ?: "when_silenced"
        set(value) = prefs.edit().putString(KEY_SPEAKER_FALLBACK_MODE, value).apply()

    var recordingStrategy: String
        get() = prefs.getString(KEY_RECORDING_STRATEGY, "hybrid") ?: "hybrid"
        set(value) = prefs.edit().putString(KEY_RECORDING_STRATEGY, value).apply()

    var askConsentBeforeArming: Boolean
        get() = prefs.getBoolean(KEY_ASK_CONSENT_BEFORE_ARMING, true)
        set(value) = prefs.edit().putBoolean(KEY_ASK_CONSENT_BEFORE_ARMING, value).apply()

    var useWirelessEngine: Boolean
        get() = if (prefs.contains(KEY_USE_WIRELESS_ENGINE)) {
            prefs.getBoolean(KEY_USE_WIRELESS_ENGINE, true)
        } else {
            prefs.getBoolean(KEY_LEGACY_USE_SHIZUKU_ENGINE, true)
        }
        set(value) = prefs.edit().putBoolean(KEY_USE_WIRELESS_ENGINE, value).apply()

    var isWirelessPaired: Boolean
        get() = prefs.getBoolean(KEY_WIRELESS_PAIRED, false)
        set(value) = prefs.edit().putBoolean(KEY_WIRELESS_PAIRED, value).apply()

    var daemonPort: Int
        get() = prefs.getInt(KEY_DAEMON_PORT, -1)
        set(value) = prefs.edit().putInt(KEY_DAEMON_PORT, value).apply()

    var daemonToken: String?
        get() = prefs.getString(KEY_DAEMON_TOKEN, null)
        set(value) {
            if (value == null) {
                prefs.edit().remove(KEY_DAEMON_TOKEN).apply()
            } else {
                prefs.edit().putString(KEY_DAEMON_TOKEN, value).apply()
            }
        }

    var oemFolderUri: String?
        get() = prefs.getString(KEY_OEM_FOLDER_URI, null)
        set(value) {
            if (value == null) {
                prefs.edit().remove(KEY_OEM_FOLDER_URI).apply()
            } else {
                prefs.edit().putString(KEY_OEM_FOLDER_URI, value).apply()
            }
        }

    var oemFolderLabel: String?
        get() = prefs.getString(KEY_OEM_FOLDER_LABEL, null)
        set(value) {
            if (value == null) {
                prefs.edit().remove(KEY_OEM_FOLDER_LABEL).apply()
            } else {
                prefs.edit().putString(KEY_OEM_FOLDER_LABEL, value).apply()
            }
        }

    var isArmed: Boolean
        get() = prefs.getBoolean(KEY_IS_ARMED, false)
        set(value) = prefs.edit().putBoolean(KEY_IS_ARMED, value).apply()

    var shouldStayArmed: Boolean
        get() = prefs.getBoolean(KEY_SHOULD_STAY_ARMED, false)
        set(value) = prefs.edit().putBoolean(KEY_SHOULD_STAY_ARMED, value).apply()

    var wasArmedBeforeReboot: Boolean
        get() = prefs.getBoolean(KEY_WAS_ARMED_BEFORE_REBOOT, false)
        set(value) = prefs.edit().putBoolean(KEY_WAS_ARMED_BEFORE_REBOOT, value).apply()

    var appLanguage: String?
        get() = prefs.getString(KEY_APP_LANGUAGE, null)
        set(value) {
            if (value == null) {
                prefs.edit().remove(KEY_APP_LANGUAGE).apply()
            } else {
                prefs.edit().putString(KEY_APP_LANGUAGE, value).apply()
            }
        }

    fun getSettingsMap(): Map<String, Any?> {
        return mapOf(
            "autoRecordOnConnect" to autoRecordOnConnect,
            "audioSourceMode" to audioSourceMode,
            "autoGainEnabled" to autoGainEnabled,
            "gainLevel" to gainLevel.toDouble(),
            "speakerFallbackMode" to speakerFallbackMode,
            "recordingStrategy" to recordingStrategy,
            "askConsentBeforeArming" to askConsentBeforeArming,
            "useWirelessEngine" to useWirelessEngine,
        )
    }

    fun updateSettingsFromMap(map: Map<*, *>) {
        val editor = prefs.edit()
        (map["autoRecordOnConnect"] as? Boolean)?.let { editor.putBoolean(KEY_AUTO_RECORD, it) }
        (map["audioSourceMode"] as? String)?.let { editor.putString(KEY_AUDIO_SOURCE_MODE, it) }
        (map["autoGainEnabled"] as? Boolean)?.let { editor.putBoolean(KEY_AUTO_GAIN_ENABLED, it) }
        (map["gainLevel"] as? Number)?.let {
            editor.putFloat(KEY_GAIN_LEVEL, it.toFloat().coerceIn(1.0f, 6.0f))
        }
        (map["speakerFallbackMode"] as? String)?.let {
            editor.putString(KEY_SPEAKER_FALLBACK_MODE, it)
        }
        (map["recordingStrategy"] as? String)?.let {
            editor.putString(KEY_RECORDING_STRATEGY, it)
        }
        (map["askConsentBeforeArming"] as? Boolean)?.let {
            editor.putBoolean(KEY_ASK_CONSENT_BEFORE_ARMING, it)
        }
        ((map["useWirelessEngine"] as? Boolean) ?: (map["useShizukuEngine"] as? Boolean))?.let {
            editor.putBoolean(KEY_USE_WIRELESS_ENGINE, it)
        }
        editor.apply()
    }

    // ── OEM Import Deduplication ─────────────────────────────────────────────

    fun getImportedOemDocIds(): MutableSet<String> {
        val existing = prefs.getStringSet(KEY_IMPORTED_OEM_IDS, emptySet()) ?: emptySet()
        return existing.toMutableSet()
    }

    fun markOemDocImported(docId: String) {
        val updated = getImportedOemDocIds()
        updated.add(docId)
        prefs.edit().putStringSet(KEY_IMPORTED_OEM_IDS, updated).apply()
    }

    // ── Completed Recordings Queue (survives UI closure) ─────────────────────

    fun enqueueCompletedRecording(entry: Map<String, Any?>) {
        synchronized(queueLock) {
            val raw = prefs.getString(KEY_PENDING_COMPLETED, "[]") ?: "[]"
            val array = try {
                JSONArray(raw)
            } catch (_: Exception) {
                JSONArray()
            }

            val obj = JSONObject()
            for ((k, v) in entry) {
                obj.put(k, v ?: JSONObject.NULL)
            }
            array.put(obj)
            prefs.edit().putString(KEY_PENDING_COMPLETED, array.toString()).apply()
        }
    }

    fun drainCompletedRecordings(): List<Map<String, Any?>> {
        synchronized(queueLock) {
            val raw = prefs.getString(KEY_PENDING_COMPLETED, "[]") ?: "[]"
            prefs.edit().putString(KEY_PENDING_COMPLETED, "[]").apply()

            val array = try {
                JSONArray(raw)
            } catch (_: Exception) {
                return emptyList()
            }

            val result = mutableListOf<Map<String, Any?>>()
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val map = mutableMapOf<String, Any?>()
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    map[key] = if (obj.isNull(key)) null else obj.get(key)
                }
                result.add(map)
            }
            return result
        }
    }
}
