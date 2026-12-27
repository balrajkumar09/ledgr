import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../models/models.dart';
import 'formatters.dart';

/// Historical window selector used by trend/lookback plots in Insights.
/// Single-month plots remain scoped to the selected month switcher.
enum InsightsRangePreset { days30, days90, months6, fy, year1, custom }

extension InsightsRangePresetMeta on InsightsRangePreset {
  String get shortLabel => switch (this) {
        InsightsRangePreset.days30 => '30D',
        InsightsRangePreset.days90 => '90D',
        InsightsRangePreset.months6 => '6M',
        InsightsRangePreset.fy => 'FY',
        InsightsRangePreset.year1 => '1Y',
        InsightsRangePreset.custom => 'Custom',
      };
}

class ResolvedInsightsRange {
  const ResolvedInsightsRange({
    required this.start,
    required this.endExclusive,
    required this.label,
    required this.days,
    required this.months,
    required this.heatmapWeeks,
    required this.anchorMonth,
  });

  final DateTime start;
  final DateTime endExclusive;
  final String label;
  final int days;
  final int months;
  final int heatmapWeeks;
  final DateTime anchorMonth;

  DateTime get endInclusive => endExclusive.subtract(const Duration(days: 1));
}

// ──────────────────────────────────────────────────────────────
// Phase 1 Data Models: Cash Flow & Wealth Core
// ──────────────────────────────────────────────────────────────

class SankeyFlowItem {
  const SankeyFlowItem({
    required this.label,
    required this.amount,
    required this.colorValue,
    this.isSavings = false,
  });

  final String label;
  final double amount;
  final int colorValue;
  final bool isSavings;
}

class SankeyFlowData {
  const SankeyFlowData({
    required this.totalIncome,
    required this.totalExpense,
    required this.netSaved,
    required this.targets,
  });

  final double totalIncome;
  final double totalExpense;
  final double netSaved;
  final List<SankeyFlowItem> targets;

  double get poolTotal => math.max(totalIncome, totalExpense);
}

class SpendingPaceData {
  const SpendingPaceData({
    required this.daysInCycle,
    required this.elapsedDays,
    required this.cumulativeActual,
    required this.cumulativeIdeal,
    required this.totalSpent,
    required this.budgetLimit,
    required this.projectedTotal,
    required this.status,
  });

  final int daysInCycle;
  final int elapsedDays;
  /// Length == elapsedDays (cumulative spend for day 1..elapsedDays).
  final List<double> cumulativeActual;
  /// Length == daysInCycle (linear ideal pace against budget or avg).
  final List<double> cumulativeIdeal;
  final double totalSpent;
  final double budgetLimit;
  final double projectedTotal;
  /// 'on_track', 'fast', or 'over_budget'.
  final String status;

  double get expectedPctToday =>
      daysInCycle > 0 ? (elapsedDays / daysInCycle).clamp(0.0, 1.0) : 0.0;
  double get budgetPctSpent =>
      budgetLimit > 0 ? (totalSpent / budgetLimit).clamp(0.0, 9.9) : 0.0;
}

class SavingsRatePoint {
  const SavingsRatePoint({
    required this.label,
    required this.income,
    required this.expense,
    required this.saved,
    required this.ratePct,
  });

  final String label;
  final double income;
  final double expense;
  final double saved;
  final double ratePct;
}

class FixedVariableSplit {
  const FixedVariableSplit({
    required this.fixedAmount,
    required this.variableAmount,
    required this.fixedCount,
    required this.variableCount,
  });

  final double fixedAmount;
  final double variableAmount;
  final int fixedCount;
  final int variableCount;

  double get total => fixedAmount + variableAmount;
  double get fixedPct => total > 0 ? fixedAmount / total : 0.0;
}

class TransferFeePoint {
  const TransferFeePoint({required this.label, required this.totalFee, required this.txCount});

  final String label;
  final double totalFee;
  final int txCount;
}

class NetWorthPoint {
  const NetWorthPoint({
    required this.label,
    required this.assets,
    required this.liabilities,
    required this.netWorth,
  });

  final String label;
  final double assets;
  final double liabilities; // positive magnitude for display below baseline
  final double netWorth;
}

class WaterfallStep {
  const WaterfallStep({
    required this.label,
    required this.start,
    required this.end,
    required this.delta,
    required this.isTotal,
  });

  final String label;
  final double start;
  final double end;
  final double delta;
  final bool isTotal;
}

class AllocationSlice {
  const AllocationSlice({
    required this.label,
    required this.amount,
    required this.pct,
    required this.colorValue,
  });

  final String label;
  final double amount;
  final double pct;
  final int colorValue;
}

class CardUtilizationItem {
  const CardUtilizationItem({
    required this.accountId,
    required this.name,
    required this.used,
    required this.limit,
    required this.billed,
    required this.unbilled,
  });

  final String accountId;
  final String name;
  final double used;
  final double limit;
  final double billed;
  final double unbilled;

  double get pct => limit > 0 ? (used / limit).clamp(0.0, 1.5) : 0.0;
}

class UpcomingEvent {
  const UpcomingEvent({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.isInflow,
    required this.kind,
  });

  final DateTime date;
  final String title;
  final String subtitle;
  final double amount;
  final bool isInflow;
  /// 'recurring_in', 'recurring_out', 'card_due', 'card_bill'
  final String kind;
}

class UpcomingTimelineData {
  const UpcomingTimelineData({
    required this.liquidBalance,
    required this.totalOutflows,
    required this.totalInflows,
    required this.events,
  });

  final double liquidBalance;
  final double totalOutflows;
  final double totalInflows;
  final List<UpcomingEvent> events;

  double get projectedNet => liquidBalance + totalInflows - totalOutflows;
}

class VerificationFreshness {
  const VerificationFreshness({
    required this.verified,
    required this.overdue,
    required this.unverified,
    required this.totalEligible,
  });

  final int verified;
  final int overdue;
  final int unverified;
  final int totalEligible;
}

// ──────────────────────────────────────────────────────────────
// Phase 2 Data Models: Habits, Categories & Tags
// ──────────────────────────────────────────────────────────────

class HeatmapCell {
  const HeatmapCell({
    required this.date,
    required this.spend,
    required this.level,
  });

  final DateTime date;
  final double spend;
  /// 0 = no spend (green), 1..4 = spending intensity quartiles.
  final int level;
}

class SpendingHeatmapData {
  const SpendingHeatmapData({
    required this.cells,
    required this.currentNoSpendStreak,
    required this.longestNoSpendStreak,
    required this.noSpendDays,
    required this.maxDailySpend,
  });

  final List<HeatmapCell> cells;
  final int currentNoSpendStreak;
  final int longestNoSpendStreak;
  final int noSpendDays;
  final double maxDailySpend;
}

