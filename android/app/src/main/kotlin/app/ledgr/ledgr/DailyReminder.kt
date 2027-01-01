package app.ledgr.ledgr

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import java.util.Calendar

/**
 * Schedules and delivers an optional daily transaction-logging reminder notification
 * using Android `AlarmManager` with `BOOT_COMPLETED` rescheduling.
 *
 * Notification action buttons:
 * - **Log Now** (opens Add Transaction sheet)
 * - **Voice Log** (opens Speak to Add sheet)
 * - **Already Logged** (dismisses the notification for today)
 */
object ReminderScheduler {
    const val PREFS_NAME = "ledgr_reminder_prefs"
    const val KEY_ENABLED = "enabled"
    const val KEY_HOUR = "hour"
    const val KEY_MINUTE = "minute"
    const val CHANNEL_ID = "ledgr_daily_reminder"
    const val NOTIFICATION_ID = 4201
    private const val REQ_ALARM = 4202

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = mgr.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "Daily Expense Reminder",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Gentle daily nudge to log today's expenses."
                }
                mgr.createNotificationChannel(ch)
            }
        }
    }

    fun schedule(context: Context, enabled: Boolean, hour: Int, minute: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putBoolean(KEY_ENABLED, enabled)
            .putInt(KEY_HOUR, hour.coerceIn(0, 23))
            .putInt(KEY_MINUTE, minute.coerceIn(0, 59))
            .apply()

        cancelAlarm(context)
        if (!enabled) return

        ensureChannel(context)
        val alarmMgr = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, DailyReminderReceiver::class.java).apply {
            action = DailyReminderReceiver.ACTION_FIRE
        }
        val pi = PendingIntent.getBroadcast(
            context,
            REQ_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour.coerceIn(0, 23))
            set(Calendar.MINUTE, minute.coerceIn(0, 59))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis() + 1000L) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }

        // setAndAllowWhileIdle delivers reliably without requiring privileged exact-alarm settings
        try {
            alarmMgr.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
        } catch (_: Exception) {
            alarmMgr.set(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
        }
    }

    fun rescheduleIfEnabled(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, false)) return
        val h = prefs.getInt(KEY_HOUR, 21)
        val m = prefs.getInt(KEY_MINUTE, 30)
        schedule(context, true, h, m)
    }

    fun cancelAlarm(context: Context) {
        val alarmMgr = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, DailyReminderReceiver::class.java).apply {
            action = DailyReminderReceiver.ACTION_FIRE
        }
        val pi = PendingIntent.getBroadcast(
            context,
            REQ_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmMgr.cancel(pi)
    }

    fun showNotification(context: Context) {
        ensureChannel(context)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        val logNowPi = LedgrWidgetUpdater.actionIntent(context, "add_expense", 4210)
        val voicePi = LedgrWidgetUpdater.actionIntent(context, "voice_log", 4211)
        val dismissIntent = Intent(context, ReminderDismissReceiver::class.java).apply {
            action = ReminderDismissReceiver.ACTION_DISMISS
        }
        val dismissPi = PendingIntent.getBroadcast(
            context,
            4212,
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_today)
            .setContentTitle("Did you log today's expenses?")
            .setContentText("Take 10 seconds to keep your Ledgr balances accurate.")
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setContentIntent(logNowPi)
            .addAction(0, "Log Now", logNowPi)
            .addAction(0, "Voice Log", voicePi)
            .addAction(0, "Already Logged", dismissPi)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
        }
    }
}

class DailyReminderReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE = "app.ledgr.ledgr.ACTION_DAILY_REMINDER"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_FIRE) return
        val prefs = context.getSharedPreferences(ReminderScheduler.PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(ReminderScheduler.KEY_ENABLED, false)) return
        ReminderScheduler.showNotification(context)
        // Schedule tomorrow's alarm cleanly
        ReminderScheduler.rescheduleIfEnabled(context)
    }
}

class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_TIME_CHANGED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED
        ) {
            ReminderScheduler.rescheduleIfEnabled(context)
            QuickParseNotification.resyncIfEnabled(context)
        }
    }
}

class ReminderDismissReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_DISMISS = "app.ledgr.ledgr.ACTION_REMINDER_DISMISS"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_DISMISS) return
        NotificationManagerCompat.from(context).cancel(ReminderScheduler.NOTIFICATION_ID)
    }
}
