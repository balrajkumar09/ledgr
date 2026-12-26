package app.ledgr.ledgr

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val widgetChannelName = "app.ledgr/widgets"
    private var widgetChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null
    private var screenOffFlag = false
    private var screenReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingWidgetAction = intent?.getStringExtra("ledgr_action")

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
    }

    override fun onDestroy() {
        screenReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        screenReceiver = null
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