class WeekdayAverage {
  const WeekdayAverage({
    required this.label,
    required this.avgSpend,
    required this.totalSpend,
    required this.txCount,
  });

  final String label;
  final double avgSpend;
  final double totalSpend;
  final int txCount;
}

class HistogramBucket {
  const HistogramBucket({
    required this.label,
    required this.count,
    required this.totalAmount,
    required this.sharePct,
  });

  final String label;
  final int count;
  final double totalAmount;
  final double sharePct;
}

class TreemapNode {
  const TreemapNode({
    required this.label,
    required this.parentLabel,
    required this.amount,
    required this.colorValue,
    required this.deltaPct,
  });

  final String label;
  final String? parentLabel;
  final double amount;
  final int colorValue;
  final double? deltaPct;
}

class MomSlopeItem {
  const MomSlopeItem({
    required this.label,
    required this.colorValue,
    required this.prevAmount,
    required this.currAmount,
  });

  final String label;
  final int colorValue;
  final double prevAmount;
  final double currAmount;

  double get delta => currAmount - prevAmount;
  double? get deltaPct => prevAmount > 0 ? ((currAmount - prevAmount) / prevAmount) * 100 : null;
}

class TagMetric {
  const TagMetric({
    required this.tag,
    required this.totalSpend,
    required this.txCount,
  });

  final String tag;
  final double totalSpend;
  final int txCount;

  double get avgTicket => txCount > 0 ? totalSpend / txCount : 0.0;
}

// ──────────────────────────────────────────────────────────────
// Phase 3 Data Models: Budgets, Account/Card Deep Dive & Widgets
// ──────────────────────────────────────────────────────────────

enum BudgetDotState { none, under, near, over }

class BudgetBulletItem {
  const BudgetBulletItem({
    required this.label,
    required this.spent,
    required this.limit,
    required this.expectedPctToday,
    required this.alertThreshold,
    required this.history6m,
  });

  final String label;
  final double spent;
  final double limit;
  final double expectedPctToday;
  final double alertThreshold;
  /// Oldest -> newest 6 month statuses.
  final List<BudgetDotState> history6m;

  double get pct => limit > 0 ? (spent / limit).clamp(0.0, 2.0) : 0.0;
}

class BudgetDeepDiveData {
  const BudgetDeepDiveData({
    required this.items,
    required this.unbudgetedSpend,
    required this.totalExpense,
    required this.monthLabels6m,
  });

  final List<BudgetBulletItem> items;
  final double unbudgetedSpend;
  final double totalExpense;
  final List<String> monthLabels6m;

  double get unbudgetedPct => totalExpense > 0 ? (unbudgetedSpend / totalExpense).clamp(0.0, 1.0) : 0.0;
}

class BalanceCurvePoint {
  const BalanceCurvePoint({
    required this.date,
    required this.balance,
    required this.dayNet,
  });

  final DateTime date;
  final double balance;
  final double dayNet;
}

class CycleBillPoint {
  const CycleBillPoint({
    required this.label,
    required this.amount,
  });

  final String label;
  final double amount;
}

class MerchantMetric {
  const MerchantMetric({
    required this.name,
    required this.total,
    required this.count,
  });

  final String name;
  final double total;
  final int count;
}

class CurrencyPointsSummary {
  const CurrencyPointsSummary({
    required this.code,
    required this.symbol,
    required this.earned,
    required this.spent,
    required this.rateToPrimary,
  });

  final String code;
  final String symbol;
  final double earned;
  final double spent;
  final double rateToPrimary;

  double get netPrimaryValue => (earned - spent) * rateToPrimary;
}

// ──────────────────────────────────────────────────────────────
// Pure Analytics Engine (Single-Pass, Fast, Zero UI Imports)
// ──────────────────────────────────────────────────────────────

class InsightsEngine {
  InsightsEngine._();

