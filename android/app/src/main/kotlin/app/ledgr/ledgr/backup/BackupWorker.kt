package app.ledgr.ledgr.backup

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit

/**
 * Background WorkManager worker executing automatic cloud backups on the user's configured
 * interval (default: 1 day). Runs natively without launching a Flutter Engine, handles retries
 * on transient failures, and respects device Doze / reboot persistence managed by WorkManager.
 */
class BackupWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val repo = BackupRepository(applicationContext)
        if (!repo.isAutoEnabled) {
            return@withContext Result.success()
        }
        if (repo.getFolderUri() == null) {
            repo.recordFailure("no_folder", "Automatic backup skipped: no backup folder selected.")
            return@withContext Result.failure()
        }
        if (!repo.hasValidPersistedPermission()) {
            repo.recordFailure(
                "permission_revoked",
                "Automatic backup failed: folder permission was revoked. Please re-select the backup folder.",
            )
            return@withContext Result.failure()
        }

        val manager = BackupManager(applicationContext)
        when (val res = manager.executeBackup(trigger = "auto")) {
            is BackupManager.BackupResult.Success -> Result.success()
            is BackupManager.BackupResult.Failure -> {
                if (res.isTransient && runAttemptCount < MAX_RETRIES) {
                    Result.retry()
                } else {
                    Result.failure()
                }
            }
        }
    }

    companion object {
        const val UNIQUE_WORK_NAME = "ledgr_cloud_auto_backup"
        private const val MAX_RETRIES = 3
    }
}

/**
 * Centralized WorkManager scheduler preventing duplicate periodic backup jobs.
 */
object BackupScheduler {
    private const val BACKOFF_MINUTES = 15L

    /** Ensures WorkManager schedule matches persisted settings without duplicating or resetting timers. */
    fun syncSchedule(context: Context, replace: Boolean = false) {
        val repo = BackupRepository(context)
        if (repo.isAutoEnabled && repo.getFolderUri() != null) {
            schedulePeriodic(context, intervalDays = repo.intervalDays, replace = replace)
        } else {
            cancel(context)
        }
    }

    fun schedulePeriodic(
        context: Context,
        intervalDays: Int = BackupRepository(context).intervalDays,
        replace: Boolean = false,
    ) {
        val safeDays = intervalDays.coerceIn(
            BackupRepository.MIN_INTERVAL_DAYS,
            BackupRepository.MAX_INTERVAL_DAYS,
        ).toLong()

        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .setRequiresStorageNotLow(true)
            .build()

        val request = PeriodicWorkRequestBuilder<BackupWorker>(
            safeDays,
            TimeUnit.DAYS,
        )
            .setConstraints(constraints)
            .setBackoffCriteria(
                BackoffPolicy.EXPONENTIAL,
                BACKOFF_MINUTES,
                TimeUnit.MINUTES,
            )
            .addTag(BackupWorker.UNIQUE_WORK_NAME)
            .build()

        val policy = if (replace) {
            ExistingPeriodicWorkPolicy.UPDATE
        } else {
            ExistingPeriodicWorkPolicy.KEEP
        }

        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            BackupWorker.UNIQUE_WORK_NAME,
            policy,
            request,
        )
    }

    fun cancel(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(BackupWorker.UNIQUE_WORK_NAME)
    }
}
