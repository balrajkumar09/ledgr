import 'dart:async';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/draft_models.dart';
import '../models/investment_models.dart';
import '../models/loan_models.dart';
import '../models/models.dart';
import '../models/purchase_emi_models.dart';
import '../services/biometric_service.dart';
import '../services/category_migration.dart';
import '../services/database_service.dart';
import '../services/formatters.dart';
import '../services/insights_engine.dart';
import '../services/ledgr_full_excel_service.dart';
import '../services/loan_engine.dart';
import '../services/money_manager_excel_service.dart';
import '../services/money_manager_sqlite_service.dart';
import '../services/purchase_emi_engine.dart';
import '../services/reminder_service.dart';
import '../services/smart_tx_parser.dart';
import '../services/widget_sync_service.dart';

class AppController extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  SharedPreferences? _prefs;

  bool isInitialized = false;
  bool isLocked = false;
  /// Temporarily skips auto-lock when launching system pickers / share sheet.
  bool suppressNextAutoLock = false;

  // Settings
  AppThemeChoice themeChoice = AppThemeChoice.obsidian;
  AppThemeChoice defaultDarkTheme = AppThemeChoice.obsidian;
  AppThemeChoice defaultLightTheme = AppThemeChoice.alabaster;
  bool liquidGlassEnabled = true;
  DesignSystemStyle designStyle = DesignSystemStyle.classic;
  String monoAccentHex = '#4B679A';
  MonoCorners monoCorners = MonoCorners.soft;
  bool monoShowCover = true;
  AtelierMeshIntensity atelierMeshIntensity = AtelierMeshIntensity.subtle;
  bool showNetWorthCard = true;
  SwipeMode swipeMode = SwipeMode.monthSwitch;
  String primaryCurrency = 'INR';
  bool indianGrouping = true;
  int monthStartDay = 1;
  MonthStartMode monthStartMode = MonthStartMode.fixedDay;
  bool hideBalances = false;
  bool hapticsEnabled = true;
  bool showSampleBanner = true;
  bool biometricEnabled = false;
  bool twoColumnAccountPicker = true;
  bool twoColumnCategoryPicker = true;
  bool txHeaderExpanded = true;
  bool txBarShowIncome = true;
  bool txBarShowExpense = true;

  // Home screen banner visibility toggles (all ON by default, synced in Full Backup/Restore)
  bool showBannerBudgetAlerts = true;
  bool showBannerLowBalance = true;
  bool showBannerUrgentCards = true;
  bool showBannerUpcomingLoan = true;
  bool showBannerOngoingEmis = true;
  bool showBannerUpcomingSips = true;
  bool showBannerInsufficientSip = true;

  // Daily reminder notification settings (default off, 21:30)
  bool reminderEnabled = false;
  int reminderHour = 21;
  int reminderMinute = 30;

  // Persistent quick-parse notification with inline text reply (default off)
  bool quickParseNotifEnabled = false;

  // On-device Local AI mode (Gemini Nano via AICore; off by default -> regex/OCR mode)
  bool localAiEnabled = false;

  // Locally cached unsaved voice / OCR drafts (NEVER included in backups)
  List<PendingDraft> pendingDrafts = [];

  // Live filter applied to Transactions tab list
  TxFilter activeListFilter = const TxFilter();

  // Collapsed section keys in Assets tab
  Set<String> collapsedAccountGroups = {};

  // Incrementing ticks used when tapping an active bottom tab to jump back to Today / focus Search
  int transResetTick = 0;
  int statsResetTick = 0;
  int searchFocusTick = 0;

  // Custom account types & section order
  List<CustomAccountGroup> customAccountGroups = [];
  List<String> accountGroupOrder = AccountGroup.values.map((g) => g.name).toList();

  // Custom currencies / reward points (e.g. PTS @ 0.25 INR = 4 pts per ₹1)
  List<CustomCurrency> customCurrencies = [];

  // Optional sidecar metadata for built-in Loan accounts (floating rate history, EMI, alerts)
  Map<String, LoanMeta> loanMetaMap = {};

  // Optional sidecar plans for Purchase EMIs on cards/accounts (with linked txn IDs)
  List<PurchaseEmiPlan> purchaseEmiPlans = [];

  // Optional sidecar metadata & synced SIP plans for Investments accounts
  Map<String, InvestmentMeta> investmentMetaMap = {};
  List<InvestmentSipPlan> investmentSipPlans = [];

  // Remembered last-used AddTx defaults & Copy dialog selection
  TxnType lastTxType = TxnType.expense;
  String? lastTxAccountId;
  String? lastTxCategoryId;
  String? lastTxSubcategory;
  String lastCopyDateChoice = 'today';

  // Active sub-tab trackers for bottom-tab tap & Android Back gesture reset
  int transSubTabIdx = 0; // 0 = Daily
  int statsSubTabIdx = 0; // 0 = Expense

  // Account group showcased in the Account Group Home Screen Widget
  String widgetAccountGroupKey = AccountGroup.bank.name;

  // Global validity window (days) for Bank/Wallet balance verification (default 6; day 7 shows pill).
  int defaultVerifyValidDays = 6;

  // User-managed tags registry (persisted alongside tags on Txn.tag so unused tags remain available).
  List<String> managedTags = [];

  // Insights customisations (isolated from other tabs)
  Set<String> fixedCategoryIds = {};
  bool autoMarkRecurringFixed = true;
  int savingsTargetPct = 20;
  int cardUtilWarnPct = 30;
  int cardUtilHighPct = 70;
  int insightsTopN = 6;
  bool insightsIncludeFeesInSankey = true;

  // Global 30-second delete undo state
  PendingUndo? pendingUndo;
  Timer? _undoTimer;
  int _undoTokenCounter = 0;

  // Data
  List<Account> accounts = [];
  List<Category> categories = [];
  List<Txn> transactions = [];
  List<Budget> budgets = [];
  List<RecurringRule> recurringRules = [];
  List<Bookmark> bookmarks = [];
  List<QuickNote> quickNotes = [];

  DateTime selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  Map<String, Account> get accountMap => {for (final a in accounts) a.id: a};
  Map<String, Category> get categoryMap => {for (final c in categories) c.id: c};

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _loadSettings();
    await reloadAll();
    await processDueRecurring();
    isLocked = biometricEnabled;
    isInitialized = true;
    notifyListeners();
  }

  void _loadSettings() {
    final p = _prefs;
    if (p == null) return;
    final themeStr = p.getString('theme') ?? 'obsidian';
    themeChoice = AppThemeChoice.values.firstWhere(
      (e) => e.name == themeStr,
      orElse: () => AppThemeChoice.obsidian,
    );
    final defDarkStr = p.getString('default_dark_theme') ?? 'obsidian';
    defaultDarkTheme = AppThemeChoice.values.firstWhere(
      (e) => e.name == defDarkStr && e.isDarkChoice,
      orElse: () => AppThemeChoice.obsidian,
    );
    final defLightStr = p.getString('default_light_theme') ?? 'alabaster';
    defaultLightTheme = AppThemeChoice.values.firstWhere(
      (e) => e.name == defLightStr && e.isLightChoice,
      orElse: () => AppThemeChoice.alabaster,
    );
    liquidGlassEnabled = p.getBool('liquid_glass_enabled') ?? true;
    final dsStr = p.getString('design_style') ?? 'classic';
    designStyle = DesignSystemStyle.values.firstWhere(
      (e) => e.name == dsStr,
      orElse: () => DesignSystemStyle.classic,
    );
    monoAccentHex = p.getString('mono_accent_hex') ?? '#4B679A';
    final mcStr = p.getString('mono_corners') ?? 'soft';
    monoCorners = MonoCorners.values.firstWhere(
      (e) => e.name == mcStr,
      orElse: () => MonoCorners.soft,
    );
    monoShowCover = p.getBool('mono_show_cover') ?? true;
    final amStr = p.getString('atelier_mesh_intensity') ?? 'subtle';
    atelierMeshIntensity = AtelierMeshIntensity.values.firstWhere(
      (e) => e.name == amStr,
      orElse: () => AtelierMeshIntensity.subtle,
    );
    showNetWorthCard = p.getBool('show_net_worth_card') ?? true;
    final swipeStr = p.getString('swipe_mode') ?? 'monthSwitch';
    swipeMode = SwipeMode.values.firstWhere(
      (e) => e.name == swipeStr,
      orElse: () => SwipeMode.monthSwitch,
    );
    primaryCurrency = p.getString('currency') ?? 'INR';
    indianGrouping = p.getBool('indian_grouping') ?? true;
    monthStartDay = p.getInt('month_start_day') ?? 1;
    monthStartMode = MonthStartModeMeta.fromName(p.getString('month_start_mode'));
    selectedMonth = financialMonthForDate(DateTime.now(), monthStartDay, mode: monthStartMode);
    hideBalances = p.getBool('hide_balances') ?? false;
    hapticsEnabled = p.getBool('haptics') ?? true;
    showSampleBanner = p.getBool('show_sample_banner') ?? true;
    biometricEnabled = p.getBool('biometric_enabled') ?? false;
    twoColumnAccountPicker = p.getBool('two_col_acc_picker') ?? true;
    twoColumnCategoryPicker = p.getBool('two_col_cat_picker') ?? true;
    txHeaderExpanded = p.getBool('tx_header_expanded') ?? true;
    txBarShowIncome = p.getBool('tx_bar_show_income') ?? true;
    txBarShowExpense = p.getBool('tx_bar_show_expense') ?? true;
    widgetAccountGroupKey = p.getString('widget_account_group_key') ?? AccountGroup.bank.name;
    defaultVerifyValidDays = (p.getInt('default_verify_valid_days') ?? 6).clamp(1, 365);
    collapsedAccountGroups = (p.getStringList('collapsed_account_groups') ?? const []).toSet();
    managedTags = List<String>.from(p.getStringList('managed_tags') ?? const []);
    fixedCategoryIds = (p.getStringList('fixed_category_ids') ?? const []).toSet();
    autoMarkRecurringFixed = p.getBool('auto_mark_recurring_fixed') ?? true;
    savingsTargetPct = (p.getInt('savings_target_pct') ?? 20).clamp(5, 80);
    cardUtilWarnPct = (p.getInt('card_util_warn_pct') ?? 30).clamp(10, 80);
    cardUtilHighPct = (p.getInt('card_util_high_pct') ?? 70).clamp(cardUtilWarnPct + 5, 95);
    insightsTopN = (p.getInt('insights_top_n') ?? 6).clamp(4, 12);
    insightsIncludeFeesInSankey = p.getBool('insights_sankey_fees') ?? true;

    final customRaw = p.getString('custom_account_groups');
    if (customRaw != null && customRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(customRaw) as List;
        customAccountGroups = decoded
            .map((e) => CustomAccountGroup.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        customAccountGroups = [];
      }
    }

    final orderRaw = p.getStringList('account_group_order');
    if (orderRaw != null && orderRaw.isNotEmpty) {
      accountGroupOrder = List<String>.from(orderRaw);
    }
    _ensureGroupOrderComplete();

    final currRaw = p.getString('custom_currencies');
    if (currRaw != null && currRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(currRaw) as List;
        customCurrencies = decoded
            .map((e) => CustomCurrency.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        customCurrencies = [];
      }
    }

    final loanRaw = p.getString('loan_meta_map');
    if (loanRaw != null && loanRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(loanRaw) as Map<String, dynamic>;
        loanMetaMap = decoded.map((k, v) => MapEntry(
              k,
              LoanMeta.fromJson(Map<String, dynamic>.from(v as Map)),
            ));
      } catch (_) {
        loanMetaMap = {};
      }
    }

    final purchaseEmiRaw = p.getString('purchase_emi_plans');
    if (purchaseEmiRaw != null && purchaseEmiRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(purchaseEmiRaw) as List<dynamic>;
        purchaseEmiPlans = decoded
            .whereType<Map>()
            .map((m) => PurchaseEmiPlan.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      } catch (_) {
        purchaseEmiPlans = [];
      }
    }

    final invMetaRaw = p.getString('investment_meta_map');
    if (invMetaRaw != null && invMetaRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(invMetaRaw) as Map<String, dynamic>;
        investmentMetaMap = decoded.map((k, v) => MapEntry(
              k,
              InvestmentMeta.fromJson(Map<String, dynamic>.from(v as Map)),
            ));
      } catch (_) {
        investmentMetaMap = {};
      }
    }

    final invSipRaw = p.getString('investment_sip_plans');
    if (invSipRaw != null && invSipRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(invSipRaw) as List<dynamic>;
        investmentSipPlans = decoded
            .whereType<Map>()
            .map((m) => InvestmentSipPlan.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      } catch (_) {
        investmentSipPlans = [];
      }
    }

    final lastTypeStr = p.getString('last_tx_type');
    if (lastTypeStr != null) {
      lastTxType = TxnType.values.firstWhere(
        (t) => t.name == lastTypeStr,
        orElse: () => TxnType.expense,
      );
    }
    lastTxAccountId = p.getString('last_tx_account_id');
    lastTxCategoryId = p.getString('last_tx_category_id');
    lastTxSubcategory = p.getString('last_tx_subcategory');
    lastCopyDateChoice = p.getString('last_copy_date_choice') ?? 'today';

    showBannerBudgetAlerts = p.getBool('banner_budget_alerts') ?? true;
    showBannerLowBalance = p.getBool('banner_low_balance') ?? true;
    showBannerUrgentCards = p.getBool('banner_urgent_cards') ?? true;
    showBannerUpcomingLoan = p.getBool('banner_upcoming_loan') ?? true;
    showBannerOngoingEmis = p.getBool('banner_ongoing_emis') ?? true;
    showBannerUpcomingSips = p.getBool('banner_upcoming_sips') ?? true;
    showBannerInsufficientSip = p.getBool('banner_insufficient_sip') ?? true;

    reminderEnabled = p.getBool('reminder_enabled') ?? false;
    reminderHour = (p.getInt('reminder_hour') ?? 21).clamp(0, 23);
    reminderMinute = (p.getInt('reminder_minute') ?? 30).clamp(0, 59);
    quickParseNotifEnabled = p.getBool('quick_parse_notif_enabled') ?? false;
    localAiEnabled = p.getBool('local_ai_enabled') ?? false;

    final draftsRaw = p.getString('pending_drafts');
    if (draftsRaw != null && draftsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(draftsRaw) as List<dynamic>;
        pendingDrafts = decoded
            .whereType<Map>()
            .map((m) => PendingDraft.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      } catch (_) {
        pendingDrafts = [];
      }
    } else {
      pendingDrafts = [];
    }
  }

  void _ensureGroupOrderComplete() {
    final allKeys = <String>[
      ...AccountGroup.values.map((g) => g.name),
      ...customAccountGroups.map((c) => c.storageKey),
    ];
    for (final k in allKeys) {
      if (!accountGroupOrder.contains(k)) accountGroupOrder.add(k);
    }
    accountGroupOrder.removeWhere((k) => !allKeys.contains(k));
  }

  Future<void> reloadAll() async {
    accounts = await _db.loadAccounts();
    categories = await _db.loadCategories();
    transactions = await _db.loadTransactions();
    budgets = await _db.loadBudgets();
    recurringRules = await _db.loadRecurringRules();
    bookmarks = await _db.loadBookmarks();
    quickNotes = await _db.loadQuickNotes();
    notifyListeners();
    _syncWidgets();
  }

  // ---- HOME SCREEN WIDGET SYNC ----
  Future<void> _syncWidgets() async {
    final now = DateTime.now();
    final fm = financialMonthForDate(now, monthStartDay, mode: monthStartMode);
    final (ws, we) = cycleWindow(fm.year, fm.month);
    final mTxns = transactionsInRange(ws, we);
    final mTot = totalsFor(mTxns);
    final todaySpend = transactions
        .where((t) => t.type == TxnType.expense && isSameDay(t.date, now))
        .fold<double>(0, (s, t) => s + t.amount);
    final globalBudget = budgets.where((b) => b.categoryId == null).firstOrNull;
    final budgetPct = (globalBudget != null && globalBudget.limitAmount > 0)
        ? (mTot.expense / globalBudget.limitAmount).clamp(0.0, 1.0)
        : 0.0;

    // 1. Credit Cards widget payload (separate Billed & Unbilled totals + status pills)
    final cardList = activeAccounts
        .where((a) => a.group == AccountGroup.creditCard && a.customGroupKey == null)
        .toList();
    double sumBilled = 0;
    double sumUnbilled = 0;
    final cardsPayload = <Map<String, Object?>>[];
    for (final c in cardList) {
      final sp = cardSplit(c);
      final st = creditCardStatusInfo(card: c, split: sp);
      sumBilled += sp.billed;
      sumUnbilled += sp.unbilled;
      cardsPayload.add({
        'name': c.name,
        'billed': fmt(sp.billed),
        'unbilled': fmt(sp.unbilled),
        'status': st.pillText,
        'isPaid': st.isPaid,
        'isOverdue': st.isOverdue,
        'showBillCountdown': st.showBillCountdown,
      });
    }

    // 2. Account Group widget payload (all accounts for scrollable ListView)
    final groupAccs = activeAccounts.where((a) => a.groupKey == widgetAccountGroupKey).toList();
    final grpTotal = groupAccs.fold<double>(0, (s, a) => s + a.balance);
    final grpPayload = groupAccs.map((a) => <String, Object?>{
          'name': a.name,
          'balance': fmt(a.balance),
        }).toList();

    // 3. Last 14 days sparkbar chart payload
    final bars14 = dailyBarsForWindow(endDate: now, days: 14);
    final chartPayload = bars14
        .map((d) => <String, Object?>{
              'label': d.label,
              'in': hideBalances ? 0.0 : d.income,
              'out': hideBalances ? 0.0 : d.expense,
            })
        .toList();

    // 4. All spending categories payload (current month, sorted highest first)
    final catMapTotals = categoryTotals(mTxns, TxnType.expense);
    final sortedCats = catMapTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final totalExp = sortedCats.fold<double>(0, (s, e) => s + e.value);
    final catPayload = sortedCats.map((e) {
      final cat = categoryMap[e.key];
      final pct = totalExp > 0 ? (e.value / totalExp) : 0.0;
      return <String, Object?>{
        'name': cat?.name ?? 'Other',
        'amount': fmt(e.value),
        'pct': pct,
        'color': cat?.colorValue ?? 0xFF8374FF,
      };
    }).toList();

    // 5. All budgets widget payload (sorted most urgent first)
    final budgetSorted = List<Budget>.from(budgets)
      ..sort((a, b) {
        final pa = a.limitAmount > 0 ? budgetSpent(a) / a.limitAmount : 0.0;
        final pb = b.limitAmount > 0 ? budgetSpent(b) / b.limitAmount : 0.0;
        return pb.compareTo(pa);
      });
    final budgetPayload = budgetSorted.map((b) {
      final spent = budgetSpent(b);
      final pct = b.limitAmount > 0 ? spent / b.limitAmount : 0.0;
      final cName = b.categoryId != null ? (categoryMap[b.categoryId!]?.name ?? 'Category') : 'Overall';
      final lbl = b.subcategory != null ? '$cName · ${b.subcategory}' : cName;
      return <String, Object?>{
        'label': lbl,
        'spent': fmt(spent),
        'limit': fmt(b.limitAmount),
        'pct': pct,
        'exceeded': spent > b.limitAmount,
        'warn': spent >= b.limitAmount * b.alertThreshold && spent <= b.limitAmount,
      };
    }).toList();

    // 6. Net worth 30d sparkline, budget pace & 7-day streak for opt-in Insights widgets
    final nwSpark = InsightsEngine.computeNetWorthSparkline30d(
      accounts: accounts,
      customGroups: customAccountGroups,
      transactions: transactions,
      nowOverride: now,
    );
    final nwDelta = nwSpark.length >= 2 ? (nwSpark.last - nwSpark.first) : 0.0;
    final nwDeltaText = nwDelta >= 0 ? '+${fmt(nwDelta)} (30d)' : '${fmt(nwDelta)} (30d)';

    final paceLimit = globalBudget?.limitAmount ?? budgets.fold<double>(0, (s, b) => s + b.limitAmount);
    final paceData = InsightsEngine.computeSpendingPace(
      cycleTxns: mTxns,
      windowStart: ws,
      windowEnd: we,
      budgetLimit: paceLimit,
      nowOverride: now,
    );
    final paceBadge = switch (paceData.status) {
      'over_budget' => 'Over budget',
      'fast' => 'Above pace',
      _ => 'On track',
    };
    final streak7 = InsightsEngine.computeSevenDayStreak(transactions, nowOverride: now);
    final quickTemplatesPayload = bookmarks.take(20).map((bm) {
      final acc = accountMap[bm.accountId];
      final fullAmt = formatMoney(
        bm.amount,
        currencyCode: primaryCurrency,
        indianGrouping: indianGrouping,
        obscure: hideBalances,
      );
      return <String, Object?>{
        'id': bm.id,
        'label': bm.label,
        'type': bm.type.name,
        'amount': bm.amount,
        'fee': 0.0,
        'amountText': fullAmt,
        'accountId': bm.accountId,
        'accountName': acc?.name ?? '',
        'toAccountId': bm.toAccountId ?? '',
        'categoryId': bm.categoryId ?? '',
        'subcategory': bm.subcategory ?? '',
        'note': bm.note.isEmpty ? bm.label : bm.note,
      };
    }).toList();

    await WidgetSyncService.syncSummary(
      netWorth: fmt(netWorth),
      monthIncome: fmt(mTot.income),
      monthExpense: fmt(mTot.expense),
      todayExpense: fmt(todaySpend),
      budgetPct: budgetPct,
      monthLabel: DateFormat('MMM yyyy').format(now),
      hidden: hideBalances,
      cardsTotalBilled: fmt(sumBilled),
      cardsTotalUnbilled: fmt(sumUnbilled),
      cards: cardsPayload,
      groupTitle: groupLabel(widgetAccountGroupKey),
      groupTotal: fmt(grpTotal),
      groupAccounts: grpPayload,
      chartDays: chartPayload,
      topCategories: catPayload,
      budgetItems: budgetPayload,
      nwSpark30d: hideBalances ? const [] : nwSpark,
      nwDeltaText: nwDeltaText,
      paceTitle: 'DAY ${paceData.elapsedDays}/${paceData.daysInCycle} · ${(paceData.budgetPctSpent * 100).clamp(0, 999).toStringAsFixed(0)}% BUDGET',
      paceBadge: paceBadge,
      pacePct: paceLimit > 0 ? paceData.budgetPctSpent.clamp(0.0, 1.0) : paceData.expectedPctToday,
      paceStatus: paceData.status,
      streakLevels: streak7.levels,
      streakDays: streak7.streak,
      quickTemplates: quickTemplatesPayload,
    );
  }

  Future<void> setWidgetAccountGroupKey(String groupKey) async {
    widgetAccountGroupKey = groupKey;
    await _prefs?.setString('widget_account_group_key', groupKey);
    notifyListeners();
    _syncWidgets();
  }

  // ---- GROUP METADATA HELPERS (Built-in + Custom Account Types) ----
  String groupLabel(String groupKey) {
    if (groupKey.startsWith('custom:')) {
      return customAccountGroups
              .where((c) => c.storageKey == groupKey)
              .firstOrNull
              ?.name ??
          'Custom';
    }
    return AccountGroup.values
        .firstWhere((g) => g.name == groupKey, orElse: () => AccountGroup.other)
        .label;
  }

  String groupShortLabel(String groupKey) {
    if (groupKey.startsWith('custom:')) {
      return groupLabel(groupKey);
    }
    return AccountGroup.values
        .firstWhere((g) => g.name == groupKey, orElse: () => AccountGroup.other)
        .shortLabel;
  }

  bool isGroupLiability(String groupKey) {
    if (groupKey.startsWith('custom:')) {
      return customAccountGroups
              .where((c) => c.storageKey == groupKey)
              .firstOrNull
              ?.isLiability ??
          false;
    }
    return AccountGroup.values
        .firstWhere((g) => g.name == groupKey, orElse: () => AccountGroup.other)
        .isLiability;
  }

  String groupDefaultIcon(String groupKey) {
    if (groupKey.startsWith('custom:')) {
      return customAccountGroups
              .where((c) => c.storageKey == groupKey)
              .firstOrNull
              ?.iconName ??
          'wallet';
    }
    return AccountGroup.values
        .firstWhere((g) => g.name == groupKey, orElse: () => AccountGroup.other)
        .defaultIcon;
  }

  Future<void> saveCustomAccountGroup(CustomAccountGroup group) async {
    final idx = customAccountGroups.indexWhere((g) => g.id == group.id);
    if (idx >= 0) {
      customAccountGroups[idx] = group;
    } else {
      customAccountGroups.add(group);
    }
    _ensureGroupOrderComplete();
    await _prefs?.setString(
      'custom_account_groups',
      jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
    );
    await _prefs?.setStringList('account_group_order', accountGroupOrder);
    notifyListeners();
  }

  Future<void> deleteCustomAccountGroup(String groupId) async {
    final key = 'custom:$groupId';
    customAccountGroups.removeWhere((g) => g.id == groupId);
    accountGroupOrder.remove(key);
    // Move any accounts using that custom type back to Other cleanly
    for (final a in accounts.where((a) => a.customGroupKey == key)) {
      await _db.upsertAccount(a.copyWith(group: AccountGroup.other, clearCustomGroupKey: true));
    }
    await _prefs?.setString(
      'custom_account_groups',
      jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
    );
    await _prefs?.setStringList('account_group_order', accountGroupOrder);
    await reloadAll();
  }

  Future<void> reorderAccountGroups(List<String> newVisibleOrder) async {
    // Keep empty hidden groups in their relative slots while updating visible order
    final remaining = accountGroupOrder.where((k) => !newVisibleOrder.contains(k)).toList();
    accountGroupOrder = [...newVisibleOrder, ...remaining];
    _ensureGroupOrderComplete();
    await _prefs?.setStringList('account_group_order', accountGroupOrder);
    notifyListeners();
  }

  Future<void> reorderAccountsInGroup(String groupKey, List<Account> reordered) async {
    for (var i = 0; i < reordered.length; i++) {
      final updated = reordered[i].copyWith(sortOrder: i);
      await _db.upsertAccount(updated);
    }
    await reloadAll();
  }

  // ---- FORMATTER SHORTCUT ----
  String fmt(double v, {bool showSign = false, bool showDecimals = false, bool allowHide = true}) {
    return formatMoney(
      v,
      currencyCode: primaryCurrency,
      indianGrouping: indianGrouping,
      showSign: showSign,
      showDecimals: showDecimals,
      obscure: allowHide && hideBalances,
    );
  }

  String fmtCompact(double v, {bool allowHide = true}) {
    return formatCompact(
      v,
      currencyCode: primaryCurrency,
      indianGrouping: indianGrouping,
      obscure: allowHide && hideBalances,
    );
  }

  // ---- SETTINGS SETTERS ----
  Future<void> setThemeChoice(AppThemeChoice c) async {
    themeChoice = c;
    await _prefs?.setString('theme', c.name);
    notifyListeners();
  }

  Future<void> setDefaultDarkTheme(AppThemeChoice c) async {
    if (!c.isDarkChoice) return;
    defaultDarkTheme = c;
    await _prefs?.setString('default_dark_theme', c.name);
    notifyListeners();
  }

  Future<void> setDefaultLightTheme(AppThemeChoice c) async {
    if (!c.isLightChoice) return;
    defaultLightTheme = c;
    await _prefs?.setString('default_light_theme', c.name);
    notifyListeners();
  }

  Future<void> setLiquidGlassEnabled(bool val) async {
    liquidGlassEnabled = val;
    await _prefs?.setBool('liquid_glass_enabled', val);
    notifyListeners();
  }

  Future<void> setDesignStyle(DesignSystemStyle style) async {
    designStyle = style;
    await _prefs?.setString('design_style', style.name);
    notifyListeners();
  }

  Future<void> setMonoAccentHex(String hex) async {
    final normalized = hex.trim().toUpperCase();
    monoAccentHex = normalized.startsWith('#') ? normalized : '#$normalized';
    await _prefs?.setString('mono_accent_hex', monoAccentHex);
    notifyListeners();
  }

  Future<void> setMonoCorners(MonoCorners corners) async {
    monoCorners = corners;
    await _prefs?.setString('mono_corners', corners.name);
    notifyListeners();
  }

  Future<void> setMonoShowCover(bool val) async {
    monoShowCover = val;
    await _prefs?.setBool('mono_show_cover', val);
    notifyListeners();
  }

  Future<void> setAtelierMeshIntensity(AtelierMeshIntensity intensity) async {
    atelierMeshIntensity = intensity;
    await _prefs?.setString('atelier_mesh_intensity', intensity.name);
    notifyListeners();
  }

  Future<void> setShowNetWorthCard(bool val) async {
    showNetWorthCard = val;
    await _prefs?.setBool('show_net_worth_card', val);
    notifyListeners();
  }

  void requestFocusSearch() {
    searchFocusTick++;
    notifyListeners();
  }

  Future<void> setSwipeMode(SwipeMode m) async {
    swipeMode = m;
    await _prefs?.setString('swipe_mode', m.name);
    notifyListeners();
  }

  Future<void> setPrimaryCurrency(String code) async {
    primaryCurrency = code;
    await _prefs?.setString('currency', code);
    notifyListeners();
    _syncWidgets();
  }

  Future<void> setIndianGrouping(bool val) async {
    indianGrouping = val;
    await _prefs?.setBool('indian_grouping', val);
    notifyListeners();
    _syncWidgets();
  }

  Future<void> setMonthStartDay(int day) async {
    await setMonthStartConfig(mode: MonthStartMode.fixedDay, day: day);
  }

  Future<void> setMonthStartConfig({
    required MonthStartMode mode,
    int? day,
  }) async {
    monthStartMode = mode;
    if (day != null) monthStartDay = day.clamp(1, 31);
    await _prefs?.setString('month_start_mode', monthStartMode.name);
    await _prefs?.setInt('month_start_day', monthStartDay);
    selectedMonth = financialMonthForDate(DateTime.now(), monthStartDay, mode: monthStartMode);
    notifyListeners();
    _syncWidgets();
  }

  (DateTime start, DateTime end) cycleWindow(int year, int month) =>
      monthCycleWindow(year, month, monthStartDay, mode: monthStartMode);

  DateTime get currentFinancialMonth =>
      financialMonthForDate(DateTime.now(), monthStartDay, mode: monthStartMode);

  Future<void> toggleHideBalances() async {
    hideBalances = !hideBalances;
    await _prefs?.setBool('hide_balances', hideBalances);
    notifyListeners();
    _syncWidgets();
  }

  /// Toggles privacy mode. Turning privacy ON hides numbers immediately.
  /// Turning privacy OFF when biometric lock is enabled requires authentication first.
  Future<({bool toggled, String? error})> toggleHideBalancesWithAuth() async {
    if (hideBalances && biometricEnabled) {
      final res = await BiometricService.instance.authenticate(
        reason: 'Verify Face Unlock or Fingerprint to reveal balances',
      );
      if (!res.success) {
        return (toggled: false, error: res.error ?? 'Authentication required to show balances');
      }
    }
    await toggleHideBalances();
    return (toggled: true, error: null);
  }

  Future<void> setHapticsEnabled(bool val) async {
    hapticsEnabled = val;
    await _prefs?.setBool('haptics', val);
    notifyListeners();
  }

  Future<void> dismissSampleBanner() async {
    showSampleBanner = false;
    await _prefs?.setBool('show_sample_banner', false);
    notifyListeners();
  }

  // ---- BIOMETRIC LOCK (Samsung Face Unlock + Fingerprint) ----
  Future<void> setBiometricEnabled(bool enabled) async {
    biometricEnabled = enabled;
    await _prefs?.setBool('biometric_enabled', enabled);
    if (!enabled) isLocked = false;
    notifyListeners();
  }

  void lockApp() {
    if (biometricEnabled) {
      isLocked = true;
      notifyListeners();
    }
  }

  void unlockApp() {
    isLocked = false;
    notifyListeners();
  }

  // ---- 30-SECOND GLOBAL UNDO ENGINE ----
  void registerUndo({
    required String label,
    required Future<void> Function() onUndo,
  }) {
    _undoTimer?.cancel();
    final token = ++_undoTokenCounter;
    pendingUndo = PendingUndo(
      token: token,
      label: label,
      onUndo: onUndo,
      expiresAt: DateTime.now().add(const Duration(seconds: 30)),
    );
    notifyListeners();

    _undoTimer = Timer(const Duration(seconds: 30), () {
      if (pendingUndo?.token == token) {
        pendingUndo = null;
        notifyListeners();
      }
    });
  }

  Future<void> executeUndo() async {
    final current = pendingUndo;
    if (current == null) return;
    _undoTimer?.cancel();
    pendingUndo = null;
    notifyListeners();
    await current.onUndo();
  }

  void dismissUndo() {
    _undoTimer?.cancel();
    pendingUndo = null;
    notifyListeners();
  }

  // ---- NAVIGATION STATE ----
  void shiftMonth(int delta) {
    selectedMonth = DateTime(selectedMonth.year, selectedMonth.month + delta);
    notifyListeners();
  }

  void setSelectedMonth(DateTime m) {
    selectedMonth = DateTime(m.year, m.month);
    notifyListeners();
  }

  // ---- FILTERED QUERIES ----
  (DateTime start, DateTime end) get activeWindow =>
      cycleWindow(selectedMonth.year, selectedMonth.month);

  List<Txn> transactionsInRange(DateTime start, DateTime end) {
    return transactions
        .where((t) => !t.date.isBefore(start) && t.date.isBefore(end))
        .toList();
  }

  List<Txn> get activeMonthTxns {
    final (s, e) = activeWindow;
    return transactionsInRange(s, e);
  }

  ({double income, double expense, double total}) totalsFor(Iterable<Txn> list) {
    double inc = 0;
    double exp = 0;
    for (final t in list) {
      if (t.type == TxnType.income) inc += t.amount;
      if (t.type == TxnType.expense) exp += t.amount;
      if (t.type == TxnType.transfer && t.fee > 0) exp += t.fee;
    }
    return (income: inc, expense: exp, total: inc - exp);
  }

  /// Accounts that are not soft-deleted/disabled (shown in Assets & pickers).
  List<Account> get activeAccounts => accounts.where((a) => !a.isDisabled).toList();

  /// Soft-deleted/archived accounts preserved for transaction history.
  List<Account> get disabledAccounts => accounts.where((a) => a.isDisabled).toList();

  double get totalAssets {
    double sum = 0;
    for (final a in accounts) {
      if (a.isDisabled || !a.includeInTotal || isGroupLiability(a.groupKey)) continue;
      sum += a.balance;
    }
    return sum;
  }

  double get totalLiabilities {
    double sum = 0;
    for (final a in accounts) {
      if (a.isDisabled || !a.includeInTotal || !isGroupLiability(a.groupKey)) continue;
      sum += a.balance;
    }
    return sum;
  }

  double get netWorth => totalAssets - totalLiabilities;

  /// Computes exact running balance *after* each transaction for [accountId].
  /// Expects [txnsNewestFirst] ordered newest-to-oldest (matching [transactionsForAccount]).
  Map<String, double> runningBalancesForAccount(
    String accountId,
    List<Txn> txnsNewestFirst,
  ) {
    final acc = accountMap[accountId];
    if (acc == null) return const {};
    final isLiab = isGroupLiability(acc.groupKey);
    double running = acc.balance;
    final out = <String, double>{};

    for (final tx in txnsNewestFirst) {
      out[tx.id] = running;
      double delta = 0;
      switch (tx.type) {
        case TxnType.expense:
          if (tx.accountId == accountId) {
            delta = isLiab ? tx.amount : -tx.amount;
          }
        case TxnType.income:
          if (tx.accountId == accountId) {
            delta = isLiab ? -tx.amount : tx.amount;
          }
        case TxnType.transfer:
          if (tx.accountId == accountId) {
            delta += isLiab ? (tx.amount + tx.fee) : -(tx.amount + tx.fee);
          }
          if (tx.toAccountId == accountId) {
            delta += isLiab ? -tx.amount : tx.amount;
          }
      }
      running -= delta;
    }
    return out;
  }

  ({double billed, double unbilled, DateTime lastBillDate, DateTime nextBillDate, DateTime nextDue})
      cardSplit(Account card) =>
          creditCardBilledUnbilled(card: card, allTransactions: transactions);

  DateTime? cardLastPaidDate(Account card) =>
      creditCardLastPaidDate(card: card, allTransactions: transactions);

  Map<String, double> categoryTotals(Iterable<Txn> list, TxnType type) {
    final map = <String, double>{};
    for (final t in list) {
      if (t.type != type) continue;
      final key = t.categoryId ?? 'other';
      map[key] = (map[key] ?? 0) + t.amount;
    }
    return map;
  }

  List<({String label, double income, double expense})> monthlySeriesForYear(int year) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return List.generate(12, (idx) {
      final (s, e) = cycleWindow(year, idx + 1);
      final totals = totalsFor(transactionsInRange(s, e));
      return (label: names[idx], income: totals.income, expense: totals.expense);
    });
  }

  /// Cashew-style daily cumulative spending series + optional linear budget pace.
  List<({String label, DateTime date, double cumulative, double dailySpend, double dailyIncome})>
      dailyCashFlowSeries(DateTime start, DateTime end) {
    final days = end.difference(start).inDays.clamp(1, 366);
    final byDayExp = <int, double>{};
    final byDayInc = <int, double>{};
    for (final t in transactionsInRange(start, end)) {
      final idx = DateTime(t.date.year, t.date.month, t.date.day).difference(start).inDays;
      if (idx < 0 || idx >= days) continue;
      if (t.type == TxnType.expense) {
        byDayExp[idx] = (byDayExp[idx] ?? 0) + t.amount;
      } else if (t.type == TxnType.income) {
        byDayInc[idx] = (byDayInc[idx] ?? 0) + t.amount;
      }
    }
    final df = DateFormat(days <= 14 ? 'EEE' : 'd MMM');
    double running = 0;
    return List.generate(days, (i) {
      final d = DateTime(start.year, start.month, start.day + i);
      final exp = byDayExp[i] ?? 0;
      final inc = byDayInc[i] ?? 0;
      running += exp;
      return (
        label: df.format(d),
        date: d,
        cumulative: running,
        dailySpend: exp,
        dailyIncome: inc,
      );
    });
  }

  /// Cumulative income series matching the expense velocity line chart.
  List<({String label, DateTime date, double cumulative, double dailySpend, double dailyIncome})>
      dailyIncomeVelocitySeries(DateTime start, DateTime end) {
    final base = dailyCashFlowSeries(start, end);
    double running = 0;
    return base.map((pt) {
      running += pt.dailyIncome;
      return (
        label: pt.label,
        date: pt.date,
        cumulative: running,
        dailySpend: pt.dailyIncome, // reused as daily delta badge in scrubber pill
        dailyIncome: pt.dailyIncome,
      );
    }).toList();
  }

  /// Daily income & expense bars ending on [endDate] spanning [days] days (e.g., 7, 14, 30, 60, 90).
  List<({DateTime date, String label, double income, double expense})> dailyBarsForWindow({
    required DateTime endDate,
    int days = 30,
  }) {
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final clampedDays = days.clamp(7, 180);
    final start = end.subtract(Duration(days: clampedDays - 1));
    final byDayInc = <int, double>{};
    final byDayExp = <int, double>{};
    for (final t in transactions) {
      final day = DateTime(t.date.year, t.date.month, t.date.day);
      final idx = day.difference(start).inDays;
      if (idx < 0 || idx >= clampedDays) continue;
      if (t.type == TxnType.income) {
        byDayInc[idx] = (byDayInc[idx] ?? 0) + t.amount;
      } else if (t.type == TxnType.expense) {
        byDayExp[idx] = (byDayExp[idx] ?? 0) + t.amount;
      }
    }
    final df = DateFormat('d MMM');
    return List.generate(clampedDays, (i) {
      final d = start.add(Duration(days: i));
      return (
        date: d,
        label: df.format(d),
        income: byDayInc[i] ?? 0,
        expense: byDayExp[i] ?? 0,
      );
    });
  }

  /// Last 30 days thin green (income) / red (expense) bars for the collapsible header chart.
  List<({DateTime date, String label, double income, double expense})> last30DaysSeries() =>
      dailyBarsForWindow(endDate: DateTime.now(), days: 30);

  /// Period comparison metrics for Cashew-style insights (supports both Expense and Income).
  ({
    double dailyAvg,
    double projectedTotal,
    double maxExpense,
    String maxExpenseLabel,
    int noSpendDays,
    double prevExpense,
    double prevIncome,
    double dailyAvgIncome,
    double projectedIncome,
    double maxIncome,
    String maxIncomeLabel,
    int incomeDays,
  }) periodInsights({
    required List<Txn> currentTxns,
    required List<Txn> previousTxns,
    required DateTime start,
    required DateTime end,
  }) {
    final totals = totalsFor(currentTxns);
    final prevTot = totalsFor(previousTxns);
    final totalDays = end.difference(start).inDays.clamp(1, 366);
    final now = DateTime.now();
    final elapsedDays = now.isAfter(start) && now.isBefore(end)
        ? (DateTime(now.year, now.month, now.day).difference(start).inDays + 1).clamp(1, totalDays)
        : totalDays;

    final dailyAvg = totals.expense / elapsedDays;
    final projectedTotal = dailyAvg * totalDays;
    final dailyAvgInc = totals.income / elapsedDays;
    final projectedInc = dailyAvgInc * totalDays;

    double maxExp = 0;
    String maxLabel = '—';
    double maxInc = 0;
    String maxIncLabel = '—';
    final spendDays = <int>{};
    final incDays = <int>{};
    for (final t in currentTxns) {
      final dayKey = DateTime(t.date.year, t.date.month, t.date.day).millisecondsSinceEpoch;
      if (t.type == TxnType.expense) {
        spendDays.add(dayKey);
        if (t.amount > maxExp) {
          maxExp = t.amount;
          maxLabel = t.note.isNotEmpty
              ? t.note
              : (categoryMap[t.categoryId ?? '']?.name ?? 'Expense');
        }
      } else if (t.type == TxnType.income) {
        incDays.add(dayKey);
        if (t.amount > maxInc) {
          maxInc = t.amount;
          maxIncLabel = t.note.isNotEmpty
              ? t.note
              : (categoryMap[t.categoryId ?? '']?.name ?? 'Income');
        }
      }
    }
    final noSpendDays = (elapsedDays - spendDays.length).clamp(0, totalDays);

    return (
      dailyAvg: dailyAvg,
      projectedTotal: projectedTotal,
      maxExpense: maxExp,
      maxExpenseLabel: maxLabel,
      noSpendDays: noSpendDays,
      prevExpense: prevTot.expense,
      prevIncome: prevTot.income,
      dailyAvgIncome: dailyAvgInc,
      projectedIncome: projectedInc,
      maxIncome: maxInc,
      maxIncomeLabel: maxIncLabel,
      incomeDays: incDays.length,
    );
  }

  /// Autocomplete note suggestions matching previously recorded descriptions.
  List<String> noteSuggestions(String query, {int limit = 25}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final counts = <String, int>{};
    for (final t in transactions) {
      final n = t.note.trim();
      if (n.isEmpty) continue;
      if (n.toLowerCase().contains(q) && n.toLowerCase() != q) {
        counts[n] = (counts[n] ?? 0) + 1;
      }
    }
    final items = counts.keys.toList();
    items.sort((a, b) {
      final aPrefix = a.toLowerCase().startsWith(q) ? 0 : 1;
      final bPrefix = b.toLowerCase().startsWith(q) ? 0 : 1;
      if (aPrefix != bPrefix) return aPrefix.compareTo(bPrefix);
      return (counts[b] ?? 0).compareTo(counts[a] ?? 0);
    });
    return items.take(limit).toList();
  }

  /// Daily inflow/outflow bars scoped strictly to a single account or credit card.
  /// For liability accounts (credit cards), spends/fees appear as `expense` (Out)
  /// and repayments/refunds appear as `income` (In).
  List<({DateTime date, String label, double income, double expense})> dailyBarsForAccount({
    required String accountId,
    required DateTime endDate,
    int days = 30,
  }) {
    final acc = accountMap[accountId];
    final isLiab = acc != null && isGroupLiability(acc.groupKey);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final clampedDays = days.clamp(7, 180);
    final start = end.subtract(Duration(days: clampedDays - 1));
    final byDayInc = <int, double>{};
    final byDayExp = <int, double>{};

    for (final t in transactions) {
      if (t.accountId != accountId && t.toAccountId != accountId) continue;
      final day = DateTime(t.date.year, t.date.month, t.date.day);
      final idx = day.difference(start).inDays;
      if (idx < 0 || idx >= clampedDays) continue;

      switch (t.type) {
        case TxnType.income:
          if (t.accountId == accountId) {
            byDayInc[idx] = (byDayInc[idx] ?? 0) + t.amount;
          }
        case TxnType.expense:
          if (t.accountId == accountId) {
            byDayExp[idx] = (byDayExp[idx] ?? 0) + t.amount;
          }
        case TxnType.transfer:
          if (t.accountId == accountId) {
            if (isLiab) {
              // Credit card outgoing transfer/refund reduces debt (cashback/credit)
              byDayInc[idx] = (byDayInc[idx] ?? 0) + t.amount;
            } else {
              byDayExp[idx] = (byDayExp[idx] ?? 0) + t.amount + t.fee;
            }
          }
          if (t.toAccountId == accountId) {
            byDayInc[idx] = (byDayInc[idx] ?? 0) + t.amount;
          }
      }
    }

    final df = DateFormat('d MMM');
    return List.generate(clampedDays, (i) {
      final d = start.add(Duration(days: i));
      return (
        date: d,
        label: df.format(d),
        income: byDayInc[i] ?? 0,
        expense: byDayExp[i] ?? 0,
      );
    });
  }

  /// Budgets currently at/above alert threshold OR exceeded for the active month.
  List<({Budget budget, String label, double spent, double pct, double overAmount, bool isExceeded})>
      triggeredBudgetAlerts() {
    final alerts =
        <({Budget budget, String label, double spent, double pct, double overAmount, bool isExceeded})>[];
    for (final b in budgets) {
      if (b.limitAmount <= 0) continue;
      final spent = budgetSpent(b);
      final pct = spent / b.limitAmount;
      if (pct < b.alertThreshold) continue;
      final catName = b.categoryId != null ? (categoryMap[b.categoryId!]?.name ?? 'Category') : 'Overall Budget';
      final label = b.subcategory != null ? '$catName · ${b.subcategory}' : catName;
      alerts.add((
        budget: b,
        label: label,
        spent: spent,
        pct: pct,
        overAmount: (spent - b.limitAmount).clamp(0, double.infinity),
        isExceeded: spent > b.limitAmount,
      ));
    }
    alerts.sort((a, b) {
      if (a.isExceeded != b.isExceeded) return a.isExceeded ? -1 : 1;
      return b.pct.compareTo(a.pct);
    });
    return alerts;
  }

  /// Pure helper returning active non-liability accounts whose balance dropped below `minBalance`.
  static List<({Account account, double minBalance, double shortfall})>
      computeLowBalanceAlerts(List<Account> accounts) {
    final out = <({Account account, double minBalance, double shortfall})>[];
    for (final a in accounts) {
      if (a.isDisabled) continue;
      final isLiab = a.group.isLiability && a.customGroupKey == null;
      if (isLiab) continue;
      final minBal = a.minBalance;
      if (minBal == null || minBal <= 0) continue;
      if (a.balance < minBal - 0.005) {
        out.add((
          account: a,
          minBalance: minBal,
          shortfall: minBal - a.balance,
        ));
      }
    }
    out.sort((a, b) => b.shortfall.compareTo(a.shortfall));
    return out;
  }

  /// Active non-liability accounts currently below their configured minimum balance.
  List<({Account account, double minBalance, double shortfall})> lowBalanceAlerts() =>
      computeLowBalanceAlerts(activeAccounts);

  /// Pure helper returning active credit cards with billed amount due in [maxDaysLeft] days or fewer (including overdue).
  static List<({Account card, double billed, String statusText, bool isOverdue, int daysDelta, DateTime statementDue})>
      computeUrgentCardAlerts({
    required List<Account> accounts,
    required ({
      double billed,
      double unbilled,
      DateTime lastBillDate,
      DateTime nextBillDate,
      DateTime nextDue,
    }) Function(Account card) splitFor,
    int maxDaysLeft = 5,
    DateTime? nowOverride,
  }) {
    final out =
        <({Account card, double billed, String statusText, bool isOverdue, int daysDelta, DateTime statementDue})>[];
    for (final c in accounts) {
      if (c.isDisabled) continue;
      if (c.customGroupKey != null || c.group != AccountGroup.creditCard) continue;
      final split = splitFor(c);
      if (split.billed <= 0.005) continue;
      final st = creditCardStatusInfo(card: c, split: split, nowOverride: nowOverride);
      if (st.daysDelta <= maxDaysLeft) {
        out.add((
          card: c,
          billed: split.billed,
          statusText: st.pillText,
          isOverdue: st.isOverdue,
          daysDelta: st.daysDelta,
          statementDue: st.statementDue,
        ));
      }
    }
    out.sort((a, b) => a.daysDelta.compareTo(b.daysDelta));
    return out;
  }

  /// Credit cards with unpaid billed amount due within 5 days (or already overdue).
  List<({Account card, double billed, String statusText, bool isOverdue, int daysDelta, DateTime statementDue})>
      urgentCardAlerts({int maxDaysLeft = 5}) => computeUrgentCardAlerts(
            accounts: activeAccounts,
            splitFor: cardSplit,
            maxDaysLeft: maxDaysLeft,
          );

  // ---- LOAN MANAGEMENT (optional sidecar metadata; core ledger stays untouched) ----
  LoanMeta? loanMetaFor(String accountId) => loanMetaMap[accountId];

  Future<void> saveLoanMeta(LoanMeta meta) async {
    loanMetaMap[meta.accountId] = meta;
    await _prefs?.setString(
      'loan_meta_map',
      jsonEncode(loanMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
    );
    notifyListeners();
  }

  Future<void> deleteLoanMeta(String accountId) async {
    loanMetaMap.remove(accountId);
    await _prefs?.setString(
      'loan_meta_map',
      jsonEncode(loanMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
    );
    notifyListeners();
  }

  Future<void> flipAccountBalancePositive(Account account) async {
    if (account.balance >= 0) return;
    await saveAccount(account.copyWith(balance: account.balance.abs()));
  }

  /// Finds the best existing expense category for loan interest (never creates duplicate categories).
  String? defaultLoanInterestCategoryId() {
    final exp = categories.where((c) => c.type == TxnType.expense).toList();
    if (exp.isEmpty) return null;
    for (final kw in const ['interest', 'loan', 'emi', 'fee', 'bank', 'bill', 'finance']) {
      final match = exp.where((c) => c.name.toLowerCase().contains(kw)).firstOrNull;
      if (match != null) return match.id;
    }
    return exp.first.id;
  }

  /// Active built-in Loan accounts with due alerts enabled, unpaid this cycle, and due within `alertDaysBefore` (or overdue).
  List<({Account loan, double emiAmount, DateTime dueDate, int daysDelta, bool isOverdue, String statusText})>
      urgentLoanAlerts({DateTime? nowOverride}) {
    final out =
        <({Account loan, double emiAmount, DateTime dueDate, int daysDelta, bool isOverdue, String statusText})>[];
    for (final a in activeAccounts) {
      if (a.customGroupKey != null || a.group != AccountGroup.loan) continue;
      final meta = loanMetaMap[a.id];
      if (meta == null || !meta.enableDueAlert) continue;
      if (a.balance <= 0.01) continue;
      final st = LoanEngine.emiDueStatus(
        meta: meta,
        accountTxns: transactionsForAccount(a.id),
        nowOverride: nowOverride,
      );
      if (!st.paidThisCycle && (st.isOverdue || st.isDueSoon)) {
        out.add((
          loan: a,
          emiAmount: meta.emiAmount,
          dueDate: st.dueDate,
          daysDelta: st.daysDelta,
          isOverdue: st.isOverdue,
          statusText: st.statusText,
        ));
      }
    }
    out.sort((a, b) => a.daysDelta.compareTo(b.daysDelta));
    return out;
  }

  // ---- PURCHASE EMI MANAGEMENT (cards & non-loan accounts; sidecar metadata) ----
  Future<void> _persistPurchaseEmiPlans() async {
    await _prefs?.setString(
      'purchase_emi_plans',
      jsonEncode(purchaseEmiPlans.map((e) => e.toJson()).toList()),
    );
  }

  List<PurchaseEmiPlan> purchaseEmiPlansForAccount(String accountId) =>
      purchaseEmiPlans.where((p) => p.accountId == accountId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// Finds the best existing expense category for EMI fees/interest/GST (never auto-creates categories).
  String? defaultPurchaseEmiChargesCategoryId() => defaultLoanInterestCategoryId();

  /// Atomically logs all Purchase EMI transactions, registers `#emi` tag (and optional extra tag),
  /// and saves the sidecar plan. Uses a single SQLite transaction & single UI reload.
  Future<void> createPurchaseEmi(PurchaseEmiPlan plan, List<Txn> txns) async {
    final storedPlan = plan.copyWith(linkedTxnIds: txns.map((t) => t.id).toList());
    // Ensure 'emi' (and optional extra tag) appear in managedTags for quick filtering.
    final toRegister = <String>['emi'];
    if (storedPlan.extraTag != null && storedPlan.extraTag!.trim().isNotEmpty) {
      toRegister.add(storedPlan.extraTag!.trim());
    }
    bool tagChanged = false;
    for (final raw in toRegister) {
      final clean = raw.replaceFirst(RegExp(r'^#+'), '').trim();
      if (clean.isNotEmpty && !managedTags.any((t) => t.toLowerCase() == clean.toLowerCase())) {
        managedTags.add(clean);
        tagChanged = true;
      }
    }
    if (tagChanged) {
      managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      await _persistManagedTags();
    }

    if (txns.isNotEmpty) {
      await _db.restoreTransactionsBatch(txns);
    }
    purchaseEmiPlans.add(storedPlan);
    await _persistPurchaseEmiPlans();
    await reloadAll();
  }

  /// Removes a Purchase EMI plan and optionally batch-deletes all linked transactions (with 30s Undo).
  Future<void> deletePurchaseEmi(String planId, {required bool deleteTransactions}) async {
    final idx = purchaseEmiPlans.indexWhere((p) => p.id == planId);
    if (idx < 0) return;
    final plan = purchaseEmiPlans.removeAt(idx);
    await _persistPurchaseEmiPlans();

    if (deleteTransactions && plan.linkedTxnIds.isNotEmpty) {
      final idSet = plan.linkedTxnIds.toSet();
      final linked = transactions.where((t) => idSet.contains(t.id)).toList();
      if (linked.isNotEmpty) {
        await deleteTransactionsBatch(linked, withUndo: true);
        return;
      }
    }
    notifyListeners();
  }

  /// Returns ongoing Purchase EMI plans + status for a specific account/card.
  List<({PurchaseEmiPlan plan, PurchaseEmiBreakdown breakdown, PurchaseEmiStatus status})>
      ongoingPurchaseEmisForAccount(String accountId, {DateTime? nowOverride}) {
    final out = <({PurchaseEmiPlan plan, PurchaseEmiBreakdown breakdown, PurchaseEmiStatus status})>[];
    for (final plan in purchaseEmiPlansForAccount(accountId)) {
      final bd = PurchaseEmiEngine.calculate(
        principal: plan.principalAmount,
        annualRatePct: plan.annualRatePct,
        tenureMonths: plan.tenureMonths,
        firstEmiDate: plan.firstEmiDate,
        processingFee: plan.processingFee,
        gstRatePct: plan.gstRatePct,
        overrideMonthlyEmi: plan.monthlyEmi > 0 ? plan.monthlyEmi : null,
      );
      final st = PurchaseEmiEngine.statusFor(
        plan: plan,
        breakdownOverride: bd,
        nowOverride: nowOverride,
      );
      if (!st.isCompleted) {
        out.add((plan: plan, breakdown: bd, status: st));
      }
    }
    return out;
  }

  /// Inserts multiple transactions in a single atomic SQLite batch and reloads once.
  Future<void> addTransactionsBatch(List<Txn> list) async {
    if (list.isEmpty) return;
    await _db.restoreTransactionsBatch(list);
    await reloadAll();
  }

  /// Consolidated ongoing Purchase EMIs across ALL active accounts/cards (for Home banner).
  List<({Account account, PurchaseEmiPlan plan, PurchaseEmiBreakdown breakdown, PurchaseEmiStatus status})>
      allOngoingPurchaseEmis({DateTime? nowOverride}) {
    final out = <({Account account, PurchaseEmiPlan plan, PurchaseEmiBreakdown breakdown, PurchaseEmiStatus status})>[];
    final activeIds = {for (final a in activeAccounts) a.id: a};
    for (final plan in purchaseEmiPlans) {
      final acc = activeIds[plan.accountId];
      if (acc == null) continue;
      final bd = PurchaseEmiEngine.calculate(
        principal: plan.principalAmount,
        annualRatePct: plan.annualRatePct,
        tenureMonths: plan.tenureMonths,
        firstEmiDate: plan.firstEmiDate,
        processingFee: plan.processingFee,
        gstRatePct: plan.gstRatePct,
        overrideMonthlyEmi: plan.monthlyEmi > 0 ? plan.monthlyEmi : null,
      );
      final st = PurchaseEmiEngine.statusFor(
        plan: plan,
        breakdownOverride: bd,
        nowOverride: nowOverride,
      );
      if (!st.isCompleted) {
        out.add((account: acc, plan: plan, breakdown: bd, status: st));
      }
    }
    out.sort((a, b) {
      final da = a.status.nextEmiDate ?? DateTime(2100);
      final db = b.status.nextEmiDate ?? DateTime(2100);
      return da.compareTo(db);
    });
    return out;
  }

  // ---- INVESTMENTS & SYNCED SIP PLANS ----
  /// True for built-in `AccountGroup.investment` AND any existing custom group named "Investment"/"Investments".
  bool isInvestmentAccount(Account a) {
    if (a.customGroupKey == null && a.group == AccountGroup.investment) return true;
    if (a.customGroupKey != null) {
      final gName = groupLabel(a.groupKey).trim().toLowerCase();
      return gName == 'investment' || gName == 'investments';
    }
    return false;
  }

  InvestmentMeta? investmentMetaFor(String accountId) => investmentMetaMap[accountId];

  Future<void> _persistInvestmentMeta() async {
    await _prefs?.setString(
      'investment_meta_map',
      jsonEncode(investmentMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  Future<void> _persistInvestmentSips() async {
    await _prefs?.setString(
      'investment_sip_plans',
      jsonEncode(investmentSipPlans.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> saveInvestmentMeta(InvestmentMeta meta) async {
    investmentMetaMap[meta.accountId] = meta;
    await _persistInvestmentMeta();
    notifyListeners();
  }

  List<InvestmentSipPlan> sipsForAccount(String accountId) =>
      investmentSipPlans.where((s) => s.accountId == accountId).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  InvestmentSipPlan? sipForRecurringRule(String ruleId) {
    for (final s in investmentSipPlans) {
      if (s.recurringRuleId == ruleId) return s;
    }
    return null;
  }

  /// Existing transfer recurring rules targeting [accountId] that are not yet linked to any SIP.
  List<RecurringRule> unlinkedRecurringRulesForAccount(String accountId) {
    final linkedRuleIds = {for (final s in investmentSipPlans) s.recurringRuleId};
    return recurringRules
        .where((r) =>
            r.type == TxnType.transfer &&
            r.toAccountId == accountId &&
            !linkedRuleIds.contains(r.id))
        .toList();
  }

  /// Creates or updates an SIP plan synced 1:1 with its underlying [RecurringRule].
  /// Registers `#sip` in `managedTags` automatically.
  Future<void> saveSipPlanAndRule({
    required InvestmentSipPlan plan,
    required RecurringRule rule,
  }) async {
    if (!managedTags.any((t) => t.toLowerCase() == 'sip')) {
      managedTags.add('sip');
      managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      await _persistManagedTags();
    }
    await _db.upsertRecurringRule(rule);
    final idx = investmentSipPlans.indexWhere((s) => s.id == plan.id);
    if (idx >= 0) {
      investmentSipPlans[idx] = plan;
    } else {
      investmentSipPlans.add(plan);
    }
    await _persistInvestmentSips();
    await reloadAll();
  }

  /// Links an existing recurring rule to a new SIP inside an Investments account.
  Future<void> linkExistingRecurringToSip({
    required String accountId,
    required RecurringRule rule,
    String? titleOverride,
    List<String> historicalTxnIds = const [],
    String? note,
  }) async {
    if (!managedTags.any((t) => t.toLowerCase() == 'sip')) {
      managedTags.add('sip');
      managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      await _persistManagedTags();
    }
    // Remove any duplicate link pointing to the same rule.
    investmentSipPlans.removeWhere((s) => s.recurringRuleId == rule.id);
    investmentSipPlans.add(InvestmentSipPlan(
      id: generateId('sip'),
      accountId: accountId,
      title: (titleOverride != null && titleOverride.trim().isNotEmpty)
          ? titleOverride.trim()
          : rule.title,
      recurringRuleId: rule.id,
      linkedHistoricalTxnIds: List<String>.from(historicalTxnIds),
      note: note,
      createdAt: DateTime.now(),
    ));
    await _persistInvestmentSips();
    notifyListeners();
  }

  /// Updates historical transactions attached to [sipId] and ensures `#sip` tag is added to newly linked ones.
  Future<void> updateSipHistoricalTxns(String sipId, List<String> txnIds) async {
    final idx = investmentSipPlans.indexWhere((s) => s.id == sipId);
    if (idx < 0) return;
    final cleanIds = txnIds.toSet().toList();
    investmentSipPlans[idx] = investmentSipPlans[idx].copyWith(linkedHistoricalTxnIds: cleanIds);
    await _persistInvestmentSips();

    // Tag newly linked historical txns with #sip so tag filters find them seamlessly.
    final tagUpdates = <String, String>{};
    for (final tx in transactions) {
      if (!cleanIds.contains(tx.id)) continue;
      final existingTags = parseTags(tx.tag);
      if (!existingTags.any((t) => t.toLowerCase() == 'sip')) {
        tagUpdates[tx.id] = joinTags([...existingTags, 'sip']);
      }
    }
    if (tagUpdates.isNotEmpty) {
      if (!managedTags.any((t) => t.toLowerCase() == 'sip')) {
        managedTags.add('sip');
        managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        await _persistManagedTags();
      }
      await _db.updateTransactionTagsBatch(tagUpdates);
      await reloadAll();
      return;
    }
    notifyListeners();
  }

  /// Stops an active SIP while preserving its history & installment count inside the banner.
  /// Snapshots all auto-logged recurring txn IDs into `linkedHistoricalTxnIds` so history
  /// remains intact even if [deleteRecurring] deletes the underlying recurring rule.
  Future<void> stopSipPlan(String sipId, {required bool deleteRecurring}) async {
    final idx = investmentSipPlans.indexWhere((s) => s.id == sipId);
    if (idx < 0) return;
    final sip = investmentSipPlans[idx];
    final m = sipMetrics(sip);
    final frozenIds = {
      ...sip.linkedHistoricalTxnIds,
      ...m.linkedTxns.map((t) => t.id),
    }.toList();
    final oldRuleId = sip.recurringRuleId;

    investmentSipPlans[idx] = sip.copyWith(
      isStopped: true,
      stoppedAt: DateTime.now(),
      stoppedAfterCount: m.count,
      stoppedTotalAmount: m.totalAmount,
      linkedHistoricalTxnIds: frozenIds,
      clearRecurringRuleId: deleteRecurring,
    );
    await _persistInvestmentSips();

    if (oldRuleId.isNotEmpty) {
      if (deleteRecurring) {
        await _db.deleteRecurringRule(oldRuleId);
        await reloadAll();
        return;
      } else {
        final existingRule = recurringRules.where((r) => r.id == oldRuleId).firstOrNull;
        if (existingRule != null && existingRule.isActive) {
          await _db.upsertRecurringRule(existingRule.copyWith(isActive: false));
          await reloadAll();
          return;
        }
      }
    }
    notifyListeners();
  }

  /// Resumes a previously stopped SIP whose recurring rule was paused (not deleted).
  Future<void> resumeSipPlan(String sipId) async {
    final idx = investmentSipPlans.indexWhere((s) => s.id == sipId);
    if (idx < 0) return;
    final sip = investmentSipPlans[idx];
    if (sip.recurringRuleId.isEmpty) return;
    final existingRule = recurringRules.where((r) => r.id == sip.recurringRuleId).firstOrNull;
    if (existingRule == null) return;

    investmentSipPlans[idx] = sip.copyWith(
      isStopped: false,
      clearStoppedAt: true,
      clearStoppedAfterCount: true,
      clearStoppedTotalAmount: true,
    );
    await _persistInvestmentSips();
    await _db.upsertRecurringRule(existingRule.copyWith(isActive: true));
    await reloadAll();
  }

  /// Removes an SIP plan and optionally deletes its linked recurring rule.
  Future<void> deleteSipPlan(String sipId, {required bool deleteRecurring}) async {
    final idx = investmentSipPlans.indexWhere((s) => s.id == sipId);
    if (idx < 0) return;
    final sip = investmentSipPlans.removeAt(idx);
    await _persistInvestmentSips();
    if (deleteRecurring && sip.recurringRuleId.isNotEmpty) {
      await _db.deleteRecurringRule(sip.recurringRuleId);
      await reloadAll();
      return;
    }
    notifyListeners();
  }

  /// Live computed metrics for an SIP (combining auto-logged rule instances + linked historical txns).
  ({
    RecurringRule? rule,
    int count,
    double totalAmount,
    DateTime? lastDate,
    List<Txn> linkedTxns,
  }) sipMetrics(InvestmentSipPlan sip) {
    final rule = recurringRules.where((r) => r.id == sip.recurringRuleId).firstOrNull;
    final histSet = sip.linkedHistoricalTxnIds.toSet();
    final matched = transactions
        .where((t) =>
            (sip.recurringRuleId.isNotEmpty && t.recurringRuleId == sip.recurringRuleId) ||
            histSet.contains(t.id))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    double total = 0;
    for (final t in matched) {
      total += t.amount;
    }
    return (
      rule: rule,
      count: matched.length,
      totalAmount: total,
      lastDate: matched.isNotEmpty ? matched.first.date : null,
      linkedTxns: matched,
    );
  }

  /// Top N largest transactions for a given period and type (sorted descending by amount).
  List<Txn> topTransactionsForRange({
    required DateTime start,
    required DateTime end,
    required TxnType type,
    int limit = 20,
  }) {
    final list = transactionsInRange(start, end)
        .where((t) => t.type == type)
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    return list.take(limit).toList();
  }

  // ---- CUSTOM CURRENCIES & EXCHANGE RATES ----
  List<({String code, String symbol, String name, double rateToPrimary, bool isCustom})>
      get availableCurrencies {
    final primaryInfo = kDefaultCurrencies.firstWhere(
      (c) => c.code == primaryCurrency,
      orElse: () => kDefaultCurrencies.first,
    );
    final out = <({String code, String symbol, String name, double rateToPrimary, bool isCustom})>[
      (
        code: primaryInfo.code,
        symbol: primaryInfo.symbol,
        name: primaryInfo.name,
        rateToPrimary: 1.0,
        isCustom: false,
      ),
    ];
    for (final cc in customCurrencies) {
      if (cc.code == primaryCurrency) continue;
      out.add((
        code: cc.code,
        symbol: cc.symbol,
        name: cc.name,
        rateToPrimary: cc.rateToPrimary,
        isCustom: true,
      ));
    }
    for (final c in kDefaultCurrencies) {
      if (c.code == primaryCurrency) continue;
      if (customCurrencies.any((cc) => cc.code == c.code)) continue;
      out.add((
        code: c.code,
        symbol: c.symbol,
        name: c.name,
        rateToPrimary: primaryInfo.rateToInr > 0 ? c.rateToInr / primaryInfo.rateToInr : c.rateToInr,
        isCustom: false,
      ));
    }
    return out;
  }

  double rateToPrimaryFor(String? code) {
    if (code == null || code.isEmpty || code.toUpperCase() == primaryCurrency.toUpperCase()) {
      return 1.0;
    }
    final upper = code.toUpperCase();
    for (final opt in availableCurrencies) {
      if (opt.code == upper) return opt.rateToPrimary;
    }
    return 1.0;
  }

  String symbolForCurrency(String? code) {
    if (code == null || code.isEmpty) return currencySymbol(primaryCurrency);
    final upper = code.toUpperCase();
    for (final opt in availableCurrencies) {
      if (opt.code == upper) return opt.symbol;
    }
    return upper;
  }

  Future<void> saveCustomCurrency(CustomCurrency cc) async {
    final upper = cc.code.trim().toUpperCase();
    final cleaned = CustomCurrency(
      code: upper,
      symbol: cc.symbol.trim().isEmpty ? upper : cc.symbol.trim(),
      name: cc.name.trim().isEmpty ? upper : cc.name.trim(),
      rateToPrimary: cc.rateToPrimary,
    );
    final idx = customCurrencies.indexWhere((c) => c.code == upper);
    if (idx >= 0) {
      customCurrencies[idx] = cleaned;
    } else {
      customCurrencies.add(cleaned);
    }
    await _prefs?.setString(
      'custom_currencies',
      jsonEncode(customCurrencies.map((c) => c.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> deleteCustomCurrency(String code) async {
    customCurrencies.removeWhere((c) => c.code == code.toUpperCase());
    await _prefs?.setString(
      'custom_currencies',
      jsonEncode(customCurrencies.map((c) => c.toJson()).toList()),
    );
    notifyListeners();
  }

  // ---- REMEMBERED ADD-TX DEFAULTS & COPY CHOICE ----
  Future<void> recordLastTxDefaults({
    required TxnType type,
    required String accountId,
    String? categoryId,
    String? subcategory,
  }) async {
    lastTxType = type;
    lastTxAccountId = accountId;
    lastTxCategoryId = categoryId;
    lastTxSubcategory = subcategory;
    await _prefs?.setString('last_tx_type', type.name);
    await _prefs?.setString('last_tx_account_id', accountId);
    if (categoryId != null) {
      await _prefs?.setString('last_tx_category_id', categoryId);
    } else {
      await _prefs?.remove('last_tx_category_id');
    }
    if (subcategory != null) {
      await _prefs?.setString('last_tx_subcategory', subcategory);
    } else {
      await _prefs?.remove('last_tx_subcategory');
    }
  }

  Future<void> setLastCopyDateChoice(String key) async {
    lastCopyDateChoice = key;
    await _prefs?.setString('last_copy_date_choice', key);
  }

  /// Applies a combinable [TxFilter] over a list of transactions (defaults to all transactions).
  List<Txn> applyFilter(TxFilter filter, {Iterable<Txn>? source}) {
    final base = source ?? transactions;
    final range = periodRangeForPreset(
      filter.period,
      referenceDate: selectedMonth,
      fyStartYear: filter.fyStartYear,
      customStart: filter.customStart,
      customEnd: filter.customEnd,
      monthStartDay: monthStartDay,
      monthStartMode: monthStartMode,
    );
    final q = filter.query.trim().toLowerCase();
    final catMap = categoryMap;
    final accMap = accountMap;

    return base.where((t) {
      if (range != null && (t.date.isBefore(range.$1) || !t.date.isBefore(range.$2))) {
        return false;
      }
      if (filter.type != null && t.type != filter.type) return false;
      if (filter.starredOnly && !t.isStarred) return false;
      if (filter.tags.isNotEmpty) {
        final txTagsLower = parseTags(t.tag).map((e) => e.toLowerCase()).toSet();
        final wanted = filter.tags.map((e) => e.toLowerCase());
        if (!wanted.any(txTagsLower.contains)) return false;
      }
      if (filter.accountId != null &&
          t.accountId != filter.accountId &&
          t.toAccountId != filter.accountId) {
        return false;
      }
      if (filter.categoryId != null && t.categoryId != filter.categoryId) return false;
      if (filter.subcategory != null && t.subcategory != filter.subcategory) return false;
      if (filter.minAmount != null && t.amount < filter.minAmount!) return false;
      if (filter.maxAmount != null && t.amount > filter.maxAmount!) return false;
      if (q.isEmpty) return true;

      final cat = t.categoryId != null ? catMap[t.categoryId!]?.name.toLowerCase() ?? '' : '';
      final sub = (t.subcategory ?? '').toLowerCase();
      final acc = accMap[t.accountId]?.name.toLowerCase() ?? '';
      final toAcc = t.toAccountId != null ? accMap[t.toAccountId!]?.name.toLowerCase() ?? '' : '';
      final note = t.note.toLowerCase();
      final desc = t.description.toLowerCase();
      final tag = t.tag.toLowerCase();
      final amt = t.amount.toString();
      return note.contains(q) ||
          desc.contains(q) ||
          tag.contains(q) ||
          cat.contains(q) ||
          sub.contains(q) ||
          acc.contains(q) ||
          toAcc.contains(q) ||
          amt.contains(q);
    }).toList();
  }

  // ---- TAG MANAGEMENT ----

  /// Union of user-managed tags and every tag currently present on transactions (case-insensitive dedup, sorted).
  List<String> get allTags {
    final byLower = <String, String>{};
    for (final raw in managedTags) {
      for (final tg in parseTags(raw)) {
        byLower.putIfAbsent(tg.toLowerCase(), () => tg);
      }
    }
    for (final tx in transactions) {
      if (tx.tag.isEmpty) continue;
      for (final tg in parseTags(tx.tag)) {
        byLower.putIfAbsent(tg.toLowerCase(), () => tg);
      }
    }
    final list = byLower.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Returns entry count, total expense, and total income keyed by canonical tag name from [allTags].
  Map<String, ({int count, double expense, double income})> tagStats() {
    final canonical = {for (final tg in allTags) tg.toLowerCase(): tg};
    final counts = <String, int>{};
    final exps = <String, double>{};
    final incs = <String, double>{};

    for (final tx in transactions) {
      if (tx.tag.isEmpty) continue;
      for (final raw in parseTags(tx.tag)) {
        final key = canonical[raw.toLowerCase()] ?? raw;
        counts[key] = (counts[key] ?? 0) + 1;
        if (tx.type == TxnType.expense) {
          exps[key] = (exps[key] ?? 0) + tx.amount;
        } else if (tx.type == TxnType.income) {
          incs[key] = (incs[key] ?? 0) + tx.amount;
        } else if (tx.fee > 0) {
          exps[key] = (exps[key] ?? 0) + tx.fee;
        }
      }
    }

    return {
      for (final tg in allTags)
        tg: (count: counts[tg] ?? 0, expense: exps[tg] ?? 0, income: incs[tg] ?? 0),
    };
  }

  Future<void> _persistManagedTags() async {
    await _prefs?.setStringList('managed_tags', managedTags);
  }

  Future<void> addTag(String rawName) async {
    final clean = rawName.trim().replaceFirst(RegExp(r'^#+'), '').trim();
    if (clean.isEmpty) return;
    if (managedTags.any((t) => t.toLowerCase() == clean.toLowerCase())) return;
    managedTags.add(clean);
    managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    await _persistManagedTags();
    notifyListeners();
  }

  /// Renames [oldName] to [newName] (or merges into [newName] if it already exists) across
  /// `managedTags` and every transaction atomically. Returns the number of updated transactions.
  Future<int> renameTag(String oldName, String newName) async {
    final oldLower = oldName.trim().toLowerCase();
    final cleanNew = newName.trim().replaceFirst(RegExp(r'^#+'), '').trim();
    if (oldLower.isEmpty || cleanNew.isEmpty) return 0;

    final updates = <String, String>{};
    for (final tx in transactions) {
      if (tx.tag.isEmpty) continue;
      final list = parseTags(tx.tag);
      if (!list.any((t) => t.toLowerCase() == oldLower)) continue;
      final replaced = list.map((t) => t.toLowerCase() == oldLower ? cleanNew : t);
      updates[tx.id] = joinTags(replaced);
    }

    if (updates.isNotEmpty) {
      await _db.updateTransactionTagsBatch(updates);
    }

    managedTags.removeWhere((t) => t.toLowerCase() == oldLower);
    if (!managedTags.any((t) => t.toLowerCase() == cleanNew.toLowerCase())) {
      managedTags.add(cleanNew);
    }
    managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    await _persistManagedTags();

    // Update any active tag filter referencing oldName.
    if (activeListFilter.tags.any((t) => t.toLowerCase() == oldLower)) {
      final nextFilterTags = parseTags(
        activeListFilter.tags.map((t) => t.toLowerCase() == oldLower ? cleanNew : t).join(','),
      );
      activeListFilter = activeListFilter.copyWith(tags: nextFilterTags);
    }

    await reloadAll();
    return updates.length;
  }

  /// Deletes [name] from `managedTags` and strips it from every transaction (without deleting transactions).
  Future<int> deleteTag(String name) async {
    final lower = name.trim().toLowerCase();
    if (lower.isEmpty) return 0;

    final updates = <String, String>{};
    for (final tx in transactions) {
      if (tx.tag.isEmpty) continue;
      final list = parseTags(tx.tag);
      if (!list.any((t) => t.toLowerCase() == lower)) continue;
      updates[tx.id] = joinTags(list.where((t) => t.toLowerCase() != lower));
    }

    if (updates.isNotEmpty) {
      await _db.updateTransactionTagsBatch(updates);
    }

    managedTags.removeWhere((t) => t.toLowerCase() == lower);
    await _persistManagedTags();

    if (activeListFilter.tags.any((t) => t.toLowerCase() == lower)) {
      final nextTags = activeListFilter.tags.where((t) => t.toLowerCase() != lower).toList();
      activeListFilter = activeListFilter.copyWith(tags: nextTags);
    }

    await reloadAll();
    return updates.length;
  }

  Future<void> setTwoColumnAccountPicker(bool val) async {
    twoColumnAccountPicker = val;
    await _prefs?.setBool('two_col_acc_picker', val);
    notifyListeners();
  }

  Future<void> setTwoColumnCategoryPicker(bool val) async {
    twoColumnCategoryPicker = val;
    await _prefs?.setBool('two_col_cat_picker', val);
    notifyListeners();
  }

  Future<void> setTxHeaderExpanded(bool val) async {
    txHeaderExpanded = val;
    await _prefs?.setBool('tx_header_expanded', val);
    notifyListeners();
  }

  Future<void> setTxBarShowIncome(bool val) async {
    txBarShowIncome = val;
    await _prefs?.setBool('tx_bar_show_income', val);
    notifyListeners();
  }

  Future<void> setTxBarShowExpense(bool val) async {
    txBarShowExpense = val;
    await _prefs?.setBool('tx_bar_show_expense', val);
    notifyListeners();
  }

  bool isGroupCollapsed(String groupKey) => collapsedAccountGroups.contains(groupKey);

  Future<void> toggleGroupCollapsed(String groupKey) async {
    if (collapsedAccountGroups.contains(groupKey)) {
      collapsedAccountGroups.remove(groupKey);
    } else {
      collapsedAccountGroups.add(groupKey);
    }
    await _prefs?.setStringList('collapsed_account_groups', collapsedAccountGroups.toList());
    notifyListeners();
  }

  void requestResetTransToToday() {
    selectedMonth = currentFinancialMonth;
    transResetTick++;
    notifyListeners();
  }

  void requestResetStatsToToday() {
    selectedMonth = currentFinancialMonth;
    statsResetTick++;
    notifyListeners();
  }

  void setActiveListFilter(TxFilter filter) {
    activeListFilter = filter;
    notifyListeners();
  }

  Future<void> reorderCategories(TxnType type, List<Category> reordered) async {
    for (var i = 0; i < reordered.length; i++) {
      await _db.upsertCategory(reordered[i].copyWith(sortOrder: i));
    }
    await reloadAll();
  }

  List<({String label, double amount})> sixMonthCategoryTrend(String categoryId, TxnType type) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final now = selectedMonth;
    return List.generate(6, (i) {
      final m = DateTime(now.year, now.month - (5 - i));
      final (s, e) = cycleWindow(m.year, m.month);
      double total = 0;
      for (final t in transactionsInRange(s, e)) {
        if (t.type == type && (t.categoryId ?? 'other') == categoryId) total += t.amount;
      }
      return (label: names[m.month - 1], amount: total);
    });
  }

  /// Monthly trend bars for a category, optionally filtered to a set of subcategories.
  List<({DateTime month, String label, double amount})> monthlyTrendForCategory({
    required String categoryId,
    required TxnType type,
    required DateTime anchorMonth,
    int months = 6,
    Set<String> subcategories = const {},
  }) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final filterSubs = subcategories.isNotEmpty;
    return List.generate(months, (i) {
      final m = DateTime(anchorMonth.year, anchorMonth.month - (months - 1 - i));
      final (s, e) = cycleWindow(m.year, m.month);
      double total = 0;
      for (final t in transactionsInRange(s, e)) {
        if (t.type != type || (t.categoryId ?? 'other') != categoryId) continue;
        if (filterSubs && !subcategories.contains(t.subcategory ?? 'General')) continue;
        total += t.amount;
      }
      return (month: m, label: names[m.month - 1], amount: total);
    });
  }

  /// Daily bar series for a category (supports scrubbing & historical scrolling).
  List<({DateTime date, String label, double amount})> dailyBarsForCategory({
    required String categoryId,
    required TxnType type,
    required DateTime endDate,
    int days = 30,
    Set<String> subcategories = const {},
  }) {
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final start = end.subtract(Duration(days: days - 1));
    final byDay = <String, double>{};
    final filterSubs = subcategories.isNotEmpty;
    for (final t in transactions) {
      if (t.type != type || (t.categoryId ?? 'other') != categoryId) continue;
      if (filterSubs && !subcategories.contains(t.subcategory ?? 'General')) continue;
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(start) || d.isAfter(end)) continue;
      final k = '${d.year}-${d.month}-${d.day}';
      byDay[k] = (byDay[k] ?? 0) + t.amount;
    }
    return List.generate(days, (i) {
      final d = start.add(Duration(days: i));
      final k = '${d.year}-${d.month}-${d.day}';
      return (
        date: d,
        label: DateFormat('d MMM').format(d),
        amount: byDay[k] ?? 0,
      );
    });
  }

  List<Txn> transactionsForAccount(String accountId) {
    return transactions
        .where((t) => t.accountId == accountId || t.toAccountId == accountId)
        .toList();
  }

  List<Category> categoriesFor(TxnType type) =>
      categories.where((c) => c.type == type).toList();

  double budgetSpent(Budget b) {
    final list = activeMonthTxns;
    if (b.categoryId == null) return totalsFor(list).expense;
    return list
        .where((t) =>
            t.type == TxnType.expense &&
            t.categoryId == b.categoryId &&
            (b.subcategory == null || t.subcategory == b.subcategory))
        .fold<double>(0, (acc, t) => acc + t.amount);
  }

  // ---- MUTATIONS WITH UNDO ----
  Future<void> addTransaction(Txn tx) async {
    await _db.insertTransaction(tx);
    await reloadAll();
  }

  Future<void> updateTransaction(Txn oldTx, Txn newTx) async {
    await _db.updateTransaction(oldTx, newTx);
    await reloadAll();
  }

  Future<void> deleteTransaction(Txn tx, {bool withUndo = true}) async {
    await _db.deleteTransaction(tx);
    await reloadAll();
    if (withUndo) {
      final label = tx.note.isNotEmpty
          ? 'Deleted "${tx.note}"'
          : 'Deleted ${fmt(tx.amount, allowHide: false)} entry';
      registerUndo(
        label: label,
        onUndo: () async {
          await _db.insertTransaction(tx);
          await reloadAll();
        },
      );
    }
  }

  /// Atomically deletes multiple selected transactions and registers a single 30s Undo for the whole batch.
  Future<void> deleteTransactionsBatch(List<Txn> list, {bool withUndo = true}) async {
    if (list.isEmpty) return;
    final snapshot = List<Txn>.from(list);
    await _db.deleteTransactionsBatch(snapshot);
    await reloadAll();
    if (withUndo) {
      final label = snapshot.length == 1
          ? (snapshot.first.note.isNotEmpty
              ? 'Deleted "${snapshot.first.note}"'
              : 'Deleted 1 entry')
          : 'Deleted ${snapshot.length} entries';
      registerUndo(
        label: label,
        onUndo: () async {
          await _db.restoreTransactionsBatch(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<void> toggleStarred(Txn tx) async {
    final updated = tx.copyWith(isStarred: !tx.isStarred);
    await _db.updateTransaction(tx, updated);
    await reloadAll();
  }

  Future<void> saveAccount(Account a) async {
    await _db.upsertAccount(a);
    await reloadAll();
  }

  Future<void> setDefaultVerifyValidDays(int days) async {
    defaultVerifyValidDays = days.clamp(1, 365);
    await _prefs?.setInt('default_verify_valid_days', defaultVerifyValidDays);
    notifyListeners();
  }

  Future<void> markAccountVerified(Account a) async {
    final updated = a.copyWith(lastVerifiedAt: DateTime.now());
    await _db.upsertAccount(updated);
    await reloadAll();
  }

  Future<void> clearAccountVerification(Account a) async {
    final updated = a.copyWith(clearLastVerifiedAt: true);
    await _db.upsertAccount(updated);
    await reloadAll();
  }

  Future<void> setAccountVerifyValidDays(Account a, int? days) async {
    final updated = days == null
        ? a.copyWith(clearVerifyValidDays: true)
        : a.copyWith(verifyValidDays: days.clamp(1, 365));
    await _db.upsertAccount(updated);
    await reloadAll();
  }

  /// Formats a primary-currency balance in an account's native currency/unit (e.g. Reward Points `PTS`).
  String fmtNativeFromPrimary(double primaryAmount, String currencyCode, {bool allowHide = true}) {
    if (allowHide && hideBalances) return '${symbolForCurrency(currencyCode)}•••••';
    final rate = rateToPrimaryFor(currencyCode);
    final nativeVal = rate > 0 ? primaryAmount / rate : primaryAmount;
    final sym = symbolForCurrency(currencyCode);
    final whole = (nativeVal - nativeVal.roundToDouble()).abs() < 0.01;
    final numStr = NumberFormat(whole ? '#,##0' : '#,##0.00', 'en_US').format(nativeVal.abs());
    return '${nativeVal < -0.005 ? '-' : ''}$numStr $sym';
  }

  Future<void> setAccountDisabled(Account a, bool disabled, {bool withUndo = true}) async {
    final updated = a.copyWith(isDisabled: disabled);
    await _db.upsertAccount(updated);
    await reloadAll();
    if (disabled && withUndo) {
      registerUndo(
        label: 'Disabled "${a.name}"',
        onUndo: () async {
          await _db.upsertAccount(a);
          await reloadAll();
        },
      );
    }
  }

  Future<void> deleteAccount(String id, {bool withUndo = true}) async {
    final snapshot = accountMap[id];
    await _db.deleteAccount(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted "${snapshot.name}"',
        onUndo: () async {
          await _db.upsertAccount(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<void> saveCategory(Category c) async {
    await _db.upsertCategory(c);
    await reloadAll();
  }

  Future<void> deleteCategory(String id, {bool withUndo = true}) async {
    final snapshot = categoryMap[id];
    await _db.deleteCategory(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted "${snapshot.name}"',
        onUndo: () async {
          await _db.upsertCategory(snapshot);
          await reloadAll();
        },
      );
    }
  }

  /// Atomically migrates matching transactions (and optionally bookmarks, recurring rules,
  /// budgets, subcategory icons, and source cleanup) from one category/subcategory scope to another.
  /// Returns a [CategoryMigrationResult] carrying a full undo snapshot.
  Future<CategoryMigrationResult> executeCategoryMigration(
    CategoryMigrationPlan plan,
  ) async {
    final srcCat = categoryMap[plan.sourceCategoryId];
    final dstCat = categoryMap[plan.targetCategoryId];
    if (srcCat == null || dstCat == null) {
      throw StateError('Source or destination category not found.');
    }

    final changes = previewCategoryMigration(plan: plan, transactions: transactions);
    final txUpdates = changes
        .map((c) => (
              id: c.tx.id,
              categoryId: c.newCategoryId,
              subcategory: c.newSubcategory,
              tag: c.newTag,
            ))
        .toList();

    final prevCategories = <Category>[srcCat, if (dstCat.id != srcCat.id) dstCat];
    final upsertCategories = <Category>[];
    final deleteCategoryIds = <String>[];

    // Ensure destination category contains any new/kept subcategory names & optional icons.
    var nextDstSubs = List<String>.from(dstCat.subcategories);
    var nextDstIcons = Map<String, String>.from(dstCat.subcategoryIcons);
    var dstChanged = false;

    void ensureTargetSub(String name, {String? copyIconFromSub}) {
      if (name.trim().isEmpty) return;
      if (!nextDstSubs.contains(name)) {
        nextDstSubs.add(name);
        dstChanged = true;
      }
      if (plan.copySubIcons && !nextDstIcons.containsKey(name)) {
        final srcIcon = copyIconFromSub != null
            ? srcCat.subcategoryIcons[copyIconFromSub]
            : null;
        final fallback = srcIcon ??
            (plan.sourceSubcategories.length == 1
                ? srcCat.subcategoryIcons[plan.sourceSubcategories.first]
                : null);
        if (fallback != null && fallback.isNotEmpty) {
          nextDstIcons[name] = fallback;
          dstChanged = true;
        }
      }
    }

    if (plan.targetSubMode == MigrationTargetSubMode.specific) {
      final tName = plan.targetSubcategory?.trim() ?? '';
      if (tName.isNotEmpty) {
        ensureTargetSub(tName);
      }
    } else if (plan.targetSubMode == MigrationTargetSubMode.keepOriginal) {
      for (final c in changes) {
        final sub = c.newSubcategory;
        if (sub != null && sub.isNotEmpty) {
          ensureTargetSub(sub, copyIconFromSub: c.oldSubcategory);
        }
      }
    }

    // Optional source subcategory cleanup (only removes subcategories that have 0 remaining txns).
    var removedSubCount = 0;
    var nextSrcSubs = List<String>.from(srcCat.subcategories);
    var nextSrcIcons = Map<String, String>.from(srcCat.subcategoryIcons);
    var srcChanged = false;

    if (plan.deleteSourceSubcategoriesIfEmpty && plan.subScope == MigrationSubScope.specific) {
      final movedById = {for (final c in changes) c.tx.id: c};
      for (final sub in plan.sourceSubcategories) {
        // Don't delete if target IS the exact same category & subcategory!
        if (plan.isSameCategory &&
            plan.targetSubMode == MigrationTargetSubMode.specific &&
            plan.targetSubcategory?.trim() == sub) {
          continue;
        }
        if (plan.isSameCategory && plan.targetSubMode == MigrationTargetSubMode.keepOriginal) {
          continue;
        }
        var stillUsed = false;
        for (final tx in transactions) {
          final effCat = movedById[tx.id]?.newCategoryId ?? tx.categoryId;
          final effSub = movedById[tx.id]?.newSubcategory ?? tx.subcategory;
          if (tx.type == plan.type && effCat == plan.sourceCategoryId && effSub == sub) {
            stillUsed = true;
            break;
          }
        }
        if (!stillUsed && nextSrcSubs.remove(sub)) {
          nextSrcIcons.remove(sub);
          removedSubCount++;
          srcChanged = true;
        }
      }
    }

    if (plan.isSameCategory) {
      // Merge both sub lists/icons cleanly into one updated Category row.
      final mergedSubs = <String>[...nextDstSubs];
      if (srcChanged) {
        mergedSubs.removeWhere((s) => !nextSrcSubs.contains(s));
      }
      final mergedIcons = Map<String, String>.from(nextDstIcons);
      if (srcChanged) {
        mergedIcons.removeWhere((k, _) => !mergedSubs.contains(k));
      }
      if (dstChanged || srcChanged) {
        upsertCategories.add(dstCat.copyWith(
          subcategories: mergedSubs,
          subcategoryIcons: mergedIcons,
        ));
      }
    } else {
      if (dstChanged) {
        upsertCategories.add(dstCat.copyWith(
          subcategories: nextDstSubs,
          subcategoryIcons: nextDstIcons,
        ));
      }
      if (plan.deleteSourceCategoryIfEmpty) {
        final remainingWhole = remainingTxCountInSource(
          plan: plan,
          allTransactions: transactions,
          changes: changes,
          wholeCategory: true,
        );
        if (remainingWhole == 0) {
          deleteCategoryIds.add(srcCat.id);
        } else if (srcChanged) {
          upsertCategories.add(srcCat.copyWith(
            subcategories: nextSrcSubs,
            subcategoryIcons: nextSrcIcons,
          ));
        }
      } else if (srcChanged) {
        upsertCategories.add(srcCat.copyWith(
          subcategories: nextSrcSubs,
          subcategoryIcons: nextSrcIcons,
        ));
      }
    }

    // Optional Bookmarks update
    final prevBookmarks = <Bookmark>[];
    final upsertBookmarks = <Bookmark>[];
    if (plan.updateBookmarks) {
      for (final bm in bookmarks) {
        if (!plan.matchesCategoryAndSub(bm.type, bm.categoryId, bm.subcategory)) continue;
        final nextSub = plan.resolveTargetSubcategory(bm.subcategory);
        if (bm.categoryId == plan.targetCategoryId && (bm.subcategory ?? '') == (nextSub ?? '')) {
          continue;
        }
        prevBookmarks.add(bm);
        upsertBookmarks.add(Bookmark(
          id: bm.id,
          label: bm.label,
          type: bm.type,
          amount: bm.amount,
          accountId: bm.accountId,
          toAccountId: bm.toAccountId,
          categoryId: plan.targetCategoryId,
          subcategory: nextSub,
          note: bm.note,
        ));
      }
    }

    // Optional Recurring Rules update
    final prevRecurring = <RecurringRule>[];
    final upsertRecurring = <RecurringRule>[];
    if (plan.updateRecurring) {
      for (final r in recurringRules) {
        if (!plan.matchesCategoryAndSub(r.type, r.categoryId, r.subcategory)) continue;
        final nextSub = plan.resolveTargetSubcategory(r.subcategory);
        if (r.categoryId == plan.targetCategoryId && (r.subcategory ?? '') == (nextSub ?? '')) {
          continue;
        }
        prevRecurring.add(r);
        upsertRecurring.add(r.copyWith(
          categoryId: plan.targetCategoryId,
          subcategory: nextSub,
          clearSubcategory: nextSub == null,
        ));
      }
    }

    // Optional Budgets move / merge (expense budgets)
    final prevBudgets = <Budget>[];
    final upsertBudgets = <Budget>[];
    final deleteBudgetIds = <String>[];
    if (plan.moveBudgets && plan.type == TxnType.expense) {
      final matching = budgets
          .where((b) => plan.matchesCategoryAndSub(TxnType.expense, b.categoryId, b.subcategory))
          .toList();
      final byScope = <String, Budget>{
        for (final b in budgets) '${b.categoryId ?? ''}|${b.subcategory ?? ''}': b,
      };
      for (final b in matching) {
        final nextSub = plan.resolveTargetSubcategory(b.subcategory);
        final targetKey = '${plan.targetCategoryId}|${nextSub ?? ''}';
        if (b.categoryId == plan.targetCategoryId && (b.subcategory ?? '') == (nextSub ?? '')) {
          continue;
        }
        prevBudgets.add(b);
        final existingTarget = byScope[targetKey];
        if (existingTarget != null && existingTarget.id != b.id) {
          // Merge limit into existing target budget
          if (!prevBudgets.any((pb) => pb.id == existingTarget.id)) {
            prevBudgets.add(existingTarget);
          }
          final merged = Budget(
            id: existingTarget.id,
            categoryId: existingTarget.categoryId,
            subcategory: existingTarget.subcategory,
            limitAmount: existingTarget.limitAmount + b.limitAmount,
            alertThreshold: existingTarget.alertThreshold,
            rollover: existingTarget.rollover,
          );
          byScope[targetKey] = merged;
          upsertBudgets.removeWhere((ub) => ub.id == merged.id);
          upsertBudgets.add(merged);
          deleteBudgetIds.add(b.id);
        } else {
          final moved = Budget(
            id: b.id,
            categoryId: plan.targetCategoryId,
            subcategory: nextSub,
            limitAmount: b.limitAmount,
            alertThreshold: b.alertThreshold,
            rollover: b.rollover,
          );
          byScope[targetKey] = moved;
          upsertBudgets.add(moved);
        }
      }
    }

    await _db.applyCategoryMigrationBatch(
      txUpdates: txUpdates,
      upsertCategories: upsertCategories,
      deleteCategoryIds: deleteCategoryIds,
      upsertBookmarks: upsertBookmarks,
      upsertRecurring: upsertRecurring,
      upsertBudgets: upsertBudgets,
      deleteBudgetIds: deleteBudgetIds,
    );

    // Ensure any newly added tags are also tracked in managedTags
    if (plan.tagAction == MigrationTagAction.add ||
        plan.tagAction == MigrationTagAction.replace) {
      var tagsDirty = false;
      for (final raw in parseTags(plan.tags.join(','))) {
        if (!managedTags.any((m) => m.toLowerCase() == raw.toLowerCase())) {
          managedTags.add(raw);
          tagsDirty = true;
        }
      }
      if (tagsDirty) {
        managedTags.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        await _persistManagedTags();
      }
    }

    if (deleteCategoryIds.contains(srcCat.id) && fixedCategoryIds.remove(srcCat.id)) {
      await _prefs?.setStringList('fixed_category_ids', fixedCategoryIds.toList());
    }

    await reloadAll();

    return CategoryMigrationResult(
      txCount: txUpdates.length,
      bookmarkCount: upsertBookmarks.length,
      recurringCount: upsertRecurring.length,
      budgetCount: prevBudgets.isEmpty ? 0 : (upsertBudgets.length + deleteBudgetIds.length),
      removedSubCount: removedSubCount,
      deletedSourceCategory: deleteCategoryIds.isNotEmpty,
      undoState: CategoryMigrationUndoState(
        txChanges: changes,
        previousCategories: prevCategories,
        previousBookmarks: prevBookmarks,
        previousRecurring: prevRecurring,
        previousBudgets: prevBudgets,
        deletedCategoryId: deleteCategoryIds.isEmpty ? null : deleteCategoryIds.first,
      ),
    );
  }

  /// Restores every transaction, category, bookmark, recurring rule, and budget touched
  /// by a previous [executeCategoryMigration] call atomically.
  Future<void> undoCategoryMigration(CategoryMigrationUndoState undo) async {
    final txUpdates = undo.txChanges
        .map((c) => (
              id: c.tx.id,
              categoryId: c.oldCategoryId,
              subcategory: c.oldSubcategory,
              tag: c.oldTag,
            ))
        .toList();
    await _db.applyCategoryMigrationBatch(
      txUpdates: txUpdates,
      upsertCategories: undo.previousCategories,
      upsertBookmarks: undo.previousBookmarks,
      upsertRecurring: undo.previousRecurring,
      upsertBudgets: undo.previousBudgets,
    );
    await reloadAll();
  }

  Future<void> saveBudget(Budget b) async {
    await _db.upsertBudget(b);
    await reloadAll();
  }

  Future<void> deleteBudget(String id, {bool withUndo = true}) async {
    final snapshot = budgets.where((b) => b.id == id).firstOrNull;
    await _db.deleteBudget(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted budget',
        onUndo: () async {
          await _db.upsertBudget(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<void> saveRecurringRule(RecurringRule r) async {
    await _db.upsertRecurringRule(r);
    // Keep linked SIP plan title synced when edited from Repeat & Auto-Log screen.
    final idx = investmentSipPlans.indexWhere((s) => s.recurringRuleId == r.id);
    if (idx >= 0 && investmentSipPlans[idx].title != r.title) {
      investmentSipPlans[idx] = investmentSipPlans[idx].copyWith(title: r.title);
      await _persistInvestmentSips();
    }
    await reloadAll();
  }

  Future<void> deleteRecurringRule(String id, {bool withUndo = true}) async {
    final snapshot = recurringRules.where((r) => r.id == id).firstOrNull;
    await _db.deleteRecurringRule(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted "${snapshot.title}"',
        onUndo: () async {
          await _db.upsertRecurringRule(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<int> processDueRecurring() async {
    final now = DateTime.now();
    int generated = 0;
    for (final rule in List<RecurringRule>.from(recurringRules)) {
      if (!rule.isActive) continue;
      final isSip = sipForRecurringRule(rule.id) != null;
      var due = rule.nextDueDate;
      var updated = false;
      int safety = 0;
      while (!due.isAfter(now) && safety < 24) {
        if (rule.endDate != null && due.isAfter(rule.endDate!)) break;
        final tx = Txn(
          id: generateId('rec_tx'),
          type: rule.type,
          amount: rule.amount,
          accountId: rule.accountId,
          toAccountId: rule.toAccountId,
          fee: rule.fee,
          categoryId: rule.categoryId,
          subcategory: rule.subcategory,
          date: due,
          note: rule.note.isEmpty ? rule.title : rule.note,
          tag: isSip ? 'sip' : '',
          isRecurringInstance: true,
          recurringRuleId: rule.id,
        );
        await _db.insertTransaction(tx);
        generated++;
        due = nextRecurringDate(due, rule.frequency, monthDays: rule.monthDays);
        updated = true;
        safety++;
      }
      if (updated) {
        await _db.upsertRecurringRule(rule.copyWith(nextDueDate: due));
      }
    }
    if (generated > 0) await reloadAll();
    return generated;
  }

  Future<void> triggerRecurringNow(RecurringRule rule) async {
    final now = DateTime.now();
    final isSip = sipForRecurringRule(rule.id) != null;
    final tx = Txn(
      id: generateId('rec_tx'),
      type: rule.type,
      amount: rule.amount,
      accountId: rule.accountId,
      toAccountId: rule.toAccountId,
      fee: rule.fee,
      categoryId: rule.categoryId,
      subcategory: rule.subcategory,
      date: now,
      note: rule.note.isEmpty ? rule.title : rule.note,
      tag: isSip ? 'sip' : '',
      isRecurringInstance: true,
      recurringRuleId: rule.id,
    );
    await _db.insertTransaction(tx);
    await _db.upsertRecurringRule(
      rule.copyWith(nextDueDate: nextRecurringDate(rule.nextDueDate, rule.frequency, monthDays: rule.monthDays)),
    );
    await reloadAll();
  }

  Future<void> saveBookmark(Bookmark bm) async {
    await _db.upsertBookmark(bm);
    await reloadAll();
  }

  Future<void> reorderBookmarks(List<Bookmark> reordered) async {
    for (var i = 0; i < reordered.length; i++) {
      await _db.upsertBookmark(reordered[i].copyWith(sortOrder: i));
    }
    await reloadAll();
  }

  Future<void> deleteBookmark(String id, {bool withUndo = true}) async {
    final snapshot = bookmarks.where((b) => b.id == id).firstOrNull;
    await _db.deleteBookmark(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted "${snapshot.label}"',
        onUndo: () async {
          await _db.upsertBookmark(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<void> quickLogBookmark(Bookmark bm) async {
    final tx = Txn(
      id: generateId('tx'),
      type: bm.type,
      amount: bm.amount,
      accountId: bm.accountId,
      toAccountId: bm.toAccountId,
      categoryId: bm.categoryId,
      subcategory: bm.subcategory,
      date: DateTime.now(),
      note: bm.note.isEmpty ? bm.label : bm.note,
    );
    await addTransaction(tx);
  }

  Future<void> saveQuickNote(QuickNote note) async {
    await _db.upsertQuickNote(note);
    await reloadAll();
  }

  Future<void> deleteQuickNote(String id, {bool withUndo = true}) async {
    final snapshot = quickNotes.where((n) => n.id == id).firstOrNull;
    await _db.deleteQuickNote(id);
    await reloadAll();
    if (withUndo && snapshot != null) {
      registerUndo(
        label: 'Deleted note "${snapshot.title}"',
        onUndo: () async {
          await _db.upsertQuickNote(snapshot);
          await reloadAll();
        },
      );
    }
  }

  Future<void> clearToFreshWorkspace() async {
    await _db.resetToEmpty();
    await dismissSampleBanner();
    dismissUndo();
    await reloadAll();
  }

  Future<void> loadSampleWorkspace() async {
    await _db.reloadSampleData();
    showSampleBanner = true;
    await _prefs?.setBool('show_sample_banner', true);
    dismissUndo();
    await reloadAll();
  }

  Future<void> importExcelReplace(MoneyManagerImportResult res) async {
    await _db.replaceWithImportedData(res);
    if (kDefaultCurrencies.any((c) => c.code == res.currencyCode)) {
      primaryCurrency = res.currencyCode;
      await _prefs?.setString('currency', primaryCurrency);
    }
    showSampleBanner = false;
    await _prefs?.setBool('show_sample_banner', false);
    dismissUndo();
    if (res.latestDate != null) {
      selectedMonth = DateTime(res.latestDate!.year, res.latestDate!.month);
    }
    await reloadAll();
  }

  Future<({int accountsAdded, int categoriesAdded, int transactionsAdded, int duplicatesSkipped})>
      importExcelMerge(MoneyManagerImportResult res) async {
    final stats = await _db.mergeImportedData(res);
    showSampleBanner = false;
    await _prefs?.setBool('show_sample_banner', false);
    await reloadAll();
    return stats;
  }

  /// Serializes all Ledgr settings & metadata (excluding biometric toggle so cross-device restore never locks you out).
  Map<String, String> buildFullBackupSettings() => {
        'theme': themeChoice.name,
        'default_dark_theme': defaultDarkTheme.name,
        'default_light_theme': defaultLightTheme.name,
        'liquid_glass_enabled': liquidGlassEnabled ? '1' : '0',
        'design_style': designStyle.name,
        'mono_accent_hex': monoAccentHex,
        'mono_corners': monoCorners.name,
        'mono_show_cover': monoShowCover ? '1' : '0',
        'atelier_mesh_intensity': atelierMeshIntensity.name,
        'show_net_worth_card': showNetWorthCard ? '1' : '0',
        'swipe_mode': swipeMode.name,
        'currency': primaryCurrency,
        'indian_grouping': indianGrouping ? '1' : '0',
        'month_start_day': monthStartDay.toString(),
        'month_start_mode': monthStartMode.name,
        'hide_balances': hideBalances ? '1' : '0',
        'haptics': hapticsEnabled ? '1' : '0',
        'default_verify_valid_days': defaultVerifyValidDays.toString(),
        'widget_account_group_key': widgetAccountGroupKey,
        'two_col_acc_picker': twoColumnAccountPicker ? '1' : '0',
        'two_col_cat_picker': twoColumnCategoryPicker ? '1' : '0',
        'tx_header_expanded': txHeaderExpanded ? '1' : '0',
        'tx_bar_show_income': txBarShowIncome ? '1' : '0',
        'tx_bar_show_expense': txBarShowExpense ? '1' : '0',
        'account_group_order': jsonEncode(accountGroupOrder),
        'collapsed_account_groups': jsonEncode(collapsedAccountGroups.toList()),
        'custom_account_groups': jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
        'custom_currencies': jsonEncode(customCurrencies.map((c) => c.toJson()).toList()),
        'loan_meta_map': jsonEncode(loanMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
        'purchase_emi_plans': jsonEncode(purchaseEmiPlans.map((e) => e.toJson()).toList()),
        'investment_meta_map': jsonEncode(investmentMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
        'investment_sip_plans': jsonEncode(investmentSipPlans.map((e) => e.toJson()).toList()),
        'managed_tags': jsonEncode(managedTags),
        'fixed_category_ids': jsonEncode(fixedCategoryIds.toList()),
        'auto_mark_recurring_fixed': autoMarkRecurringFixed ? '1' : '0',
        'savings_target_pct': savingsTargetPct.toString(),
        'card_util_warn_pct': cardUtilWarnPct.toString(),
        'card_util_high_pct': cardUtilHighPct.toString(),
        'insights_top_n': insightsTopN.toString(),
        'insights_sankey_fees': insightsIncludeFeesInSankey ? '1' : '0',
        'banner_budget_alerts': showBannerBudgetAlerts ? '1' : '0',
        'banner_low_balance': showBannerLowBalance ? '1' : '0',
        'banner_urgent_cards': showBannerUrgentCards ? '1' : '0',
        'banner_upcoming_loan': showBannerUpcomingLoan ? '1' : '0',
        'banner_ongoing_emis': showBannerOngoingEmis ? '1' : '0',
        'banner_upcoming_sips': showBannerUpcomingSips ? '1' : '0',
        'banner_insufficient_sip': showBannerInsufficientSip ? '1' : '0',
        'reminder_enabled': reminderEnabled ? '1' : '0',
        'reminder_hour': reminderHour.toString(),
        'reminder_minute': reminderMinute.toString(),
        'quick_parse_notif_enabled': quickParseNotifEnabled ? '1' : '0',
        'local_ai_enabled': localAiEnabled ? '1' : '0',
      };

  /// Non-destructively imports a Money Manager SQLite backup:
  /// - Preserves Ledgr-only settings (OLED theme, biometric lock, swipe mode, picker layout, last defaults).
  /// - Preserves Ledgr-only customization on matched entities (logos, skins, colors, icons, sub-icons, thresholds, receipts).
  /// - Merges custom account types & custom currencies without removing existing Ledgr ones.
  Future<
      ({
        int accountsMerged,
        int accountsAdded,
        int categoriesMerged,
        int categoriesAdded,
        int transactionsAdded,
        int transactionsUpdated,
        int budgetsUpserted,
        int recurringUpserted,
        int notesUpserted,
      })> importMoneyManagerSqlite(MoneyManagerSqliteData data) async {
    final p = _prefs;

    // 1. Merge custom account groups (preserving any existing Ledgr custom types)
    final existingGroupKeys = {for (final g in customAccountGroups) g.storageKey};
    for (final cg in data.customAccountGroups) {
      if (!existingGroupKeys.contains(cg.storageKey)) {
        customAccountGroups.add(cg);
        existingGroupKeys.add(cg.storageKey);
      }
    }
    await p?.setString(
      'custom_account_groups',
      jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
    );

    // 2. Merge group order (adopt MM order for imported groups while retaining Ledgr-only groups at end)
    final nextOrder = <String>[];
    for (final k in data.accountGroupOrder) {
      if (!nextOrder.contains(k)) nextOrder.add(k);
    }
    for (final k in accountGroupOrder) {
      if (!nextOrder.contains(k)) nextOrder.add(k);
    }
    accountGroupOrder = nextOrder;
    _ensureGroupOrderComplete();
    await p?.setStringList('account_group_order', accountGroupOrder);

    // 3. Merge custom currencies (keep existing Ledgr rate overrides unless currency is new)
    final existingCodes = {for (final c in customCurrencies) c.code.toUpperCase()};
    for (final cc in data.customCurrencies) {
      if (!existingCodes.contains(cc.code.toUpperCase())) {
        customCurrencies.add(cc);
        existingCodes.add(cc.code.toUpperCase());
      }
    }
    await p?.setString(
      'custom_currencies',
      jsonEncode(customCurrencies.map((c) => c.toJson()).toList()),
    );

    // 4. Smart DB merge (preserves all Ledgr-only entity metadata)
    final stats = await _db.mergeMoneyManagerSqlite(data);
    showSampleBanner = false;
    await p?.setBool('show_sample_banner', false);
    dismissUndo();
    await reloadAll();
    return stats;
  }

  Future<void> closeDatabaseForRestore() => _db.closeForRestore();

  /// Reloads SharedPreferences, reopens SQLite (triggering migrations if older), and refreshes widgets/UI.
  Future<void> reloadAfterCloudRestore() async {
    if (_prefs != null) {
      await _prefs!.reload();
    } else {
      _prefs = await SharedPreferences.getInstance();
    }
    _loadSettings();
    dismissUndo();
    await reloadAll();
  }

  Future<LedgrFullBackupData> importFullSqliteBackup(
    String tempPath, {
    Map<String, String> receiptPathMap = const {},
  }) async {
    final res = await _db.importFullSqliteBackup(tempPath, receiptPathMap: receiptPathMap);
    await _applyBackupSettings(res.data);
    return res.data;
  }

  LedgrFullBackupData buildFullBackupData() {
    return LedgrFullBackupData(
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      budgets: budgets,
      recurringRules: recurringRules,
      bookmarks: bookmarks,
      quickNotes: quickNotes,
      customAccountGroups: customAccountGroups,
      settings: buildFullBackupSettings(),
    );
  }

  Future<void> importFullBackup(LedgrFullBackupData data) async {
    await _db.replaceWithFullBackup(data);
    await _applyBackupSettings(data);
  }

  Future<void> _applyBackupSettings(LedgrFullBackupData data) async {
    final p = _prefs;
    if (data.customAccountGroups.isNotEmpty) {
      customAccountGroups = List<CustomAccountGroup>.from(data.customAccountGroups);
      await p?.setString(
        'custom_account_groups',
        jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
      );
    }

    final s = data.settings;
    if (s.containsKey('custom_account_groups')) {
      try {
        final decoded = jsonDecode(s['custom_account_groups']!) as List;
        customAccountGroups = decoded
            .map((e) => CustomAccountGroup.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        await p?.setString(
          'custom_account_groups',
          jsonEncode(customAccountGroups.map((g) => g.toJson()).toList()),
        );
      } catch (_) {}
    }
    if (s.containsKey('custom_currencies')) {
      try {
        final decoded = jsonDecode(s['custom_currencies']!) as List;
        customCurrencies = decoded
            .map((e) => CustomCurrency.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        await p?.setString(
          'custom_currencies',
          jsonEncode(customCurrencies.map((c) => c.toJson()).toList()),
        );
      } catch (_) {}
    }
    if (s.containsKey('loan_meta_map')) {
      try {
        final decoded = jsonDecode(s['loan_meta_map']!) as Map<String, dynamic>;
        loanMetaMap = decoded.map((k, v) => MapEntry(
              k,
              LoanMeta.fromJson(Map<String, dynamic>.from(v as Map)),
            ));
        await p?.setString(
          'loan_meta_map',
          jsonEncode(loanMetaMap.map((k, v) => MapEntry(k, v.toJson()))),
        );
      } catch (_) {}
    }
    if (s.containsKey('purchase_emi_plans')) {
      try {
        final decoded = jsonDecode(s['purchase_emi_plans']!) as List<dynamic>;
        purchaseEmiPlans = decoded
            .whereType<Map>()
            .map((m) => PurchaseEmiPlan.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        await _persistPurchaseEmiPlans();
      } catch (_) {}
    }
    if (s.containsKey('investment_meta_map')) {
      try {
        final decoded = jsonDecode(s['investment_meta_map']!) as Map<String, dynamic>;
        investmentMetaMap = decoded.map((k, v) => MapEntry(
              k,
              InvestmentMeta.fromJson(Map<String, dynamic>.from(v as Map)),
            ));
        await _persistInvestmentMeta();
      } catch (_) {}
    }
    if (s.containsKey('investment_sip_plans')) {
      try {
        final decoded = jsonDecode(s['investment_sip_plans']!) as List<dynamic>;
        investmentSipPlans = decoded
            .whereType<Map>()
            .map((m) => InvestmentSipPlan.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        await _persistInvestmentSips();
      } catch (_) {}
    }
    if (s.containsKey('theme')) {
      themeChoice = AppThemeChoice.values.firstWhere(
        (e) => e.name == s['theme'],
        orElse: () => themeChoice,
      );
      await p?.setString('theme', themeChoice.name);
    }
    if (s.containsKey('default_dark_theme')) {
      defaultDarkTheme = AppThemeChoice.values.firstWhere(
        (e) => e.name == s['default_dark_theme'] && e.isDarkChoice,
        orElse: () => defaultDarkTheme,
      );
      await p?.setString('default_dark_theme', defaultDarkTheme.name);
    }
    if (s.containsKey('default_light_theme')) {
      defaultLightTheme = AppThemeChoice.values.firstWhere(
        (e) => e.name == s['default_light_theme'] && e.isLightChoice,
        orElse: () => defaultLightTheme,
      );
      await p?.setString('default_light_theme', defaultLightTheme.name);
    }
    if (s.containsKey('liquid_glass_enabled')) {
      liquidGlassEnabled = s['liquid_glass_enabled'] == '1';
      await p?.setBool('liquid_glass_enabled', liquidGlassEnabled);
    }
    if (s.containsKey('design_style')) {
      designStyle = DesignSystemStyle.values.firstWhere(
        (e) => e.name == s['design_style'],
        orElse: () => designStyle,
      );
      await p?.setString('design_style', designStyle.name);
    }
    if (s.containsKey('mono_accent_hex') && (s['mono_accent_hex'] ?? '').isNotEmpty) {
      monoAccentHex = s['mono_accent_hex']!;
      await p?.setString('mono_accent_hex', monoAccentHex);
    }
    if (s.containsKey('mono_corners')) {
      monoCorners = MonoCorners.values.firstWhere(
        (e) => e.name == s['mono_corners'],
        orElse: () => monoCorners,
      );
      await p?.setString('mono_corners', monoCorners.name);
    }
    if (s.containsKey('mono_show_cover')) {
      monoShowCover = s['mono_show_cover'] == '1';
      await p?.setBool('mono_show_cover', monoShowCover);
    }
    if (s.containsKey('atelier_mesh_intensity')) {
      atelierMeshIntensity = AtelierMeshIntensity.values.firstWhere(
        (e) => e.name == s['atelier_mesh_intensity'],
        orElse: () => atelierMeshIntensity,
      );
      await p?.setString('atelier_mesh_intensity', atelierMeshIntensity.name);
    }
    if (s.containsKey('show_net_worth_card')) {
      showNetWorthCard = s['show_net_worth_card'] == '1';
      await p?.setBool('show_net_worth_card', showNetWorthCard);
    }
    if (s.containsKey('swipe_mode')) {
      swipeMode = SwipeMode.values.firstWhere(
        (e) => e.name == s['swipe_mode'],
        orElse: () => swipeMode,
      );
      await p?.setString('swipe_mode', swipeMode.name);
    }
    if (s.containsKey('currency') && s['currency']!.isNotEmpty) {
      primaryCurrency = s['currency']!;
      await p?.setString('currency', primaryCurrency);
    }
    if (s.containsKey('default_verify_valid_days')) {
      final parsedDays = int.tryParse(s['default_verify_valid_days'] ?? '');
      if (parsedDays != null && parsedDays >= 1) {
        defaultVerifyValidDays = parsedDays.clamp(1, 365);
        await p?.setInt('default_verify_valid_days', defaultVerifyValidDays);
      }
    }
    if (s.containsKey('indian_grouping')) {
      indianGrouping = s['indian_grouping'] == '1';
      await p?.setBool('indian_grouping', indianGrouping);
    }
    if (s.containsKey('month_start_day')) {
      monthStartDay = (int.tryParse(s['month_start_day']!) ?? monthStartDay).clamp(1, 31);
      await p?.setInt('month_start_day', monthStartDay);
    }
    if (s.containsKey('month_start_mode')) {
      monthStartMode = MonthStartModeMeta.fromName(s['month_start_mode']);
      await p?.setString('month_start_mode', monthStartMode.name);
    }
    if (s.containsKey('hide_balances')) {
      hideBalances = s['hide_balances'] == '1';
      await p?.setBool('hide_balances', hideBalances);
    }
    if (s.containsKey('haptics')) {
      hapticsEnabled = s['haptics'] == '1';
      await p?.setBool('haptics', hapticsEnabled);
    }
    if (s.containsKey('widget_account_group_key') && s['widget_account_group_key']!.isNotEmpty) {
      widgetAccountGroupKey = s['widget_account_group_key']!;
      await p?.setString('widget_account_group_key', widgetAccountGroupKey);
    }
    if (s.containsKey('two_col_acc_picker')) {
      twoColumnAccountPicker = s['two_col_acc_picker'] == '1';
      await p?.setBool('two_col_acc_picker', twoColumnAccountPicker);
    }
    if (s.containsKey('two_col_cat_picker')) {
      twoColumnCategoryPicker = s['two_col_cat_picker'] == '1';
      await p?.setBool('two_col_cat_picker', twoColumnCategoryPicker);
    }
    if (s.containsKey('tx_header_expanded')) {
      txHeaderExpanded = s['tx_header_expanded'] == '1';
      await p?.setBool('tx_header_expanded', txHeaderExpanded);
    }
    if (s.containsKey('tx_bar_show_income')) {
      txBarShowIncome = s['tx_bar_show_income'] == '1';
      await p?.setBool('tx_bar_show_income', txBarShowIncome);
    }
    if (s.containsKey('tx_bar_show_expense')) {
      txBarShowExpense = s['tx_bar_show_expense'] == '1';
      await p?.setBool('tx_bar_show_expense', txBarShowExpense);
    }
    if (s.containsKey('account_group_order')) {
      try {
        accountGroupOrder = List<String>.from(jsonDecode(s['account_group_order']!) as List);
      } catch (_) {}
    }
    if (s.containsKey('collapsed_account_groups')) {
      try {
        collapsedAccountGroups = Set<String>.from(jsonDecode(s['collapsed_account_groups']!) as List);
        await p?.setStringList('collapsed_account_groups', collapsedAccountGroups.toList());
      } catch (_) {}
    }
    if (s.containsKey('managed_tags')) {
      try {
        managedTags = parseTags((jsonDecode(s['managed_tags']!) as List).join(','));
        await p?.setStringList('managed_tags', managedTags);
      } catch (_) {}
    }
    if (s.containsKey('fixed_category_ids')) {
      try {
        fixedCategoryIds = Set<String>.from(jsonDecode(s['fixed_category_ids']!) as List);
        await p?.setStringList('fixed_category_ids', fixedCategoryIds.toList());
      } catch (_) {}
    }
    if (s.containsKey('auto_mark_recurring_fixed')) {
      autoMarkRecurringFixed = s['auto_mark_recurring_fixed'] == '1';
      await p?.setBool('auto_mark_recurring_fixed', autoMarkRecurringFixed);
    }
    if (s.containsKey('savings_target_pct')) {
      final parsed = int.tryParse(s['savings_target_pct'] ?? '');
      if (parsed != null) {
        savingsTargetPct = parsed.clamp(5, 80);
        await p?.setInt('savings_target_pct', savingsTargetPct);
      }
    }
    if (s.containsKey('card_util_warn_pct')) {
      final parsed = int.tryParse(s['card_util_warn_pct'] ?? '');
      if (parsed != null) {
        cardUtilWarnPct = parsed.clamp(10, 80);
        await p?.setInt('card_util_warn_pct', cardUtilWarnPct);
      }
    }
    if (s.containsKey('card_util_high_pct')) {
      final parsed = int.tryParse(s['card_util_high_pct'] ?? '');
      if (parsed != null) {
        cardUtilHighPct = parsed.clamp(cardUtilWarnPct + 5, 95);
        await p?.setInt('card_util_high_pct', cardUtilHighPct);
      }
    }
    if (s.containsKey('insights_top_n')) {
      final parsed = int.tryParse(s['insights_top_n'] ?? '');
      if (parsed != null) {
        insightsTopN = parsed.clamp(4, 12);
        await p?.setInt('insights_top_n', insightsTopN);
      }
    }
    if (s.containsKey('insights_sankey_fees')) {
      insightsIncludeFeesInSankey = s['insights_sankey_fees'] == '1';
      await p?.setBool('insights_sankey_fees', insightsIncludeFeesInSankey);
    }
    Future<void> restoreBool(String key, void Function(bool) apply) async {
      if (s.containsKey(key)) {
        final v = s[key] == '1';
        apply(v);
        await p?.setBool(key, v);
      }
    }
    await restoreBool('banner_budget_alerts', (v) => showBannerBudgetAlerts = v);
    await restoreBool('banner_low_balance', (v) => showBannerLowBalance = v);
    await restoreBool('banner_urgent_cards', (v) => showBannerUrgentCards = v);
    await restoreBool('banner_upcoming_loan', (v) => showBannerUpcomingLoan = v);
    await restoreBool('banner_ongoing_emis', (v) => showBannerOngoingEmis = v);
    await restoreBool('banner_upcoming_sips', (v) => showBannerUpcomingSips = v);
    await restoreBool('banner_insufficient_sip', (v) => showBannerInsufficientSip = v);
    await restoreBool('reminder_enabled', (v) => reminderEnabled = v);
    await restoreBool('quick_parse_notif_enabled', (v) => quickParseNotifEnabled = v);
    await restoreBool('local_ai_enabled', (v) => localAiEnabled = v);
    if (s.containsKey('reminder_hour')) {
      final parsed = int.tryParse(s['reminder_hour'] ?? '');
      if (parsed != null) {
        reminderHour = parsed.clamp(0, 23);
        await p?.setInt('reminder_hour', reminderHour);
      }
    }
    if (s.containsKey('reminder_minute')) {
      final parsed = int.tryParse(s['reminder_minute'] ?? '');
      if (parsed != null) {
        reminderMinute = parsed.clamp(0, 59);
        await p?.setInt('reminder_minute', reminderMinute);
      }
    }
    _ensureGroupOrderComplete();
    await p?.setStringList('account_group_order', accountGroupOrder);

    showSampleBanner = false;
    await p?.setBool('show_sample_banner', false);
    dismissUndo();
    await reloadAll();
  }

  // ---- INSIGHTS CUSTOMISATIONS ----
  Future<void> setFixedCategoryIds(Set<String> ids) async {
    fixedCategoryIds = Set<String>.from(ids);
    await _prefs?.setStringList('fixed_category_ids', fixedCategoryIds.toList());
    notifyListeners();
  }

  Future<void> setAutoMarkRecurringFixed(bool enabled) async {
    autoMarkRecurringFixed = enabled;
    await _prefs?.setBool('auto_mark_recurring_fixed', enabled);
    notifyListeners();
  }

  Future<void> setSavingsTargetPct(int pct) async {
    savingsTargetPct = pct.clamp(5, 80);
    await _prefs?.setInt('savings_target_pct', savingsTargetPct);
    notifyListeners();
  }

  Future<void> setCardUtilThresholds({required int warnPct, required int highPct}) async {
    cardUtilWarnPct = warnPct.clamp(10, 80);
    cardUtilHighPct = highPct.clamp(cardUtilWarnPct + 5, 95);
    await _prefs?.setInt('card_util_warn_pct', cardUtilWarnPct);
    await _prefs?.setInt('card_util_high_pct', cardUtilHighPct);
    notifyListeners();
  }

  Future<void> setInsightsTopN(int n) async {
    insightsTopN = n.clamp(4, 12);
    await _prefs?.setInt('insights_top_n', insightsTopN);
    notifyListeners();
  }

  Future<void> setInsightsIncludeFeesInSankey(bool include) async {
    insightsIncludeFeesInSankey = include;
    await _prefs?.setBool('insights_sankey_fees', include);
    notifyListeners();
  }

  // ---- HOME BANNER VISIBILITY TOGGLES ----
  Future<void> setBannerVisibility(String key, bool visible) async {
    switch (key) {
      case 'banner_budget_alerts':
        showBannerBudgetAlerts = visible;
      case 'banner_low_balance':
        showBannerLowBalance = visible;
      case 'banner_urgent_cards':
        showBannerUrgentCards = visible;
      case 'banner_upcoming_loan':
        showBannerUpcomingLoan = visible;
      case 'banner_ongoing_emis':
        showBannerOngoingEmis = visible;
      case 'banner_upcoming_sips':
        showBannerUpcomingSips = visible;
      case 'banner_insufficient_sip':
        showBannerInsufficientSip = visible;
      default:
        return;
    }
    await _prefs?.setBool(key, visible);
    notifyListeners();
  }

  // ---- DAILY REMINDER SETTINGS ----
  Future<void> setReminderSettings({
    bool? enabled,
    int? hour,
    int? minute,
  }) async {
    if (enabled != null) {
      reminderEnabled = enabled;
      await _prefs?.setBool('reminder_enabled', enabled);
    }
    if (hour != null) {
      reminderHour = hour.clamp(0, 23);
      await _prefs?.setInt('reminder_hour', reminderHour);
    }
    if (minute != null) {
      reminderMinute = minute.clamp(0, 59);
      await _prefs?.setInt('reminder_minute', reminderMinute);
    }
    notifyListeners();
  }

  Future<void> setQuickParseNotifEnabled(bool enabled) async {
    quickParseNotifEnabled = enabled;
    await _prefs?.setBool('quick_parse_notif_enabled', enabled);
    notifyListeners();
  }

  // ---- ON-DEVICE LOCAL AI MODE (GEMINI NANO SDK) ----
  Future<void> setLocalAiEnabled(bool enabled) async {
    localAiEnabled = enabled;
    await _prefs?.setBool('local_ai_enabled', enabled);
    notifyListeners();
  }

  // ---- LOCALLY CACHED DRAFTS (EXCLUDED FROM BACKUPS) ----
  int get pendingDraftCount => pendingDrafts.length;

  Future<void> _persistPendingDrafts() async {
    await _prefs?.setString(
      'pending_drafts',
      jsonEncode(pendingDrafts.map((d) => d.toJson()).toList()),
    );
  }

  Future<void> upsertPendingDrafts(List<PendingDraft> incoming) async {
    if (incoming.isEmpty) return;
    for (final d in incoming) {
      final idx = pendingDrafts.indexWhere((x) => x.id == d.id);
      if (idx >= 0) {
        pendingDrafts[idx] = d;
      } else {
        pendingDrafts.insert(0, d);
      }
    }
    pendingDrafts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await _persistPendingDrafts();
    notifyListeners();
  }

  Future<void> removePendingDraft(String id) async {
    final before = pendingDrafts.length;
    pendingDrafts.removeWhere((d) => d.id == id);
    if (pendingDrafts.length != before) {
      await _persistPendingDrafts();
      notifyListeners();
    }
  }

  Future<void> clearPendingDrafts() async {
    if (pendingDrafts.isEmpty) return;
    pendingDrafts = [];
    await _persistPendingDrafts();
    notifyListeners();
  }

  bool _drainingQuickInputs = false;

  /// Parses queued entries from the Quick Parse Box home-screen widget using the user's
  /// active parsing mode (offline Regex + history, or on-device Gemini Nano Local AI)
  /// and saves every parsed transaction directly into [pendingDrafts] (Bell icon).
  Future<int> processQuickInputQueue({
    Future<SmartParseResult> Function(String text)? parserOverride,
  }) async {
    if (_drainingQuickInputs) return 0;
    _drainingQuickInputs = true;
    try {
      final rawItems = parserOverride != null
          ? <String>[]
          : await ReminderService.drainQuickInputQueue();
      if (rawItems.isEmpty) return 0;
      return await ingestQuickInputTexts(rawItems, parserOverride: parserOverride);
    } finally {
      _drainingQuickInputs = false;
    }
  }

  /// Parses a list of raw quick-entry strings and appends all resulting drafts into [pendingDrafts].
  Future<int> ingestQuickInputTexts(
    List<String> texts, {
    Future<SmartParseResult> Function(String text)? parserOverride,
  }) async {
    var added = 0;
    final toAdd = <PendingDraft>[];
    for (final raw in texts) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final SmartParseResult res;
      if (parserOverride != null) {
        res = await parserOverride(clean);
      } else {
        res = await parseTextWithActiveMode(
          text: clean,
          localAiEnabled: localAiEnabled,
          accounts: accounts,
          categories: categories,
          history: transactions,
          primaryCurrency: primaryCurrency,
        );
      }
      for (final d in res.drafts) {
        toAdd.add(
          PendingDraft.fromVoiceDraft(
            d,
            source: res.source,
            rawText: res.snippet.isNotEmpty ? res.snippet : clean,
          ),
        );
        added++;
      }
    }
    if (toAdd.isNotEmpty) {
      await upsertPendingDrafts(toAdd);
    }
    return added;
  }

  // ---- UPCOMING SIPs THIS MONTH & INSUFFICIENT BALANCE ALERTS ----
  List<({
    InvestmentSipPlan plan,
    RecurringRule rule,
    Account sourceAccount,
    Account fundAccount,
    DateTime dueDate,
    double amount,
  })> upcomingSipsThisMonth({DateTime? nowOverride}) {
    final now = nowOverride ?? DateTime.now();
    final finMonth = financialMonthForDate(now, monthStartDay, mode: monthStartMode);
    final (cycleStart, cycleEndExclusive) =
        monthCycleWindow(finMonth.year, finMonth.month, monthStartDay, mode: monthStartMode);
    final cycleEndInclusive = cycleEndExclusive.subtract(const Duration(days: 1));
    final calendarMonthEnd = DateTime(now.year, now.month + 1, 0);
    // Cover the active financial cycle (e.g. Dec 30 -> Jan 27 for 2nd-last working day)
    // and never stop before the calendar month end if the cycle starts mid-month.
    final windowEnd = cycleEndInclusive.isAfter(calendarMonthEnd)
        ? cycleEndInclusive
        : calendarMonthEnd;
    final ruleById = {for (final r in recurringRules) r.id: r};
    final out = <({
      InvestmentSipPlan plan,
      RecurringRule rule,
      Account sourceAccount,
      Account fundAccount,
      DateTime dueDate,
      double amount,
    })>[];

    for (final plan in investmentSipPlans) {
      if (plan.isStopped || plan.recurringRuleId.isEmpty) continue;
      final rule = ruleById[plan.recurringRuleId];
      if (rule == null || !rule.isActive) continue;
      final src = accountMap[rule.accountId];
      final dst = accountMap[plan.accountId];
      if (src == null || dst == null) continue;
      if (src.isDisabled || dst.isDisabled) continue;

      final endLimit = rule.endDate != null
          ? DateTime(rule.endDate!.year, rule.endDate!.month, rule.endDate!.day)
          : null;
      var cursor = DateTime(rule.nextDueDate.year, rule.nextDueDate.month, rule.nextDueDate.day);
      var guard = 0;
      while (guard++ < 64) {
        if (cursor.isAfter(windowEnd)) break;
        if (endLimit != null && cursor.isAfter(endLimit)) break;
        if (!cursor.isBefore(cycleStart)) {
          out.add((
            plan: plan,
            rule: rule,
            sourceAccount: src,
            fundAccount: dst,
            dueDate: cursor,
            amount: rule.amount,
          ));
        }
        final next = nextRecurringDate(cursor, rule.frequency, monthDays: rule.monthDays);
        final nextDay = DateTime(next.year, next.month, next.day);
        if (!nextDay.isAfter(cursor)) break;
        cursor = nextDay;
      }
    }

    out.sort((a, b) {
      final dc = a.dueDate.compareTo(b.dueDate);
      if (dc != 0) return dc;
      return a.plan.title.toLowerCase().compareTo(b.plan.title.toLowerCase());
    });
    return out;
  }

  List<({
    Account sourceAccount,
    double requiredAmount,
    double currentBalance,
    double shortfall,
    List<({String title, String fundName, DateTime dueDate, double amount})> sips,
  })> insufficientSipBalanceAlerts({DateTime? nowOverride}) {
    final upcoming = upcomingSipsThisMonth(nowOverride: nowOverride);
    if (upcoming.isEmpty) return const [];

    final bySrc = <String, List<({
      InvestmentSipPlan plan,
      RecurringRule rule,
      Account sourceAccount,
      Account fundAccount,
      DateTime dueDate,
      double amount,
    })>>{};
    for (final item in upcoming) {
      if (item.sourceAccount.group.isLiability) continue;
      bySrc.putIfAbsent(item.sourceAccount.id, () => []).add(item);
    }

    final alerts = <({
      Account sourceAccount,
      double requiredAmount,
      double currentBalance,
      double shortfall,
      List<({String title, String fundName, DateTime dueDate, double amount})> sips,
    })>[];

    for (final entry in bySrc.entries) {
      final items = entry.value;
      final acc = items.first.sourceAccount;
      final totalReq = items.fold<double>(0, (s, x) => s + x.amount);
      if (acc.balance + 0.005 < totalReq) {
        alerts.add((
          sourceAccount: acc,
          requiredAmount: totalReq,
          currentBalance: acc.balance,
          shortfall: totalReq - acc.balance,
          sips: items
              .map((x) => (
                    title: x.plan.title,
                    fundName: x.fundAccount.name,
                    dueDate: x.dueDate,
                    amount: x.amount,
                  ))
              .toList(),
        ));
      }
    }

    alerts.sort((a, b) => b.shortfall.compareTo(a.shortfall));
    return alerts;
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }
}