  static bool _inRange(DateTime d, DateTime start, DateTime end) =>
      !d.isBefore(start) && d.isBefore(end);

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Resolves an [InsightsRangePreset] into concrete dates, label, day span, month count & heatmap weeks.
  static ResolvedInsightsRange resolveRange({
    required InsightsRangePreset preset,
    DateTime? customStart,
    DateTime? customEnd,
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(nowOverride ?? DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    switch (preset) {
      case InsightsRangePreset.days30:
        final s = today.subtract(const Duration(days: 29));
        return ResolvedInsightsRange(
          start: s,
          endExclusive: tomorrow,
          label: '30D',
          days: 30,
          months: 2,
          heatmapWeeks: 5,
          anchorMonth: DateTime(today.year, today.month),
        );
      case InsightsRangePreset.days90:
        final s = today.subtract(const Duration(days: 89));
        return ResolvedInsightsRange(
          start: s,
          endExclusive: tomorrow,
          label: '90D',
          days: 90,
          months: 3,
          heatmapWeeks: 13,
          anchorMonth: DateTime(today.year, today.month),
        );
      case InsightsRangePreset.months6:
        final s = DateTime(today.year, today.month - 5, 1);
        final days = math.max(1, tomorrow.difference(s).inDays);
        return ResolvedInsightsRange(
          start: s,
          endExclusive: tomorrow,
          label: '6M',
          days: days,
          months: 6,
          heatmapWeeks: ((days / 7).ceil()).clamp(5, 26),
          anchorMonth: DateTime(today.year, today.month),
        );
      case InsightsRangePreset.fy:
        final fyStartYear = today.month >= 4 ? today.year : today.year - 1;
        final s = DateTime(fyStartYear, 4, 1);
        final fyEndExcl = DateTime(fyStartYear + 1, 4, 1);
        final endExcl = today.isBefore(fyEndExcl) ? tomorrow : fyEndExcl;
        final days = math.max(1, endExcl.difference(s).inDays);
        final endInc = endExcl.subtract(const Duration(days: 1));
        final months = ((endInc.year - s.year) * 12 + (endInc.month - s.month) + 1).clamp(1, 12);
        return ResolvedInsightsRange(
          start: s,
          endExclusive: endExcl,
          label: financialYearLabelForYear(fyStartYear),
          days: days,
          months: months,
          heatmapWeeks: ((days / 7).ceil()).clamp(5, 52),
          anchorMonth: DateTime(endInc.year, endInc.month),
        );
      case InsightsRangePreset.year1:
        final s = DateTime(today.year, today.month - 11, 1);
        final days = math.max(1, tomorrow.difference(s).inDays);
        return ResolvedInsightsRange(
          start: s,
          endExclusive: tomorrow,
          label: '1Y',
          days: days,
          months: 12,
          heatmapWeeks: ((days / 7).ceil()).clamp(5, 52),
          anchorMonth: DateTime(today.year, today.month),
        );
      case InsightsRangePreset.custom:
        final rawS = _dayOnly(customStart ?? today.subtract(const Duration(days: 89)));
        final rawE = _dayOnly(customEnd ?? today);
        final s = rawS.isAfter(rawE) ? rawE : rawS;
        final e = rawS.isAfter(rawE) ? rawS : rawE;
        final endExcl = e.add(const Duration(days: 1));
        final days = math.max(1, endExcl.difference(s).inDays);
        final months = ((e.year - s.year) * 12 + (e.month - s.month) + 1).clamp(1, 24);
        final df = DateFormat('d MMM');
        final lbl = s.year == e.year ? '${df.format(s)}–${df.format(e)}' : '${DateFormat('d MMM yy').format(s)}–${DateFormat('d MMM yy').format(e)}';
        return ResolvedInsightsRange(
          start: s,
          endExclusive: endExcl,
          label: lbl,
          days: days,
          months: months,
          heatmapWeeks: ((days / 7).ceil()).clamp(1, 52),
          anchorMonth: DateTime(e.year, e.month),
        );
    }
  }

  static bool _isLiability(Account a, List<CustomAccountGroup> customGroups) {
    if (a.customGroupKey != null) {
      final match = customGroups.where((g) => g.storageKey == a.customGroupKey).firstOrNull;
      if (match != null) return match.isLiability;
    }
    return a.group.isLiability;
  }

  /// Signed delta to net worth caused by a single transaction.
  /// (Transfers between included accounts change net worth only by `-fee`.)
  static double _netWorthDelta(
    Txn tx,
    Map<String, Account> accMap,
    List<CustomAccountGroup> customGroups,
  ) {
    final src = accMap[tx.accountId];
    final srcIncluded = src != null && src.includeInTotal;
    switch (tx.type) {
      case TxnType.income:
        return srcIncluded ? tx.amount : 0.0;
      case TxnType.expense:
        return srcIncluded ? -tx.amount : 0.0;
      case TxnType.transfer:
        final dst = tx.toAccountId != null ? accMap[tx.toAccountId!] : null;
        final dstIncluded = dst != null && dst.includeInTotal;
        double d = 0.0;
        if (srcIncluded && !dstIncluded) d -= tx.amount;
        if (!srcIncluded && dstIncluded) d += tx.amount;
        if (srcIncluded && tx.fee > 0) d -= tx.fee;
        return d;
    }
  }

  /// Signed balance delta on a single account (`+` increases asset balance OR increases card/loan balance owed).
  static double _accountBalanceDelta(Txn tx, String accountId, bool isLiability) {
    double d = 0.0;
    if (tx.type == TxnType.expense && tx.accountId == accountId) {
      d += isLiability ? tx.amount : -tx.amount;
    } else if (tx.type == TxnType.income && tx.accountId == accountId) {
      d += isLiability ? -tx.amount : tx.amount;
    } else if (tx.type == TxnType.transfer) {
      if (tx.accountId == accountId) {
        d += isLiability ? (tx.amount + tx.fee) : -(tx.amount + tx.fee);
      }
      if (tx.toAccountId == accountId) {
        d += isLiability ? -tx.amount : tx.amount;
      }
    }
    return d;
  }

  // ---- PHASE 1 ----

  static SankeyFlowData computeCashFlowSankey({
    required List<Txn> cycleTxns,
    required Map<String, Category> categoryMap,
    int maxCategories = 6,
    bool includeFees = true,
  }) {
    double inc = 0;
    double exp = 0;
    final byCat = <String, double>{};

    for (final t in cycleTxns) {
      if (t.type == TxnType.income) {
        inc += t.amount;
      } else if (t.type == TxnType.expense) {
        exp += t.amount;
        final key = t.categoryId ?? '_other';
        byCat[key] = (byCat[key] ?? 0) + t.amount;
      } else if (includeFees && t.type == TxnType.transfer && t.fee > 0) {
        exp += t.fee;
        byCat['_fees'] = (byCat['_fees'] ?? 0) + t.fee;
      }
    }

    final sorted = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final targets = <SankeyFlowItem>[];
    double otherSum = 0;

    for (var i = 0; i < sorted.length; i++) {
      final e = sorted[i];
      if (e.value <= 0) continue;
      if (i < maxCategories) {
        if (e.key == '_fees') {
          targets.add(SankeyFlowItem(label: 'Fees', amount: e.value, colorValue: 0xFFFFB547));
        } else {
          final cat = categoryMap[e.key];
          targets.add(SankeyFlowItem(
            label: cat?.name ?? 'Other',
            amount: e.value,
            colorValue: cat?.colorValue ?? 0xFF8374FF,
          ));
        }
      } else {
        otherSum += e.value;
      }
    }
    if (otherSum > 0) {
      targets.add(SankeyFlowItem(label: 'Other', amount: otherSum, colorValue: 0xFF7A7A8C));
    }

    final saved = math.max(0.0, inc - exp);
    if (saved > 0.5) {
      targets.add(SankeyFlowItem(
        label: 'Saved',
        amount: saved,
        colorValue: 0xFF00F0A8,
        isSavings: true,
      ));
    }

    return SankeyFlowData(
      totalIncome: inc,
      totalExpense: exp,
      netSaved: inc - exp,
      targets: targets,
    );
  }

  static SpendingPaceData computeSpendingPace({
    required List<Txn> cycleTxns,
    required DateTime windowStart,
    required DateTime windowEnd,
    required double budgetLimit,
    DateTime? nowOverride,
  }) {
    final now = _dayOnly(nowOverride ?? DateTime.now());
    final start = _dayOnly(windowStart);
    final end = _dayOnly(windowEnd);
    final totalDays = math.max(1, end.difference(start).inDays);

    int elapsed;
    if (!now.isBefore(end)) {
      elapsed = totalDays;
    } else if (now.isBefore(start)) {
      elapsed = 1;
    } else {
      elapsed = (now.difference(start).inDays + 1).clamp(1, totalDays);
    }

    final daily = List<double>.filled(totalDays, 0.0);
    for (final t in cycleTxns) {
      if (t.type != TxnType.expense) continue;
      final idx = _dayOnly(t.date).difference(start).inDays;
      if (idx >= 0 && idx < totalDays) {
        daily[idx] += t.amount;
      }
    }

    final cumActual = <double>[];
    double running = 0;
    for (var i = 0; i < elapsed; i++) {
      running += daily[i];
      cumActual.add(running);
    }

    final targetTotal = budgetLimit > 0 ? budgetLimit : (running / elapsed) * totalDays;
    final cumIdeal = List<double>.generate(
      totalDays,
      (i) => targetTotal * ((i + 1) / totalDays),
    );

    final projected = elapsed > 0 ? (running / elapsed) * totalDays : 0.0;
    final String status;
    if (budgetLimit > 0 && running > budgetLimit) {
      status = 'over_budget';
    } else if (budgetLimit > 0 && projected > budgetLimit * 1.05) {
      status = 'fast';
    } else {
      status = 'on_track';
    }

    return SpendingPaceData(
      daysInCycle: totalDays,
      elapsedDays: elapsed,
      cumulativeActual: cumActual,
      cumulativeIdeal: cumIdeal,
      totalSpent: running,
      budgetLimit: budgetLimit,
      projectedTotal: projected,
      status: status,
    );
  }

  static List<SavingsRatePoint> computeSavingsRateSeries({
    required List<Txn> transactions,
    required DateTime anchorMonth,
    required int monthStartDay,
    MonthStartMode monthStartMode = MonthStartMode.fixedDay,
    int months = 6,
  }) {
    final pts = <SavingsRatePoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = DateTime(anchorMonth.year, anchorMonth.month - i);
      final (ws, we) = monthCycleWindow(m.year, m.month, monthStartDay, mode: monthStartMode);
      double inc = 0;
      double exp = 0;
      for (final t in transactions) {
        if (!_inRange(t.date, ws, we)) continue;
        if (t.type == TxnType.income) inc += t.amount;
        if (t.type == TxnType.expense) exp += t.amount;
      }
      final saved = inc - exp;
      final rate = inc > 0 ? ((saved / inc) * 100.0).clamp(-100.0, 100.0) : 0.0;
      pts.add(SavingsRatePoint(
        label: DateFormat('MMM').format(m),
        income: inc,
        expense: exp,
        saved: saved,
        ratePct: rate,
      ));
    }
    return pts;
  }

  static FixedVariableSplit computeFixedVsVariable(
    List<Txn> cycleTxns, {
    Set<String> fixedCategoryIds = const {},
    bool includeRecurring = true,
  }) {
    double fixed = 0;
    double variable = 0;
    int fc = 0;
    int vc = 0;
    for (final t in cycleTxns) {
      if (t.type != TxnType.expense) continue;
      final byRecurring = includeRecurring && (t.isRecurringInstance || t.recurringRuleId != null);
      final byCategory = t.categoryId != null && fixedCategoryIds.contains(t.categoryId);
      if (byRecurring || byCategory) {
        fixed += t.amount;
        fc++;
      } else {
        variable += t.amount;
        vc++;
      }
    }
    return FixedVariableSplit(
      fixedAmount: fixed,
      variableAmount: variable,
      fixedCount: fc,
      variableCount: vc,
    );
  }

  static List<TransferFeePoint> computeTransferFeesSeries({
    required List<Txn> transactions,
    required DateTime anchorMonth,
    required int monthStartDay,
    MonthStartMode monthStartMode = MonthStartMode.fixedDay,
    int months = 6,
  }) {
    final out = <TransferFeePoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = DateTime(anchorMonth.year, anchorMonth.month - i);
      final (ws, we) = monthCycleWindow(m.year, m.month, monthStartDay, mode: monthStartMode);
      double fee = 0;
      int cnt = 0;
      for (final t in transactions) {
        if (t.fee > 0 && _inRange(t.date, ws, we)) {
          fee += t.fee;
          cnt++;
        }
      }
      out.add(TransferFeePoint(
        label: DateFormat('MMM').format(m),
        totalFee: fee,
        txCount: cnt,
      ));
    }
    return out;
  }

