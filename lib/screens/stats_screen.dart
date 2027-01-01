import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/category_icon.dart';
import '../widgets/charts.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/editorial_cover_shell.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import '../widgets/tx_receipt_sheet.dart';
import '../widgets/tx_row.dart';
import 'budgets_sheet.dart';
import 'category_detail_screen.dart';
import '../widgets/ledgr_header_actions.dart';

enum _StatsMode { expense, income, budget }
enum _StatsPeriod { weekly, monthly, yearly }

const int _kStatsEpochPage = 12000;

class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    required this.ctrl,
    this.onSubTabChanged,
  });

  final AppController ctrl;
  final ValueChanged<int>? onSubTabChanged;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  _StatsMode _mode = _StatsMode.expense;
  _StatsPeriod _period = _StatsPeriod.monthly;
  String? _selectedSliceId;
  int _lastResetTick = 0;
  int _currentPage = _kStatsEpochPage;
  late final DateTime _baseMonth;
  late final DateTime _baseWeekStart;
  late final PageController _pageCtrl;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _baseMonth = DateTime(widget.ctrl.selectedMonth.year, widget.ctrl.selectedMonth.month);
    _baseWeekStart = today.subtract(Duration(days: today.weekday - 1)); // Monday of current week
    _lastResetTick = widget.ctrl.statsResetTick;
    _pageCtrl = PageController(initialPage: _kStatsEpochPage);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _setMode(_StatsMode next) {
    if (_mode == next) return;
    setState(() {
      _mode = next;
      _selectedSliceId = null;
    });
    widget.ctrl.statsSubTabIdx = next.index;
    widget.onSubTabChanged?.call(next.index);
  }

  DateTime _anchorForPage(int page) {
    final delta = page - _kStatsEpochPage;
    return switch (_period) {
      _StatsPeriod.weekly => _baseWeekStart.add(Duration(days: delta * 7)),
      _StatsPeriod.monthly => DateTime(_baseMonth.year, _baseMonth.month + delta),
      _StatsPeriod.yearly => DateTime(_baseMonth.year + delta, _baseMonth.month),
    };
  }

  void _shiftPage(int dir) {
    if (!_pageCtrl.hasClients) return;
    final next = (_pageCtrl.page?.round() ?? _currentPage) + dir;
    _pageCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _resetToTodayPage() {
    final todayFm = widget.ctrl.currentFinancialMonth;
    final target = switch (_period) {
      _StatsPeriod.weekly => _kStatsEpochPage,
      _StatsPeriod.monthly => _kStatsEpochPage + (todayFm.year - _baseMonth.year) * 12 + (todayFm.month - _baseMonth.month),
      _StatsPeriod.yearly => _kStatsEpochPage + (todayFm.year - _baseMonth.year),
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _mode = _StatsMode.expense;
        _currentPage = target;
        _selectedSliceId = null;
      });
      widget.ctrl.statsSubTabIdx = 0;
      widget.onSubTabChanged?.call(0);
      if (_pageCtrl.hasClients) {
        _pageCtrl.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      }
    });
  }

  (List<Txn> current, List<Txn> prev, DateTime start, DateTime end, String label) _scopedData(DateTime anchor) {
    final ctrl = widget.ctrl;
    switch (_period) {
      case _StatsPeriod.weekly:
        final start = DateTime(anchor.year, anchor.month, anchor.day);
        final end = start.add(const Duration(days: 7));
        final prevStart = start.subtract(const Duration(days: 7));
        final endLabel = end.subtract(const Duration(days: 1));
        return (
          ctrl.transactionsInRange(start, end),
          ctrl.transactionsInRange(prevStart, start),
          start,
          end,
          '${DateFormat('dd MMM').format(start)} – ${DateFormat('dd MMM yyyy').format(endLabel)}'
        );
      case _StatsPeriod.monthly:
        final (s, e) = ctrl.cycleWindow(anchor.year, anchor.month);
        final (ps, pe) = ctrl.cycleWindow(anchor.year, anchor.month - 1);
        return (
          ctrl.transactionsInRange(s, e),
          ctrl.transactionsInRange(ps, pe),
          s,
          e,
          DateFormat('MMMM yyyy').format(anchor)
        );
      case _StatsPeriod.yearly:
        final start = DateTime(anchor.year, 1, 1);
        final end = DateTime(anchor.year + 1, 1, 1);
        final prevStart = DateTime(anchor.year - 1, 1, 1);
        return (
          ctrl.transactionsInRange(start, end),
          ctrl.transactionsInRange(prevStart, start),
          start,
          end,
          '${anchor.year}'
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;

    if (ctrl.statsResetTick != _lastResetTick) {
      _lastResetTick = ctrl.statsResetTick;
      _resetToTodayPage();
    }

    final (activeTxns, _, _, _, periodLabel) = _scopedData(_anchorForPage(_currentPage));
    final activeTotals = ctrl.totalsFor(activeTxns);
    final isIncomeMode = _mode == _StatsMode.income;
    final isBudgetMode = _mode == _StatsMode.budget;
    final coverValue = isIncomeMode ? activeTotals.income : activeTotals.expense;
    final coverPct = activeTotals.income > 0
        ? (activeTotals.expense / activeTotals.income) * 100.0
        : (activeTotals.expense > 0 ? 100.0 : 0.0);
    final periodHeading = switch (_period) {
      _StatsPeriod.weekly => 'Weekly',
      _StatsPeriod.monthly => 'Monthly',
      _StatsPeriod.yearly => 'Yearly',
    };
    final swipeAllowed = ctrl.swipeMode == SwipeMode.monthSwitch;

    return Scaffold(
      backgroundColor: p.scaffoldBg,
      body: EditorialCoverShell(
        enabled: p.isMono && ctrl.monoShowCover && !isBudgetMode,
        eyebrow: 'ANALYTICS  ·  $periodLabel',
        headingTop: periodHeading,
        headingBottom: isIncomeMode ? 'income' : 'expense',
        heroValue: coverValue,
        heroFormatter: (v) => ctrl.fmt(v),
        heroPeriodKey: 'st_${_mode.name}_${_period.name}_$_currentPage',
        behavior: SpendingBehavior.forSpendPct(
          coverPct,
          isIncome: isIncomeMode,
          isPrivate: ctrl.hideBalances,
        ),
        metaLine: ctrl.hideBalances
            ? '${activeTxns.length} ENTRIES  ·  NET ••••'
            : '${activeTxns.length} ENTRIES  ·  NET ${ctrl.fmtCompact(activeTotals.income - activeTotals.expense)}',
        isPrivate: ctrl.hideBalances,
        progressFraction: isIncomeMode || activeTotals.income <= 0
            ? null
            : (activeTotals.expense / activeTotals.income).clamp(0.0, 1.0),
        compactLabel: '${periodHeading.toUpperCase()} ${isIncomeMode ? 'INCOME' : 'EXPENSE'}',
        trailingAction: LedgrHeaderActions(ctrl: ctrl),
        browseChild: SafeArea(
          bottom: false,
          child: Column(
            children: [
            LedgrGlassHeaderBar(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Analytics',
                          style: displayHeadingStyle(p, size: 24, weight: FontWeight.w800),
                        ),
                        Text(
                          periodLabel,
                          style: TextStyle(
                            fontFamily: p.monoFont,
                            color: p.textSecondary,
                            fontSize: p.monoFont != null ? 10.8 : 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  LedgrGlassIconBtn(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Previous period',
                    onTap: () => _shiftPage(-1),
                  ),
                  const SizedBox(width: 6),
                  LedgrGlassIconBtn(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Next period',
                    onTap: () => _shiftPage(1),
                  ),
                  const SizedBox(width: 6),
                  LedgrHeaderActions(ctrl: ctrl),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SlidingSegmentedPill<_StatsMode>(
                values: _StatsMode.values,
                labels: const ['Expense', 'Income', 'Budgets'],
                selected: _mode,
                activeColor: switch (_mode) {
                  _StatsMode.expense => p.expense,
                  _StatsMode.income => p.income,
                  _StatsMode.budget => p.accent,
                },
                onChanged: _setMode,
              ),
            ),

            if (_mode != _StatsMode.budget) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SlidingSegmentedPill<_StatsPeriod>(
                  values: _StatsPeriod.values,
                  labels: const ['Weekly', 'Monthly', 'Yearly'],
                  selected: _period,
                  height: 36,
                  fontSize: 11.5,
                  onChanged: (per) {
                    setState(() {
                      _period = per;
                      _selectedSliceId = null;
                      _currentPage = _kStatsEpochPage;
                    });
                    if (_pageCtrl.hasClients) _pageCtrl.jumpToPage(_kStatsEpochPage);
                  },
                ),
              ),
            ],

            const SizedBox(height: 12),

            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                physics: swipeAllowed ? const PageScrollPhysics() : const NeverScrollableScrollPhysics(),
                onPageChanged: (page) {
                  final next = _anchorForPage(page);
                  setState(() {
                    _currentPage = page;
                    _selectedSliceId = null;
                  });
                  if (_period != _StatsPeriod.weekly) {
                    ctrl.setSelectedMonth(next);
                  }
                },
                itemBuilder: (_, page) {
                  final pageDate = _anchorForPage(page);
                  final (scopedTxns, prevTxns, start, end, _) = _scopedData(pageDate);
                  if (_mode == _StatsMode.budget) {
                    return _BudgetsPanel(ctrl: ctrl);
                  }
                  final labeledMonth = _period == _StatsPeriod.weekly
                      ? financialMonthForDate(pageDate, ctrl.monthStartDay, mode: ctrl.monthStartMode)
                      : DateTime(pageDate.year, pageDate.month);
                  return _ChartPanel(
                    ctrl: ctrl,
                    txns: scopedTxns,
                    prevTxns: prevTxns,
                    start: start,
                    end: end,
                    labeledMonth: labeledMonth,
                    type: _mode == _StatsMode.income ? TxnType.income : TxnType.expense,
                    selectedSliceId: _selectedSliceId,
                    onSelectSlice: (id) => setState(() => _selectedSliceId = id),
                    showBudgetPace: _mode == _StatsMode.expense && _period == _StatsPeriod.monthly,
                  );
                },
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ChartPanel extends StatelessWidget {
  const _ChartPanel({
    required this.ctrl,
    required this.txns,
    required this.prevTxns,
    required this.start,
    required this.end,
    required this.labeledMonth,
    required this.type,
    required this.selectedSliceId,
    required this.onSelectSlice,
    required this.showBudgetPace,
  });

  final AppController ctrl;
  final List<Txn> txns;
  final List<Txn> prevTxns;
  final DateTime start;
  final DateTime end;
  final DateTime labeledMonth;
  final TxnType type;
  final String? selectedSliceId;
  final ValueChanged<String?> onSelectSlice;
  final bool showBudgetPace;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final isIncome = type == TxnType.income;
    final themeColor = isIncome ? p.income : p.expense;

    final totalsMap = ctrl.categoryTotals(txns, type);
    final entries = totalsMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final grandTotal = entries.fold<double>(0, (s, e) => s + e.value);

    final currTotals = ctrl.totalsFor(txns);
    final insights = ctrl.periodInsights(
      currentTxns: txns,
      previousTxns: prevTxns,
      start: start,
      end: end,
    );

    final series = isIncome
        ? ctrl.dailyIncomeVelocitySeries(start, end)
        : ctrl.dailyCashFlowSeries(start, end);
    final globalBudget = showBudgetPace
        ? ctrl.budgets.where((b) => b.categoryId == null).firstOrNull?.limitAmount
        : null;

    final slices = entries.map((e) {
      final cat = ctrl.categoryMap[e.key];
      return DonutSlice(id: e.key, label: cat?.name ?? 'Other', value: e.value, color: cat?.color ?? p.accent);
    }).toList();

    final selectedSlice = selectedSliceId != null
        ? slices.where((s) => s.id == selectedSliceId).firstOrNull
        : null;

    if (entries.isEmpty) {
      return Center(child: Text('No ${type.name} entries for this period.', style: TextStyle(color: p.textSecondary, fontSize: 14)));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 128),
      children: [
        Row(
          children: [
            Expanded(
              child: _InsightMiniCard(
                label: isIncome ? 'DAILY AVG IN' : 'DAILY AVG OUT',
                value: ctrl.fmt(isIncome ? insights.dailyAvgIncome : insights.dailyAvg),
                sub: isIncome ? 'Avg earned per day' : 'Avg spend per day',
                color: p.accent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _InsightMiniCard(
                label: 'PROJECTED END',
                value: ctrl.fmt(isIncome ? insights.projectedIncome : insights.projectedTotal),
                sub: isIncome
                    ? 'At current earning pace'
                    : (globalBudget != null
                        ? (insights.projectedTotal <= globalBudget ? 'On track vs budget' : 'Above budget pace')
                        : 'At current pace'),
                color: isIncome
                    ? p.income
                    : (globalBudget != null && insights.projectedTotal > globalBudget ? p.expense : p.income),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _InsightMiniCard(
                label: isIncome ? 'LARGEST INCOME' : 'LARGEST EXPENSE',
                value: ctrl.fmt(isIncome ? insights.maxIncome : insights.maxExpense),
                sub: '${isIncome ? insights.maxIncomeLabel : insights.maxExpenseLabel} · Tap Top 20',
                color: isIncome ? p.income : p.warning,
                onTap: () => _openTopTransactionsModal(context, start, end, type),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _InsightMiniCard(
                label: isIncome ? 'INCOME DAYS' : 'NO-SPEND DAYS',
                value: '${isIncome ? insights.incomeDays : insights.noSpendDays} days',
                sub: isIncome ? 'Days with inflow' : 'Zero outflow days',
                color: p.income,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (series.length > 1) ...[
          LedgrCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isIncome ? 'INCOME VELOCITY & TREND' : 'SPENDING VELOCITY & PACE',
                  style: microLabel(p.textSecondary),
                ),
                const SizedBox(height: 10),
                InteractiveLineAreaChart(
                  points: series,
                  lineColor: themeColor,
                  budgetLimit: globalBudget,
                  valueFormatter: (v) => ctrl.fmt(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        LedgrCard(
          child: PeriodComparisonCard(
            currentExpense: currTotals.expense,
            previousExpense: insights.prevExpense,
            currentIncome: currTotals.income,
            previousIncome: insights.prevIncome,
            formatter: (v) => ctrl.fmt(v),
          ),
        ),
        const SizedBox(height: 14),

        LedgrCard(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Center(
            child: AnimatedDonutChart(
              slices: slices,
              selectedId: selectedSliceId,
              onSelect: onSelectSlice,
              centerTitle: selectedSlice?.label ?? 'Total ${type.name}',
              centerValue: ctrl.fmt(selectedSlice?.value ?? grandTotal),
              centerSubtitle: selectedSlice != null && grandTotal > 0
                  ? '${((selectedSlice.value / grandTotal) * 100).toStringAsFixed(1)}% of total'
                  : '${entries.length} categories',
            ),
          ),
        ),
        const SizedBox(height: 14),

        Text('CATEGORY BREAKDOWN', style: microLabel(p.textSecondary)),
        const SizedBox(height: 8),
        LedgrCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: List.generate(entries.length, (i) {
              final e = entries[i];
              final cat = ctrl.categoryMap[e.key];
              final pct = grandTotal > 0 ? (e.value / grandTotal).clamp(0.0, 1.0) : 0.0;
              final active = selectedSliceId == e.key;
              return InkWell(
                onTap: () => _openCategoryDrilldown(context, cat, e.key, type, txns),
                child: Container(
                  color: active ? (cat?.color ?? p.accent).withValues(alpha: 0.08) : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      CategoryBadge(iconName: cat?.iconName ?? 'more_horiz', color: cat?.color ?? p.accent, size: 40, radius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(cat?.name ?? 'Other', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w700))),
                                Text(ctrl.fmt(e.value), style: numericStyle(color: p.textPrimary, size: 14)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(value: pct, minHeight: 5, backgroundColor: p.surfaceElevated, valueColor: AlwaysStoppedAnimation(cat?.color ?? p.accent)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 40,
                                  child: Text('${(pct * 100).toStringAsFixed(0)}%', textAlign: TextAlign.right, style: numericStyle(color: p.textSecondary, size: 11.5, weight: FontWeight.w600)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 18),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  void _openCategoryDrilldown(BuildContext context, Category? cat, String catId, TxnType type, List<Txn> scope) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryDetailScreen(
          ctrl: ctrl,
          categoryId: catId,
          type: type,
          initialMonth: DateTime(labeledMonth.year, labeledMonth.month),
        ),
      ),
    );
  }
  void _openTopTransactionsModal(BuildContext context, DateTime start, DateTime end, TxnType type) {
    final p = context.p;
    final isIncome = type == TxnType.income;
    final topList = ctrl.topTransactionsForRange(start: start, end: end, type: type, limit: 20);
    final accent = isIncome ? p.income : p.expense;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isIncome ? 'TOP 20 LARGEST INCOMES' : 'TOP 20 LARGEST EXPENSES',
                          style: microLabel(accent, size: 9.8, spacing: 1.1),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${topList.length} entries · ${DateFormat('d MMM yy').format(start)} – ${DateFormat('d MMM yy').format(end.subtract(const Duration(days: 1)))}',
                          style: TextStyle(color: p.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.border),
            Expanded(
              child: topList.isEmpty
                  ? Center(
                      child: Text('No entries in this period.', style: TextStyle(color: p.textSecondary)),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 28),
                      itemCount: topList.length,
                      separatorBuilder: (_, _) => Divider(height: 1, indent: 68, endIndent: 16, color: p.border),
                      itemBuilder: (_, i) {
                        final tx = topList[i];
                        return Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${i + 1}',
                                textAlign: TextAlign.center,
                                style: numericStyle(
                                  color: i < 3 ? accent : p.textTertiary,
                                  size: 12,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              child: TxRow(
                                tx: tx,
                                account: ctrl.accountMap[tx.accountId],
                                toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                                category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                                amountText: ctrl.fmt(tx.amount),
                                showDate: true,
                                dateLabel: DateFormat('dd MMM yyyy').format(tx.date),
                                enableSwipeActions: false,
                                onTap: () {
                                  final hostCtx = Navigator.of(context, rootNavigator: true).context;
                                  Navigator.pop(context);
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    if (!hostCtx.mounted) return;
                                    showTxReceiptSheet(hostCtx, ctrl: ctrl, tx: tx);
                                  });
                                },
                                onDelete: () => ctrl.deleteTransaction(tx),
                                onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightMiniCard extends StatelessWidget {
  const _InsightMiniCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
    this.onTap,
  });
  final String label;
  final String value;
  final String sub;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final card = LedgrCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: microLabel(p.textTertiary, size: 9, spacing: 1.0))),
              if (onTap != null) Icon(Icons.open_in_new_rounded, size: 12.5, color: color.withValues(alpha: 0.75)),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: numericStyle(color: color, size: 17, weight: FontWeight.w800))),
          const SizedBox(height: 2),
          Text(sub, style: TextStyle(color: p.textSecondary, fontSize: 10.8, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
    if (onTap == null) return card;
    return BouncyTap(onTap: onTap!, scaleFactor: 0.97, child: card);
  }
}

/// Refined Budgets Panel:
/// Envelopes subcategory budgets cleanly **inside** their parent Category card box,
/// with smooth expand/collapse toggle when a category has subcategory budgets!
class _BudgetsPanel extends StatefulWidget {
  const _BudgetsPanel({required this.ctrl});
  final AppController ctrl;

  @override
  State<_BudgetsPanel> createState() => _BudgetsPanelState();
}

class _BudgetsPanelState extends State<_BudgetsPanel> {
  final Set<String> _collapsedBudgetCats = {};

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final globalBudget = ctrl.budgets.where((b) => b.categoryId == null).firstOrNull;
    final catBudgets = <String, Budget>{};
    final subBudgets = <String, List<Budget>>{};

    for (final b in ctrl.budgets) {
      if (b.categoryId == null) continue;
      if (b.subcategory == null) {
        catBudgets[b.categoryId!] = b;
      } else {
        subBudgets.putIfAbsent(b.categoryId!, () => []).add(b);
      }
    }

    final categoryIds = <String>{...catBudgets.keys, ...subBudgets.keys}.toList()
      ..sort((a, b) => (ctrl.categoryMap[a]?.name ?? '').compareTo(ctrl.categoryMap[b]?.name ?? ''));

    final now = DateTime.now();
    final (_, end) = ctrl.activeWindow;
    final daysLeft = end.difference(DateTime(now.year, now.month, now.day)).inDays.clamp(1, 31);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 128),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('MONTHLY BUDGETS', style: microLabel(p.textSecondary)),
            TextButton.icon(
              onPressed: () => showBudgetEditorSheet(context, ctrl: ctrl),
              icon: Icon(Icons.add_rounded, size: 17, color: p.accent),
              label: Text('Add Budget', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ],
        ),

        if (globalBudget == null && categoryIds.isEmpty)
          LedgrCard(
            child: Column(
              children: [
                Icon(Icons.track_changes_rounded, color: p.textTertiary, size: 34),
                const SizedBox(height: 10),
                Text('No budgets configured yet', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Set overall, category, or subcategory monthly limits.', style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
              ],
            ),
          ),

        // Global Monthly Budget Hero Card
        if (globalBudget != null) ...[
          _buildGlobalCard(context, p, globalBudget, daysLeft),
          const SizedBox(height: 12),
        ],

        // Grouped Category Cards enveloping their collapsible Subcategory Budgets!
        for (final catId in categoryIds) ...[
          Builder(builder: (_) {
            final cat = ctrl.categoryMap[catId];
            final parentBudget = catBudgets[catId];
            final subs = subBudgets[catId] ?? const [];
            final isCollapsed = _collapsedBudgetCats.contains(catId);
            final catColor = cat?.color ?? p.accent;
            final catSpent = parentBudget != null
                ? ctrl.budgetSpent(parentBudget)
                : ctrl.activeMonthTxns
                    .where((t) => t.type == TxnType.expense && t.categoryId == catId)
                    .fold<double>(0, (s, t) => s + t.amount);
            final parentRatio = (parentBudget != null && parentBudget.limitAmount > 0)
                ? catSpent / parentBudget.limitAmount
                : 0.0;
            final parentBarColor = parentBudget == null
                ? catColor
                : (parentRatio >= 1.0 ? p.expense : (parentRatio >= parentBudget.alertThreshold ? p.warning : p.income));

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LedgrCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Parent Category Header Row (tap to edit parent budget, or add one!)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => showBudgetEditorSheet(
                        context,
                        ctrl: ctrl,
                        existing: parentBudget,
                        initialCategoryId: catId,
                      ),
                      child: Row(
                        children: [
                          CategoryBadge(iconName: cat?.iconName ?? 'more_horiz', color: catColor, size: 42, radius: 13),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(cat?.name ?? 'Category', style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w800)),
                                if (parentBudget != null) ...[
                                  Builder(builder: (_) {
                                    final rem = parentBudget.limitAmount - catSpent;
                                    return Text(
                                      rem >= 0
                                          ? '${ctrl.fmt(rem)} left · ${ctrl.fmt(rem / daysLeft)}/day'
                                          : 'Over by ${ctrl.fmt(-rem)}',
                                      style: TextStyle(color: rem >= 0 ? p.textSecondary : p.expense, fontSize: 11.6, fontWeight: FontWeight.w600),
                                    );
                                  }),
                                ] else
                                  Text('Spent ${ctrl.fmt(catSpent)} · No parent limit set', style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                              ],
                            ),
                          ),
                          if (parentBudget != null)
                            Text('${(parentRatio * 100).round()}%', style: numericStyle(color: parentBarColor, size: 15.5, weight: FontWeight.w800))
                          else
                            Icon(Icons.add_circle_outline_rounded, size: 19, color: p.accent),
                        ],
                      ),
                    ),

                    if (parentBudget != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: parentRatio.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: p.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation(parentBarColor),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Spent ${ctrl.fmt(catSpent)}', style: TextStyle(color: p.textTertiary, fontSize: 11, fontWeight: FontWeight.w600)),
                          Text('Limit ${ctrl.fmt(parentBudget.limitAmount)}', style: TextStyle(color: p.textTertiary, fontSize: 11, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],

                    // Enveloped Collapsible Subcategory Budgets inside the same Category Card Box!
                    if (subs.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Column(
                          children: [
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                setState(() {
                                  if (isCollapsed) {
                                    _collapsedBudgetCats.remove(catId);
                                  } else {
                                    _collapsedBudgetCats.add(catId);
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    AnimatedRotation(
                                      turns: isCollapsed ? -0.25 : 0.0,
                                      duration: const Duration(milliseconds: 200),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: p.textSecondary),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'SUBCATEGORY BUDGETS (${subs.length})',
                                      style: microLabel(p.textTertiary, size: 8.5, spacing: 1.0),
                                    ),
                                    const Spacer(),
                                    if (cat != null && cat.subcategories.isNotEmpty)
                                      GestureDetector(
                                        onTap: () => showBudgetEditorSheet(context, ctrl: ctrl, initialCategoryId: catId),
                                        child: Text('+ Sub', style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: isCollapsed
                                  ? const SizedBox(width: double.infinity, height: 0)
                                  : Column(
                                      children: [
                                        const SizedBox(height: 4),
                                        for (var i = 0; i < subs.length; i++) ...[
                                          Builder(builder: (_) {
                                            final sb = subs[i];
                                            final sSpent = ctrl.budgetSpent(sb);
                                            final sRatio = sb.limitAmount > 0 ? sSpent / sb.limitAmount : 0.0;
                                            final sRem = sb.limitAmount - sSpent;
                                            final sColor = sRatio >= 1.0 ? p.expense : (sRatio >= sb.alertThreshold ? p.warning : catColor);
                                            return InkWell(
                                              borderRadius: BorderRadius.circular(10),
                                              onTap: () => showBudgetEditorSheet(context, ctrl: ctrl, existing: sb),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(vertical: 7),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Container(width: 6, height: 6, decoration: BoxDecoration(color: sColor, shape: BoxShape.circle)),
                                                        const SizedBox(width: 8),
                                                        Expanded(
                                                          child: Text(sb.subcategory ?? '', style: TextStyle(color: p.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w700)),
                                                        ),
                                                        Text(
                                                          '${ctrl.fmt(sSpent)} / ${ctrl.fmt(sb.limitAmount)}',
                                                          style: numericStyle(color: p.textSecondary, size: 11.4, weight: FontWeight.w600),
                                                        ),
                                                        const SizedBox(width: 8),
                                                        Text('${(sRatio * 100).round()}%', style: numericStyle(color: sColor, size: 12, weight: FontWeight.w800)),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 5),
                                                    ClipRRect(
                                                      borderRadius: BorderRadius.circular(4),
                                                      child: LinearProgressIndicator(
                                                        value: sRatio.clamp(0.0, 1.0),
                                                        minHeight: 5,
                                                        backgroundColor: p.bg,
                                                        valueColor: AlwaysStoppedAnimation(sColor),
                                                      ),
                                                    ),
                                                    if (sRem < 0)
                                                      Padding(
                                                        padding: const EdgeInsets.only(top: 3),
                                                        child: Text('Over by ${ctrl.fmt(-sRem)}', style: TextStyle(color: p.expense, fontSize: 10.2, fontWeight: FontWeight.w700)),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          }),
                                          if (i != subs.length - 1) Divider(height: 1, color: p.border),
                                        ],
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (cat != null && cat.subcategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () => showBudgetEditorSheet(context, ctrl: ctrl, initialCategoryId: catId),
                          child: Text(
                            '+ Add subcategory budget',
                            style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildGlobalCard(BuildContext context, LedgrPalette p, Budget b, int daysLeft) {
    final ctrl = widget.ctrl;
    final spent = ctrl.budgetSpent(b);
    final ratio = b.limitAmount > 0 ? spent / b.limitAmount : 0.0;
    final remaining = b.limitAmount - spent;
    final barColor = ratio >= 1.0 ? p.expense : (ratio >= b.alertThreshold ? p.warning : p.income);

    return LedgrCard(
      onTap: () => showBudgetEditorSheet(context, ctrl: ctrl, existing: b),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.heroStart, p.heroEnd],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('OVERALL MONTHLY BUDGET', style: microLabel(Colors.white.withValues(alpha: 0.6), size: 9.5)),
              const Spacer(),
              Text('${(ratio * 100).round()}%', style: numericStyle(color: barColor, size: 17, weight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            remaining >= 0 ? '${ctrl.fmt(remaining)} remaining' : 'Over by ${ctrl.fmt(-remaining)}',
            style: numericStyle(color: Colors.white, size: 22, weight: FontWeight.w800),
          ),
          Text(
            remaining >= 0 ? '${ctrl.fmt(remaining / daysLeft)} safe spend / day ($daysLeft days left)' : 'Limit ${ctrl.fmt(b.limitAmount)} exceeded',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 11.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
              valueColor: AlwaysStoppedAnimation(barColor),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Spent ${ctrl.fmt(spent)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
              Text('Limit ${ctrl.fmt(b.limitAmount)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
