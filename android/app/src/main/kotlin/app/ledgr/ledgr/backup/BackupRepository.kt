package app.ledgr.ledgr.backup

import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile

/**
 * Persistence layer for Cloud Backup settings & status.
 * Stored in a dedicated MODE_PRIVATE SharedPreferences file that is NEVER included in backups.
 */
class BackupRepository(private val context: Context) {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    companion object {
        const val PREFS_NAME = "ledgr_cloud_backup_prefs"
        const val DEFAULT_INTERVAL_DAYS = 1
        const val MIN_INTERVAL_DAYS = 1
        const val MAX_INTERVAL_DAYS = 90
        private const val KEY_AUTO_ENABLED = "auto_enabled"
        private const val KEY_INTERVAL_DAYS = "interval_days"
        private const val KEY_FOLDER_URI = "folder_uri"
        private const val KEY_FOLDER_NAME = "folder_name"
        private const val KEY_PROVIDER_NAME = "provider_name"
        private const val KEY_LAST_SUCCESS_MS = "last_success_ms"
        private const val KEY_LAST_SUCCESS_FILE = "last_success_file"
        private const val KEY_LAST_SUCCESS_SIZE = "last_success_size_bytes"
        private const val KEY_LAST_ATTEMPT_MS = "last_attempt_ms"
        private const val KEY_LAST_STATUS = "last_status"
        private const val KEY_LAST_MESSAGE = "last_message"
        private const val KEY_LAST_ERROR = "last_error"
        private const val KEY_LAST_RETENTION_NOTE = "last_retention_note"
        private const val KEY_ENCRYPTION_ENABLED = "encryption_enabled"
        private const val KEY_WRAPPED_PASSPHRASE = "wrapped_passphrase"
    }

    var isAutoEnabled: Boolean
        get() = prefs.getBoolean(KEY_AUTO_ENABLED, false)
        set(value) { prefs.edit().putBoolean(KEY_AUTO_ENABLED, value).apply() }

    var intervalDays: Int
        get() = prefs.getInt(KEY_INTERVAL_DAYS, DEFAULT_INTERVAL_DAYS)
            .coerceIn(MIN_INTERVAL_DAYS, MAX_INTERVAL_DAYS)
        set(value) {
            prefs.edit()
                .putInt(KEY_INTERVAL_DAYS, value.coerceIn(MIN_INTERVAL_DAYS, MAX_INTERVAL_DAYS))
                .apply()
        }

