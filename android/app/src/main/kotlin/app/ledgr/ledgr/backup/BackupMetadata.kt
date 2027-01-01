package app.ledgr.ledgr.backup

import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import org.xmlpull.v1.XmlSerializer
import android.util.Xml
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Pure metadata, filename, retention, and preference-sanitization helpers for SAF cloud backups.
 */
object BackupMetadata {
    const val FORMAT_ID = "ledgr-saf-cloud-backup"
    const val FORMAT_SCHEMA_VERSION = 1
    const val APP_ID = "app.ledgr.ledgr"
    const val DB_NAME = "ledgr_v1.db"
    const val CURRENT_DB_SCHEMA_VERSION = 11
    const val PREFS_FILE_NAME = "FlutterSharedPreferences.xml"

    const val ENTRY_METADATA = "metadata.json"
    const val ENTRY_DATABASE = "database/ledgr_v1.db"
    const val ENTRY_PREFERENCES = "preferences/FlutterSharedPreferences.xml"
    const val ENTRY_ENCRYPTED_PAYLOAD = "payload.enc"
    const val ENTRY_RECEIPTS_PREFIX = "files/receipts/"

    const val RETENTION_KEEP_COUNT = 5
    const val BACKUP_PREFIX = "backup_"
    const val BACKUP_SUFFIX = ".zip"

    private val FILENAME_REGEX = Regex("^backup_(\\d{4}-\\d{2}-\\d{2}_\\d{2}-\\d{2}-\\d{2})\\.zip$")

    /** Keys excluded from backups so secrets, device lock settings, and local SAF URIs never leak. */
    private val EXCLUDED_PREF_SUBSTRINGS = listOf(
        "biometric_enabled",
        "cloud_backup",
        "backup_pass",
        "password",
        "passcode",
        "pin_hash",
        "auth_token",
        "access_token",
        "refresh_token",
        "api_key",
        "secret",
        "credential",
    )

    fun formatBackupFileName(epochMs: Long = System.currentTimeMillis()): String {
        val fmt = SimpleDateFormat("yyyy-MM-dd_HH-mm-ss", Locale.US)
        return "${BACKUP_PREFIX}${fmt.format(Date(epochMs))}${BACKUP_SUFFIX}"
    }

    fun parseBackupTimestampMs(fileName: String): Long? {
        val match = FILENAME_REGEX.matchEntire(fileName) ?: return null
        val stamp = match.groupValues[1]
        return try {
            val fmt = SimpleDateFormat("yyyy-MM-dd_HH-mm-ss", Locale.US)
            fmt.parse(stamp)?.time
        } catch (_: Exception) {
            null
        }
    }

    fun isBackupFileName(fileName: String): Boolean = FILENAME_REGEX.matches(fileName)

    /**
     * Given a list of (name, fallbackLastModifiedMs), returns the names that should be deleted
     * to keep only the latest [keepCount] valid app backup files. Never returns non-backup files.
     */
    fun selectFilesToPrune(
        files: List<Pair<String, Long>>,
        keepCount: Int = RETENTION_KEEP_COUNT,
    ): List<String> {
        val owned = files.filter { isBackupFileName(it.first) }
        if (owned.size <= keepCount) return emptyList()
        return owned
            .sortedWith(
                compareByDescending<Pair<String, Long>> { parseBackupTimestampMs(it.first) ?: it.second }
                    .thenByDescending { it.first },
            )
            .drop(keepCount)
            .map { it.first }
    }

    fun shouldExcludePrefKey(key: String): Boolean {
        val lower = key.lowercase(Locale.US)
        return EXCLUDED_PREF_SUBSTRINGS.any { lower.contains(it) }
    }

