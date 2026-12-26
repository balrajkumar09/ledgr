package app.ledgr.ledgr.backup

import java.util.concurrent.atomic.AtomicBoolean

/**
 * Process-wide non-reentrant guard preventing concurrent backup and restore operations
 * (manual backup, WorkManager background backup, and SAF restore).
 */
object BackupMutex {
    private val busy = AtomicBoolean(false)

    @Volatile
    var currentOperation: String? = null
        private set

    fun tryAcquire(operation: String): Boolean {
        val acquired = busy.compareAndSet(false, true)
        if (acquired) {
            currentOperation = operation
        }
        return acquired
    }

    fun release() {
        currentOperation = null
        busy.set(false)
    }

    fun isBusy(): Boolean = busy.get()
}
