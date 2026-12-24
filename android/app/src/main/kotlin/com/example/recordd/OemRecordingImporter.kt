package com.example.recordd

import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.util.Locale

data class OemFolderSuggestion(
    val brandLabel: String,
    val displayPath: String,
    val documentId: String,
)

object OemRecordingImporter {

    private const val TAG = "RecorddOem"

    private val syncLock = Any()

    private val SUPPORTED_EXTENSIONS = setOf(
        "m4a", "mp3", "amr", "3gp", "wav", "ogg", "aac", "opus"
    )

    private data class CandidateFile(
        val docId: String,
        val displayName: String,
        val mimeType: String,
        val lastModified: Long,
        val uri: Uri,
    )

    fun getSuggestedOemFolder(): OemFolderSuggestion {
        val rawMfr = Build.MANUFACTURER ?: "Android"
        val rawBrand = Build.BRAND ?: ""
        val id = "$rawMfr $rawBrand".lowercase(Locale.US)
        return when {
            id.contains("samsung") -> OemFolderSuggestion(
                brandLabel = "Samsung Phone",
                displayPath = "Recordings/Call",
                documentId = "primary:Recordings/Call"
            )
            id.contains("xiaomi") || id.contains("redmi") || id.contains("poco") -> OemFolderSuggestion(
                brandLabel = "Xiaomi / HyperOS",
                displayPath = "MIUI/sound_recorder/call_rec",
                documentId = "primary:MIUI/sound_recorder/call_rec"
            )
            id.contains("oneplus") || id.contains("oppo") || id.contains("realme") -> OemFolderSuggestion(
                brandLabel = "OnePlus / OPPO / Realme (ODialer)",
                displayPath = "Music/Recordings/Call Recordings",
                documentId = "primary:Music/Recordings/Call Recordings"
            )
            id.contains("vivo") || id.contains("iqoo") -> OemFolderSuggestion(
                brandLabel = "Vivo / iQOO",
                displayPath = "Record/Call",
                documentId = "primary:Record/Call"
            )
            id.contains("huawei") || id.contains("honor") -> OemFolderSuggestion(
                brandLabel = "Huawei / Honor",
                displayPath = "Sounds/CallRecord",
                documentId = "primary:Sounds/CallRecord"
            )
            id.contains("infinix") || id.contains("tecno") || id.contains("itel") -> OemFolderSuggestion(
                brandLabel = "Infinix / Tecno / Itel",
                displayPath = "PhoneRecord",
                documentId = "primary:PhoneRecord"
            )
            else -> OemFolderSuggestion(
                brandLabel = rawMfr.replaceFirstChar { it.uppercase(Locale.US) },
                displayPath = "Recordings",
                documentId = "primary:Recordings"
            )
        }
    }