    /**
     * Streams Flutter's SharedPreferences XML and strips any security/secret/device-local keys.
     * Works with standard Android SharedPreferences `<map>` XML tags (`string`, `int`, `long`,
     * `float`, `boolean`, `set`).
     */
    fun sanitizePreferencesXml(input: InputStream): ByteArray {
        val parser = XmlPullParserFactory.newInstance().newPullParser().apply {
            setInput(input, "UTF-8")
        }
        val out = ByteArrayOutputStream()
        val serializer: XmlSerializer = Xml.newSerializer().apply {
            setOutput(out, "UTF-8")
            startDocument("UTF-8", true)
            text("\n")
            startTag(null, "map")
            text("\n")
        }

        var event = parser.eventType
        var skipDepth = 0
        var insideMap = false

        while (event != XmlPullParser.END_DOCUMENT) {
            when (event) {
                XmlPullParser.START_TAG -> {
                    val tag = parser.name
                    if (!insideMap) {
                        if (tag == "map") insideMap = true
                    } else if (skipDepth > 0) {
                        skipDepth++
                    } else if (parser.depth == 2) {
                        val nameAttr = parser.getAttributeValue(null, "name") ?: ""
                        if (shouldExcludePrefKey(nameAttr)) {
                            skipDepth = 1
                        } else {
                            serializer.text("    ")
                            serializer.startTag(null, tag)
                            for (i in 0 until parser.attributeCount) {
                                serializer.attribute(
                                    parser.getAttributeNamespace(i).ifEmpty { null },
                                    parser.getAttributeName(i),
                                    parser.getAttributeValue(i),
                                )
                            }
                        }
                    } else {
                        serializer.startTag(null, tag)
                        for (i in 0 until parser.attributeCount) {
                            serializer.attribute(
                                parser.getAttributeNamespace(i).ifEmpty { null },
                                parser.getAttributeName(i),
                                parser.getAttributeValue(i),
                            )
                        }
                    }
                }
                XmlPullParser.TEXT -> {
                    if (insideMap && skipDepth == 0 && parser.depth >= 2) {
                        val t = parser.text
                        if (!t.isNullOrEmpty() && (parser.depth > 2 || t.isNotBlank())) {
                            serializer.text(t)
                        }
                    }
                }
                XmlPullParser.END_TAG -> {
                    val tag = parser.name
                    if (skipDepth > 0) {
                        skipDepth--
                    } else if (insideMap && tag == "map" && parser.depth == 1) {
                        insideMap = false
                    } else if (insideMap && parser.depth >= 2) {
                        serializer.endTag(null, tag)
                        if (parser.depth == 2) serializer.text("\n")
                    }
                }
            }
            event = parser.next()
        }

        serializer.endTag(null, "map")
        serializer.text("\n")
        serializer.endDocument()
        serializer.flush()
        return out.toByteArray()
    }

    /** Parses `<map>` SharedPreferences XML entries while skipping excluded keys. */
    fun parsePreferencesXmlEntries(input: InputStream): List<PrefEntry> {
        val entries = mutableListOf<PrefEntry>()
        val parser = XmlPullParserFactory.newInstance().newPullParser().apply {
            setInput(input, "UTF-8")
        }
        var event = parser.eventType
        var currentTag: String? = null
        var currentName: String? = null
        var currentValueAttr: String? = null
        var currentText = StringBuilder()
        var currentSet = mutableSetOf<String>()
        var insideSetItem = false

        while (event != XmlPullParser.END_DOCUMENT) {
            when (event) {
                XmlPullParser.START_TAG -> {
                    val tag = parser.name
                    if (parser.depth == 2) {
                        currentTag = tag
                        currentName = parser.getAttributeValue(null, "name")
                        currentValueAttr = parser.getAttributeValue(null, "value")
                        currentText = StringBuilder()
                        currentSet = mutableSetOf()
                    } else if (parser.depth == 3 && currentTag == "set" && tag == "string") {
                        insideSetItem = true
                        currentText = StringBuilder()
                    }
                }
                XmlPullParser.TEXT -> {
                    if (currentTag == "string" && parser.depth == 2) {
                        currentText.append(parser.text ?: "")
                    } else if (insideSetItem && parser.depth == 3) {
                        currentText.append(parser.text ?: "")
                    }
                }
                XmlPullParser.END_TAG -> {
                    if (insideSetItem && parser.depth == 3 && parser.name == "string") {
                        currentSet.add(currentText.toString())
                        insideSetItem = false
                    } else if (parser.depth == 2 && currentTag != null && !currentName.isNullOrEmpty()) {
                        val key = currentName!!
                        if (!shouldExcludePrefKey(key)) {
                            when (currentTag) {
                                "string" -> entries.add(PrefEntry(key, "string", currentText.toString()))
                                "boolean" -> currentValueAttr?.toBooleanStrictOrNull()?.let {
                                    entries.add(PrefEntry(key, "boolean", it))
                                }
                                "int" -> currentValueAttr?.toIntOrNull()?.let {
                                    entries.add(PrefEntry(key, "int", it))
                                }
                                "long" -> currentValueAttr?.toLongOrNull()?.let {
                                    entries.add(PrefEntry(key, "long", it))
                                }
                                "float" -> currentValueAttr?.toFloatOrNull()?.let {
                                    entries.add(PrefEntry(key, "float", it))
                                }
                                "set" -> entries.add(PrefEntry(key, "set", currentSet.toSet()))
                            }
                        }
                        currentTag = null
                        currentName = null
                        currentValueAttr = null
                    }
                }
            }
            event = parser.next()
        }
        return entries
    }