  static List<NetWorthPoint> computeNetWorthHistory({
    required List<Account> accounts,
    required List<CustomAccountGroup> customGroups,
    required List<Txn> transactions,
    required DateTime anchorMonth,
    required int monthStartDay,
    MonthStartMode monthStartMode = MonthStartMode.fixedDay,
    int months = 6,
  }) {
    final accMap = {for (final a in accounts) a.id: a};
    double curAssets = 0;
    double curLiab = 0;
    for (final a in accounts) {
      if (!a.includeInTotal) continue;
      if (_isLiability(a, customGroups)) {
        curLiab += math.max(0.0, a.balance);
      } else {
        curAssets += a.balance;
      }
    }
    final curNet = curAssets - curLiab;

    // Build month-end cutoff dates (oldest -> newest)
    final cutoffs = <DateTime>[];
    final labels = <String>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = DateTime(anchorMonth.year, anchorMonth.month - i);
      final (_, we) = monthCycleWindow(m.year, m.month, monthStartDay, mode: monthStartMode);
      cutoffs.add(we);
      labels.add(DateFormat('MMM').format(m));
    }

    // Reconstruct net worth backwards from current net worth
    final pts = <NetWorthPoint>[];
    for (var i = 0; i < cutoffs.length; i++) {
      final cutoff = cutoffs[i];
      double deltaAfter = 0;
      double assetOutAfter = 0;
      double liabDeltaAfter = 0;
      for (final t in transactions) {
        if (!t.date.isBefore(cutoff)) {
          deltaAfter += _netWorthDelta(t, accMap, customGroups);
          final src = accMap[t.accountId];
          final srcLiab = src != null && _isLiability(src, customGroups);
          if (src != null && src.includeInTotal) {
            if (srcLiab) {
              if (t.type == TxnType.expense) liabDeltaAfter += t.amount;
              if (t.type == TxnType.income) liabDeltaAfter -= t.amount;
              if (t.type == TxnType.transfer) liabDeltaAfter += t.amount + t.fee;
            } else {
              if (t.type == TxnType.income) assetOutAfter += t.amount;
              if (t.type == TxnType.expense) assetOutAfter -= t.amount;
              if (t.type == TxnType.transfer) assetOutAfter -= (t.amount + t.fee);
            }
          }
          if (t.type == TxnType.transfer && t.toAccountId != null) {
            final dst = accMap[t.toAccountId!];
            if (dst != null && dst.includeInTotal) {
              if (_isLiability(dst, customGroups)) {
                liabDeltaAfter -= t.amount;
              } else {
                assetOutAfter += t.amount;
              }
            }
          }
        }
      }
      final nw = curNet - deltaAfter;
      final aVal = math.max(0.0, curAssets - assetOutAfter);
      final lVal = math.max(0.0, curLiab - liabDeltaAfter);
      pts.add(NetWorthPoint(
        label: labels[i],
        assets: aVal,
        liabilities: lVal,
        netWorth: nw,
      ));
    }
    return pts;
  }

  static List<WaterfallStep> computeNetWorthWaterfall({
    required List<Txn> cycleTxns,
    required double endingNetWorth,
    required Map<String, Account> accMap,
    required List<CustomAccountGroup> customGroups,
  }) {
    double inc = 0;
    double exp = 0;
    double fees = 0;
    for (final t in cycleTxns) {
      final src = accMap[t.accountId];
      final incFlag = src != null && src.includeInTotal;
      if (t.type == TxnType.income && incFlag) {
        inc += t.amount;
      } else if (t.type == TxnType.expense && incFlag) {
        exp += t.amount;
      } else if (t.type == TxnType.transfer && incFlag && t.fee > 0) {
        fees += t.fee;
      }
    }
    final netChange = inc - exp - fees;
    final startNw = endingNetWorth - netChange;
    final afterInc = startNw + inc;
    final afterExp = afterInc - exp;

    return [
      WaterfallStep(label: 'Start', start: 0, end: startNw, delta: startNw, isTotal: true),
      WaterfallStep(label: 'Income', start: startNw, end: afterInc, delta: inc, isTotal: false),
      WaterfallStep(label: 'Spend', start: afterInc, end: afterExp, delta: -exp, isTotal: false),
      if (fees > 0)
        WaterfallStep(label: 'Fees', start: afterExp, end: endingNetWorth, delta: -fees, isTotal: false),
      WaterfallStep(label: 'End', start: 0, end: endingNetWorth, delta: endingNetWorth, isTotal: true),
    ];
  }

  static List<AllocationSlice> computeAssetAllocation({
    required List<Account> accounts,
    required List<CustomAccountGroup> customGroups,
    required String Function(String groupKey) labelForKey,
  }) {
    final palette = [
      0xFF8374FF,
      0xFF00F0A8,
      0xFF5BC0FF,
      0xFFFFB547,
      0xFFFF6B9D,
      0xFF9C88FF,
      0xFF38BDF8,
    ];
    final byGroup = <String, double>{};
    double total = 0;
    for (final a in accounts) {
      if (a.isDisabled || !a.includeInTotal) continue;
      if (_isLiability(a, customGroups)) continue;
      if (a.balance <= 0) continue;
      byGroup[a.groupKey] = (byGroup[a.groupKey] ?? 0) + a.balance;
      total += a.balance;
    }
    final entries = byGroup.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (var i = 0; i < entries.length; i++)
        AllocationSlice(
          label: labelForKey(entries[i].key),
          amount: entries[i].value,
          pct: total > 0 ? entries[i].value / total : 0.0,
          colorValue: palette[i % palette.length],
        ),
    ];
  }

  static List<CardUtilizationItem> computeCardUtilization({
    required List<Account> activeAccounts,
    required ({
      double billed,
      double unbilled,
      DateTime lastBillDate,
      DateTime nextBillDate,
      DateTime nextDue,
    }) Function(Account card) splitFor,
  }) {
    final items = <CardUtilizationItem>[];
    for (final a in activeAccounts) {
      if (a.group != AccountGroup.creditCard || a.customGroupKey != null) continue;
      final limit = a.creditLimit ?? 0;
      if (limit <= 0) continue;
      final sp = splitFor(a);
      final used = math.max(0.0, sp.billed + sp.unbilled);
      items.add(CardUtilizationItem(
        accountId: a.id,
        name: a.name,
        used: used,
        limit: limit,
        billed: math.max(0.0, sp.billed),
        unbilled: math.max(0.0, sp.unbilled),
      ));
    }
    items.sort((a, b) => b.pct.compareTo(a.pct));
    return items;
  }

  static UpcomingTimelineData computeUpcomingTimeline({
    required List<Account> activeAccounts,
    required List<RecurringRule> recurringRules,
    required ({
      double billed,
      double unbilled,
      DateTime lastBillDate,
      DateTime nextBillDate,
      DateTime nextDue,
    }) Function(Account card) splitFor,
    int horizonDays = 30,
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(nowOverride ?? DateTime.now());
    final end = today.add(Duration(days: horizonDays));

    double liquid = 0;
    for (final a in activeAccounts) {
      if (a.includeInTotal &&
          a.customGroupKey == null &&
          (a.group == AccountGroup.bank || a.group == AccountGroup.cash || a.group == AccountGroup.wallet)) {
        liquid += a.balance;
      }
    }

    final events = <UpcomingEvent>[];
    double inflows = 0;
    double outflows = 0;

    // 1. Recurring rules falling in the next 30 days
    for (final r in recurringRules) {
      if (!r.isActive) continue;
      var cursor = _dayOnly(r.nextDueDate);
      var guard = 0;
      while (cursor.isBefore(today) && guard < 12) {
        cursor = _dayOnly(nextRecurringDate(cursor, r.frequency, monthDays: r.monthDays));
        guard++;
      }
      var count = 0;
      while (!cursor.isAfter(end) && count < 6) {
        if (r.endDate != null && cursor.isAfter(_dayOnly(r.endDate!))) break;
        if (r.type == TxnType.income) {
          inflows += r.amount;
          events.add(UpcomingEvent(
            date: cursor,
            title: r.title,
            subtitle: r.frequency.label,
            amount: r.amount,
            isInflow: true,
            kind: 'recurring_in',
          ));
        } else if (r.type == TxnType.expense) {
          outflows += r.amount;
          events.add(UpcomingEvent(
            date: cursor,
            title: r.title,
            subtitle: r.frequency.label,
            amount: r.amount,
            isInflow: false,
            kind: 'recurring_out',
          ));
        }
        cursor = _dayOnly(nextRecurringDate(cursor, r.frequency, monthDays: r.monthDays));
        count++;
      }
    }

    // 2. Credit card dues & bill generation dates
    for (final c in activeAccounts) {
      if (c.group != AccountGroup.creditCard || c.customGroupKey != null) continue;
      final sp = splitFor(c);
      final st = creditCardStatusInfo(card: c, split: sp, nowOverride: today);
      if (sp.billed > 0.005) {
        final due = _dayOnly(st.statementDue);
        if (!due.isAfter(end)) {
          outflows += sp.billed;
          events.add(UpcomingEvent(
            date: due,
            title: '${c.name} bill due',
            subtitle: st.pillText,
            amount: sp.billed,
            isInflow: false,
            kind: 'card_due',
          ));
        }
      } else if (sp.unbilled > 0.005) {
        final gen = DateTime(sp.nextBillDate.year, sp.nextBillDate.month, sp.nextBillDate.day + 1);
        if (!gen.isBefore(today) && !gen.isAfter(end)) {
          events.add(UpcomingEvent(
            date: gen,
            title: '${c.name} bill closes',
            subtitle: 'Unbilled statement',
            amount: sp.unbilled,
            isInflow: false,
            kind: 'card_bill',
          ));
        }
      }
    }

    events.sort((a, b) => a.date.compareTo(b.date));
    return UpcomingTimelineData(
      liquidBalance: liquid,
      totalOutflows: outflows,
      totalInflows: inflows,
      events: events,
    );
  }

  static VerificationFreshness computeVerificationFreshness({
    required List<Account> activeAccounts,
    required int defaultValidDays,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    int verified = 0;
    int overdue = 0;
    int unverified = 0;
    for (final a in activeAccounts) {
      if (!a.supportsBalanceVerification) continue;
      final st = a.balanceVerificationStatus(
        defaultValidDays: defaultValidDays,
        nowOverride: now,
      );
      if (!st.hasEverVerified) {
        unverified++;
      } else if (st.isValid) {
        verified++;
      } else {
        overdue++;
      }
    }
    return VerificationFreshness(
      verified: verified,
      overdue: overdue,
      unverified: unverified,
      totalEligible: verified + overdue + unverified,
    );
  }

  // ---- PHASE 2 ----

  static SpendingHeatmapData computeSpendingHeatmap({
    required List<Txn> transactions,
    int weeks = 13,
    DateTime? startOverride,
    DateTime? endOverride,
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(endOverride ?? nowOverride ?? DateTime.now());
    final rawTotalDays = startOverride != null
        ? math.max(1, today.difference(_dayOnly(startOverride)).inDays + 1).clamp(1, 366)
        : weeks * 7;
    final start = startOverride != null
        ? _dayOnly(startOverride)
        : today.subtract(Duration(days: rawTotalDays - 1));
    final totalDays = rawTotalDays;
    final dailyMap = <DateTime, double>{};

    for (final t in transactions) {
      if (t.type != TxnType.expense) continue;
      final d = _dayOnly(t.date);
      if (d.isBefore(start) || d.isAfter(today)) continue;
      dailyMap[d] = (dailyMap[d] ?? 0) + t.amount;
    }

    final nonZero = dailyMap.values.where((v) => v > 0).toList()..sort();
    final q1 = nonZero.isEmpty ? 0.0 : nonZero[(nonZero.length * 0.25).floor().clamp(0, nonZero.length - 1)];
    final q2 = nonZero.isEmpty ? 0.0 : nonZero[(nonZero.length * 0.50).floor().clamp(0, nonZero.length - 1)];
    final q3 = nonZero.isEmpty ? 0.0 : nonZero[(nonZero.length * 0.75).floor().clamp(0, nonZero.length - 1)];
    final maxVal = nonZero.isEmpty ? 0.0 : nonZero.last;

    final cells = <HeatmapCell>[];
    int noSpend = 0;
    int longest = 0;
    int streak = 0;
    for (var i = 0; i < totalDays; i++) {
      final d = start.add(Duration(days: i));
      final spend = dailyMap[d] ?? 0.0;
      int level = 0;
      if (spend > 0) {
        if (spend <= q1) {
          level = 1;
        } else if (spend <= q2) {
          level = 2;
        } else if (spend <= q3) {
          level = 3;
        } else {
          level = 4;
        }
        streak = 0;
      } else {
        noSpend++;
        streak++;
        if (streak > longest) longest = streak;
      }
      cells.add(HeatmapCell(date: d, spend: spend, level: level));
    }

    int currentStreak = 0;
    for (var i = cells.length - 1; i >= 0; i--) {
      if (cells[i].spend <= 0) {
        currentStreak++;
      } else {
        break;
      }
    }

    return SpendingHeatmapData(
      cells: cells,
      currentNoSpendStreak: currentStreak,
      longestNoSpendStreak: longest,
      noSpendDays: noSpend,
      maxDailySpend: maxVal,
    );
  }

  static List<WeekdayAverage> computeWeekdayAverages(
    List<Txn> transactions, {
    int lookbackDays = 90,
    DateTime? startOverride,
    DateTime? endOverride,
  }) {
    final today = _dayOnly(endOverride ?? DateTime.now());
    final start = startOverride != null
        ? _dayOnly(startOverride)
        : today.subtract(Duration(days: lookbackDays - 1));
    final totalDays = math.max(1, today.difference(start).inDays + 1);
    final sums = List<double>.filled(7, 0);
    final counts = List<int>.filled(7, 0);
    final occDays = List<int>.filled(7, 0);

    for (var i = 0; i < totalDays; i++) {
      final d = start.add(Duration(days: i));
      occDays[d.weekday - 1]++;
    }

    for (final t in transactions) {
      if (t.type != TxnType.expense) continue;
      final d = _dayOnly(t.date);
      if (d.isBefore(start) || d.isAfter(today)) continue;
      final idx = d.weekday - 1;
      sums[idx] += t.amount;
      counts[idx]++;
    }

    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return [
      for (var i = 0; i < 7; i++)
        WeekdayAverage(
          label: labels[i],
          avgSpend: occDays[i] > 0 ? sums[i] / occDays[i] : 0.0,
          totalSpend: sums[i],
          txCount: counts[i],
        ),
    ];
  }

  static List<HistogramBucket> computeExpenseHistogram(List<Txn> cycleTxns) {
    final limits = [200.0, 500.0, 2000.0, 10000.0, double.infinity];
    final labels = ['<200', '200–500', '500–2k', '2k–10k', '10k+'];
    final counts = List<int>.filled(labels.length, 0);
    final sums = List<double>.filled(labels.length, 0.0);
    int totalCount = 0;

    for (final t in cycleTxns) {
      if (t.type != TxnType.expense || t.amount <= 0) continue;
      totalCount++;
      for (var i = 0; i < limits.length; i++) {
        if (t.amount < limits[i]) {
          counts[i]++;
          sums[i] += t.amount;
          break;
        }
      }
    }

    return [
      for (var i = 0; i < labels.length; i++)
        HistogramBucket(
          label: labels[i],
          count: counts[i],
          totalAmount: sums[i],
          sharePct: totalCount > 0 ? counts[i] / totalCount : 0.0,
        ),
    ];
  }

  static List<TreemapNode> computeTreemapItems({
    required List<Txn> currTxns,
    required List<Txn> prevTxns,
    required Map<String, Category> categoryMap,
    int maxItems = 10,
  }) {
    final curr = <String, double>{};
    final prev = <String, double>{};
    final meta = <String, ({String label, String? parent, int color})>{};

    for (final t in currTxns) {
      if (t.type != TxnType.expense || t.amount <= 0) continue;
      final cat = categoryMap[t.categoryId];
      final key = '${t.categoryId ?? '_other'}::${t.subcategory ?? ''}';
      curr[key] = (curr[key] ?? 0) + t.amount;
      meta[key] = (
        label: t.subcategory?.isNotEmpty == true ? t.subcategory! : (cat?.name ?? 'Other'),
        parent: t.subcategory?.isNotEmpty == true ? (cat?.name ?? 'Other') : null,
        color: cat?.colorValue ?? 0xFF8374FF,
      );
    }
    for (final t in prevTxns) {
      if (t.type != TxnType.expense || t.amount <= 0) continue;
      final key = '${t.categoryId ?? '_other'}::${t.subcategory ?? ''}';
      prev[key] = (prev[key] ?? 0) + t.amount;
    }

    final sorted = curr.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(maxItems).map((e) {
      final m = meta[e.key]!;
      final pVal = prev[e.key] ?? 0;
      final delta = pVal > 0 ? ((e.value - pVal) / pVal) * 100.0 : null;
      return TreemapNode(
        label: m.label,
        parentLabel: m.parent,
        amount: e.value,
        colorValue: m.color,
        deltaPct: delta,
      );
    }).toList();
  }

  static List<MomSlopeItem> computeMomSlope({
    required List<Txn> currTxns,
    required List<Txn> prevTxns,
    required Map<String, Category> categoryMap,
    int maxItems = 7,
  }) {
    final curr = <String, double>{};
    final prev = <String, double>{};
    for (final t in currTxns) {
      if (t.type != TxnType.expense) continue;
      final k = t.categoryId ?? '_other';
      curr[k] = (curr[k] ?? 0) + t.amount;
    }
    for (final t in prevTxns) {
      if (t.type != TxnType.expense) continue;
      final k = t.categoryId ?? '_other';
      prev[k] = (prev[k] ?? 0) + t.amount;
    }
    final keys = {...curr.keys, ...prev.keys};
    final items = keys.map((k) {
      final c = categoryMap[k];
      return MomSlopeItem(
        label: c?.name ?? 'Other',
        colorValue: c?.colorValue ?? 0xFF8374FF,
        prevAmount: prev[k] ?? 0,
        currAmount: curr[k] ?? 0,
      );
    }).toList()
      ..sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
    return items.take(maxItems).toList();
  }

  static List<TagMetric> computeTagAnalytics(List<Txn> cycleTxns, {int maxItems = 8}) {
    final sums = <String, double>{};
    final counts = <String, int>{};
    for (final t in cycleTxns) {
      if (t.type != TxnType.expense || t.tag.isEmpty) continue;
      for (final tg in parseTags(t.tag)) {
        sums[tg] = (sums[tg] ?? 0) + t.amount;
        counts[tg] = (counts[tg] ?? 0) + 1;
      }
    }
    final list = sums.entries
        .map((e) => TagMetric(tag: e.key, totalSpend: e.value, txCount: counts[e.key] ?? 0))
        .toList()
      ..sort((a, b) => b.totalSpend.compareTo(a.totalSpend));
    return list.take(maxItems).toList();
  }

  // ---- PHASE 3 ----

  static BudgetDeepDiveData computeBudgetDeepDive({
    required List<Budget> budgets,
    required List<Txn> transactions,
    required Map<String, Category> categoryMap,
    required DateTime anchorMonth,
    required int monthStartDay,
    MonthStartMode monthStartMode = MonthStartMode.fixedDay,
    DateTime? nowOverride,
  }) {
    final (currStart, currEnd) = monthCycleWindow(anchorMonth.year, anchorMonth.month, monthStartDay, mode: monthStartMode);
    final now = _dayOnly(nowOverride ?? DateTime.now());
    final totalDays = math.max(1, _dayOnly(currEnd).difference(_dayOnly(currStart)).inDays);
    final elapsed = now.isBefore(currStart)
        ? 1
        : (!now.isBefore(currEnd) ? totalDays : now.difference(_dayOnly(currStart)).inDays + 1);
    final expectedPct = (elapsed / totalDays).clamp(0.0, 1.0);

    final windows = <(DateTime s, DateTime e)>[];
    final monthLabels = <String>[];
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(anchorMonth.year, anchorMonth.month - i);
      windows.add(monthCycleWindow(m.year, m.month, monthStartDay, mode: monthStartMode));
      monthLabels.add(DateFormat('MMM').format(m).substring(0, 1));
    }

    double totalExp = 0;
    final budgetedCats = <String>{};
    bool hasGlobal = false;
    for (final b in budgets) {
      if (b.categoryId == null) {
        hasGlobal = true;
      } else {
        budgetedCats.add(b.categoryId!);
      }
    }

    double unbudgeted = 0;
    for (final t in transactions) {
      if (t.type != TxnType.expense || !_inRange(t.date, currStart, currEnd)) continue;
      totalExp += t.amount;
      if (!hasGlobal && (t.categoryId == null || !budgetedCats.contains(t.categoryId!))) {
        unbudgeted += t.amount;
      }
    }

    final items = budgets.map((b) {
      double spentInWindow(DateTime s, DateTime e) {
        double sum = 0;
        for (final t in transactions) {
          if (t.type != TxnType.expense || !_inRange(t.date, s, e)) continue;
          if (b.categoryId != null && t.categoryId != b.categoryId) continue;
          if (b.subcategory != null && t.subcategory != b.subcategory) continue;
          sum += t.amount;
        }
        return sum;
      }

      final currSpent = spentInWindow(currStart, currEnd);
      final hist = <BudgetDotState>[];
      for (final (ws, we) in windows) {
        final s = spentInWindow(ws, we);
        if (s <= 0) {
          hist.add(BudgetDotState.none);
        } else if (s > b.limitAmount) {
          hist.add(BudgetDotState.over);
        } else if (s >= b.limitAmount * b.alertThreshold) {
          hist.add(BudgetDotState.near);
        } else {
          hist.add(BudgetDotState.under);
        }
      }
      final catName = b.categoryId != null ? (categoryMap[b.categoryId!]?.name ?? 'Category') : 'Overall';
      final label = b.subcategory != null ? '$catName · ${b.subcategory}' : catName;
      return BudgetBulletItem(
        label: label,
        spent: currSpent,
        limit: b.limitAmount,
        expectedPctToday: expectedPct,
        alertThreshold: b.alertThreshold,
        history6m: hist,
      );
    }).toList()
      ..sort((a, b) => b.pct.compareTo(a.pct));

    return BudgetDeepDiveData(
      items: items,
      unbudgetedSpend: unbudgeted,
      totalExpense: totalExp,
      monthLabels6m: monthLabels,
    );
  }

  static List<BalanceCurvePoint> computeAccountRunningCurve({
    required Account account,
    required List<CustomAccountGroup> customGroups,
    required List<Txn> transactions,
    int days = 60,
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(nowOverride ?? DateTime.now());
    final start = today.subtract(Duration(days: days - 1));
    final isLiab = _isLiability(account, customGroups);

    final dailyDelta = <DateTime, double>{};
    double deltaAfterStart = 0;

    for (final t in transactions) {
      final d = _dayOnly(t.date);
      final delta = _accountBalanceDelta(t, account.id, isLiab);
      if (delta == 0) continue;
      if (!d.isBefore(start)) {
        deltaAfterStart += delta;
        if (!d.isAfter(today)) {
          dailyDelta[d] = (dailyDelta[d] ?? 0) + delta;
        }
      }
    }

    double running = account.balance - deltaAfterStart;
    final pts = <BalanceCurvePoint>[];
    for (var i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final dayDelta = dailyDelta[d] ?? 0.0;
      running += dayDelta;
      pts.add(BalanceCurvePoint(date: d, balance: running, dayNet: dayDelta));
    }
    return pts;
  }

  static List<CycleBillPoint> computeCardCycleHistory({
    required Account card,
    required List<Txn> transactions,
    int cycles = 6,
    DateTime? nowOverride,
  }) {
    final now = _dayOnly(nowOverride ?? DateTime.now());
    final bDay = (card.billingDay ?? 15).clamp(1, 31);
    DateTime curClose = clampedMonthDate(now.year, now.month, bDay);
    if (curClose.isAfter(now)) {
      curClose = clampedMonthDate(now.year, now.month - 1, bDay);
    }

    final out = <CycleBillPoint>[];
    for (var i = cycles - 1; i >= 0; i--) {
      final closeDate = clampedMonthDate(curClose.year, curClose.month - i, bDay);
      final prevClose = clampedMonthDate(closeDate.year, closeDate.month - 1, bDay);
      final start = DateTime(prevClose.year, prevClose.month, prevClose.day + 1);
      final end = DateTime(closeDate.year, closeDate.month, closeDate.day + 1);
      double total = 0;
      for (final t in transactions) {
        if (!_inRange(t.date, start, end)) continue;
        if (t.accountId == card.id && t.type == TxnType.expense) {
          total += t.amount;
        } else if (t.accountId == card.id && t.type == TxnType.transfer) {
          total += t.amount + t.fee;
        }
      }
      out.add(CycleBillPoint(
        label: DateFormat('MMM').format(closeDate),
        amount: math.max(0.0, total),
      ));
    }
    return out;
  }

  static List<MerchantMetric> computeTopMerchants({
    required String accountId,
    required List<Txn> transactions,
    int lookbackDays = 90,
    int limit = 6,
    DateTime? startOverride,
    DateTime? endOverride,
  }) {
    final end = _dayOnly(endOverride ?? DateTime.now()).add(const Duration(days: 1));
    final cutoff = startOverride != null
        ? _dayOnly(startOverride)
        : _dayOnly(DateTime.now()).subtract(Duration(days: lookbackDays));
    final sums = <String, double>{};
    final counts = <String, int>{};
    final display = <String, String>{};

    for (final t in transactions) {
      if (t.accountId != accountId ||
          t.type != TxnType.expense ||
          t.date.isBefore(cutoff) ||
          !t.date.isBefore(end)) {
        continue;
      }
      final raw = t.note.trim();
      if (raw.isEmpty) continue;
      final key = raw.toLowerCase();
      sums[key] = (sums[key] ?? 0) + t.amount;
      counts[key] = (counts[key] ?? 0) + 1;
      display.putIfAbsent(key, () => raw);
    }

    final list = sums.entries
        .map((e) => MerchantMetric(name: display[e.key]!, total: e.value, count: counts[e.key] ?? 0))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return list.take(limit).toList();
  }

  static List<CurrencyPointsSummary> computeCurrencyBreakdown({
    required List<Txn> transactions,
    required List<CustomCurrency> customCurrencies,
  }) {
    if (customCurrencies.isEmpty) return const [];
    final earned = <String, double>{};
    final spent = <String, double>{};
    for (final t in transactions) {
      final code = t.currency;
      final orig = t.originalAmount;
      if (code == null || orig == null) continue;
      if (t.type == TxnType.income) {
        earned[code] = (earned[code] ?? 0) + orig;
      } else if (t.type == TxnType.expense) {
        spent[code] = (spent[code] ?? 0) + orig;
      }
    }
    return customCurrencies
        .where((c) => (earned[c.code] ?? 0) > 0 || (spent[c.code] ?? 0) > 0)
        .map((c) => CurrencyPointsSummary(
              code: c.code,
              symbol: c.symbol,
              earned: earned[c.code] ?? 0,
              spent: spent[c.code] ?? 0,
              rateToPrimary: c.rateToPrimary,
            ))
        .toList();
  }

  /// Last 7 days intensity levels (`0=no spend`, `1=low`, `2=mid`, `3=high`) + current no-spend streak.
  static ({List<int> levels, List<String> labels, int streak}) computeSevenDayStreak(
    List<Txn> transactions, {
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(nowOverride ?? DateTime.now());
    final start = today.subtract(const Duration(days: 6));
    final daily = List<double>.filled(7, 0);

    for (final t in transactions) {
      if (t.type != TxnType.expense || t.amount <= 0) continue;
      final idx = _dayOnly(t.date).difference(start).inDays;
      if (idx >= 0 && idx < 7) daily[idx] += t.amount;
    }

    final maxV = daily.fold<double>(0, math.max);
    final levels = daily.map((v) {
      if (v <= 0) return 0;
      if (maxV <= 0) return 1;
      final r = v / maxV;
      if (r <= 0.35) return 1;
      if (r <= 0.7) return 2;
      return 3;
    }).toList();
    final labels = List<String>.generate(
      7,
      (i) => DateFormat('E').format(start.add(Duration(days: i))).substring(0, 1),
    );
    int streak = 0;
    for (var i = 6; i >= 0; i--) {
      if (daily[i] <= 0) {
        streak++;
      } else {
        break;
      }
    }
    return (levels: levels, labels: labels, streak: streak);
  }

  /// Lightweight 30-day reconstructed net worth sparkline for the Android home widget.
  static List<double> computeNetWorthSparkline30d({
    required List<Account> accounts,
    required List<CustomAccountGroup> customGroups,
    required List<Txn> transactions,
    DateTime? nowOverride,
  }) {
    final today = _dayOnly(nowOverride ?? DateTime.now());
    final start = today.subtract(const Duration(days: 29));
    final accMap = {for (final a in accounts) a.id: a};
    double curNet = 0;
    for (final a in accounts) {
      if (!a.includeInTotal) continue;
      curNet += _isLiability(a, customGroups) ? -math.max(0.0, a.balance) : a.balance;
    }

    final dailyDelta = List<double>.filled(30, 0);
    double afterStart = 0;
    for (final t in transactions) {
      final d = _dayOnly(t.date);
      if (d.isBefore(start)) continue;
      final delta = _netWorthDelta(t, accMap, customGroups);
      afterStart += delta;
      final idx = d.difference(start).inDays;
      if (idx >= 0 && idx < 30) dailyDelta[idx] += delta;
    }

    double run = curNet - afterStart;
    final out = <double>[];
    for (var i = 0; i < 30; i++) {
      run += dailyDelta[i];
      out.add(run);
    }
    return out;
  }
}
