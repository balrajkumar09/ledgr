package app.ledgr.ledgr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.os.Bundle
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import kotlin.math.max

object LedgrWidgetPrefs {
    const val NAME = "ledgr_widget_prefs"
}

object LedgrWidgetUpdater {
    fun actionIntent(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("ledgr_action", action)
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** PendingIntent template required by scrollable ListView widgets (mutable on S+). */
    fun listTemplateIntent(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("ledgr_action", action)
        }
        val flags = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, reqCode, intent, flags)
    }

    fun serviceIntent(context: Context, serviceCls: Class<out RemoteViewsService>, widgetId: Int): Intent {
        return Intent(context, serviceCls).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            // Unique URI ensures Android binds a fresh RemoteViewsFactory per widget ID.
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }
    }

    fun updateAll(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        val providers = listOf(
            LedgrBalanceWidget::class.java,
            LedgrQuickAddWidget::class.java,
            LedgrCompactWidget::class.java,
            LedgrCardsWidget::class.java,
            LedgrAccountsWidget::class.java,
            LedgrChartWidget::class.java,
            LedgrCategoriesWidget::class.java,
            LedgrBudgetsWidget::class.java,
            LedgrNetWorthSparkWidget::class.java,
            LedgrBudgetPaceWidget::class.java,
            LedgrStreakWidget::class.java,
            LedgrQuickLogWidget::class.java,
            LedgrQuickInputWidget::class.java,
        )
        for (cls in providers) {
            val ids = mgr.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isNotEmpty()) {
                val update = Intent(context, cls).apply {
                    action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                }
                context.sendBroadcast(update)
            }
        }
        // Immediately notify all scrollable ListView adapters to reload fresh JSON data.
        val cardsIds = mgr.getAppWidgetIds(ComponentName(context, LedgrCardsWidget::class.java))
        if (cardsIds.isNotEmpty()) mgr.notifyAppWidgetViewDataChanged(cardsIds, R.id.wcards_list)
        val accIds = mgr.getAppWidgetIds(ComponentName(context, LedgrAccountsWidget::class.java))
        if (accIds.isNotEmpty()) mgr.notifyAppWidgetViewDataChanged(accIds, R.id.wacc_list)
        val catIds = mgr.getAppWidgetIds(ComponentName(context, LedgrCategoriesWidget::class.java))
        if (catIds.isNotEmpty()) mgr.notifyAppWidgetViewDataChanged(catIds, R.id.wcat_list)
        val budIds = mgr.getAppWidgetIds(ComponentName(context, LedgrBudgetsWidget::class.java))
        if (budIds.isNotEmpty()) mgr.notifyAppWidgetViewDataChanged(budIds, R.id.wbud_list)
        val qlogIds = mgr.getAppWidgetIds(ComponentName(context, LedgrQuickLogWidget::class.java))
        if (qlogIds.isNotEmpty()) mgr.notifyAppWidgetViewDataChanged(qlogIds, R.id.wqlog_list)
    }
}

private fun loadPrefsArray(context: Context, key: String): JSONArray {
    val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
    return try {
        JSONArray(prefs.getString(key, "[]") ?: "[]")
    } catch (_: Exception) {
        JSONArray()
    }
}

