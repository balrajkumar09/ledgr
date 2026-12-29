package app.ledgr.ledgr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Scrollable Home Screen Widget displaying pinned/bookmarked Quick-Tap templates.
 * Tapping a row logs the transaction DIRECTLY to `ledgr_v1.db` atomically and updates
 * account balance(s) with ZERO app launch, shows a confirmation Toast, and refreshes widgets.
 */
class LedgrQuickLogWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString("quickTemplatesJson", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }

        for (id in ids) {
            val rv = RemoteViews(context.packageName, R.layout.widget_quick_log)
            rv.setOnClickPendingIntent(
                R.id.wqlog_header,
                LedgrWidgetUpdater.actionIntent(context, "add_expense", 600),
            )
            rv.setOnClickPendingIntent(
                R.id.wqlog_add_btn,
                LedgrWidgetUpdater.actionIntent(context, "add_expense", 601),
            )
            if (arr.length() == 0) {
                rv.setViewVisibility(R.id.wqlog_list, android.view.View.GONE)
                rv.setViewVisibility(R.id.wqlog_empty, android.view.View.VISIBLE)
                rv.setOnClickPendingIntent(
                    R.id.wqlog_empty,
                    LedgrWidgetUpdater.actionIntent(context, "add_expense", 602),
                )
            } else {
                rv.setViewVisibility(R.id.wqlog_list, android.view.View.VISIBLE)
                rv.setViewVisibility(R.id.wqlog_empty, android.view.View.GONE)
                rv.setRemoteAdapter(
                    R.id.wqlog_list,
                    LedgrWidgetUpdater.serviceIntent(context, LedgrQuickLogWidgetService::class.java, id),
                )
                rv.setEmptyView(R.id.wqlog_list, R.id.wqlog_empty)

                val clickIntent = Intent(context, QuickLogReceiver::class.java).apply {
                    action = QuickLogReceiver.ACTION_QUICK_LOG
                }
                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                val pending = PendingIntent.getBroadcast(context, 610 + id, clickIntent, flags)
                rv.setPendingIntentTemplate(R.id.wqlog_list, pending)
            }
            mgr.updateAppWidget(id, rv)
            mgr.notifyAppWidgetViewDataChanged(id, R.id.wqlog_list)
        }
    }
}

class LedgrQuickLogWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        QuickLogRemoteViewsFactory(applicationContext)
}

