package app.ledgr.ledgr.backup

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.util.zip.ZipInputStream

/**
 * Safely copies, validates, optionally decrypts, stages, and atomically restores
 * a SAF-selected Ledgr cloud backup ZIP without overwriting live data until validated.
 */
class BackupRestoreManager(private val context: Context) {
    private val repo = BackupRepository(context)

    companion object {
        private const val BUFFER_BYTES = 64 * 1024
        private const val TMP_ROOT_NAME = "cloud_restore_tmp"
        private const val MAX_ENTRY_COUNT = 20_000
        private const val MAX_UNCOMPRESSED_BYTES = 512L * 1024L * 1024L // 512 MB zip-bomb ceiling
        private val SQLITE_MAGIC = "SQLite format 3\u0000".toByteArray(Charsets.US_ASCII)
    }

    data class BackupPreview(
        val tempZipPath: String,
        val fileName: String,
        val fileSizeBytes: Long,
        val createdAtMs: Long,
        val appVersionName: String,
        val appVersionCode: Long,
        val dbSchemaVersion: Int,
        val currentDbSchemaVersion: Int,
        val encrypted: Boolean,
        val databaseSizeBytes: Long,
        val receiptsCount: Int,
        val compatible: Boolean,
        val compatibilityNote: String?,
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "tempZipPath" to tempZipPath,
            "fileName" to fileName,
            "fileSizeBytes" to fileSizeBytes,
            "createdAtMs" to createdAtMs,
            "appVersionName" to appVersionName,
            "appVersionCode" to appVersionCode,
            "dbSchemaVersion" to dbSchemaVersion,
            "currentDbSchemaVersion" to currentDbSchemaVersion,
            "encrypted" to encrypted,
            "databaseSizeBytes" to databaseSizeBytes,
            "receiptsCount" to receiptsCount,
            "compatible" to compatible,
            "compatibilityNote" to compatibilityNote,
        )
    }

    sealed class RestoreResult {
        data class Success(
            val appVersionName: String,
            val receiptsRestored: Int,
            val prefsRestored: Int,
            val migratedFromOlderSchema: Boolean,
        ) : RestoreResult()

        data class Failure(
            val code: String,
            val message: String,
        ) : RestoreResult()
    }

    /**
     * Streams a user-selected document URI into private cache storage and validates its ZIP
     * structure & metadata BEFORE showing confirmation or modifying any live data.
     */
    fun stageAndInspect(documentUri: Uri, displayName: String?): BackupPreview {
        cleanupStaleRestoreDirs()
        val dir = File(context.cacheDir, "${TMP_ROOT_NAME}/${System.currentTimeMillis()}").apply { mkdirs() }
        val localZip = File(dir, "picked_backup.zip")

        try {
            val input = context.contentResolver.openInputStream(documentUri)
                ?: throw IOException("Unable to read the selected backup file from the storage provider.")
            var totalBytes = 0L
            input.use { rawIn ->
                BufferedInputStream(rawIn, BUFFER_BYTES).use { bis ->
                    BufferedOutputStream(FileOutputStream(localZip), BUFFER_BYTES).use { bos ->
                        val buffer = ByteArray(BUFFER_BYTES)
                        while (true) {
                            val read = bis.read(buffer)
                            if (read <= 0) break
                            totalBytes += read
                            if (totalBytes > MAX_UNCOMPRESSED_BYTES) {
                                throw IOException("Selected backup file is unexpectedly large.")
                            }
                            bos.write(buffer, 0, read)
                        }
                        bos.flush()
                    }
                }
            }

            if (localZip.length() < 22L) {
                throw IOException("Selected file is empty or corrupted (not a valid ZIP archive).")
            }

            // Inspect ZIP structure without extracting full payload into memory
            var metadataJson: String? = null
            var hasEncryptedPayload = false
            var hasDatabaseEntry = false
            var entryCount = 0

            ZipInputStream(BufferedInputStream(FileInputStream(localZip), BUFFER_BYTES)).use { zis ->
                while (true) {
                    val entry = zis.nextEntry ?: break
                    entryCount++
                    if (entryCount > MAX_ENTRY_COUNT) {
                        throw IOException("Backup archive contains too many entries.")
                    }
                    val normalized = entry.name.replace('\\', '/')
                    if (normalized.contains("..") || normalized.startsWith("/")) {
                        throw SecurityException("Backup archive contains unsafe file paths.")
                    }
                    if (!entry.isDirectory) {
                        when (normalized) {
                            BackupMetadata.ENTRY_METADATA -> {
                                val out = java.io.ByteArrayOutputStream()
                                val buf = ByteArray(4096)
                                var readTotal = 0
                                while (true) {
                                    val r = zis.read(buf)
                                    if (r <= 0) break
                                    readTotal += r
                                    if (readTotal > 256 * 1024) {
                                        throw IOException("Backup metadata file is unexpectedly large.")
                                    }
                                    out.write(buf, 0, r)
                                }
                                metadataJson = out.toString("UTF-8")
                            }
                            BackupMetadata.ENTRY_ENCRYPTED_PAYLOAD -> hasEncryptedPayload = true
                            BackupMetadata.ENTRY_DATABASE -> hasDatabaseEntry = true
                        }
                    }
                    zis.closeEntry()
                }
            }

            if (entryCount == 0) {
                throw IOException("Selected file is not a valid ZIP archive.")
            }
            if (metadataJson.isNullOrBlank()) {
                throw IOException("This ZIP file is missing Ledgr backup metadata (metadata.json).")
            }

            val meta = try {
                BackupMetadata.MetadataInfo.fromJsonString(metadataJson!!)
            } catch (e: Exception) {
                throw IOException("Backup metadata is corrupted or unreadable.")
            }

            if (meta.format != BackupMetadata.FORMAT_ID || meta.appId != BackupMetadata.APP_ID) {
                throw IOException("This ZIP file is not a Ledgr cloud backup archive.")
            }
            if (meta.encrypted && !hasEncryptedPayload) {
                throw IOException("Encrypted backup archive is incomplete (missing payload.enc).")
            }
            if (!meta.encrypted && !hasDatabaseEntry) {
                throw IOException("Backup archive is incomplete (missing database/ledgr_v1.db).")
            }

            val currentDbVer = BackupMetadata.CURRENT_DB_SCHEMA_VERSION
            val compatible = meta.dbSchemaVersion in 1..currentDbVer
            val compatNote = when {
                meta.dbSchemaVersion > currentDbVer ->
                    "Created by a newer app database schema (v${meta.dbSchemaVersion}). Please update Ledgr before restoring."
                meta.dbSchemaVersion < currentDbVer ->
                    "Created on an older schema (v${meta.dbSchemaVersion}); it will be upgraded automatically to v$currentDbVer."
                else -> null
            }

            return BackupPreview(
                tempZipPath = localZip.absolutePath,
                fileName = displayName?.takeIf { it.isNotBlank() } ?: "backup.zip",
                fileSizeBytes = localZip.length(),
                createdAtMs = meta.createdAtMs,
                appVersionName = meta.appVersionName,
                appVersionCode = meta.appVersionCode,
                dbSchemaVersion = meta.dbSchemaVersion,
                currentDbSchemaVersion = currentDbVer,
                encrypted = meta.encrypted,
                databaseSizeBytes = meta.databaseSizeBytes,
                receiptsCount = meta.receiptsCount,
                compatible = compatible,
                compatibilityNote = compatNote,
            )
        } catch (e: Exception) {
            safeDeleteRecursive(dir)
            throw e
        }
    }

    /** Discards a staged restore ZIP if the user cancels confirmation. */
    fun discardStagedBackup(tempZipPath: String?) {
        if (tempZipPath.isNullOrBlank()) return
        try {
            val file = File(tempZipPath)
            val root = File(context.cacheDir, TMP_ROOT_NAME).canonicalFile
            if (file.canonicalPath.startsWith(root.canonicalPath + File.separator)) {
                safeDeleteRecursive(file.parentFile ?: file)
            }
        } catch (_: Exception) {
        }
    }

    /**
     * Atomically validates, decrypts (if needed), and restores the staged ZIP.
     * Caller MUST close Flutter's SQLite handle before calling this method and reopen afterward.
     */
    fun performRestore(tempZipPath: String, passphrase: String?): RestoreResult {
        if (!BackupMutex.tryAcquire("restore")) {
            return RestoreResult.Failure("busy", "Another backup or restore operation is already in progress.")
        }

        val localZip = File(tempZipPath)
        val workDir = File(context.cacheDir, "${TMP_ROOT_NAME}/apply_${System.currentTimeMillis()}").apply { mkdirs() }
        val stagingDir = File(workDir, "staging").apply { mkdirs() }
        val rollbackDir = File(workDir, "rollback").apply { mkdirs() }

        try {
            if (!localZip.exists() || localZip.length() < 22L) {
                return RestoreResult.Failure("missing_file", "Staged backup file is no longer available. Please select it again.")
            }

            // 1. Re-read metadata from outer ZIP
            val metadataJson = readSingleEntryText(localZip, BackupMetadata.ENTRY_METADATA)
                ?: return RestoreResult.Failure("invalid_backup", "Backup archive is missing metadata.json.")
            val meta = BackupMetadata.MetadataInfo.fromJsonString(metadataJson)
            if (meta.format != BackupMetadata.FORMAT_ID || meta.appId != BackupMetadata.APP_ID) {
                return RestoreResult.Failure("invalid_backup", "Selected archive is not a valid Ledgr backup.")
            }
            if (meta.dbSchemaVersion > BackupMetadata.CURRENT_DB_SCHEMA_VERSION || meta.dbSchemaVersion < 1) {
                return RestoreResult.Failure(
                    "incompatible_version",
                    "Backup database schema (v${meta.dbSchemaVersion}) is incompatible with this app version (v${BackupMetadata.CURRENT_DB_SCHEMA_VERSION}).",
                )
            }

            // 2. Determine the payload ZIP (decrypt payload.enc if encrypted)
            val payloadZip: File = if (meta.encrypted) {
                if (passphrase.isNullOrEmpty()) {
                    return RestoreResult.Failure("passphrase_required", "Please enter the passphrase to decrypt this backup.")
                }
                val encFile = File(workDir, BackupMetadata.ENTRY_ENCRYPTED_PAYLOAD)
                extractSingleEntryToFile(localZip, BackupMetadata.ENTRY_ENCRYPTED_PAYLOAD, encFile)
                val decryptedZip = File(workDir, "decrypted.zip")
                try {
                    BufferedInputStream(FileInputStream(encFile), BUFFER_BYTES).use { input ->
                        BufferedOutputStream(FileOutputStream(decryptedZip), BUFFER_BYTES).use { out ->
                            BackupCrypto.decryptStream(input, out, passphrase)
                        }
                    }
                } catch (se: SecurityException) {
                    return RestoreResult.Failure("bad_passphrase", se.message ?: "Incorrect passphrase or corrupted encrypted backup.")
                } finally {
                    encFile.delete()
                }
                decryptedZip
            } else {
                localZip
            }

            // 3. Extract payload ZIP into isolated staging directory (with Zip Slip & zip-bomb guards)
            extractZipSafely(payloadZip, stagingDir)

            // 4. Validate staged SQLite database thoroughly before touching live files
            val stagedDb = File(stagingDir, BackupMetadata.ENTRY_DATABASE)
            if (!stagedDb.exists() || stagedDb.length() < SQLITE_MAGIC.size) {
                return RestoreResult.Failure("corrupted_db", "Backup database is missing or corrupted.")
            }
            validateSqliteFile(stagedDb)

            // 5. Validate staged SharedPreferences XML (if present) before touching live prefs
            val stagedPrefsXml = File(stagingDir, BackupMetadata.ENTRY_PREFERENCES)
            val prefEntries: List<BackupMetadata.PrefEntry> = if (stagedPrefsXml.exists() && stagedPrefsXml.length() > 0L) {
                try {
                    FileInputStream(stagedPrefsXml).use { BackupMetadata.parsePreferencesXmlEntries(it) }
                } catch (e: Exception) {
                    return RestoreResult.Failure("corrupted_prefs", "Backup preferences XML is corrupted: ${e.message}")
                }
            } else {
                emptyList()
            }

            // 6. Prepare rollback snapshots of live DB & receipts
            val liveDb = context.getDatabasePath(BackupMetadata.DB_NAME)
            val liveDbRollback = File(rollbackDir, BackupMetadata.DB_NAME)
            if (liveDb.exists()) {
                copyFile(liveDb, liveDbRollback)
            }
            val receiptsRoot = File(context.getDir("flutter", Context.MODE_PRIVATE), "receipts")
            val stagedReceipts = File(stagingDir, "files/receipts")
            val rollbackReceipts = File(rollbackDir, "receipts")

            var dbSwapped = false
            var receiptsSwapped = false

            try {
                // Swap SQLite database & clear stale WAL/SHM/journal sidecars
                liveDb.parentFile?.mkdirs()
                for (suffix in listOf("-wal", "-shm", "-journal")) {
                    val sidecar = File(liveDb.path + suffix)
                    if (sidecar.exists()) sidecar.delete()
                }
                val tmpTarget = File(liveDb.path + ".restoring")
                copyFile(stagedDb, tmpTarget)
                if (liveDb.exists()) liveDb.delete()
                if (!tmpTarget.renameTo(liveDb)) {
                    copyFile(tmpTarget, liveDb)
                    tmpTarget.delete()
                }
                dbSwapped = true

                // Restore receipts atomically if included in archive
                var receiptsRestored = 0
                if (stagedReceipts.exists() && stagedReceipts.isDirectory) {
                    if (receiptsRoot.exists()) {
                        receiptsRoot.renameTo(rollbackReceipts)
                    }
                    receiptsRoot.mkdirs()
                    receiptsRestored = copyDirectoryRecursive(stagedReceipts, receiptsRoot)
                    receiptsSwapped = true
                }

                // Restore sanitized FlutterSharedPreferences while preserving device-local security keys
                if (prefEntries.isNotEmpty()) {
                    val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val editor = flutterPrefs.edit()
                    for (entry in prefEntries) {
                        when (entry.type) {
                            "string" -> editor.putString(entry.key, entry.value as String)
                            "boolean" -> editor.putBoolean(entry.key, entry.value as Boolean)
                            "int" -> editor.putInt(entry.key, entry.value as Int)
                            "long" -> editor.putLong(entry.key, entry.value as Long)
                            "float" -> editor.putFloat(entry.key, entry.value as Float)
                            "set" -> {
                                @Suppress("UNCHECKED_CAST")
                                editor.putStringSet(entry.key, entry.value as Set<String>)
                            }
                        }
                    }
                    editor.commit()
                }

                val msg = "Restored backup from Ledgr v${meta.appVersionName} ($receiptsRestored receipts, ${prefEntries.size} settings)."
                repo.recordRestoreSuccess(msg)
                return RestoreResult.Success(
                    appVersionName = meta.appVersionName,
                    receiptsRestored = receiptsRestored,
                    prefsRestored = prefEntries.size,
                    migratedFromOlderSchema = meta.dbSchemaVersion < BackupMetadata.CURRENT_DB_SCHEMA_VERSION,
                )
            } catch (swapErr: Exception) {
                // Roll back live database & receipts if swap failed halfway
                if (dbSwapped && liveDbRollback.exists()) {
                    try {
                        copyFile(liveDbRollback, liveDb)
                    } catch (_: Exception) {
                    }
                }
                if (receiptsSwapped && rollbackReceipts.exists()) {
                    try {
                        safeDeleteRecursive(receiptsRoot)
                        rollbackReceipts.renameTo(receiptsRoot)
                    } catch (_: Exception) {
                    }
                }
                return RestoreResult.Failure(
                    "restore_failed",
                    "Restore failed safely and your previous data was kept intact: ${swapErr.message}",
                )
            }
        } catch (e: Exception) {
            return RestoreResult.Failure(
                "restore_failed",
                "Restore failed: ${e.message ?: e.javaClass.simpleName}.",
            )
        } finally {
            safeDeleteRecursive(workDir)
            discardStagedBackup(tempZipPath)
            BackupMutex.release()
        }
    }

    private fun validateSqliteFile(dbFile: File) {
        val header = ByteArray(SQLITE_MAGIC.size)
        FileInputStream(dbFile).use { fis ->
            val read = fis.read(header)
            if (read != SQLITE_MAGIC.size || !header.contentEquals(SQLITE_MAGIC)) {
                throw IOException("Backup database does not have a valid SQLite header.")
            }
        }
        val db = SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READONLY)
        try {
            val integrityOk = db.rawQuery("PRAGMA integrity_check", null).use { c ->
                c.moveToFirst() && c.getString(0).equals("ok", ignoreCase = true)
            }
            if (!integrityOk) {
                throw IOException("Backup database failed SQLite integrity check.")
            }
            val tables = mutableSetOf<String>()
            db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'", null).use { c ->
                while (c.moveToNext()) tables.add(c.getString(0))
            }
            if (!tables.contains("accounts") || !tables.contains("transactions")) {
                throw IOException("Backup database is missing required Ledgr tables.")
            }
        } finally {
            db.close()
        }
    }

    private fun readSingleEntryText(zipFile: File, targetEntry: String): String? {
        ZipInputStream(BufferedInputStream(FileInputStream(zipFile), BUFFER_BYTES)).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                if (entry.name.replace('\\', '/') == targetEntry && !entry.isDirectory) {
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(4096)
                    while (true) {
                        val r = zis.read(buf)
                        if (r <= 0) break
                        out.write(buf, 0, r)
                    }
                    return out.toString("UTF-8")
                }
                zis.closeEntry()
            }
        }
        return null
    }

    private fun extractSingleEntryToFile(zipFile: File, targetEntry: String, destFile: File) {
        ZipInputStream(BufferedInputStream(FileInputStream(zipFile), BUFFER_BYTES)).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                if (entry.name.replace('\\', '/') == targetEntry && !entry.isDirectory) {
                    BufferedOutputStream(FileOutputStream(destFile), BUFFER_BYTES).use { bos ->
                        val buf = ByteArray(BUFFER_BYTES)
                        while (true) {
                            val r = zis.read(buf)
                            if (r <= 0) break
                            bos.write(buf, 0, r)
                        }
                        bos.flush()
                    }
                    return
                }
                zis.closeEntry()
            }
        }
        throw IOException("Backup archive is missing $targetEntry.")
    }

    private fun extractZipSafely(zipFile: File, destDir: File) {
        val destCanonical = destDir.canonicalPath + File.separator
        var totalExtracted = 0L
        var count = 0

        ZipInputStream(BufferedInputStream(FileInputStream(zipFile), BUFFER_BYTES)).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                count++
                if (count > MAX_ENTRY_COUNT) {
                    throw IOException("Backup archive contains too many entries.")
                }
                val normalized = entry.name.replace('\\', '/')
                if (normalized.contains("..") || normalized.startsWith("/")) {
                    throw SecurityException("Backup archive contains unsafe file path: $normalized")
                }
                val outFile = File(destDir, normalized)
                if (!outFile.canonicalPath.startsWith(destCanonical)) {
                    throw SecurityException("Zip path traversal detected: $normalized")
                }
                if (entry.isDirectory) {
                    outFile.mkdirs()
                } else {
                    outFile.parentFile?.mkdirs()
                    BufferedOutputStream(FileOutputStream(outFile), BUFFER_BYTES).use { bos ->
                        val buffer = ByteArray(BUFFER_BYTES)
                        while (true) {
                            val read = zis.read(buffer)
                            if (read <= 0) break
                            totalExtracted += read
                            if (totalExtracted > MAX_UNCOMPRESSED_BYTES) {
                                throw IOException("Backup archive exceeds safe extraction limit.")
                            }
                            bos.write(buffer, 0, read)
                        }
                        bos.flush()
                    }
                }
                zis.closeEntry()
            }
        }
    }

    private fun copyFile(src: File, dst: File) {
        dst.parentFile?.mkdirs()
        BufferedInputStream(FileInputStream(src), BUFFER_BYTES).use { input ->
            BufferedOutputStream(FileOutputStream(dst), BUFFER_BYTES).use { out ->
                input.copyTo(out, BUFFER_BYTES)
                out.flush()
            }
        }
    }

    private fun copyDirectoryRecursive(srcDir: File, dstDir: File): Int {
        var count = 0
        srcDir.walkTopDown().forEach { f ->
            if (f.isFile) {
                val rel = f.relativeTo(srcDir).path
                copyFile(f, File(dstDir, rel))
                count++
            }
        }
        return count
    }

    private fun cleanupStaleRestoreDirs() {
        val root = File(context.cacheDir, TMP_ROOT_NAME)
        if (!root.exists()) return
        val cutoff = System.currentTimeMillis() - 60 * 60 * 1000L
        root.listFiles()?.forEach { child ->
            if (child.lastModified() < cutoff) safeDeleteRecursive(child)
        }
    }

    private fun safeDeleteRecursive(file: File) {
        try {
            if (file.exists()) file.deleteRecursively()
        } catch (_: Exception) {
        }
    }
}
