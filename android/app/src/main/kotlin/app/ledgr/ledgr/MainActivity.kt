package app.ledgr.ledgr

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import app.ledgr.ledgr.backup.BackupManager
import app.ledgr.ledgr.backup.BackupRepository
import app.ledgr.ledgr.backup.BackupRestoreManager
import app.ledgr.ledgr.backup.BackupScheduler
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val widgetChannelName = "app.ledgr/widgets"
    private val cloudBackupChannelName = "app.ledgr/cloud_backup"
    private val speechChannelName = "app.ledgr/speech"
    private val shareOcrChannelName = "app.ledgr/share_ocr"
    private val remindersChannelName = "app.ledgr/reminders"
    private val localAiChannelName = "app.ledgr/local_ai"
    private var widgetChannel: MethodChannel? = null
    private var speechChannel: MethodChannel? = null
    private var shareOcrChannel: MethodChannel? = null
    private var remindersChannel: MethodChannel? = null
    private var localAiBridge: LocalAiBridge? = null
    private var speechRecognizer: SpeechRecognizer? = null
    private var pendingMicPermResult: MethodChannel.Result? = null
    private var pendingNotifPermResult: MethodChannel.Result? = null
    private var speechRetriedFallbackLocale = false
    private var lastSpeechLocale: String = "en-IN"
    private var pendingWidgetAction: String? = null
    private var pendingSharedImagePath: String? = null
    private var screenOffFlag = false
    private var screenReceiver: BroadcastReceiver? = null
    private var quickInputReceiver: BroadcastReceiver? = null

    private val backupExecutor = Executors.newSingleThreadExecutor()
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingRestorePickResult: MethodChannel.Result? = null

    companion object {
        private const val REQ_PICK_BACKUP_FOLDER = 9101
        private const val REQ_PICK_RESTORE_FILE = 9102
        private const val REQ_RECORD_AUDIO = 9103
        private const val REQ_POST_NOTIFICATIONS = 9104
    }

    private fun extractSharedImageFromIntent(inIntent: Intent?): String? {
        if (inIntent == null) return null
        if (inIntent.action != Intent.ACTION_SEND) return null
        val mime = inIntent.type ?: return null
        if (!mime.startsWith("image/")) return null
        val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            inIntent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            inIntent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        return uri?.let { ReceiptOcrHelper.copySharedImage(applicationContext, it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingWidgetAction = intent?.getStringExtra("ledgr_action")
        pendingSharedImagePath = extractSharedImageFromIntent(intent)
        try {
            ReminderScheduler.rescheduleIfEnabled(applicationContext)
        } catch (_: Exception) {
        }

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
                        editor.putString("quickTemplatesJson", call.argument<String>("quickTemplatesJson") ?: "[]")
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

        shareOcrChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareOcrChannelName).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePendingSharedImage" -> {
                        val path = pendingSharedImagePath
                        pendingSharedImagePath = null
                        result.success(path)
                    }
                    "recognizeReceiptText" -> {
                        val path = call.argument<String>("path") ?: ""
                        ReceiptOcrHelper.recognizeText(
                            context = applicationContext,
                            imagePath = path,
                            onSuccess = { blocks -> runOnUiThread { result.success(blocks) } },
                            onError = { err -> runOnUiThread { result.error("ocr_failed", err, null) } },
                        )
                    }
                    else -> result.notImplemented()
                }
            }
        }

        remindersChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, remindersChannelName)
        remindersChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    val granted = ContextCompat.checkSelfPermission(
                        this,
                        Manifest.permission.POST_NOTIFICATIONS,
                    ) == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    if (pendingNotifPermResult != null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    pendingNotifPermResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        REQ_POST_NOTIFICATIONS,
                    )
                }
                "setDailyReminder" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val hour = call.argument<Int>("hour") ?: 21
                    val minute = call.argument<Int>("minute") ?: 30
                    ReminderScheduler.schedule(applicationContext, enabled, hour, minute)
                    result.success(true)
                }
                "setQuickParseNotification" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    QuickParseNotification.setEnabled(applicationContext, enabled)
                    result.success(true)
                }
                "isQuickParseNotificationEnabled" -> {
                    result.success(QuickParseNotification.isEnabled(applicationContext))
                }
                "consumeDbDirtyFromWidget" -> {
                    val prefs = getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
                    val dirty = prefs.getBoolean("dbDirtyFromWidget", false)
                    if (dirty) prefs.edit().putBoolean("dbDirtyFromWidget", false).apply()
                    result.success(dirty)
                }
                "drainQuickInputQueue" -> {
                    val drained = QuickInputQueue.drain(applicationContext)
                    LedgrWidgetUpdater.updateAll(applicationContext)
                    if (drained.isNotEmpty()) {
                        QuickParseNotification.resyncIfEnabled(applicationContext)
                    }
                    result.success(drained)
                }
                else -> result.notImplemented()
            }
        }
        if (quickInputReceiver == null) {
            quickInputReceiver = object : BroadcastReceiver() {
                override fun onReceive(ctx: Context?, intent: Intent?) {
                    runOnUiThread {
                        remindersChannel?.invokeMethod("onQuickInputQueued", null)
                    }
                }
            }
            ContextCompat.registerReceiver(
                this,
                quickInputReceiver,
                IntentFilter(QuickInputQueue.ACTION_QUICK_INPUT_SUBMITTED),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
        }

        localAiBridge = LocalAiBridge(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, localAiChannelName).setMethodCallHandler { call, result ->
            localAiBridge?.handle(call, result) ?: result.error("closed", "Local AI bridge unavailable.", null)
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

        speechChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, speechChannelName).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> {
                        val avail = try {
                            SpeechRecognizer.isRecognitionAvailable(this)
                        } catch (_: Exception) {
                            false
                        }
                        result.success(avail)
                    }
                    "hasPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.RECORD_AUDIO,
                        ) == PackageManager.PERMISSION_GRANTED
                        result.success(granted)
                    }
                    "requestPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.RECORD_AUDIO,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success("granted")
                            return@setMethodCallHandler
                        }
                        if (pendingMicPermResult != null) {
                            result.error("perm_busy", "Permission prompt is already open.", null)
                            return@setMethodCallHandler
                        }
                        pendingMicPermResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            REQ_RECORD_AUDIO,
                        )
                    }
                    "startListening" -> {
                        val locale = call.argument<String>("locale") ?: "en-IN"
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.RECORD_AUDIO,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            result.error("no_permission", "Microphone permission is required.", null)
                            return@setMethodCallHandler
                        }
                        lastSpeechLocale = locale
                        speechRetriedFallbackLocale = false
                        runOnUiThread {
                            val ok = startNativeSpeech(locale)
                            if (ok) {
                                result.success(locale)
                            } else {
                                result.error("unavailable", "Speech recognition is unavailable on this device.", null)
                            }
                        }
                    }
                    "stopListening" -> {
                        runOnUiThread {
                            try {
                                speechRecognizer?.stopListening()
                            } catch (_: Exception) {
                            }
                            result.success(true)
                        }
                    }
                    "cancelListening" -> {
                        runOnUiThread {
                            destroyNativeSpeech()
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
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

    private fun startNativeSpeech(localeTag: String): Boolean {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) return false
        destroyNativeSpeech()
        val recognizer = try {
            SpeechRecognizer.createSpeechRecognizer(this)
        } catch (_: Exception) {
            return false
        }
        speechRecognizer = recognizer
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                speechChannel?.invokeMethod("onReady", mapOf("locale" to localeTag))
            }

            override fun onBeginningOfSpeech() {}

            override fun onRmsChanged(rmsdB: Float) {
                speechChannel?.invokeMethod("onRmsChanged", mapOf("rms" to rmsdB.toDouble()))
            }

            override fun onBufferReceived(buffer: ByteArray?) {}

            override fun onEndOfSpeech() {
                speechChannel?.invokeMethod("onEndOfSpeech", null)
            }

            override fun onError(error: Int) {
                val deviceTag = Locale.getDefault().toLanguageTag()
                if (!speechRetriedFallbackLocale &&
                    (error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED ||
                        error == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE) &&
                    !localeTag.equals(deviceTag, ignoreCase = true)
                ) {
                    speechRetriedFallbackLocale = true
                    startNativeSpeech(deviceTag)
                    return
                }
                speechChannel?.invokeMethod(
                    "onError",
                    mapOf("code" to error, "message" to speechErrorMessage(error)),
                )
            }

            override fun onResults(results: Bundle?) {
                val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                val text = matches?.firstOrNull().orEmpty()
                speechChannel?.invokeMethod("onResult", mapOf("text" to text))
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                val text = matches?.firstOrNull().orEmpty()
                if (text.isNotEmpty()) {
                    speechChannel?.invokeMethod("onPartialResult", mapOf("text" to text))
                }
            }

            override fun onEvent(eventType: Int, params: Bundle?) {}
        })

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeTag)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, localeTag)
            putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, localeTag)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2200L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 1800L)
        }
        return try {
            recognizer.startListening(intent)
            true
        } catch (_: Exception) {
            destroyNativeSpeech()
            false
        }
    }

    private fun destroyNativeSpeech() {
        speechRecognizer?.let { r ->
            try {
                r.cancel()
            } catch (_: Exception) {
            }
            try {
                r.destroy()
            } catch (_: Exception) {
            }
        }
        speechRecognizer = null
    }

    private fun speechErrorMessage(code: Int): String = when (code) {
        SpeechRecognizer.ERROR_AUDIO -> "Audio recording error. Check microphone access."
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Microphone permission was denied."
        SpeechRecognizer.ERROR_NETWORK,
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "Voice engine unavailable offline. Download en-IN offline speech pack in Android settings, or edit text manually."
        SpeechRecognizer.ERROR_NO_MATCH -> "Didn't catch that. Tap mic to try again or type below."
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "Speech recognizer is busy. Please try again."
        SpeechRecognizer.ERROR_SERVER -> "Speech service error. Please try again."
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "No speech detected. Tap mic to try again."
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "Selected voice language pack isn't installed."
        else -> "Voice input stopped (code $code)."
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == REQ_RECORD_AUDIO) {
            val cb = pendingMicPermResult
            pendingMicPermResult = null
            if (cb != null) {
                val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    cb.success("granted")
                } else {
                    val canAskAgain = ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.RECORD_AUDIO,
                    )
                    cb.success(if (canAskAgain) "denied" else "permanently_denied")
                }
            }
            return
        }
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val cb = pendingNotifPermResult
            pendingNotifPermResult = null
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            cb?.success(granted)
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        destroyNativeSpeech()
        localAiBridge?.close()
        localAiBridge = null
        screenReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        screenReceiver = null
        quickInputReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        quickInputReceiver = null
        backupExecutor.shutdown()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val sharedPath = extractSharedImageFromIntent(intent)
        if (!sharedPath.isNullOrEmpty()) {
            if (shareOcrChannel != null) {
                shareOcrChannel?.invokeMethod("onSharedImage", sharedPath)
            } else {
                pendingSharedImagePath = sharedPath
            }
        }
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