    data class PrefEntry(
        val key: String,
        val type: String,
        val value: Any,
    )

    data class MetadataInfo(
        val format: String,
        val schemaVersion: Int,
        val appId: String,
        val appVersionName: String,
        val appVersionCode: Long,
        val dbSchemaVersion: Int,
        val createdAtMs: Long,
        val encrypted: Boolean,
        val encryptionAlgo: String?,
        val databaseSizeBytes: Long,
        val receiptsCount: Int,
        val receiptsTotalBytes: Long,
        val trigger: String,
    ) {
        fun toJsonString(): String {
            val isoFmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }
            val obj = JSONObject().apply {
                put("format", format)
                put("schemaVersion", schemaVersion)
                put("appId", appId)
                put("appVersionName", appVersionName)
                put("appVersionCode", appVersionCode)
                put("dbSchemaVersion", dbSchemaVersion)
                put("createdAtMs", createdAtMs)
                put("createdAtIso", isoFmt.format(Date(createdAtMs)))
                put("encrypted", encrypted)
                if (encryptionAlgo != null) put("encryptionAlgo", encryptionAlgo)
                put("trigger", trigger)
                put(
                    "contents",
                    JSONObject().apply {
                        put("database", ENTRY_DATABASE)
                        put("databaseSizeBytes", databaseSizeBytes)
                        put("preferences", ENTRY_PREFERENCES)
                        put("receiptsCount", receiptsCount)
                        put("receiptsTotalBytes", receiptsTotalBytes)
                    },
                )
            }
            return obj.toString(2)
        }

        companion object {
            fun fromJsonString(raw: String): MetadataInfo {
                val obj = JSONObject(raw)
                val contents = obj.optJSONObject("contents")
                return MetadataInfo(
                    format = obj.optString("format", ""),
                    schemaVersion = obj.optInt("schemaVersion", 0),
                    appId = obj.optString("appId", ""),
                    appVersionName = obj.optString("appVersionName", "unknown"),
                    appVersionCode = obj.optLong("appVersionCode", 0L),
                    dbSchemaVersion = obj.optInt("dbSchemaVersion", 0),
                    createdAtMs = obj.optLong("createdAtMs", 0L),
                    encrypted = obj.optBoolean("encrypted", false),
                    encryptionAlgo = if (obj.isNull("encryptionAlgo")) null else obj.optString("encryptionAlgo", null),
                    databaseSizeBytes = contents?.optLong("databaseSizeBytes", 0L) ?: 0L,
                    receiptsCount = contents?.optInt("receiptsCount", 0) ?: 0,
                    receiptsTotalBytes = contents?.optLong("receiptsTotalBytes", 0L) ?: 0L,
                    trigger = obj.optString("trigger", "manual"),
                )
            }
        }
    }

    fun providerDisplayName(authority: String?): String {
        val a = (authority ?: "").lowercase(Locale.US)
        return when {
            a.contains("com.google.android.apps.docs") -> "Google Drive"
            a.contains("microsoft.skydrive") || a.contains("onedrive") -> "OneDrive"
            a.contains("dropbox") -> "Dropbox"
            a.contains("nextcloud") -> "Nextcloud"
            a.contains("owncloud") -> "ownCloud"
            a.contains("box.android") -> "Box"
            a.contains("externalstorage") -> "Device / Local Storage"
            a.contains("downloads") -> "Downloads"
            a.isNotBlank() -> a.substringAfterLast('.').replaceFirstChar { it.uppercaseChar() }
            else -> "Cloud / Document Provider"
        }
    }
}