/** 4×2 OLED Balance Overview + Budget Progress + Quick Action Buttons Widget */
class LedgrBalanceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val netWorth = if (hidden) "••••" else (prefs.getString("netWorth", "₹0") ?: "₹0")
        val income = if (hidden) "••••" else "+${prefs.getString("monthIncome", "₹0") ?: "₹0"}"
        val expense = if (hidden) "••••" else "-${prefs.getString("monthExpense", "₹0") ?: "₹0"}"
        val monthLabel = prefs.getString("monthLabel", "This Month") ?: "This Month"
        val budgetPct = if (hidden) 0 else (prefs.getFloat("budgetPct", 0f) * 100f).toInt().coerceIn(0, 100)
        val budgetLabel = if (hidden) "••% budget" else "$budgetPct% budget"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_balance)
            views.setTextViewText(R.id.w_month, monthLabel.uppercase())
            views.setTextViewText(R.id.w_net_worth, netWorth)
            views.setTextViewText(R.id.w_income, income)
            views.setTextViewText(R.id.w_expense, expense)
            views.setProgressBar(R.id.w_budget_bar, 100, budgetPct, false)
            views.setTextViewText(R.id.w_budget_pct, budgetLabel)

            views.setOnClickPendingIntent(R.id.w_root, LedgrWidgetUpdater.actionIntent(context, "open_assets", 101))
            views.setOnClickPendingIntent(R.id.w_btn_exp, LedgrWidgetUpdater.actionIntent(context, "add_expense", 102))
            views.setOnClickPendingIntent(R.id.w_btn_inc, LedgrWidgetUpdater.actionIntent(context, "add_income", 103))
            views.setOnClickPendingIntent(R.id.w_btn_tr, LedgrWidgetUpdater.actionIntent(context, "add_transfer", 104))
            mgr.updateAppWidget(id, views)
        }
    }
}

/** 4×1 Quick Add Action Bar Widget */
class LedgrQuickAddWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_add)
            views.setOnClickPendingIntent(R.id.qa_exp, LedgrWidgetUpdater.actionIntent(context, "add_expense", 201))
            views.setOnClickPendingIntent(R.id.qa_inc, LedgrWidgetUpdater.actionIntent(context, "add_income", 202))
            views.setOnClickPendingIntent(R.id.qa_tr, LedgrWidgetUpdater.actionIntent(context, "add_transfer", 203))
            views.setOnClickPendingIntent(R.id.qa_stats, LedgrWidgetUpdater.actionIntent(context, "open_stats", 204))
            mgr.updateAppWidget(id, views)
        }
    }
}

/** 2×1 Compact OLED Balance & Today Spend Pill Widget */
class LedgrCompactWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val netWorth = if (hidden) "••••" else (prefs.getString("netWorth", "₹0") ?: "₹0")
        val todayText = if (hidden) "Today •••" else "Today -${prefs.getString("todayExpense", "₹0") ?: "₹0"}"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_compact)
            views.setTextViewText(R.id.wc_net_worth, netWorth)
            views.setTextViewText(R.id.wc_today, todayText)
            views.setOnClickPendingIntent(R.id.wc_root, LedgrWidgetUpdater.actionIntent(context, "open_assets", 301))
            views.setOnClickPendingIntent(R.id.wc_add, LedgrWidgetUpdater.actionIntent(context, "add_expense", 302))
            mgr.updateAppWidget(id, views)
        }
    }
}

/** Scrollable Credit Cards Widget with Separate Billed & Unbilled Totals */
class LedgrCardsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val totalBilled = if (hidden) "••••" else (prefs.getString("cardsTotalBilled", "₹0") ?: "₹0")
        val totalUnbilled = if (hidden) "••••" else (prefs.getString("cardsTotalUnbilled", "₹0") ?: "₹0")
        val count = loadPrefsArray(context, "cardsJson").length()
        val titleText = if (count > 0) "CREDIT CARDS ($count)" else "CREDIT CARDS"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_cards)
            views.setTextViewText(R.id.wcards_title, titleText)
            views.setTextViewText(R.id.wcards_total_billed, totalBilled)
            views.setTextViewText(R.id.wcards_total_unbilled, totalUnbilled)
            views.setRemoteAdapter(
                R.id.wcards_list,
                LedgrWidgetUpdater.serviceIntent(context, LedgrCardsWidgetService::class.java, id),
            )
            views.setEmptyView(R.id.wcards_list, R.id.wcards_empty)
            views.setPendingIntentTemplate(
                R.id.wcards_list,
                LedgrWidgetUpdater.listTemplateIntent(context, "open_assets", 402),
            )
            views.setOnClickPendingIntent(R.id.wcards_root, LedgrWidgetUpdater.actionIntent(context, "open_assets", 401))
            mgr.updateAppWidget(id, views)
            mgr.notifyAppWidgetViewDataChanged(id, R.id.wcards_list)
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle?) {
        super.onAppWidgetOptionsChanged(context, mgr, id, newOptions)
        onUpdate(context, mgr, intArrayOf(id))
    }
}

class LedgrCardsWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = CardsFactory(applicationContext)

    private class CardsFactory(private val context: Context) : RemoteViewsFactory {
        private var items = JSONArray()
        private var hidden = false

        override fun onCreate() = reload()
        override fun onDataSetChanged() = reload()
        override fun onDestroy() {}

        private fun reload() {
            val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
            hidden = prefs.getBoolean("hidden", false)
            items = loadPrefsArray(context, "cardsJson")
        }

        override fun getCount(): Int = items.length()

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_item_card)
            val obj = items.optJSONObject(position)
            val isPaid = obj?.optBoolean("isPaid", false) ?: false
            val isOverdue = obj?.optBoolean("isOverdue", false) ?: false
            val showBillCountdown = obj?.optBoolean("showBillCountdown", false) ?: false
            val statusColor = when {
                isOverdue -> Color.parseColor("#FFFF5A72")       // Red: overdue
                !isPaid -> Color.parseColor("#FFFFB547")         // Amber: billed due in Xd / due today
                showBillCountdown -> Color.parseColor("#FF5BC0FF") // Sky Blue: bill generating in Xd
                else -> Color.parseColor("#FF00F0A8")            // Mint Green: all paid
            }
            rv.setTextViewText(R.id.wi_card_name, obj?.optString("name", "") ?: "")
            rv.setTextViewText(R.id.wi_card_status, obj?.optString("status", "") ?: "")
            rv.setTextColor(R.id.wi_card_status, statusColor)
            rv.setTextViewText(R.id.wi_card_billed, if (hidden) "•••" else (obj?.optString("billed", "₹0") ?: "₹0"))
            rv.setTextViewText(R.id.wi_card_unbilled, if (hidden) "•••" else (obj?.optString("unbilled", "₹0") ?: "₹0"))
            rv.setOnClickFillInIntent(R.id.wi_card_root, Intent())
            return rv
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 1
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}

/** Scrollable Account Group Snapshot Widget (configurable from More -> Home Screen Widgets) */
class LedgrAccountsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val groupTitle = prefs.getString("groupTitle", "Banks") ?: "Banks"
        val groupTotal = if (hidden) "••••" else (prefs.getString("groupTotal", "₹0") ?: "₹0")
        val count = loadPrefsArray(context, "groupAccountsJson").length()
        val header = if (count > 0) "${groupTitle.uppercase()} ($count)" else groupTitle.uppercase()

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_accounts)
            views.setTextViewText(R.id.wacc_title, header)
            views.setTextViewText(R.id.wacc_total, groupTotal)
            views.setRemoteAdapter(
                R.id.wacc_list,
                LedgrWidgetUpdater.serviceIntent(context, LedgrAccountsWidgetService::class.java, id),
            )
            views.setEmptyView(R.id.wacc_list, R.id.wacc_empty)
            views.setPendingIntentTemplate(
                R.id.wacc_list,
                LedgrWidgetUpdater.listTemplateIntent(context, "open_assets", 502),
            )
            views.setOnClickPendingIntent(R.id.wacc_root, LedgrWidgetUpdater.actionIntent(context, "open_assets", 501))
            mgr.updateAppWidget(id, views)
            mgr.notifyAppWidgetViewDataChanged(id, R.id.wacc_list)
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle?) {
        super.onAppWidgetOptionsChanged(context, mgr, id, newOptions)
        onUpdate(context, mgr, intArrayOf(id))
    }
}

class LedgrAccountsWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = AccountsFactory(applicationContext)

    private class AccountsFactory(private val context: Context) : RemoteViewsFactory {
        private var items = JSONArray()
        private var hidden = false

        override fun onCreate() = reload()
        override fun onDataSetChanged() = reload()
        override fun onDestroy() {}

        private fun reload() {
            val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
            hidden = prefs.getBoolean("hidden", false)
            items = loadPrefsArray(context, "groupAccountsJson")
        }

        override fun getCount(): Int = items.length()

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_item_account)
            val obj = items.optJSONObject(position)
            rv.setTextViewText(R.id.wi_acc_name, obj?.optString("name", "") ?: "")
            rv.setTextViewText(R.id.wi_acc_bal, if (hidden) "••••" else (obj?.optString("balance", "₹0") ?: "₹0"))
            rv.setOnClickFillInIntent(R.id.wi_acc_root, Intent())
            return rv
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 1
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}

/** 4×2 14-Day Green/Red Activity Bar Chart Widget (rendered via Bitmap) */
class LedgrChartWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val arr = loadPrefsArray(context, "chartDaysJson")

        val bitmap = renderBarsBitmap(arr, hidden)
        val startLbl = if (arr.length() > 0) arr.optJSONObject(0)?.optString("label", "") ?: "" else ""
        val endLbl = if (arr.length() > 0) arr.optJSONObject(arr.length() - 1)?.optString("label", "Today") ?: "Today" else "Today"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_chart)
            views.setImageViewBitmap(R.id.wchart_img, bitmap)
            views.setTextViewText(R.id.wchart_start, startLbl)
            views.setTextViewText(R.id.wchart_end, endLbl)
            views.setTextViewText(R.id.wchart_in, if (hidden) "••" else "● In")
            views.setTextViewText(R.id.wchart_out, if (hidden) "••" else "● Out")
            views.setOnClickPendingIntent(R.id.wchart_root, LedgrWidgetUpdater.actionIntent(context, "open_stats", 601))
            mgr.updateAppWidget(id, views)
        }
    }

    private fun renderBarsBitmap(arr: JSONArray, hidden: Boolean): Bitmap {
        val w = 640
        val h = 180
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)

        val baselinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#FF242430")
            strokeWidth = 2f
        }
        canvas.drawLine(0f, h - 10f, w.toFloat(), h - 10f, baselinePaint)

        if (hidden) {
            val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#FF7A7A8C")
                textSize = 28f
                textAlign = Paint.Align.CENTER
                isFakeBoldText = true
            }
            canvas.drawText("••••  Privacy Mode On  ••••", w / 2f, h / 2f + 10f, textPaint)
            return bmp
        }

        val count = arr.length().coerceAtLeast(1)
        var maxVal = 1.0
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            maxVal = max(maxVal, max(o.optDouble("in", 0.0), o.optDouble("out", 0.0)))
        }

        val inPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FF00F0A8") }
        val outPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FFFF5A72") }
        val zeroPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FF262634") }

        val slotW = w.toFloat() / count
        val usableH = (h - 24).toFloat()
        val barW = (slotW * 0.28f).coerceAtLeast(6f)
        val gap = 3f

        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val inc = o.optDouble("in", 0.0)
            val out = o.optDouble("out", 0.0)
            val cx = i * slotW + slotW / 2f
            val baseBottom = h - 12f

            if (inc <= 0.0 && out <= 0.0) {
                canvas.drawRoundRect(
                    RectF(cx - barW / 2f, baseBottom - 4f, cx + barW / 2f, baseBottom),
                    2f, 2f, zeroPaint,
                )
            } else {
                val incH = ((inc / maxVal) * usableH).toFloat()
                val outH = ((out / maxVal) * usableH).toFloat()
                if (inc > 0.0) {
                    val left = cx - barW - gap / 2f
                    canvas.drawRoundRect(
                        RectF(left, baseBottom - incH.coerceAtLeast(6f), left + barW, baseBottom),
                        4f, 4f, inPaint,
                    )
                }
                if (out > 0.0) {
                    val left = cx + gap / 2f
                    canvas.drawRoundRect(
                        RectF(left, baseBottom - outH.coerceAtLeast(6f), left + barW, baseBottom),
                        4f, 4f, outPaint,
                    )
                }
            }
        }
        return bmp
    }
}

