import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

/// Bridges live Ledgr data to all native Android Home Screen Widgets:
/// Balance, Quick Add, Compact Pill, Credit Cards, Account Group, 14d Chart, Categories,
/// Budgets, Net Worth Sparkline, Budget Pace, Streak & Quick-Tap Log.
/// All numeric fields respect the global Privacy Mode (`hidden`) flag.
class WidgetSyncService {
  WidgetSyncService._();
  static const _channel = MethodChannel('app.ledgr/widgets');

  static Future<void> syncSummary({
    required String netWorth,
    required String monthIncome,
    required String monthExpense,
    required String todayExpense,
    required double budgetPct,
    required String monthLabel,
    required bool hidden,
    String cardsTotalBilled = '₹0',
    String cardsTotalUnbilled = '₹0',
    List<Map<String, Object?>> cards = const [],
    String groupTitle = 'Banks',
    String groupTotal = '₹0',
    List<Map<String, Object?>> groupAccounts = const [],
    List<Map<String, Object?>> chartDays = const [],
    List<Map<String, Object?>> topCategories = const [],
    List<Map<String, Object?>> budgetItems = const [],
    List<double> nwSpark30d = const [],
    String nwDeltaText = '',
    String paceTitle = 'BUDGET PACE',
    String paceBadge = 'On track',
    double pacePct = 0.0,
    String paceStatus = 'ok',
    List<int> streakLevels = const [],
    int streakDays = 0,
    List<Map<String, Object?>> quickTemplates = const [],
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updateWidgetData', {
        'netWorth': netWorth,
        'monthIncome': monthIncome,
        'monthExpense': monthExpense,
        'todayExpense': todayExpense,
        'budgetPct': budgetPct.clamp(0.0, 1.0),
        'monthLabel': monthLabel,
        'hidden': hidden,
        'cardsTotalBilled': cardsTotalBilled,
        'cardsTotalUnbilled': cardsTotalUnbilled,
        'cardsJson': jsonEncode(cards),
        'groupTitle': groupTitle,
        'groupTotal': groupTotal,
        'groupAccountsJson': jsonEncode(groupAccounts),
        'chartDaysJson': jsonEncode(chartDays),
        'topCategoriesJson': jsonEncode(topCategories),
        'budgetsJson': jsonEncode(budgetItems),
        'nwSparkJson': jsonEncode(nwSpark30d),
        'nwDeltaText': nwDeltaText,
        'paceTitle': paceTitle,
        'paceBadge': paceBadge,
        'pacePct': pacePct.clamp(0.0, 1.0),
        'paceStatus': paceStatus,
        'streakLevelsJson': jsonEncode(streakLevels),
        'streakDays': streakDays,
        'quickTemplatesJson': jsonEncode(quickTemplates),
      });
    } catch (_) {
      // Safe no-op in tests or unsupported platforms.
    }
  }

  /// Returns and clears any pending deep-link action launched from a widget or notification tap.
  static Future<String?> consumeLaunchAction() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }

  static void listenActions(void Function(String action) onAction) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetAction' && call.arguments is String) {
        onAction(call.arguments as String);
      }
    });
  }
}