    fun buildFolderPickerIntent(): Intent {
        val suggestion = getSuggestedOemFolder()
        return Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    val initialUri = DocumentsContract.buildDocumentUri(
                        "com.android.externalstorage.documents",
                        suggestion.documentId
                    )
                    putExtra(DocumentsContract.EXTRA_INITIAL_URI, initialUri)
                } catch (_: Exception) {
                    // Some OEM file pickers ignore or reject non-existent initial URIs.
                }
            }
        }
    }

    fun persistFolderUri(context: Context, uri: Uri): String {
        val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
        context.contentResolver.takePersistableUriPermission(uri, flags)
        val label = extractReadableLabel(uri)
        val prefs = RecorderPreferences(context)
        prefs.oemFolderUri = uri.toString()
        prefs.oemFolderLabel = label
        return label
    }

    fun clearFolderUri(context: Context) {
        val prefs = RecorderPreferences(context)
        val uriStr = prefs.oemFolderUri
        if (uriStr != null) {
            try {
                context.contentResolver.releasePersistableUriPermission(
                    Uri.parse(uriStr),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Exception) {
                // Permission may already be revoked.
            }
        }
        prefs.oemFolderUri = null
        prefs.oemFolderLabel = null
    }

    fun syncNewRecordings(
        context: Context,
        recentCallWindowMs: Long? = null,
        fallbackNumber: String? = null,
        fallbackName: String? = null,
    ): List<Map<String, Any?>> = synchronized(syncLock) {
        val prefs = RecorderPreferences(context)
        val treeUriStr = prefs.oemFolderUri ?: return@synchronized emptyList()
        val treeUri = try {
            Uri.parse(treeUriStr)
        } catch (_: Exception) {
            return@synchronized emptyList()
        }

        val importedIds = prefs.getImportedOemDocIds()
        val rootDocId = try {
            DocumentsContract.getTreeDocumentId(treeUri)
        } catch (e: Exception) {
            Log.w(TAG, "Invalid tree URI: ${e.message}")
            return@synchronized emptyList()
        }

        val files = mutableListOf<CandidateFile>()
        try {
            collectAudioFiles(context, treeUri, rootDocId, depth = 0, out = files)
        } catch (e: SecurityException) {
            Log.w(TAG, "Lost SAF read permission for OEM folder: ${e.message}")
            return@synchronized emptyList()
        }

        val now = System.currentTimeMillis()
        val candidates = files
            .filter { !importedIds.contains(it.docId) }
            .filter { file ->
                if (recentCallWindowMs == null) {
                    true
                } else {
                    file.lastModified <= 0L || (now - file.lastModified) <= recentCallWindowMs
                }
            }
            .sortedByDescending { it.lastModified }

        if (candidates.isEmpty()) return@synchronized emptyList()

        val destDir = File(context.getExternalFilesDir(null), "recordings")
        if (!destDir.exists()) destDir.mkdirs()

        val importedEntries = mutableListOf<Map<String, Any?>>()
        for ((index, candidate) in candidates.withIndex()) {
            try {
                val entry = importSingleFile(
                    context = context,
                    destDir = destDir,
                    candidate = candidate,
                    fallbackNumber = fallbackNumber,
                    fallbackName = fallbackName,
                    useFallbackCaller = recentCallWindowMs != null && index == 0 && candidate.lastModified > 0L
                )
                if (entry != null) {
                    prefs.markOemDocImported(candidate.docId)
                    importedEntries.add(entry)
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to import ${candidate.displayName}: ${e.message}")
            }
        }
        return@synchronized importedEntries
    }

    private fun collectAudioFiles(
        context: Context,
        treeUri: Uri,
        parentDocId: String,
        depth: Int,
        out: MutableList<CandidateFile>,
    ) {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )

        var cursor: Cursor? = null
        try {
            cursor = context.contentResolver.query(childrenUri, projection, null, null, null)
            if (cursor == null) return

            val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

            while (cursor.moveToNext()) {
                val docId = if (idIdx >= 0) cursor.getString(idIdx) else continue
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "" else ""
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) ?: "" else ""
                val lastMod = if (modIdx >= 0 && !cursor.isNull(modIdx)) cursor.getLong(modIdx) else 0L

                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (depth < 1) {
                        collectAudioFiles(context, treeUri, docId, depth + 1, out)
                    }
                } else if (isSupportedAudio(name, mime)) {
                    val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                    out.add(CandidateFile(docId, name, mime, lastMod, fileUri))
                }
            }
        } finally {
            cursor?.close()
        }
    }

    private fun importSingleFile(
        context: Context,
        destDir: File,
        candidate: CandidateFile,
        fallbackNumber: String?,
        fallbackName: String?,
        useFallbackCaller: Boolean,
    ): Map<String, Any?>? {
        val ext = candidate.displayName.substringAfterLast('.', "").lowercase(Locale.US)
        val safeExt = if (ext in SUPPORTED_EXTENSIONS) {
            ext
        } else {
            extensionFromMimeType(candidate.mimeType)
        }
        val baseName = candidate.displayName.substringBeforeLast('.')
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .replace(Regex("_+"), "_")
            .trim('_')
            .take(40)
            .ifEmpty { "call" }
        val docHash = candidate.docId.hashCode().toUInt().toString(16)
        val timestampMs = if (candidate.lastModified > 0L) candidate.lastModified else System.currentTimeMillis()
        val destFile = File(destDir, "oem_${timestampMs}_${docHash}_${baseName}.$safeExt")

        context.contentResolver.openInputStream(candidate.uri)?.use { input ->
            FileOutputStream(destFile).use { output ->
                input.copyTo(output)
            }
        } ?: return null

        if (destFile.length() == 0L) {
            destFile.delete()
            return null
        }

        val durationMs = extractDurationMs(destFile.absolutePath)
        val parsed = parseCallerFromFilename(candidate.displayName)
        val callerName = parsed.first ?: if (useFallbackCaller) fallbackName else null
        val callerNumber = parsed.second ?: if (useFallbackCaller) fallbackNumber else null

        val uniqueId = "oem_${timestampMs}_$docHash"
        return mapOf(
            "id" to uniqueId,
            "filePath" to destFile.absolutePath,
            "timestampMs" to timestampMs,
            "durationMs" to durationMs,
            "callerNumber" to callerNumber,
            "callerName" to callerName,
            "source" to "oem_native",
            "audioSourceUsed" to "OEM_NATIVE",
            "wasSilenced" to false,
        )
    }

    private fun extractDurationMs(filePath: String): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(filePath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
        } catch (_: Exception) {
            0L
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    /**
     * Best-effort caller metadata extraction from common OEM filename formats:
     * - Samsung: "Call recording John Doe_260101_143012.m4a"
     * - Xiaomi:  "John Doe(0123456789)_20260101143012.mp3"
     * - ODialer: "0123456789-260101-143012.amr"
     */
    private fun parseCallerFromFilename(filename: String): Pair<String?, String?> {
        val stem = filename.substringBeforeLast('.')

        // Xiaomi format: Name(Number)_YYYYMMDDHHMMSS
        Regex("""^(.+?)\(([+\d\s-]+)\)_\d{8,}""").find(stem)?.let { match ->
            val name = match.groupValues[1].trim().ifEmpty { null }
            val number = match.groupValues[2].trim().ifEmpty { null }
            return name to number
        }

        // Samsung format (EN/AR): "Call recording <name or number>_YYMMDD_HHMMSS"
        Regex(
            """^(?:Call recording|تسجيل مكالمة|تسجيل المكالمة)\s+(.+?)_\d{6}_\d{6}$""",
            RegexOption.IGNORE_CASE
        ).find(stem)?.let { match ->
            val value = match.groupValues[1].trim()
            return if (value.matches(Regex("""^[+\d\s()-]+$"""))) {
                null to value
            } else {
                value.ifEmpty { null } to null
            }
        }

        // ODialer / OnePlus format: "<number or name>-YYMMDD-HHMMSS"
        Regex("""^(.+?)-\d{6}-\d{6}$""").find(stem)?.let { match ->
            val value = match.groupValues[1].trim()
            return if (value.matches(Regex("""^[+\d\s()-]+$"""))) {
                null to value
            } else {
                value.ifEmpty { null } to null
            }
        }

        // Generic / Xiaomi number-only format: "0123456789_20260101143012"
        Regex("""^([+\d][\d\s-]{4,})_\d{8,}$""").find(stem)?.let { match ->
            val number = match.groupValues[1].trim().ifEmpty { null }
            return null to number
        }

        return null to null
    }

    private fun isSupportedAudio(displayName: String, mimeType: String): Boolean {
        val ext = displayName.substringAfterLast('.', "").lowercase(Locale.US)
        if (ext in SUPPORTED_EXTENSIONS) return true
        return mimeType.startsWith("audio/")
    }

    private fun extensionFromMimeType(mimeType: String): String {
        return when (mimeType.lowercase(Locale.US).substringBefore(';').trim()) {
            "audio/mpeg", "audio/mp3" -> "mp3"
            "audio/amr", "audio/amr-wb" -> "amr"
            "audio/3gpp", "audio/3gpp2" -> "3gp"
            "audio/ogg" -> "ogg"
            "audio/opus" -> "opus"
            "audio/wav", "audio/x-wav", "audio/wave" -> "wav"
            "audio/aac" -> "aac"
            else -> "m4a"
        }
    }

    private fun extractReadableLabel(uri: Uri): String {
        val docId = try {
            DocumentsContract.getTreeDocumentId(uri)
        } catch (_: Exception) {
            return uri.lastPathSegment ?: "Linked folder"
        }
        return docId.substringAfter(':', docId).ifEmpty { "Linked folder" }
    }
}
