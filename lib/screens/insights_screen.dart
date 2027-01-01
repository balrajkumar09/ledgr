import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/insights_engine.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/editorial_cover_shell.dart';
import '../widgets/insights_charts.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import '../widgets/ledgr_header_actions.dart';

/// Dedicated visual analytics hub isolated in its own bottom-navigation tab
/// so existing Transactions, Stats, Assets, and More tabs remain completely uncluttered.
/// Features a pinned static header, customisable historical date ranges, and per-chart rules.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.ctrl,
    required this.isVisible,
    this.onSubTabChanged,
  });

  final AppController ctrl;
  final bool isVisible;
  final ValueChanged<int>? onSubTabChanged;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  static const _tabs = ['Cash Flow', 'Habits', 'Categories', 'Wealth', 'Deep Dive'];
  int _subTab = 0;
  bool _hasVisited = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _selectedAccountId;

  // Customisable historical range (applies to trend / lookback plots; single-month plots use [_month]).
  InsightsRangePreset _rangePreset = InsightsRangePreset.months6;
  DateTime? _customStart;
  DateTime? _customEnd;

  // Lightweight memo cache so switching tabs or scrubbing doesn't recompute everything.
  String _cacheKey = '';
  final Map<String, Object> _cache = {};

  void _ensureCacheFresh(ResolvedInsightsRange range) {
    final c = widget.ctrl;
    final key =
        '${c.transactions.length}|${c.accounts.length}|${c.budgets.length}|${c.recurringRules.length}|'
        '${c.customCurrencies.length}|${_month.year}-${_month.month}|${c.monthStartDay}|${c.monthStartMode.name}|'
        '${c.defaultVerifyValidDays}|${_selectedAccountId ?? ''}|'
        '${_rangePreset.name}|${range.start.millisecondsSinceEpoch}|${range.endExclusive.millisecondsSinceEpoch}|'
        '${c.fixedCategoryIds.join(',')}|${c.autoMarkRecurringFixed}|${c.savingsTargetPct}|'
        '${c.cardUtilWarnPct}|${c.cardUtilHighPct}|${c.insightsTopN}|${c.insightsIncludeFeesInSankey}';
    if (key != _cacheKey) {
      _cacheKey = key;
      _cache.clear();
    }
  }

  T _memo<T extends Object>(String id, T Function() compute) {
    final existing = _cache[id];
    if (existing is T) return existing;
    final val = compute();
    _cache[id] = val;
    return val;
  }

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  Future<void> _selectRange(InsightsRangePreset preset) async {
    HapticFeedback.selectionClick();
    if (preset == InsightsRangePreset.custom) {
      final now = DateTime.now();
      final initStart = _customStart ?? now.subtract(const Duration(days: 89));
      final initEnd = _customEnd ?? now;
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2015, 1, 1),
        lastDate: DateTime(now.year + 1, 12, 31),
        initialDateRange: DateTimeRange(start: initStart, end: initEnd),
      );
      if (picked == null || !mounted) return;
      setState(() {
        _rangePreset = InsightsRangePreset.custom;
        _customStart = picked.start;
        _customEnd = picked.end;
      });
      return;
    }
    setState(() => _rangePreset = preset);
  }

  Future<void> _openFixedCategoriesSheet() async {
    final p = context.p;
    final ctrl = widget.ctrl;
    final expenseCats = ctrl.categories.where((c) => c.type == TxnType.expense).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final selected = Set<String>.from(ctrl.fixedCategoryIds);
    bool autoRec = ctrl.autoMarkRecurringFixed;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FIXED VS VARIABLE CATEGORIES', style: microLabel(p.textSecondary)),
                          const SizedBox(height: 2),
                          Text(
                            'Checked categories count as Fixed; all others count as Variable.',
                            style: TextStyle(color: p.textTertiary, fontSize: 11.4),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                title: Text(
                  'Also count recurring entries as Fixed',
                  style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Auto-logged rules stay Fixed even if category is Variable',
                  style: TextStyle(color: p.textTertiary, fontSize: 11),
                ),
                value: autoRec,
                activeThumbColor: p.accent,
                onChanged: (v) async {
                  setSheet(() => autoRec = v);
                  await ctrl.setAutoMarkRecurringFixed(v);
                },
              ),
              Divider(height: 1, color: p.border),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: expenseCats.length,
                  itemBuilder: (_, i) {
                    final cat = expenseCats[i];
                    final isFixed = selected.contains(cat.id);
                    return CheckboxListTile(
                      value: isFixed,
                      activeColor: p.accent,
                      secondary: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(color: cat.color, shape: BoxShape.circle),
                      ),
                      title: Text(
                        cat.name,
                        style: TextStyle(color: p.textPrimary, fontSize: 13.8, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        isFixed ? 'Fixed expense' : 'Variable expense',
                        style: TextStyle(
                          color: isFixed ? p.accent : p.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                      onChanged: (checked) async {
                        setSheet(() {
                          if (checked == true) {
                            selected.add(cat.id);
                          } else {
                            selected.remove(cat.id);
                          }
                        });
                        await ctrl.setFixedCategoryIds(selected);
                      },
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

  Future<void> _openSavingsTargetSheet() async {
    final p = context.p;
    final ctrl = widget.ctrl;
    final presets = [10, 15, 20, 25, 30, 40, 50];
    int current = ctrl.savingsTargetPct;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SAVINGS RATE TARGET', style: microLabel(p.textSecondary)),
              const SizedBox(height: 6),
              Text(
                'Target: $current% of monthly income (green bar & dashed line).',
                style: TextStyle(color: p.textTertiary, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets.map((pct) {
                  final active = pct == current;
                  return ChoiceChip(
                    label: Text('$pct%'),
                    selected: active,
                    selectedColor: p.income,
                    labelStyle: TextStyle(
                      color: active ? Colors.black : p.textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                    onSelected: (_) async {
                      setSheet(() => current = pct);
                      await ctrl.setSavingsTargetPct(pct);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Slider(
                min: 5,
                max: 80,
                divisions: 15,
                value: current.toDouble(),
                activeColor: p.income,
                label: '$current%',
                onChanged: (v) => setSheet(() => current = v.round()),
                onChangeEnd: (v) => ctrl.setSavingsTargetPct(v.round()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCardThresholdsSheet() async {
    final p = context.p;
    final ctrl = widget.ctrl;
    int warn = ctrl.cardUtilWarnPct;
    int high = ctrl.cardUtilHighPct;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CARD UTILIZATION MARKERS', style: microLabel(p.textSecondary)),
              const SizedBox(height: 10),
              Text(
                'Amber warning tick: $warn%',
                style: TextStyle(color: p.warning, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              Slider(
                min: 10,
                max: 70,
                divisions: 12,
                value: warn.toDouble(),
                activeColor: p.warning,
                onChanged: (v) => setSheet(() {
                  warn = v.round();
                  if (high <= warn + 5) high = (warn + 10).clamp(20, 95);
                }),
                onChangeEnd: (_) => ctrl.setCardUtilThresholds(warnPct: warn, highPct: high),
              ),
              Text(
                'Red high-usage tick: $high%',
                style: TextStyle(color: p.expense, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              Slider(
                min: 20,
                max: 95,
                divisions: 15,
                value: high.toDouble(),
                activeColor: p.expense,
                onChanged: (v) => setSheet(() {
                  high = math.max(warn + 5, v.round());
                }),
                onChangeEnd: (_) => ctrl.setCardUtilThresholds(warnPct: warn, highPct: high),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openInsightsSettingsSheet() async {
    final p = context.p;
    final ctrl = widget.ctrl;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: ctrl,
        builder: (_, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('CUSTOMISE INSIGHTS', style: microLabel(p.textSecondary)),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Icon(Icons.tune_rounded, color: p.accent),
                  title: Text('Fixed vs Variable Categories', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${ctrl.fixedCategoryIds.length} fixed categories · Recurring ${ctrl.autoMarkRecurringFixed ? 'included' : 'excluded'}',
                    style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openFixedCategoriesSheet();
                  },
                ),
                ListTile(
                  leading: Icon(Icons.savings_rounded, color: p.income),
                  title: Text('Savings Rate Target', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text('Currently ${ctrl.savingsTargetPct}% of income', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openSavingsTargetSheet();
                  },
                ),
                ListTile(
                  leading: Icon(Icons.credit_score_rounded, color: p.warning),
                  title: Text('Card Utilization Thresholds', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    'Warn ${ctrl.cardUtilWarnPct}% · High ${ctrl.cardUtilHighPct}%',
                    style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openCardThresholdsSheet();
                  },
                ),
                SwitchListTile(
                  secondary: Icon(Icons.receipt_long_rounded, color: p.transfer),
                  title: Text('Include Fees in Sankey', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text('Show transfer & convenience charges as a flow', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                  value: ctrl.insightsIncludeFeesInSankey,
                  activeThumbColor: p.accent,
                  onChanged: ctrl.setInsightsIncludeFeesInSankey,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Text('Top N Categories', style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      for (final n in [5, 6, 8, 10])
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text('$n'),
                            visualDensity: VisualDensity.compact,
                            selected: ctrl.insightsTopN == n,
                            selectedColor: p.accent,
                            labelStyle: TextStyle(
                              color: ctrl.insightsTopN == n ? Colors.white : p.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => ctrl.setInsightsTopN(n),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isVisible) _hasVisited = true;
    // Lazy mount: zero compute/paint cost until the user actually opens Insights.
    if (!_hasVisited) return const SizedBox.shrink();

    final p = context.p;
    final ctrl = widget.ctrl;
    final range = InsightsEngine.resolveRange(
      preset: _rangePreset,
      customStart: _customStart,
      customEnd: _customEnd,
    );
    _ensureCacheFresh(range);

    final (ws, we) = ctrl.cycleWindow(_month.year, _month.month);
    final prevMonth = DateTime(_month.year, _month.month - 1);
    final (pws, pwe) = ctrl.cycleWindow(prevMonth.year, prevMonth.month);

    List<Txn> cycleTxns() => _memo(
          'curr_txns',
          () => ctrl.transactions
              .where((t) => !t.date.isBefore(ws) && t.date.isBefore(we))
              .toList(),
        );
    List<Txn> prevCycleTxns() => _memo(
          'prev_txns',
          () => ctrl.transactions
              .where((t) => !t.date.isBefore(pws) && t.date.isBefore(pwe))
              .toList(),
        );

    String fmt(double v) => ctrl.fmt(v);
    final hidden = ctrl.hideBalances;
    final currTot = ctrl.totalsFor(cycleTxns());
    final savingsRate = currTot.income > 0
        ? (((currTot.income - currTot.expense) / currTot.income) * 100.0)
        : 0.0;
    final netVal = currTot.income - currTot.expense;

    return Scaffold(
      backgroundColor: p.scaffoldBg,
      body: EditorialCoverShell(
        enabled: p.isMono && ctrl.monoShowCover,
        eyebrow: 'INSIGHTS  ·  ${DateFormat('MMM yyyy').format(_month)}  ·  ${range.label}',
        headingTop: 'Savings',
        headingBottom: 'rate',
        heroValue: savingsRate,
        heroFormatter: (v) => '${v.toStringAsFixed(0)}%',
        heroPeriodKey: 'in_${_month.year}_${_month.month}_${_rangePreset.name}',
        behavior: SpendingBehavior.forSavingsRate(
          savingsRate,
          isPrivate: hidden,
        ),
        metaLine: hidden
            ? 'NET ••••  ·  SPENT ••••'
            : 'NET ${ctrl.fmtCompact(netVal)}  ·  SPENT ${ctrl.fmtCompact(currTot.expense)}',
        isPrivate: hidden,
        progressFraction: (savingsRate / 100.0).clamp(0.0, 1.0),
        compactLabel: 'INSIGHTS  ·  ${DateFormat('MMM yyyy').format(_month).toUpperCase()}',
        trailingAction: LedgrHeaderActions(ctrl: ctrl),
        browseChild: SafeArea(
          bottom: false,
          child: Column(
            children: [
            // Pinned / Static Header (never scrolls away!)
            LedgrGlassHeaderBar(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Insights',
                        style: displayHeadingStyle(p, size: 23, weight: FontWeight.w800),
                      ),
                      const SizedBox(width: 8),
                      LedgrGlassIconBtn(
                        size: 30,
                        icon: Icons.tune_rounded,
                        iconColor: p.textSecondary,
                        tooltip: 'Customise insights',
                        onTap: _openInsightsSettingsSheet,
                      ),
                      const Spacer(),
                      _monthBtn(p, Icons.chevron_left_rounded, () => _shiftMonth(-1)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          DateFormat('MMM yyyy').format(_month),
                          style: TextStyle(
                            fontFamily: p.monoFont,
                            color: p.textPrimary,
                            fontSize: p.monoFont != null ? 11.4 : 12.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _monthBtn(p, Icons.chevron_right_rounded, () => _shiftMonth(1)),
                      const SizedBox(width: 6),
                      LedgrHeaderActions(ctrl: ctrl),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Sub-tab pills (pinned)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(_tabs.length, (i) {
                        final active = _subTab == i;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: BouncyTap(
                            onTap: () {
                              setState(() => _subTab = i);
                              widget.onSubTabChanged?.call(i);
                            },
                            child: AnimatedContainer(
                              duration: ledgrReducedMotion(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                              decoration: BoxDecoration(
                                color: active ? p.accent : p.surfaceElevated,
                                borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 13),
                                border: Border.all(
                                  color: active ? p.accent : (p.isMono ? p.borderStrong : p.border),
                                ),
                              ),
                              child: Text(
                                _tabs[i],
                                style: TextStyle(
                                  fontFamily: p.monoFont,
                                  color: active
                                      ? (p.isMono ? p.accentInk : Colors.white)
                                      : p.textSecondary,
                                  fontSize: p.monoFont != null ? 10.6 : 11.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Historical range selector strip (pinned)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text('RANGE  ', style: monoLabelStyle(p, size: 8.8, spacing: 1.0)),
                        ...InsightsRangePreset.values.map((preset) {
                          final active = _rangePreset == preset;
                          final text = (preset == InsightsRangePreset.custom && active)
                              ? range.label
                              : (preset == InsightsRangePreset.fy && active
                                  ? range.label
                                  : preset.shortLabel);
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () => _selectRange(preset),
                              child: AnimatedContainer(
                                duration: ledgrReducedMotion(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 150),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                                decoration: BoxDecoration(
                                  color: active ? p.accent.withValues(alpha: 0.18) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 9),
                                  border: Border.all(
                                    color: active ? p.accent : p.border,
                                  ),
                                ),
                                child: Text(
                                  text,
                                  style: TextStyle(
                                    fontFamily: p.monoFont,
                                    color: active ? p.accent : p.textSecondary,
                                    fontSize: p.monoFont != null ? 9.8 : 10.6,
                                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.border),

            // Scrollable chart cards region
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
                children: [
                  switch (_subTab) {
                    0 => _buildCashFlow(p, ctrl, ws, we, range, cycleTxns(), fmt, hidden),
                    1 => _buildHabits(p, ctrl, range, cycleTxns(), fmt, hidden),
                    2 => _buildCategories(p, ctrl, cycleTxns(), prevCycleTxns(), fmt, hidden),
                    3 => _buildWealth(p, ctrl, range, cycleTxns(), fmt, hidden),
                    _ => _buildDeepDive(p, ctrl, range, fmt, hidden),
                  },
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildCashFlow(
    LedgrPalette p,
    AppController ctrl,
    DateTime ws,
    DateTime we,
    ResolvedInsightsRange range,
    List<Txn> currTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final globalBudget = ctrl.budgets.where((b) => b.categoryId == null).firstOrNull;
    final budgetLimit = globalBudget?.limitAmount ??
        ctrl.budgets.fold<double>(0, (s, b) => s + b.limitAmount);

    final pace = _memo(
      'pace',
      () => InsightsEngine.computeSpendingPace(
        cycleTxns: currTxns,
        windowStart: ws,
        windowEnd: we,
        budgetLimit: budgetLimit,
      ),
    );
    final sankey = _memo(
      'sankey',
      () => InsightsEngine.computeCashFlowSankey(
        cycleTxns: currTxns,
        categoryMap: ctrl.categoryMap,
        maxCategories: ctrl.insightsTopN,
        includeFees: ctrl.insightsIncludeFeesInSankey,
      ),
    );
    final savings = _memo(
      'savings_range',
      () => InsightsEngine.computeSavingsRateSeries(
        transactions: ctrl.transactions,
        anchorMonth: range.anchorMonth,
        monthStartDay: ctrl.monthStartDay,
        monthStartMode: ctrl.monthStartMode,
        months: range.months.clamp(2, 12),
      ),
    );
    final fixedVar = _memo(
      'fixed_var',
      () => InsightsEngine.computeFixedVsVariable(
        currTxns,
        fixedCategoryIds: ctrl.fixedCategoryIds,
        includeRecurring: ctrl.autoMarkRecurringFixed,
      ),
    );
    final fees = _memo(
      'fees_range',
      () => InsightsEngine.computeTransferFeesSeries(
        transactions: ctrl.transactions,
        anchorMonth: range.anchorMonth,
        monthStartDay: ctrl.monthStartDay,
        monthStartMode: ctrl.monthStartMode,
        months: range.months.clamp(2, 12),
      ),
    );

    final monthLbl = DateFormat('MMM yyyy').format(_month);

    return Column(
      children: [
        _chartCard(
          p,
          title: 'SPENDING PACE · $monthLbl',
          subtitle: 'Actual spend vs linear pace & projected cycle finish',
          child: SpendingPaceChart(data: pace, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'CASH-FLOW SANKEY · $monthLbl',
          subtitle: 'Top ${ctrl.insightsTopN} categories${ctrl.insightsIncludeFeesInSankey ? ' + fees' : ''} & savings',
          trailing: _miniChipBtn(
            p,
            ctrl.insightsIncludeFeesInSankey ? 'Fees On' : 'Fees Off',
            () => ctrl.setInsightsIncludeFeesInSankey(!ctrl.insightsIncludeFeesInSankey),
          ),
          child: SankeyFlowChart(data: sankey, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'SAVINGS RATE TREND (${range.label})',
          subtitle: 'Dashed line marks ${ctrl.savingsTargetPct}% target savings rate',
          trailing: _miniChipBtn(p, 'Target ${ctrl.savingsTargetPct}%', _openSavingsTargetSheet),
          child: SavingsRateChart(points: savings, targetPct: ctrl.savingsTargetPct),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'FIXED VS VARIABLE · $monthLbl',
          subtitle: ctrl.fixedCategoryIds.isEmpty
              ? 'Using recurring entries · Tap Edit to classify categories'
              : '${ctrl.fixedCategoryIds.length} fixed categories${ctrl.autoMarkRecurringFixed ? ' + recurring' : ''}',
          trailing: _miniChipBtn(p, 'Edit Rules', _openFixedCategoriesSheet),
          child: FixedVariableBarChart(split: fixedVar, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'TRANSFER FEES & CHARGES (${range.label})',
          subtitle: 'Convenience & transfer fees across selected window',
          child: TransferFeesChart(points: fees, fmt: fmt, hidden: hidden),
        ),
      ],
    );
  }

  Widget _buildHabits(
    LedgrPalette p,
    AppController ctrl,
    ResolvedInsightsRange range,
    List<Txn> currTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final heatmap = _memo(
      'heatmap_range',
      () => InsightsEngine.computeSpendingHeatmap(
        transactions: ctrl.transactions,
        startOverride: range.start,
        endOverride: range.endInclusive,
      ),
    );
    final weekday = _memo(
      'weekday_range',
      () => InsightsEngine.computeWeekdayAverages(
        ctrl.transactions,
        startOverride: range.start,
        endOverride: range.endInclusive,
      ),
    );
    final hist = _memo('hist', () => InsightsEngine.computeExpenseHistogram(currTxns));

    return Column(
      children: [
        _chartCard(
          p,
          title: 'SPENDING HEATMAP (${range.label})',
          subtitle: 'Green squares are no-spend days · Scroll left for earlier weeks',
          child: SpendingHeatmapGrid(data: heatmap, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'AVERAGE SPEND BY WEEKDAY (${range.label})',
          subtitle: 'Peak weekday highlighted in red',
          child: WeekdayBarsChart(items: weekday, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'EXPENSE SIZE DISTRIBUTION · ${DateFormat('MMM yyyy').format(_month)}',
          subtitle: 'Spots micro-spend drag vs occasional big purchases',
          child: ExpenseHistogramChart(buckets: hist, fmt: fmt, hidden: hidden),
        ),
      ],
    );
  }

  Widget _buildCategories(
    LedgrPalette p,
    AppController ctrl,
    List<Txn> currTxns,
    List<Txn> prevTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final treemap = _memo(
      'treemap',
      () => InsightsEngine.computeTreemapItems(
        currTxns: currTxns,
        prevTxns: prevTxns,
        categoryMap: ctrl.categoryMap,
        maxItems: ctrl.insightsTopN + 4,
      ),
    );
    final slope = _memo(
      'slope',
      () => InsightsEngine.computeMomSlope(
        currTxns: currTxns,
        prevTxns: prevTxns,
        categoryMap: ctrl.categoryMap,
        maxItems: ctrl.insightsTopN + 1,
      ),
    );
    final tags = _memo(
      'tags',
      () => InsightsEngine.computeTagAnalytics(currTxns, maxItems: ctrl.insightsTopN + 2),
    );

    final monthLbl = DateFormat('MMM yyyy').format(_month);

    return Column(
      children: [
        _chartCard(
          p,
          title: 'CATEGORY & SUBCATEGORY TREEMAP · $monthLbl',
          subtitle: 'Tile width scales with share of spending · Includes MoM %',
          child: CategoryTreemap(items: treemap, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'BIGGEST MONTH-OVER-MONTH MOVERS · $monthLbl',
          subtitle: 'Grey dot = last cycle · Colored dot = this cycle',
          child: MomSlopeChart(items: slope, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: '#TAG SPENDING BREAKDOWN · $monthLbl',
          subtitle: 'Cross-category totals & average ticket per tag',
          child: TagAnalyticsCardBody(tags: tags, fmt: fmt, hidden: hidden),
        ),
      ],
    );
  }

  Widget _buildWealth(
    LedgrPalette p,
    AppController ctrl,
    ResolvedInsightsRange range,
    List<Txn> currTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final nwHist = _memo(
      'nw_hist_range',
      () => InsightsEngine.computeNetWorthHistory(
        accounts: ctrl.accounts,
        customGroups: ctrl.customAccountGroups,
        transactions: ctrl.transactions,
        anchorMonth: range.anchorMonth,
        monthStartDay: ctrl.monthStartDay,
        monthStartMode: ctrl.monthStartMode,
        months: range.months.clamp(2, 12),
      ),
    );
    final waterfall = _memo(
      'waterfall',
      () => InsightsEngine.computeNetWorthWaterfall(
        cycleTxns: currTxns,
        endingNetWorth: ctrl.netWorth,
        accMap: ctrl.accountMap,
        customGroups: ctrl.customAccountGroups,
      ),
    );
    final alloc = _memo(
      'alloc',
      () => InsightsEngine.computeAssetAllocation(
        accounts: ctrl.accounts,
        customGroups: ctrl.customAccountGroups,
        labelForKey: ctrl.groupLabel,
      ),
    );
    final util = _memo(
      'card_util',
      () => InsightsEngine.computeCardUtilization(
        activeAccounts: ctrl.activeAccounts,
        splitFor: ctrl.cardSplit,
      ),
    );
    final upcoming = _memo(
      'upcoming',
      () => InsightsEngine.computeUpcomingTimeline(
        activeAccounts: ctrl.activeAccounts,
        recurringRules: ctrl.recurringRules,
        splitFor: ctrl.cardSplit,
      ),
    );
    final freshness = _memo(
      'freshness',
      () => InsightsEngine.computeVerificationFreshness(
        activeAccounts: ctrl.activeAccounts,
        defaultValidDays: ctrl.defaultVerifyValidDays,
      ),
    );

    return Column(
      children: [
        _chartCard(
          p,
          title: 'NET WORTH HISTORY (${range.label})',
          subtitle: 'Assets above zero, liabilities below · Reconstructed from current balance',
          child: NetWorthAreaChart(points: nwHist, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'MONTHLY NET WORTH BRIDGE · ${DateFormat('MMM yyyy').format(_month)}',
          subtitle: 'How income, spend & fees moved your net worth',
          child: NetWorthWaterfallChart(steps: waterfall, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'ASSET ALLOCATION',
          subtitle: 'Positive accounts included in Net Worth',
          child: AllocationBarChart(slices: alloc, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'CREDIT CARD UTILIZATION',
          subtitle: 'Tick marks at ${ctrl.cardUtilWarnPct}% & ${ctrl.cardUtilHighPct}% of credit limit',
          trailing: _miniChipBtn(p, '${ctrl.cardUtilWarnPct}/${ctrl.cardUtilHighPct}%', _openCardThresholdsSheet),
          child: CardUtilizationList(
            items: util,
            fmt: fmt,
            hidden: hidden,
            warnPct: ctrl.cardUtilWarnPct,
            highPct: ctrl.cardUtilHighPct,
          ),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'UPCOMING 30-DAY BILLS & CASH FLOW',
          subtitle: 'Recurring items & card statements vs liquid balance',
          child: UpcomingTimelineCardBody(data: upcoming, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'BALANCE VERIFICATION FRESHNESS',
          subtitle: 'Accuracy status across Bank & Wallet accounts',
          child: VerificationFreshnessBar(data: freshness),
        ),
      ],
    );
  }

  Widget _buildDeepDive(
    LedgrPalette p,
    AppController ctrl,
    ResolvedInsightsRange range,
    String Function(double) fmt,
    bool hidden,
  ) {
    final activeAccs = ctrl.activeAccounts;
    final selected = activeAccs.where((a) => a.id == _selectedAccountId).firstOrNull ??
        activeAccs.firstOrNull;

    final budgetDive = _memo(
      'budget_dive',
      () => InsightsEngine.computeBudgetDeepDive(
        budgets: ctrl.budgets,
        transactions: ctrl.transactions,
        categoryMap: ctrl.categoryMap,
        anchorMonth: _month,
        monthStartDay: ctrl.monthStartDay,
        monthStartMode: ctrl.monthStartMode,
      ),
    );
    final currencySummary = _memo(
      'curr_pts',
      () => InsightsEngine.computeCurrencyBreakdown(
        transactions: ctrl.transactions,
        customCurrencies: ctrl.customCurrencies,
      ),
    );

    final isCard = selected != null &&
        selected.group == AccountGroup.creditCard &&
        selected.customGroupKey == null;

    final curveDays = range.days.clamp(7, 365);
    final balanceCurve = selected == null
        ? const <BalanceCurvePoint>[]
        : _memo(
            'curve_${selected.id}',
            () => InsightsEngine.computeAccountRunningCurve(
              account: selected,
              customGroups: ctrl.customAccountGroups,
              transactions: ctrl.transactions,
              days: curveDays,
              nowOverride: range.endInclusive,
            ),
          );
    final cycleCount = range.months.clamp(3, 12);
    final cardCycles = !isCard
        ? const <CycleBillPoint>[]
        : _memo(
            'cycles_${selected.id}',
            () => InsightsEngine.computeCardCycleHistory(
              card: selected,
              transactions: ctrl.transactions,
              cycles: cycleCount,
              nowOverride: range.endInclusive,
            ),
          );
    final merchants = selected == null
        ? const <MerchantMetric>[]
        : _memo(
            'merchants_${selected.id}',
            () => InsightsEngine.computeTopMerchants(
              accountId: selected.id,
              transactions: ctrl.transactions,
              startOverride: range.start,
              endOverride: range.endInclusive,
              limit: ctrl.insightsTopN,
            ),
          );

    return Column(
      children: [
        _chartCard(
          p,
          title: 'BUDGET BULLET PACE · ${DateFormat('MMM yyyy').format(_month)}',
          subtitle: 'Vertical tick marks expected spend pace for today + 6m matrix',
          child: BudgetBulletCardBody(data: budgetDive, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        if (selected != null) ...[
          _chartCard(
            p,
            title: 'ACCOUNT / CARD DEEP DIVE (${range.label})',
            subtitle: 'Select an account to inspect balance curve & top merchants',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: activeAccs.map((a) {
                      final active = a.id == selected.id;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(a.name),
                          selected: active,
                          selectedColor: p.accent,
                          labelStyle: TextStyle(
                            color: active ? Colors.white : p.textSecondary,
                            fontSize: 11.2,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => setState(() => _selectedAccountId = a.id),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isCard ? 'RUNNING AMOUNT OWED (${range.label})' : 'RUNNING BALANCE (${range.label})',
                  style: microLabel(p.textTertiary, size: 9.2),
                ),
                const SizedBox(height: 6),
                RunningBalanceChart(points: balanceCurve, fmt: fmt, hidden: hidden),
                if (isCard) ...[
                  const SizedBox(height: 16),
                  Text('CLOSED BILL HISTORY ($cycleCount CYCLES)', style: microLabel(p.textTertiary, size: 9.2)),
                  const SizedBox(height: 6),
                  CycleBillHistoryChart(cycles: cardCycles, fmt: fmt, hidden: hidden),
                ],
                const SizedBox(height: 16),
                Text('TOP MERCHANTS / NOTES (${range.label})', style: microLabel(p.textTertiary, size: 9.2)),
                const SizedBox(height: 6),
                if (merchants.isEmpty)
                  Text('No labeled expenses in this date range.', style: TextStyle(color: p.textTertiary, fontSize: 11.5))
                else
                  ...merchants.map((m) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text('${m.count} tx  ·  ', style: TextStyle(color: p.textTertiary, fontSize: 10.4)),
                            Text(
                              hidden ? '•••' : fmt(m.total),
                              style: TextStyle(color: p.textSecondary, fontSize: 11.2, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
          ),
        ],
        if (currencySummary.isNotEmpty) ...[
          const SizedBox(height: 12),
          _chartCard(
            p,
            title: 'CUSTOM CURRENCIES & POINTS',
            subtitle: 'Earned vs redeemed units converted to primary currency',
            child: Column(
              children: currencySummary.map((cs) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(cs.code, style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w800)),
                              Text(
                                hidden
                                    ? '••••'
                                    : 'In ${cs.earned.toStringAsFixed(0)} · Out ${cs.spent.toStringAsFixed(0)} ${cs.symbol}',
                                style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          hidden ? '•••' : fmt(cs.netPrimaryValue),
                          style: TextStyle(color: p.income, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  )).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _monthBtn(LedgrPalette p, IconData icon, VoidCallback onTap) => BouncyTap(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          child: Icon(icon, color: p.textSecondary, size: 19),
        ),
      );

  Widget _miniChipBtn(LedgrPalette p, String label, VoidCallback onTap) => BouncyTap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: p.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: p.accent.withValues(alpha: 0.32)),
          ),
          child: Text(
            label,
            style: TextStyle(color: p.accent, fontSize: 10, fontWeight: FontWeight.w800),
          ),
        ),
      );

  Widget _chartCard(
    LedgrPalette p, {
    required String title,
    required String subtitle,
    Widget? trailing,
    required Widget child,
  }) =>
      LedgrCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: microLabel(p.textSecondary, size: 9.6, spacing: 0.9)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );
}
