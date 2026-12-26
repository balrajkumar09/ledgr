package app.ledgr.ledgr.backup

import android.content.Context
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Build
import android.os.StatFs
import androidx.documentfile.provider.DocumentFile
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * Reusable native Android cloud backup service.
 * Creates consistent snapshots of Ledgr's SQLite database, sanitized SharedPreferences,
 * and receipt attachments, packages them as a streaming ZIP (optionally AES-256-GCM encrypted),
 * uploads via Android Storage Access Framework (ContentResolver + DocumentFile), and enforces
 * latest-5 retention strictly on app-owned backup files.
 */
class BackupManager(private val context: Context) {
    private val repo = BackupRepository(context)

    companion object {
        private const val BUFFER_BYTES = 64 * 1024
        private const val TMP_ROOT_NAME = "cloud_backup_tmp"
        private const val MIN_FREE_BYTES = 16L * 1024L * 1024L // 16 MB safety headroom
    }

    sealed class BackupResult {
        data class Success(
            val fileName: String,
            val sizeBytes: Long,
            val prunedCount: Int,
            val retentionNote: String?,
            val encrypted: Boolean,
        ) : BackupResult()

        data class Failure(
            val code: String,
            val message: String,
            val isTransient: Boolean,
        ) : BackupResult()
    }