/** Scrollable Spending Categories Widget */
class LedgrCategoriesWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val monthLabel = prefs.getString("monthLabel", "This Month") ?: "This Month"
        val count = loadPrefsArray(context, "topCategoriesJson").length()
        val header = if (count > 0) "CATEGORIES ($count)" else "TOP CATEGORIES"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_categories)
            views.setTextViewText(R.id.wcat_title, header)
            views.setTextViewText(R.id.wcat_month, monthLabel.uppercase())
            views.setRemoteAdapter(
                R.id.wcat_list,
                LedgrWidgetUpdater.serviceIntent(context, LedgrCategoriesWidgetService::class.java, id),
            )
            views.setEmptyView(R.id.wcat_list, R.id.wcat_empty)
            views.setPendingIntentTemplate(
                R.id.wcat_list,
                LedgrWidgetUpdater.listTemplateIntent(context, "open_stats", 702),
            )
            views.setOnClickPendingIntent(R.id.wcat_root, LedgrWidgetUpdater.actionIntent(context, "open_stats", 701))
            mgr.updateAppWidget(id, views)
            mgr.notifyAppWidgetViewDataChanged(id, R.id.wcat_list)
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle?) {
        super.onAppWidgetOptionsChanged(context, mgr, id, newOptions)
        onUpdate(context, mgr, intArrayOf(id))
    }
}

class LedgrCategoriesWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = CategoriesFactory(applicationContext)

    private class CategoriesFactory(private val context: Context) : RemoteViewsFactory {
        private var items = JSONArray()
        private var hidden = false

        override fun onCreate() = reload()
        override fun onDataSetChanged() = reload()
        override fun onDestroy() {}

        private fun reload() {
            val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
            hidden = prefs.getBoolean("hidden", false)
            items = loadPrefsArray(context, "topCategoriesJson")
        }

        override fun getCount(): Int = items.length()

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_item_category)
            val obj = items.optJSONObject(position)
            val pct = (obj?.optDouble("pct", 0.0) ?: 0.0) * 100.0
            val amt = obj?.optString("amount", "₹0") ?: "₹0"
            rv.setTextViewText(R.id.wi_cat_name, obj?.optString("name", "") ?: "")
            rv.setTextViewText(R.id.wi_cat_val, if (hidden) "••••" else "$amt · ${pct.toInt()}%")
            rv.setProgressBar(R.id.wi_cat_bar, 100, if (hidden) 0 else pct.toInt().coerceIn(0, 100), false)
            rv.setOnClickFillInIntent(R.id.wi_cat_root, Intent())
            return rv
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 1
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}

/** Scrollable Budgets Tracker Widget */
class LedgrBudgetsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val monthLabel = prefs.getString("monthLabel", "This Month") ?: "This Month"
        val count = loadPrefsArray(context, "budgetsJson").length()
        val header = if (count > 0) "BUDGETS ($count)" else "BUDGETS"

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_budgets)
            views.setTextViewText(R.id.wbud_title, header)
            views.setTextViewText(R.id.wbud_month, monthLabel.uppercase())
            views.setRemoteAdapter(
                R.id.wbud_list,
                LedgrWidgetUpdater.serviceIntent(context, LedgrBudgetsWidgetService::class.java, id),
            )
            views.setEmptyView(R.id.wbud_list, R.id.wbud_empty)
            views.setPendingIntentTemplate(
                R.id.wbud_list,
                LedgrWidgetUpdater.listTemplateIntent(context, "open_stats", 802),
            )
            views.setOnClickPendingIntent(R.id.wbud_root, LedgrWidgetUpdater.actionIntent(context, "open_stats", 801))
            mgr.updateAppWidget(id, views)
            mgr.notifyAppWidgetViewDataChanged(id, R.id.wbud_list)
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle?) {
        super.onAppWidgetOptionsChanged(context, mgr, id, newOptions)
        onUpdate(context, mgr, intArrayOf(id))
    }
}

class LedgrBudgetsWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = BudgetsFactory(applicationContext)

    private class BudgetsFactory(private val context: Context) : RemoteViewsFactory {
        private var items = JSONArray()
        private var hidden = false

        override fun onCreate() = reload()
        override fun onDataSetChanged() = reload()
        override fun onDestroy() {}

        private fun reload() {
            val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
            hidden = prefs.getBoolean("hidden", false)
            items = loadPrefsArray(context, "budgetsJson")
        }

        override fun getCount(): Int = items.length()

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_item_budget)
            val obj = items.optJSONObject(position)
            val pct = (obj?.optDouble("pct", 0.0) ?: 0.0) * 100.0
            val exceeded = obj?.optBoolean("exceeded", false) ?: false
            val warn = obj?.optBoolean("warn", false) ?: false
            val spent = obj?.optString("spent", "₹0") ?: "₹0"
            val limit = obj?.optString("limit", "₹0") ?: "₹0"
            val col = when {
                hidden -> Color.parseColor("#FF9C9CAD")
                exceeded -> Color.parseColor("#FFFF5A72")
                warn -> Color.parseColor("#FFFFB547")
                else -> Color.parseColor("#FF00F0A8")
            }
            rv.setTextViewText(R.id.wi_bud_name, obj?.optString("label", "") ?: "")
            rv.setTextViewText(R.id.wi_bud_val, if (hidden) "••••" else "$spent / $limit (${pct.toInt()}%)")
            rv.setTextColor(R.id.wi_bud_val, col)
            rv.setProgressBar(R.id.wi_bud_bar, 100, if (hidden) 0 else pct.toInt().coerceIn(0, 100), false)
            rv.setOnClickFillInIntent(R.id.wi_bud_root, Intent())
            return rv
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 1
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}

/** 4×2 30-Day Net Worth Trend Sparkline Widget (rendered via Canvas Bitmap) */
class LedgrNetWorthSparkWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val nwText = if (hidden) "••••" else (prefs.getString("netWorth", "₹0") ?: "₹0")
        val deltaText = if (hidden) "Privacy" else (prefs.getString("nwDeltaText", "Today") ?: "Today")
        val raw = prefs.getString("nwSparkJson", "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
        val bmp = renderSparkBitmap(arr, hidden)

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_nw_spark)
            views.setTextViewText(R.id.wnw_value, nwText)
            views.setTextViewText(R.id.wnw_delta, deltaText)
            val isNeg = deltaText.startsWith("-")
            views.setTextColor(
                R.id.wnw_delta,
                if (hidden) Color.parseColor("#FF9C9CAD")
                else if (isNeg) Color.parseColor("#FFFF5A72")
                else Color.parseColor("#FF00F0A8"),
            )
            views.setImageViewBitmap(R.id.wnw_img, bmp)
            views.setOnClickPendingIntent(R.id.wnw_root, LedgrWidgetUpdater.actionIntent(context, "open_insights", 901))
            mgr.updateAppWidget(id, views)
        }
    }

    private fun renderSparkBitmap(arr: JSONArray, hidden: Boolean): Bitmap {
        val w = 640
        val h = 180
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        if (hidden || arr.length() < 2) {
            val tp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#FF7A7A8C")
                textSize = 26f
                textAlign = Paint.Align.CENTER
                isFakeBoldText = true
            }
            canvas.drawText(if (hidden) "•••• Privacy Mode ••••" else "Add more entries to plot", w / 2f, h / 2f + 8f, tp)
            return bmp
        }
        val pts = DoubleArray(arr.length()) { arr.optDouble(it, 0.0) }
        val minV = pts.minOrNull() ?: 0.0
        val maxV = pts.maxOrNull() ?: 1.0
        val span = max(1.0, maxV - minV) * 1.15
        val path = android.graphics.Path()
        val fill = android.graphics.Path()
        for (i in pts.indices) {
            val x = (i.toFloat() / (pts.size - 1)) * (w - 16f) + 8f
            val y = h - 14f - (((pts[i] - (minV - span * 0.05)) / span) * (h - 28f)).toFloat()
            if (i == 0) {
                path.moveTo(x, y)
                fill.moveTo(x, h - 8f)
                fill.lineTo(x, y)
            } else {
                path.lineTo(x, y)
                fill.lineTo(x, y)
            }
        }
        fill.lineTo(w - 8f, h - 8f)
        fill.close()
        val trendUp = pts.last() >= pts.first()
        val strokeCol = if (trendUp) Color.parseColor("#FF00F0A8") else Color.parseColor("#FFFF5A72")
        val fillCol = if (trendUp) Color.parseColor("#3300F0A8") else Color.parseColor("#33FF5A72")
        canvas.drawPath(fill, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = fillCol })
        canvas.drawPath(
            path,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = strokeCol
                style = Paint.Style.STROKE
                strokeWidth = 5f
                strokeCap = Paint.Cap.ROUND
            },
        )
        return bmp
    }
}

