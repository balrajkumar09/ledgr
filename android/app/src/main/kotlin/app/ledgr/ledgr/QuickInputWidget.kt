package app.ledgr.ledgr

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.ImageButton
import android.widget.RemoteViews
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray

/**
 * Durable queue storing raw texts captured from the home-screen Quick Parse Box widget.
 * Drained through Flutter's exact `parseTextWithActiveMode` pipeline (supporting both
 * deterministic Regex + history and Local AI Gemini Nano) straight into Pending Drafts.
 */
object QuickInputQueue {
    const val PREF_KEY = "pendingQuickInputQueue"
    const val ACTION_QUICK_INPUT_SUBMITTED = "app.ledgr.ledgr.ACTION_QUICK_INPUT_SUBMITTED"

    @Synchronized
    fun enqueue(context: Context, rawText: String) {
        val clean = rawText.trim()
        if (clean.isEmpty()) return
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString(PREF_KEY, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(clean)
        prefs.edit().putString(PREF_KEY, arr.toString()).commit()
    }

    @Synchronized
    fun drain(context: Context): List<String> {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(PREF_KEY, "[]") ?: "[]"
        val out = mutableListOf<String>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val s = arr.optString(i, "").trim()
                if (s.isNotEmpty()) out.add(s)
            }
        } catch (_: Exception) {}
        if (raw != "[]") {
            prefs.edit().putString(PREF_KEY, "[]").commit()
        }
        return out
    }

    fun count(context: Context): Int {
        val prefs = context.getSharedPreferences(LedgrWidgetPrefs.NAME, Context.MODE_PRIVATE)
        return try {
            JSONArray(prefs.getString(PREF_KEY, "[]") ?: "[]").length()
        } catch (_: Exception) {
            0
        }
    }
}

/**
 * 4×1 interactive home-screen text-box widget.
 * Because Android AppWidgets (`RemoteViews`) cannot embed a live `EditText`, tapping the
 * input pill or Send icon opens [QuickInputActivity], a lightweight translucent overlay
 * floating directly over your home screen with keyboard auto-focused and Send enabled.
 */
class LedgrQuickInputWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val queued = QuickInputQueue.count(context)
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_input)
            if (queued > 0) {
                views.setViewVisibility(R.id.wqin_badge, View.VISIBLE)
                views.setTextViewText(R.id.wqin_badge, if (queued == 1) "1 queued" else "$queued queued")
            } else {
                views.setViewVisibility(R.id.wqin_badge, View.GONE)
            }

            val launchIntent = Intent(context, QuickInputActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getActivity(context, 4100 + id, launchIntent, flags)
            views.setOnClickPendingIntent(R.id.wqin_root, pi)
            views.setOnClickPendingIntent(R.id.wqin_input_box, pi)
            views.setOnClickPendingIntent(R.id.wqin_send_btn, pi)
            mgr.updateAppWidget(id, views)
        }
    }
}

/**
 * Lightweight translucent overlay Activity floating over the home screen wallpaper so the
 * user can type `"chai 40 hdfc bank"` and tap Send (or press keyboard Send) without ever
 * leaving the home screen or booting the full Ledgr UI.
 */
class QuickInputActivity : Activity() {
    private var submitted = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setSoftInputMode(
            WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE or
                WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE,
        )
        setContentView(R.layout.activity_quick_input)

        val backdrop = findViewById<View>(R.id.qi_backdrop)
        val cancelBtn = findViewById<TextView>(R.id.qi_cancel)
        val edit = findViewById<EditText>(R.id.qi_edit_text)
        val sendBtn = findViewById<ImageButton>(R.id.qi_send_btn)

        backdrop.setOnClickListener { finishSmooth() }
        cancelBtn.setOnClickListener { finishSmooth() }
        sendBtn.setOnClickListener { submit(edit.text?.toString() ?: "") }

        edit.setOnEditorActionListener { _, actionId, event ->
            val isSend = actionId == EditorInfo.IME_ACTION_SEND ||
                actionId == EditorInfo.IME_ACTION_DONE ||
                actionId == EditorInfo.IME_ACTION_GO ||
                (event != null && event.keyCode == KeyEvent.KEYCODE_ENTER && event.action == KeyEvent.ACTION_DOWN)
            if (isSend) {
                submit(edit.text?.toString() ?: "")
                true
            } else {
                false
            }
        }

        edit.requestFocus()
        edit.postDelayed({
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.showSoftInput(edit, InputMethodManager.SHOW_IMPLICIT)
        }, 80)
    }

    private fun submit(raw: String) {
        if (submitted) return
        val clean = raw.trim()
        if (clean.isEmpty()) {
            Toast.makeText(this, "Type a transaction first, e.g. chai 40 hdfc bank", Toast.LENGTH_SHORT).show()
            return
        }
        submitted = true
        QuickInputQueue.enqueue(applicationContext, clean)
        LedgrWidgetUpdater.updateAll(applicationContext)

        // Notify live MainActivity if running so Dart parses immediately into the bell icon drafts!
        val notifyIntent = Intent(QuickInputQueue.ACTION_QUICK_INPUT_SUBMITTED).apply {
            setPackage(packageName)
        }
        applicationContext.sendBroadcast(notifyIntent)

        Toast.makeText(this, "Added to Ledgr drafts — check the bell icon", Toast.LENGTH_SHORT).show()
        finishSmooth()
    }

    private fun finishSmooth() {
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        currentFocus?.let { imm?.hideSoftInputFromWindow(it.windowToken, 0) }
        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }
}