    fun executeBackup(trigger: String = "manual"): BackupResult {
        if (!BackupMutex.tryAcquire(if (trigger == "auto") "auto_backup" else "manual_backup")) {
            return BackupResult.Failure(
                code = "busy",
                message = "Another backup or restore operation is already in progress.",
                isTransient = true,
            )
        }

        val tempDir = File(context.cacheDir, "${TMP_ROOT_NAME}/${System.currentTimeMillis()}")
        var createdRemoteDoc: DocumentFile? = null

        try {
            // 1. Validate folder & persisted permission
            val treeUri = repo.getFolderUri()
                ?: return fail("no_folder", "Please select a backup folder first.", isTransient = false)

            if (!repo.hasValidPersistedPermission()) {
                return fail(
                    "permission_revoked",
                    "Folder permission was revoked or expired. Please re-select your backup folder.",
                    isTransient = false,
                )
            }

            // 2. Check optional encryption passphrase
            val encrypt = repo.isEncryptionEnabled
            val passphrase = if (encrypt) repo.getPassphrase() else null
            if (encrypt && passphrase.isNullOrEmpty()) {
                return fail(
                    "encryption_error",
                    "Backup encryption passphrase could not be accessed. Please re-set it in Backup Settings.",
                    isTransient = false,
                )
            }

            // 3. Verify local scratch space
            if (!tempDir.mkdirs() && !tempDir.isDirectory) {
                return fail("io_error", "Unable to create temporary backup directory.", isTransient = true)
            }
            cleanupStaleTempDirs(keep = tempDir)
            if (!hasEnoughSpace(context.cacheDir, MIN_FREE_BYTES)) {
                return fail(
                    "insufficient_storage",
                    "Not enough free storage on device to prepare the backup snapshot.",
                    isTransient = false,
                )
            }

            repo.recordInProgress(
                if (trigger == "auto") "Running automatic cloud backup..." else "Preparing backup snapshot...",
            )

            // 4. Snapshot SQLite database consistently
            val snapshotDb = File(tempDir, BackupMetadata.DB_NAME)
            val dbVersion = snapshotDatabase(snapshotDb)
            val dbSize = snapshotDb.length()

            // 5. Snapshot sanitized SharedPreferences XML (excludes secrets, lock flags & cloud URI)
            val prefsXmlFile = File(context.applicationInfo.dataDir, "shared_prefs/${BackupMetadata.PREFS_FILE_NAME}")
            val sanitizedPrefsBytes: ByteArray? = if (prefsXmlFile.exists() && prefsXmlFile.length() > 0L) {
                FileInputStream(prefsXmlFile).use { BackupMetadata.sanitizePreferencesXml(it) }
            } else {
                null
            }

            // 6. Collect receipt attachments (excluding cache, temp, and hidden files)
            val receiptsDir = File(context.getDir("flutter", Context.MODE_PRIVATE), "receipts")
            val receiptFiles = collectReceiptFiles(receiptsDir)
            val receiptsTotalBytes = receiptFiles.sumOf { it.length() }

            // 7. Build metadata JSON
            val (appVersionName, appVersionCode) = getAppVersionInfo()
            val nowMs = System.currentTimeMillis()
            val fileName = BackupMetadata.formatBackupFileName(nowMs)
            val metadata = BackupMetadata.MetadataInfo(
                format = BackupMetadata.FORMAT_ID,
                schemaVersion = BackupMetadata.FORMAT_SCHEMA_VERSION,
                appId = BackupMetadata.APP_ID,
                appVersionName = appVersionName,
                appVersionCode = appVersionCode,
                dbSchemaVersion = dbVersion,
                createdAtMs = nowMs,
                encrypted = encrypt,
                encryptionAlgo = if (encrypt) BackupCrypto.ALGO_LABEL else null,
                databaseSizeBytes = dbSize,
                receiptsCount = receiptFiles.size,
                receiptsTotalBytes = receiptsTotalBytes,
                trigger = trigger,
            )

            // 8. Stream ZIP creation (normal ZIP when unencrypted; outer ZIP + AES-256-GCM payload.enc when encrypted)
            val finalZip = File(tempDir, fileName)
            if (encrypt && passphrase != null) {
                val innerZip = File(tempDir, "inner.zip")
                writePayloadZip(
                    targetZip = innerZip,
                    metadata = null,
                    snapshotDb = snapshotDb,
                    sanitizedPrefsBytes = sanitizedPrefsBytes,
                    receiptFiles = receiptFiles,
                )
                val encPayload = File(tempDir, BackupMetadata.ENTRY_ENCRYPTED_PAYLOAD)
                FileInputStream(innerZip).use { fis ->
                    BufferedOutputStream(FileOutputStream(encPayload), BUFFER_BYTES).use { bos ->
                        BackupCrypto.encryptStream(fis, bos, passphrase)
                    }
                }
                innerZip.delete()

                ZipOutputStream(BufferedOutputStream(FileOutputStream(finalZip), BUFFER_BYTES)).use { zos ->
                    writeBytesEntry(zos, BackupMetadata.ENTRY_METADATA, metadata.toJsonString().toByteArray(Charsets.UTF_8))
                    // Ciphertext is incompressible; store directly to save CPU & battery.
                    val entry = ZipEntry(BackupMetadata.ENTRY_ENCRYPTED_PAYLOAD).apply {
                        method = ZipEntry.STORED
                        size = encPayload.length()
                        compressedSize = encPayload.length()
                        crc = computeCrc32(encPayload)
                    }
                    zos.putNextEntry(entry)
                    streamFileInto(encPayload, zos)
                    zos.closeEntry()
                }
                encPayload.delete()
            } else {
                writePayloadZip(
                    targetZip = finalZip,
                    metadata = metadata,
                    snapshotDb = snapshotDb,
                    sanitizedPrefsBytes = sanitizedPrefsBytes,
                    receiptFiles = receiptFiles,
                )
            }

            // Free snapshot copy early before uploading
            snapshotDb.delete()

            val zipSize = finalZip.length()
            if (zipSize <= 0L) {
                return fail("zip_error", "Backup archive was unexpectedly empty.", isTransient = true)
            }

            // 9. Resolve SAF destination folder & upload stream via ContentResolver / DocumentFile
            val treeDoc = try {
                DocumentFile.fromTreeUri(context, treeUri)
            } catch (se: SecurityException) {
                return fail(
                    "permission_revoked",
                    "Access to the selected folder was revoked. Please choose it again.",
                    isTransient = false,
                )
            } catch (e: Exception) {
                return fail(
                    "provider_unavailable",
                    "Cloud storage provider is currently unavailable: ${e.message ?: "unknown error"}.",
                    isTransient = true,
                )
            }

            if (treeDoc == null || !treeDoc.exists()) {
                return fail(
                    "provider_unavailable",
                    "Selected backup folder could not be found or the cloud provider is unavailable.",
                    isTransient = true,
                )
            }
            if (!treeDoc.canWrite()) {
                return fail(
                    "permission_revoked",
                    "The selected folder is read-only or write permission was revoked. Please re-select a writable folder.",
                    isTransient = false,
                )
            }

            createdRemoteDoc = treeDoc.createFile("application/zip", fileName)
                ?: return fail(
                    "upload_failed",
                    "Cloud provider could not create the backup file. Check connectivity, permissions, or storage space.",
                    isTransient = true,
                )

            val outputStream = try {
                context.contentResolver.openOutputStream(createdRemoteDoc.uri, "w")
            } catch (se: SecurityException) {
                safeDeleteRemote(createdRemoteDoc)
                createdRemoteDoc = null
                return fail(
                    "permission_revoked",
                    "Write permission was denied by the storage provider. Please re-select your backup folder.",
                    isTransient = false,
                )
            }

            if (outputStream == null) {
                safeDeleteRemote(createdRemoteDoc)
                createdRemoteDoc = null
                return fail(
                    "upload_failed",
                    "Could not open destination stream in cloud storage.",
                    isTransient = true,
                )
            }

            var bytesWritten = 0L
            outputStream.use { rawOut ->
                BufferedOutputStream(rawOut, BUFFER_BYTES).use { out ->
                    BufferedInputStream(FileInputStream(finalZip), BUFFER_BYTES).use { input ->
                        val buffer = ByteArray(BUFFER_BYTES)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            out.write(buffer, 0, read)
                            bytesWritten += read
                        }
                    }
                    out.flush()
                }
            }

            if (bytesWritten != zipSize) {
                safeDeleteRemote(createdRemoteDoc)
                createdRemoteDoc = null
                return fail(
                    "upload_incomplete",
                    "Backup upload was interrupted before finishing ($bytesWritten of $zipSize bytes written).",
                    isTransient = true,
                )
            }

            // Upload fully written and closed — safe to update timestamp & run retention!
            createdRemoteDoc = null
            val (prunedCount, retentionNote) = pruneOldBackupsGracefully(treeDoc)
            repo.recordBackupSuccess(
                fileName = fileName,
                sizeBytes = zipSize,
                trigger = trigger,
                retentionNote = retentionNote,
            )

            return BackupResult.Success(
                fileName = fileName,
                sizeBytes = zipSize,
                prunedCount = prunedCount,
                retentionNote = retentionNote,
                encrypted = encrypt,
            )
        } catch (se: SecurityException) {
            safeDeleteRemote(createdRemoteDoc)
            return fail(
                "permission_revoked",
                "Storage permission was denied or revoked. Please re-select your backup folder.",
                isTransient = false,
            )
        } catch (ioe: IOException) {
            safeDeleteRemote(createdRemoteDoc)
            val msg = (ioe.message ?: "").lowercase()
            val isNoSpace = msg.contains("enospc") || msg.contains("no space") || msg.contains("quota") || msg.contains("storage full")
            return fail(
                code = if (isNoSpace) "insufficient_storage" else "upload_failed",
                message = if (isNoSpace) {
                    "Insufficient storage space in destination cloud folder or device."
                } else {
                    "Backup upload failed due to an I/O or network interruption: ${ioe.message ?: "connection lost"}."
                },
                isTransient = !isNoSpace,
            )
        } catch (e: Exception) {
            safeDeleteRemote(createdRemoteDoc)
            return fail(
                code = "backup_error",
                message = "Backup failed: ${e.message ?: e.javaClass.simpleName}.",
                isTransient = true,
            )
        } finally {
            safeDeleteRecursive(tempDir)
            BackupMutex.release()
        }
    }

    private fun fail(code: String, message: String, isTransient: Boolean): BackupResult.Failure {
        repo.recordFailure(code, message)
        return BackupResult.Failure(code = code, message = message, isTransient = isTransient)
    }

    /**
     * Produces a consistent single-file snapshot of `ledgr_v1.db`.
     * Uses `VACUUM INTO` when supported (API 30+ / SQLite 3.27+) with safe checkpoint + copy fallback,
     * and validates `PRAGMA integrity_check == "ok"` before returning.
     */
    private fun snapshotDatabase(destFile: File): Int {
        val liveDbFile = context.getDatabasePath(BackupMetadata.DB_NAME)
        if (!liveDbFile.exists()) {
            throw IOException("Database file not found yet. Open the app once to initialize data.")
        }

        if (destFile.exists()) destFile.delete()
        var version = BackupMetadata.CURRENT_DB_SCHEMA_VERSION
        var vacuumWorked = false

        try {
            val db = SQLiteDatabase.openDatabase(
                liveDbFile.path,
                null,
                SQLiteDatabase.OPEN_READWRITE,
            )
            try {
                version = db.version.takeIf { it > 0 } ?: version
                db.rawQuery("PRAGMA wal_checkpoint(FULL)", null).use { it.moveToFirst() }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val escaped = destFile.absolutePath.replace("'", "''")
                    db.execSQL("VACUUM INTO '$escaped'")
                    vacuumWorked = destFile.exists() && destFile.length() > 0L
                }
            } finally {
                db.close()
            }
        } catch (_: Exception) {
            // Fall back to checkpoint + file copy below.
            vacuumWorked = false
            if (destFile.exists()) destFile.delete()
        }

        if (!vacuumWorked) {
            // Safe fallback copy for older SQLite builds
            try {
                SQLiteDatabase.openDatabase(
                    liveDbFile.path,
                    null,
                    SQLiteDatabase.OPEN_READONLY,
                ).use { db ->
                    version = db.version.takeIf { it > 0 } ?: version
                }
            } catch (_: Exception) {}
            BufferedInputStream(FileInputStream(liveDbFile), BUFFER_BYTES).use { input ->
                BufferedOutputStream(FileOutputStream(destFile), BUFFER_BYTES).use { out ->
                    input.copyTo(out, BUFFER_BYTES)
                    out.flush()
                }
            }
        }

        // Verify snapshot integrity before packaging
        val checkDb = SQLiteDatabase.openDatabase(destFile.path, null, SQLiteDatabase.OPEN_READONLY)
        try {
            val ok = checkDb.rawQuery("PRAGMA integrity_check", null).use { c ->
                c.moveToFirst() && c.getString(0).equals("ok", ignoreCase = true)
            }
            if (!ok) {
                throw IOException("Database snapshot failed integrity check.")
            }
            version = checkDb.version.takeIf { it > 0 } ?: version
        } finally {
            checkDb.close()
        }
        return version
    }

    private fun collectReceiptFiles(receiptsDir: File): List<File> {
        if (!receiptsDir.exists() || !receiptsDir.isDirectory) return emptyList()
        val result = mutableListOf<File>()
        receiptsDir.walkTopDown().forEach { f ->
            if (f.isFile && !f.name.startsWith(".") && !f.name.endsWith(".tmp") && !f.name.endsWith(".lock")) {
                result.add(f)
            }
        }
        return result.sortedBy { it.name }
    }

    private fun writePayloadZip(
        targetZip: File,
        metadata: BackupMetadata.MetadataInfo?,
        snapshotDb: File,
        sanitizedPrefsBytes: ByteArray?,
        receiptFiles: List<File>,
    ) {
        val receiptsRoot = File(context.getDir("flutter", Context.MODE_PRIVATE), "receipts").canonicalFile
        ZipOutputStream(BufferedOutputStream(FileOutputStream(targetZip), BUFFER_BYTES)).use { zos ->
            zos.setLevel(Deflater.DEFAULT_COMPRESSION)
            if (metadata != null) {
                writeBytesEntry(zos, BackupMetadata.ENTRY_METADATA, metadata.toJsonString().toByteArray(Charsets.UTF_8))
            }
            writeFileEntry(zos, BackupMetadata.ENTRY_DATABASE, snapshotDb)
            if (sanitizedPrefsBytes != null) {
                writeBytesEntry(zos, BackupMetadata.ENTRY_PREFERENCES, sanitizedPrefsBytes)
            }
            for (rf in receiptFiles) {
                val rel = try {
                    rf.canonicalFile.relativeTo(receiptsRoot).invariantSeparatorsPath
                } catch (_: Exception) {
                    rf.name
                }
                if (rel.isNotBlank() && !rel.contains("..")) {
                    writeFileEntry(zos, BackupMetadata.ENTRY_RECEIPTS_PREFIX + rel, rf)
                }
            }
        }
    }

    private fun writeBytesEntry(zos: ZipOutputStream, entryName: String, bytes: ByteArray) {
        zos.putNextEntry(ZipEntry(entryName))
        zos.write(bytes)
        zos.closeEntry()
    }

    private fun writeFileEntry(zos: ZipOutputStream, entryName: String, file: File) {
        zos.putNextEntry(ZipEntry(entryName))
        streamFileInto(file, zos)
        zos.closeEntry()
    }

    private fun streamFileInto(file: File, out: ZipOutputStream) {
        BufferedInputStream(FileInputStream(file), BUFFER_BYTES).use { input ->
            val buffer = ByteArray(BUFFER_BYTES)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                out.write(buffer, 0, read)
            }
        }
    }

    private fun computeCrc32(file: File): Long {
        val crc = java.util.zip.CRC32()
        BufferedInputStream(FileInputStream(file), BUFFER_BYTES).use { input ->
            val buffer = ByteArray(BUFFER_BYTES)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                crc.update(buffer, 0, read)
            }
        }
        return crc.value
    }

    /**
     * Retains only the latest [BackupMetadata.RETENTION_KEEP_COUNT] backups created by this app.
     * Never fails the overall backup if the provider does not support listing or deleting.
     */
    private fun pruneOldBackupsGracefully(treeDoc: DocumentFile): Pair<Int, String?> {
        return try {
            val allChildren = treeDoc.listFiles()
            val candidatePairs = allChildren
                .filter { it.isFile && !it.name.isNullOrBlank() }
                .map { it.name!! to it.lastModified() }
            val byName = allChildren
                .filter { it.isFile && !it.name.isNullOrBlank() }
                .associateBy { it.name!! }

            val toPrune = BackupMetadata.selectFilesToPrune(candidatePairs, BackupMetadata.RETENTION_KEEP_COUNT)
            var deleted = 0
            var failed = 0
            for (name in toPrune) {
                val doc = byName[name] ?: continue
                val ok = try {
                    doc.delete()
                } catch (_: Exception) {
                    false
                }
                if (ok) deleted++ else failed++
            }
            val note = if (failed > 0) {
                "Could not delete $failed older backup(s); provider may restrict deletions."
            } else {
                null
            }
            deleted to note
        } catch (_: UnsupportedOperationException) {
            0 to "Storage provider does not support listing or pruning older backups."
        } catch (_: Exception) {
            0 to "Retention cleanup was skipped because the storage provider could not list folder contents."
        }
    }

    private fun safeDeleteRemote(doc: DocumentFile?) {
        if (doc == null) return
        try {
            doc.delete()
        } catch (_: Exception) {
        }
    }

    private fun getAppVersionInfo(): Pair<String, Long> {
        return try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(context.packageName, 0)
            }
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            (info.versionName ?: "1.0.0") to code
        } catch (_: Exception) {
            "1.0.0" to 1L
        }
    }

    private fun hasEnoughSpace(dir: File, minBytes: Long): Boolean {
        return try {
            val stat = StatFs(dir.path)
            stat.availableBytes >= minBytes
        } catch (_: Exception) {
            true
        }
    }

    private fun cleanupStaleTempDirs(keep: File?) {
        val root = File(context.cacheDir, TMP_ROOT_NAME)
        if (!root.exists()) return
        root.listFiles()?.forEach { child ->
            if (keep == null || child.absolutePath != keep.absolutePath) {
                safeDeleteRecursive(child)
            }
        }
    }

    private fun safeDeleteRecursive(file: File) {
        try {
            if (file.exists()) file.deleteRecursively()
        } catch (_: Exception) {
        }
    }
}