private class QuickLogRemoteViewsFactory(private val context: Context) :
    RemoteViewsService.RemoteViewsFactory {
    private var items = JSONArray()
    private var hidden = false

    override fun onCreate() {
        reload()
    }

    override fun onDataSetChanged() {
        reload()
    }

    private fun reload() {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        hidden = prefs.getBoolean("hidden", false)
        items = try {
            JSONArray(prefs.getString("quickTemplatesJson", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
    }

    override fun onDestroy() {}
    override fun getCount(): Int = items.length()
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = position.toLong()
    override fun hasStableIds(): Boolean = false

    override fun getViewAt(position: Int): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_quick_log_item)
        if (position < 0 || position >= items.length()) return rv
        val o = items.optJSONObject(position) ?: return rv

        val label = o.optString("label", "Quick Entry")
        val type = o.optString("type", "expense")
        val accountName = o.optString("accountName", "")
        val amountText = if (hidden) "₹•••••" else o.optString("amountText", "₹0")

        val color = when (type) {
            "income" -> 0xFF1FD18B.toInt()
            "transfer" -> 0xFF6EA8FE.toInt()
            else -> 0xFFFF5A72.toInt()
        }

        rv.setTextViewText(R.id.wqlog_item_title, label)
        rv.setTextViewText(R.id.wqlog_item_sub, accountName)
        rv.setTextViewText(R.id.wqlog_item_amt, amountText)
        rv.setTextColor(R.id.wqlog_item_amt, color)
        rv.setInt(R.id.wqlog_item_dot, "setColorFilter", color)

        val fillIn = Intent().apply {
            putExtra(QuickLogReceiver.EXTRA_TEMPLATE_JSON, o.toString())
        }
        rv.setOnClickFillInIntent(R.id.wqlog_item_root, fillIn)
        return rv
    }
}

/**
 * BroadcastReceiver that logs a quick-tap widget template directly to Ledgr's SQLite
 * database without opening the app. Mirrors `DatabaseService._applyBalanceDelta` liability
 * sign rules identically.
 */
class QuickLogReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_QUICK_LOG = "app.ledgr.ledgr.ACTION_QUICK_LOG"
        const val EXTRA_TEMPLATE_JSON = "template_json"
        private val LIABILITY_GROUPS = setOf("creditCard", "loan")
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_QUICK_LOG) return
        val raw = intent.getStringExtra(EXTRA_TEMPLATE_JSON) ?: return
        val pendingResult = goAsync()
        Thread {
            try {
                val o = JSONObject(raw)
                val label = o.optString("label", "Entry")
                val type = o.optString("type", "expense")
                val amount = o.optDouble("amount", 0.0)
                val fee = o.optDouble("fee", 0.0)
                val accountId = o.optString("accountId", "")
                val toAccountId = o.optString("toAccountId", "").takeIf { it.isNotEmpty() }
                val categoryId = o.optString("categoryId", "").takeIf { it.isNotEmpty() }
                val subcategory = o.optString("subcategory", "").takeIf { it.isNotEmpty() }
                val note = o.optString("note", label)
                val amountText = o.optString("amountText", "₹${amount.toInt()}")

                if (amount == 0.0 || accountId.isEmpty()) {
                    showToast(context, "Template incomplete — open Ledgr to edit")
                    return@Thread
                }

                val dbFile = findLedgrDbFile(context)
                if (dbFile == null || !dbFile.exists()) {
                    showToast(context, "Open Ledgr once to initialize database")
                    return@Thread
                }

                val db = SQLiteDatabase.openDatabase(
                    dbFile.absolutePath,
                    null,
                    SQLiteDatabase.OPEN_READWRITE,
                )
                try {
                    val now = System.currentTimeMillis()
                    val txId = "tx_w_${UUID.randomUUID().toString().replace("-", "").take(12)}"
                    db.beginTransaction()
                    try {
                        val values = ContentValues().apply {
                            put("id", txId)
                            put("type", type)
                            put("amount", amount)
                            put("account_id", accountId)
                            if (type == "transfer" && toAccountId != null) {
                                put("to_account_id", toAccountId)
                            } else {
                                putNull("to_account_id")
                            }
                            put("fee", if (type == "transfer") fee else 0.0)
                            if (type != "transfer" && categoryId != null) {
                                put("category_id", categoryId)
                            } else {
                                putNull("category_id")
                            }
                            if (type != "transfer" && subcategory != null) {
                                put("subcategory", subcategory)
                            } else {
                                putNull("subcategory")
                            }
                            put("date_ms", now)
                            put("note", note)
                            put("description", "")
                            put("tag", "")
                            putNull("currency")
                            putNull("original_amount")
                            putNull("receipt_path")
                            put("is_recurring_instance", 0)
                            putNull("recurring_rule_id")
                            put("is_starred", 0)
                            put("created_at_ms", now)
                        }
                        db.insertOrThrow("transactions", null, values)

                        // Mirror DatabaseService._applyBalanceDelta(sign = +1)
                        applyAccountDelta(db, accountId, type, amount, fee, isDestination = false)
                        if (type == "transfer" && toAccountId != null) {
                            applyAccountDelta(db, toAccountId, type, amount, fee, isDestination = true)
                        }
                        db.setTransactionSuccessful()
                    } finally {
                        db.endTransaction()
                    }
                } finally {
                    db.close()
                }

                // Mark flag so Flutter immediately reloads when resumed
                val wPrefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
                wPrefs.edit().putBoolean("dbDirtyFromWidget", true).apply()

                LedgrWidgetUpdater.updateAll(context)
                val hidden = wPrefs.getBoolean("hidden", false)
                showToast(context, if (hidden) "Logged: $label" else "Logged: $label · $amountText")
            } catch (e: Exception) {
                showToast(context, "Could not log: ${e.message ?: "error"}")
            } finally {
                pendingResult.finish()
            }
        }.start()
    }

    private fun findLedgrDbFile(context: Context): File? {
        val primary = context.getDatabasePath("ledgr_v1.db")
        if (primary.exists()) return primary
        val alt = File(context.applicationInfo.dataDir, "databases/ledgr_v1.db")
        return if (alt.exists()) alt else null
    }

    private fun applyAccountDelta(
        db: SQLiteDatabase,
        accountId: String,
        type: String,
        amount: Double,
        fee: Double,
        isDestination: Boolean,
    ) {
        val c = db.rawQuery(
            "SELECT account_group, balance FROM accounts WHERE id = ?",
            arrayOf(accountId),
        )
        c.use {
            if (!it.moveToFirst()) return
            val group = it.getString(0) ?: ""
            val balance = it.getDouble(1)
            val isLiab = LIABILITY_GROUPS.contains(group)
            val delta = if (isDestination) {
                if (isLiab) -amount else amount
            } else {
                when (type) {
                    "expense" -> if (isLiab) amount else -amount
                    "income" -> if (isLiab) -amount else amount
                    "transfer" -> if (isLiab) (amount + fee) else -(amount + fee)
                    else -> 0.0
                }
            }
            val upd = ContentValues().apply { put("balance", balance + delta) }
            db.update("accounts", upd, "id = ?", arrayOf(accountId))
        }
    }

    private fun showToast(context: Context, msg: String) {
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            Toast.makeText(context.applicationContext, msg, Toast.LENGTH_SHORT).show()
        }
    }
}
