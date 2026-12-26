package app.ledgr.ledgr

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import app.ledgr.ledgr.backup.BackupManager
import app.ledgr.ledgr.backup.BackupRepository
import app.ledgr.ledgr.backup.BackupRestoreManager
import app.ledgr.ledgr.backup.BackupScheduler
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val widgetChannelName = "app.ledgr/widgets"
    private val cloudBackupChannelName = "app.ledgr/cloud_backup"
    private var widgetChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null
    private var screenOffFlag = false
    private var screenReceiver: BroadcastReceiver? = null

    private val backupExecutor = Executors.newSingleThreadExecutor()
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingRestorePickResult: MethodChannel.Result? = null

    companion object {
        private const val REQ_PICK_BACKUP_FOLDER = 9101
        private const val REQ_PICK_RESTORE_FILE = 9102
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingWidgetAction = intent?.getStringExtra("ledgr_action")

        // Ensure WorkManager periodic schedule matches saved preferences without duplicating work.
        try {
            BackupScheduler.syncSchedule(applicationContext)
        } catch (_: Exception) {
        }

        // Track actual phone lock / screen-off events so switching apps does NOT re-lock Ledgr.
        if (screenReceiver == null) {
            screenReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action == Intent.ACTION_SCREEN_OFF) {
                        screenOffFlag = true
                    }
                }
            }
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(screenReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(screenReceiver, filter)
            }
        }

        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannelName).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidgetData" -> {
                        val prefs = getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
                        val editor = prefs.edit()
                        editor.putString("netWorth", call.argument<String>("netWorth") ?: "₹0")
                        editor.putString("monthIncome", call.argument<String>("monthIncome") ?: "₹0")
                        editor.putString("monthExpense", call.argument<String>("monthExpense") ?: "₹0")
                        editor.putString("todayExpense", call.argument<String>("todayExpense") ?: "₹0")
                        editor.putFloat("budgetPct", (call.argument<Double>("budgetPct") ?: 0.0).toFloat())
                        editor.putString("monthLabel", call.argument<String>("monthLabel") ?: "Month")
                        editor.putBoolean("hidden", call.argument<Boolean>("hidden") ?: false)
                        editor.putString("cardsTotalBilled", call.argument<String>("cardsTotalBilled") ?: "₹0")
                        editor.putString("cardsTotalUnbilled", call.argument<String>("cardsTotalUnbilled") ?: "₹0")
                        editor.putString("cardsJson", call.argument<String>("cardsJson") ?: "[]")
                        editor.putString("groupTitle", call.argument<String>("groupTitle") ?: "Banks")
                        editor.putString("groupTotal", call.argument<String>("groupTotal") ?: "₹0")
                        editor.putString("groupAccountsJson", call.argument<String>("groupAccountsJson") ?: "[]")
                        editor.putString("chartDaysJson", call.argument<String>("chartDaysJson") ?: "[]")
                        editor.putString("topCategoriesJson", call.argument<String>("topCategoriesJson") ?: "[]")
                        editor.putString("budgetsJson", call.argument<String>("budgetsJson") ?: "[]")
                        editor.putString("nwSparkJson", call.argument<String>("nwSparkJson") ?: "[]")
                        editor.putString("nwDeltaText", call.argument<String>("nwDeltaText") ?: "")
                        editor.putString("paceTitle", call.argument<String>("paceTitle") ?: "BUDGET PACE")
                        editor.putString("paceBadge", call.argument<String>("paceBadge") ?: "On track")
                        editor.putFloat("pacePct", (call.argument<Double>("pacePct") ?: 0.0).toFloat())
                        editor.putString("paceStatus", call.argument<String>("paceStatus") ?: "ok")
                        editor.putString("streakLevelsJson", call.argument<String>("streakLevelsJson") ?: "[]")
                        editor.putInt("streakDays", call.argument<Int>("streakDays") ?: 0)
                        editor.apply()
                        LedgrWidgetUpdater.updateAll(this)
                        result.success(true)
                    }
                    "consumeLaunchAction" -> {
                        val action = pendingWidgetAction
                        pendingWidgetAction = null
                        result.success(action)
                    }
                    "consumeScreenWasLocked" -> {
                        val locked = screenOffFlag
                        screenOffFlag = false
                        result.success(locked)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, cloudBackupChannelName).setMethodCallHandler { call, result ->
            val repo = BackupRepository(applicationContext)
            when (call.method) {
                "getStatus" -> result.success(repo.toStatusMap())

                "selectBackupFolder" -> {
                    if (pendingFolderResult != null) {
                        result.error("picker_busy", "Folder picker is already open.", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
                        )
                    }
                    try {
                        pendingFolderResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_BACKUP_FOLDER)
                    } catch (e: Exception) {
                        pendingFolderResult = null
                        result.error("picker_failed", "Could not open folder picker: ${e.message}", null)
                    }
                }

                "clearBackupFolder" -> {
                    repo.getFolderUri()?.let { oldUri ->
                        try {
                            contentResolver.releasePersistableUriPermission(
                                oldUri,
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                            )
                        } catch (_: Exception) {
                        }
                    }
                    repo.clearSelectedFolder()
                    BackupScheduler.cancel(applicationContext)
                    result.success(repo.toStatusMap())
                }

                "setAutoBackupEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    if (enabled && repo.getFolderUri() == null) {
                        result.error("no_folder", "Please choose a backup folder before enabling automatic backups.", null)
                        return@setMethodCallHandler
                    }
                    repo.isAutoEnabled = enabled
                    BackupScheduler.syncSchedule(applicationContext)
                    result.success(repo.toStatusMap())
                }

                "setIntervalDays" -> {
                    val days = (call.argument<Int>("intervalDays") ?: BackupRepository.DEFAULT_INTERVAL_DAYS)
                        .coerceIn(BackupRepository.MIN_INTERVAL_DAYS, BackupRepository.MAX_INTERVAL_DAYS)
                    repo.intervalDays = days
                    BackupScheduler.syncSchedule(applicationContext, replace = true)
                    result.success(repo.toStatusMap())
                }

                "setEncryption" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val passphrase = call.argument<String>("passphrase")
                    if (enabled && (passphrase == null || passphrase.length < 4)) {
                        result.error("weak_passphrase", "Passphrase must be at least 4 characters.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        repo.setEncryption(enabled, passphrase)
                        result.success(repo.toStatusMap())
                    } catch (e: Exception) {
                        result.error("keystore_error", "Could not save encryption passphrase: ${e.message}", null)
                    }
                }

                "runBackupNow" -> {
                    backupExecutor.execute {
                        val res = BackupManager(applicationContext).executeBackup(trigger = "manual")
                        val status = BackupRepository(applicationContext).toStatusMap()
                        val payload: Map<String, Any?> = when (res) {
                            is BackupManager.BackupResult.Success -> mapOf(
                                "ok" to true,
                                "fileName" to res.fileName,
                                "sizeBytes" to res.sizeBytes,
                                "prunedCount" to res.prunedCount,
                                "retentionNote" to res.retentionNote,
                                "encrypted" to res.encrypted,
                                "status" to status,
                            )
                            is BackupManager.BackupResult.Failure -> mapOf(
                                "ok" to false,
                                "code" to res.code,
                                "message" to res.message,
                                "isTransient" to res.isTransient,
                                "status" to status,
                            )
                        }
                        runOnUiThread { result.success(payload) }
                    }
                }

                "pickBackupForRestore" -> {
                    if (pendingRestorePickResult != null) {
                        result.error("picker_busy", "File picker is already open.", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf(
                                "application/zip",
                                "application/x-zip-compressed",
                                "application/octet-stream",
                            ),
                        )
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    try {
                        pendingRestorePickResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_RESTORE_FILE)
                    } catch (e: Exception) {
                        pendingRestorePickResult = null
                        result.error("picker_failed", "Could not open file picker: ${e.message}", null)
                    }
                }

                "discardStagedRestore" -> {
                    val tempZipPath = call.argument<String>("tempZipPath")
                    backupExecutor.execute {
                        BackupRestoreManager(applicationContext).discardStagedBackup(tempZipPath)
                        runOnUiThread { result.success(true) }
                    }
                }

                "performRestore" -> {
                    val tempZipPath = call.argument<String>("tempZipPath")
                    val passphrase = call.argument<String>("passphrase")
                    if (tempZipPath.isNullOrBlank()) {
                        result.error("missing_file", "No staged backup file was provided.", null)
                        return@setMethodCallHandler
                    }
                    backupExecutor.execute {
                        val res = BackupRestoreManager(applicationContext).performRestore(tempZipPath, passphrase)
                        val status = BackupRepository(applicationContext).toStatusMap()
                        val payload: Map<String, Any?> = when (res) {
                            is BackupRestoreManager.RestoreResult.Success -> mapOf(
                                "ok" to true,
                                "appVersionName" to res.appVersionName,
                                "receiptsRestored" to res.receiptsRestored,
                                "prefsRestored" to res.prefsRestored,
                                "migratedFromOlderSchema" to res.migratedFromOlderSchema,
                                "status" to status,
                            )
                            is BackupRestoreManager.RestoreResult.Failure -> mapOf(
                                "ok" to false,
                                "code" to res.code,
                                "message" to res.message,
                                "status" to status,
                            )
                        }
                        runOnUiThread { result.success(payload) }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            REQ_PICK_BACKUP_FOLDER -> {
                val callback = pendingFolderResult
                pendingFolderResult = null
                if (callback == null) return
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    callback.success(null)
                    return
                }
                val uri = data.data!!
                val takeFlags = data.flags and (
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    )
                val repo = BackupRepository(applicationContext)
                try {
                    val effectiveFlags = if (takeFlags != 0) {
                        takeFlags
                    } else {
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    }
                    contentResolver.takePersistableUriPermission(uri, effectiveFlags)
                    // Release previous folder grant only after the new one succeeded.
                    val previousUri = repo.getFolderUri()
                    if (previousUri != null && previousUri != uri) {
                        try {
                            contentResolver.releasePersistableUriPermission(
                                previousUri,
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                            )
                        } catch (_: Exception) {
                        }
                    }
                    repo.saveSelectedFolder(uri)
                    BackupScheduler.syncSchedule(applicationContext)
                    callback.success(repo.toStatusMap())
                } catch (e: SecurityException) {
                    callback.error(
                        "permission_failed",
                        "Could not persist read/write access to this folder. Try selecting a different folder or provider.",
                        null,
                    )
                } catch (e: Exception) {
                    callback.error("folder_error", "Failed to save backup folder: ${e.message}", null)
                }
                return
            }

            REQ_PICK_RESTORE_FILE -> {
                val callback = pendingRestorePickResult
                pendingRestorePickResult = null
                if (callback == null) return
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    callback.success(null)
                    return
                }
                val uri = data.data!!
                val displayName = queryDisplayName(uri)
                backupExecutor.execute {
                    try {
                        val preview = BackupRestoreManager(applicationContext).stageAndInspect(uri, displayName)
                        runOnUiThread { callback.success(preview.toMap()) }
                    } catch (e: Exception) {
                        runOnUiThread {
                            callback.error(
                                "invalid_backup",
                                e.message ?: "Selected file is not a valid Ledgr backup ZIP.",
                                null,
                            )
                        }
                    }
                }
                return
            }
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }

    override fun onDestroy() {
        screenReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        screenReceiver = null
        backupExecutor.shutdown()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra("ledgr_action")
        if (!action.isNullOrEmpty()) {
            if (widgetChannel != null) {
                widgetChannel?.invokeMethod("onWidgetAction", action)
            } else {
                pendingWidgetAction = action
            }
        }
    }
}