/** 4×1 Budget Pace Strip Widget */
class LedgrBudgetPaceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val title = prefs.getString("paceTitle", "BUDGET PACE") ?: "BUDGET PACE"
        val badge = if (hidden) "Hidden" else (prefs.getString("paceBadge", "On track") ?: "On track")
        val pct = if (hidden) 0 else (prefs.getFloat("pacePct", 0f) * 100f).toInt().coerceIn(0, 100)
        val status = prefs.getString("paceStatus", "on_track") ?: "on_track"
        val col = when {
            hidden -> Color.parseColor("#FF9C9CAD")
            status == "over_budget" -> Color.parseColor("#FFFF5A72")
            status == "fast" -> Color.parseColor("#FFFFB547")
            else -> Color.parseColor("#FF00F0A8")
        }

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_budget_pace)
            views.setTextViewText(R.id.wpace_title, title)
            views.setTextViewText(R.id.wpace_badge, badge)
            views.setTextColor(R.id.wpace_badge, col)
            views.setProgressBar(R.id.wpace_bar, 100, pct, false)
            views.setOnClickPendingIntent(R.id.wpace_root, LedgrWidgetUpdater.actionIntent(context, "open_insights", 902))
            mgr.updateAppWidget(id, views)
        }
    }
}

/** 4×1 7-Day No-Spend Streak Dots Widget */
class LedgrStreakWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val hidden = prefs.getBoolean("hidden", false)
        val streakDays = prefs.getInt("streakDays", 0)
        val raw = prefs.getString("streakLevelsJson", "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
        val bmp = renderDotsBitmap(arr, hidden)

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_streak)
            views.setTextViewText(R.id.wstr_label, if (hidden) "•••" else "${streakDays}d no-spend")
            views.setImageViewBitmap(R.id.wstr_dots, bmp)
            views.setOnClickPendingIntent(R.id.wstr_root, LedgrWidgetUpdater.actionIntent(context, "open_insights", 903))
            mgr.updateAppWidget(id, views)
        }
    }

    private fun renderDotsBitmap(arr: JSONArray, hidden: Boolean): Bitmap {
        val w = 320
        val h = 64
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val count = 7
        val slot = w.toFloat() / count
        for (i in 0 until count) {
            val lvl = if (hidden) -1 else arr.optInt(i, 0)
            val col = when (lvl) {
                -1 -> Color.parseColor("#FF4A4A5A")
                0 -> Color.parseColor("#FF00F0A8") // no-spend green!
                1 -> Color.parseColor("#FF8374FF")
                2 -> Color.parseColor("#FFFFB547")
                else -> Color.parseColor("#FFFF5A72")
            }
            val cx = slot * i + slot / 2f
            canvas.drawCircle(cx, h / 2f, 15f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = col })
        }
        return bmp
    }
}