    var folderUriString: String?
        get() = prefs.getString(KEY_FOLDER_URI, null)?.takeIf { it.isNotBlank() }
        private set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_FOLDER_URI) else putString(KEY_FOLDER_URI, value)
            }.apply()
        }

    var folderName: String?
        get() = prefs.getString(KEY_FOLDER_NAME, null)?.takeIf { it.isNotBlank() }
        private set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_FOLDER_NAME) else putString(KEY_FOLDER_NAME, value)
            }.apply()
        }

    var providerName: String?
        get() = prefs.getString(KEY_PROVIDER_NAME, null)?.takeIf { it.isNotBlank() }
        private set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_PROVIDER_NAME) else putString(KEY_PROVIDER_NAME, value)
            }.apply()
        }

    val lastSuccessMs: Long
        get() = prefs.getLong(KEY_LAST_SUCCESS_MS, 0L)

    val lastSuccessFile: String?
        get() = prefs.getString(KEY_LAST_SUCCESS_FILE, null)?.takeIf { it.isNotBlank() }

    val lastSuccessSizeBytes: Long
        get() = prefs.getLong(KEY_LAST_SUCCESS_SIZE, 0L)

    val lastAttemptMs: Long
        get() = prefs.getLong(KEY_LAST_ATTEMPT_MS, 0L)

    val lastStatus: String
        get() = prefs.getString(KEY_LAST_STATUS, "idle") ?: "idle"

    val lastMessage: String?
        get() = prefs.getString(KEY_LAST_MESSAGE, null)?.takeIf { it.isNotBlank() }

    val lastError: String?
        get() = prefs.getString(KEY_LAST_ERROR, null)?.takeIf { it.isNotBlank() }

    val lastRetentionNote: String?
        get() = prefs.getString(KEY_LAST_RETENTION_NOTE, null)?.takeIf { it.isNotBlank() }

    val isEncryptionEnabled: Boolean
        get() = prefs.getBoolean(KEY_ENCRYPTION_ENABLED, false) && getPassphrase() != null

    fun setEncryption(enabled: Boolean, passphrase: String?) {
        val editor = prefs.edit()
        if (!enabled || passphrase.isNullOrEmpty()) {
            editor.putBoolean(KEY_ENCRYPTION_ENABLED, false)
            editor.remove(KEY_WRAPPED_PASSPHRASE)
        } else {
            val wrapped = BackupCrypto.protectPassphraseLocally(passphrase)
            editor.putBoolean(KEY_ENCRYPTION_ENABLED, true)
            editor.putString(KEY_WRAPPED_PASSPHRASE, wrapped)
        }
        editor.apply()
    }

    fun getPassphrase(): String? {
        return BackupCrypto.unprotectPassphraseLocally(prefs.getString(KEY_WRAPPED_PASSPHRASE, null))
    }

    fun saveSelectedFolder(uri: Uri) {
        val doc = try {
            DocumentFile.fromTreeUri(context, uri)
        } catch (_: Exception) {
            null
        }
        val display = doc?.name?.takeIf { it.isNotBlank() }
            ?: uri.lastPathSegment?.substringAfterLast(':')?.substringAfterLast('/')?.takeIf { it.isNotBlank() }
            ?: "Selected Folder"
        val provider = BackupMetadata.providerDisplayName(uri.authority)
        folderUriString = uri.toString()
        folderName = display
        providerName = provider
        prefs.edit()
            .putString(KEY_LAST_STATUS, if (lastSuccessMs > 0L) "success" else "ready")
            .putString(KEY_LAST_MESSAGE, "Backup folder set to $display ($provider)")
            .remove(KEY_LAST_ERROR)
            .apply()
    }

    fun clearSelectedFolder() {
        prefs.edit()
            .remove(KEY_FOLDER_URI)
            .remove(KEY_FOLDER_NAME)
            .remove(KEY_PROVIDER_NAME)
            .putBoolean(KEY_AUTO_ENABLED, false)
            .putString(KEY_LAST_STATUS, "idle")
            .putString(KEY_LAST_MESSAGE, "No backup folder selected.")
            .remove(KEY_LAST_ERROR)
            .apply()
    }

    fun getFolderUri(): Uri? = folderUriString?.let {
        try {
            Uri.parse(it)
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Checks whether the persisted SAF tree URI still holds both read & write grants.
     * Note: remote cloud providers may still throw IOException at runtime if offline.
     */
    fun hasValidPersistedPermission(): Boolean {
        val target = getFolderUri() ?: return false
        return try {
            context.contentResolver.persistedUriPermissions.any { perm ->
                perm.uri == target && perm.isReadPermission && perm.isWritePermission
            }
        } catch (_: Exception) {
            false
        }
    }

    fun recordInProgress(message: String) {
        prefs.edit()
            .putLong(KEY_LAST_ATTEMPT_MS, System.currentTimeMillis())
            .putString(KEY_LAST_STATUS, "running")
            .putString(KEY_LAST_MESSAGE, message)
            .remove(KEY_LAST_ERROR)
            .apply()
    }

    fun recordBackupSuccess(
        fileName: String,
        sizeBytes: Long,
        trigger: String,
        retentionNote: String? = null,
    ) {
        val now = System.currentTimeMillis()
        val label = if (trigger == "auto") "Automatic backup" else "Backup"
        prefs.edit()
            .putLong(KEY_LAST_SUCCESS_MS, now)
            .putLong(KEY_LAST_ATTEMPT_MS, now)
            .putString(KEY_LAST_SUCCESS_FILE, fileName)
            .putLong(KEY_LAST_SUCCESS_SIZE, sizeBytes)
            .putString(KEY_LAST_STATUS, "success")
            .putString(KEY_LAST_MESSAGE, "$label saved as $fileName")
            .remove(KEY_LAST_ERROR)
            .apply {
                if (retentionNote.isNullOrBlank()) {
                    remove(KEY_LAST_RETENTION_NOTE)
                } else {
                    putString(KEY_LAST_RETENTION_NOTE, retentionNote)
                }
            }
            .apply()
    }

    fun recordFailure(statusCode: String, errorMessage: String) {
        prefs.edit()
            .putLong(KEY_LAST_ATTEMPT_MS, System.currentTimeMillis())
            .putString(KEY_LAST_STATUS, statusCode)
            .putString(KEY_LAST_ERROR, errorMessage)
            .putString(KEY_LAST_MESSAGE, errorMessage)
            .apply()
    }

    fun recordRestoreSuccess(message: String) {
        prefs.edit()
            .putString(KEY_LAST_STATUS, "restored")
            .putString(KEY_LAST_MESSAGE, message)
            .remove(KEY_LAST_ERROR)
            .apply()
    }

    fun toStatusMap(): Map<String, Any?> {
        val uriStr = folderUriString
        val hasPerm = uriStr != null && hasValidPersistedPermission()
        val effectiveStatus = if (uriStr != null && !hasPerm && lastStatus != "running") {
            "permission_revoked"
        } else {
            lastStatus
        }
        return mapOf(
            "autoEnabled" to isAutoEnabled,
            "hasFolder" to (uriStr != null),
            "folderUri" to uriStr,
            "folderName" to folderName,
            "providerName" to providerName,
            "permissionValid" to hasPerm,
            "lastSuccessMs" to lastSuccessMs,
            "lastSuccessFile" to lastSuccessFile,
            "lastSuccessSizeBytes" to lastSuccessSizeBytes,
            "lastAttemptMs" to lastAttemptMs,
            "status" to effectiveStatus,
            "message" to (if (effectiveStatus == "permission_revoked") {
                "Folder permission was revoked or expired. Please re-select your backup folder."
            } else {
                lastMessage
            }),
            "error" to lastError,
            "retentionNote" to lastRetentionNote,
            "encryptionEnabled" to isEncryptionEnabled,
            "isBusy" to BackupMutex.isBusy(),
            "currentOperation" to BackupMutex.currentOperation,
            "keepCount" to BackupMetadata.RETENTION_KEEP_COUNT,
            "intervalDays" to intervalDays,
        )
    }
}
