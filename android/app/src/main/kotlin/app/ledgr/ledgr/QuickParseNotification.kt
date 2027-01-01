package app.ledgr.ledgr

import android.Manifest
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
import androidx.core.app.RemoteInput
import androidx.core.content.ContextCompat

/**
 * Maintains an optional persistent (ongoing, silent) notification featuring an inline
 * [RemoteInput] text box so the user can type transactions like `"chai 40 hdfc bank"`
 * straight from the notification shade in both Light and Dark mode.
 *
 * Submitted text reuses [QuickInputQueue] and flows through Flutter's exact
 * `parseTextWithActiveMode` pipeline straight into Bell Pending Drafts.
 */
object QuickParseNotification {
    const val PREFS_NAME = "ledgr_quick_parse_notif_prefs"
    const val KEY_ENABLED = "enabled"
    const val KEY_REPLY_TEXT = "quick_parse_reply_text"
    const val CHANNEL_ID = "ledgr_quick_parse_persistent"
    const val NOTIFICATION_ID = 4250

    private const val REQ_REPLY = 4251
    private const val REQ_OPEN_BOX = 4252
    private const val REQ_HIDE = 4253

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (mgr.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "Quick Parse Entry Bar",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Persistent silent notification with an inline text box to queue entries into drafts."
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                }
                mgr.createNotificationChannel(ch)
            }
        }
    }

    fun isEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_ENABLED, false)
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_ENABLED, enabled).apply()
        if (enabled) {
            showOrUpdate(context, statusText = null)
        } else {
            cancel(context)
        }
    }

    fun resyncIfEnabled(context: Context) {
        if (isEnabled(context)) {
            showOrUpdate(context, statusText = null)
        }
    }

    fun cancel(context: Context) {
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    fun showOrUpdate(context: Context, statusText: String? = null) {
        ensureChannel(context)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        // Inline RemoteInput reply intent MUST be mutable on Android 12+ (S+).
        val replyIntent = Intent(context, QuickParseNotifReceiver::class.java).apply {
            action = QuickParseNotifReceiver.ACTION_REPLY
        }
        val replyFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val replyPi = PendingIntent.getBroadcast(context, REQ_REPLY, replyIntent, replyFlags)

        val remoteInput = RemoteInput.Builder(KEY_REPLY_TEXT)
            .setLabel("e.g. chai 40 hdfc bank")
            .build()

        val replyAction = NotificationCompat.Action.Builder(
            0,
            "Type Entry",
            replyPi,
        )
            .addRemoteInput(remoteInput)
            .setAllowGeneratedReplies(false)
            .build()

        val openBoxIntent = Intent(context, QuickInputActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val immFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openBoxPi = PendingIntent.getActivity(context, REQ_OPEN_BOX, openBoxIntent, immFlags)

        val hideIntent = Intent(context, QuickParseNotifReceiver::class.java).apply {
            action = QuickParseNotifReceiver.ACTION_HIDE
        }
        val hidePi = PendingIntent.getBroadcast(context, REQ_HIDE, hideIntent, immFlags)

        val queuedCount = QuickInputQueue.count(context)
        val contentText = statusText ?: when {
            queuedCount == 1 -> "1 entry queued · tap Type Entry to add another"
            queuedCount > 1 -> "$queuedCount entries queued · tap Type Entry to add another"
            else -> "Tap Type Entry to log directly to Ledgr drafts"
        }

        val accentColor = ContextCompat.getColor(context, R.color.qi_accent)

        // Lock-screen safe public version (never reveals queued entry text)
        val publicNotification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_ledgr)
            .setColor(accentColor)
            .setContentTitle("Ledgr Quick Entry")
            .setContentText("Unlock to type an entry")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .build()

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_ledgr)
            .setColor(accentColor)
            .setContentTitle("Ledgr Quick Entry")
            .setContentText(contentText)
            .setStyle(NotificationCompat.BigTextStyle().bigText(contentText))
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicNotification)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setSilent(true)
            .setContentIntent(openBoxPi)
            .addAction(replyAction)
            .addAction(0, "Open Box", openBoxPi)
            .addAction(0, "Hide", hidePi)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
        }
    }
}

class QuickParseNotifReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_REPLY = "app.ledgr.ledgr.ACTION_QUICK_PARSE_REPLY"
        const val ACTION_HIDE = "app.ledgr.ledgr.ACTION_QUICK_PARSE_HIDE"
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_REPLY -> {
                val results = RemoteInput.getResultsFromIntent(intent)
                val raw = results?.getCharSequence(QuickParseNotification.KEY_REPLY_TEXT)?.toString()?.trim() ?: ""
                if (raw.isNotEmpty()) {
                    QuickInputQueue.enqueue(context.applicationContext, raw)
                    LedgrWidgetUpdater.updateAll(context.applicationContext)

                    // Trigger instant parse into Bell drafts when MainActivity is alive
                    val notifyIntent = Intent(QuickInputQueue.ACTION_QUICK_INPUT_SUBMITTED).apply {
                        setPackage(context.packageName)
                    }
                    context.applicationContext.sendBroadcast(notifyIntent)

                    val preview = if (raw.length > 36) raw.take(36) + "…" else raw
                    QuickParseNotification.showOrUpdate(
                        context.applicationContext,
                        statusText = "Queued \"$preview\" · open Bell icon to review",
                    )
                } else {
                    QuickParseNotification.showOrUpdate(context.applicationContext, statusText = null)
                }
            }
            ACTION_HIDE -> {
                QuickParseNotification.setEnabled(context.applicationContext, false)
            }
        }
    }
}
