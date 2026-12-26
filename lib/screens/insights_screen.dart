import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../services/insights_engine.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/insights_charts.dart';
import '../widgets/motion.dart';

/// Dedicated visual analytics hub isolated in its own bottom-navigation tab
/// so existing Transactions, Stats, Assets, and More tabs remain completely uncluttered.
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

  // Lightweight memo cache so switching tabs or scrubbing doesn't recompute everything.
  String _cacheKey = '';
  final Map<String, Object> _cache = {};

  void _ensureCacheFresh() {
    final c = widget.ctrl;
    final key =
        '${c.transactions.length}|${c.accounts.length}|${c.budgets.length}|${c.recurringRules.length}|'
        '${c.customCurrencies.length}|${_month.year}-${_month.month}|${c.monthStartDay}|'
        '${c.defaultVerifyValidDays}|${_selectedAccountId ?? ''}';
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

  @override
  Widget build(BuildContext context) {
    if (widget.isVisible) _hasVisited = true;
    // Lazy mount: zero compute/paint cost until the user actually opens Insights.
    if (!_hasVisited) return const SizedBox.shrink();

    final p = context.p;
    final ctrl = widget.ctrl;
    _ensureCacheFresh();

    final (ws, we) = monthCycleWindow(_month.year, _month.month, ctrl.monthStartDay);
    final prevMonth = DateTime(_month.year, _month.month - 1);
    final (pws, pwe) = monthCycleWindow(prevMonth.year, prevMonth.month, ctrl.monthStartDay);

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

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 128),
          children: [
            // Header + Month switcher (scoped only to Insights)
            Row(
              children: [
                Text(
                  'Insights',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const Spacer(),
                _monthBtn(p, Icons.chevron_left_rounded, () => _shiftMonth(-1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    DateFormat('MMM yyyy').format(_month),
                    style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                _monthBtn(p, Icons.chevron_right_rounded, () => _shiftMonth(1)),
              ],
            ),
            const SizedBox(height: 12),

            // Clean pill sub-tabs
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_tabs.length, (i) {
                  final active = _subTab == i;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: BouncyTap(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _subTab = i);
                        widget.onSubTabChanged?.call(i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: active ? p.accent : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: active ? p.accent : p.border),
                        ),
                        child: Text(
                          _tabs[i],
                          style: TextStyle(
                            color: active ? Colors.white : p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 14),

            // Only build & paint the active section
            switch (_subTab) {
              0 => _buildCashFlow(p, ctrl, ws, we, cycleTxns(), fmt, hidden),
              1 => _buildHabits(p, ctrl, cycleTxns(), fmt, hidden),
              2 => _buildCategories(p, ctrl, cycleTxns(), prevCycleTxns(), fmt, hidden),
              3 => _buildWealth(p, ctrl, cycleTxns(), fmt, hidden),
              _ => _buildDeepDive(p, ctrl, fmt, hidden),
            },
          ],
        ),
      ),
    );
  }

  Widget _buildCashFlow(
    LedgrPalette p,
    AppController ctrl,
    DateTime ws,
    DateTime we,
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
      ),
    );
    final savings = _memo(
      'savings_6m',
      () => InsightsEngine.computeSavingsRateSeries(
        transactions: ctrl.transactions,
        anchorMonth: _month,
        monthStartDay: ctrl.monthStartDay,
      ),
    );
    final fixedVar = _memo('fixed_var', () => InsightsEngine.computeFixedVsVariable(currTxns));
    final fees = _memo(
      'fees_6m',
      () => InsightsEngine.computeTransferFeesSeries(
        transactions: ctrl.transactions,
        anchorMonth: _month,
        monthStartDay: ctrl.monthStartDay,
      ),
    );

    return Column(
      children: [
        _chartCard(
          p,
          title: 'SPENDING PACE & PROJECTION',
          subtitle: 'Actual spend vs linear pace & projected cycle finish',
          child: SpendingPaceChart(data: pace, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'CASH-FLOW SANKEY',
          subtitle: 'Where this cycle’s income flowed across top categories & savings',
          child: SankeyFlowChart(data: sankey, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'SAVINGS RATE TREND (6M)',
          subtitle: 'Dashed line marks 20% target savings rate',
          child: SavingsRateChart(points: savings),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'FIXED VS VARIABLE SPEND',
          subtitle: 'Recurring bills & SIPs vs flexible one-off purchases',
          child: FixedVariableBarChart(split: fixedVar, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'TRANSFER FEES & CHARGES',
          subtitle: 'Last 6 months of convenience & transfer fees',
          child: TransferFeesChart(points: fees, fmt: fmt, hidden: hidden),
        ),
      ],
    );
  }

  Widget _buildHabits(
    LedgrPalette p,
    AppController ctrl,
    List<Txn> currTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final heatmap = _memo(
      'heatmap_13w',
      () => InsightsEngine.computeSpendingHeatmap(transactions: ctrl.transactions, weeks: 13),
    );
    final weekday = _memo(
      'weekday_90d',
      () => InsightsEngine.computeWeekdayAverages(ctrl.transactions, lookbackDays: 90),
    );
    final hist = _memo('hist', () => InsightsEngine.computeExpenseHistogram(currTxns));

    return Column(
      children: [
        _chartCard(
          p,
          title: 'SPENDING HEATMAP (90 DAYS)',
          subtitle: 'Green squares are no-spend days · Scroll left for earlier weeks',
          child: SpendingHeatmapGrid(data: heatmap, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'AVERAGE SPEND BY WEEKDAY',
          subtitle: 'Last 90 days · Peak day highlighted in red',
          child: WeekdayBarsChart(items: weekday, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'EXPENSE SIZE DISTRIBUTION',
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
      ),
    );
    final slope = _memo(
      'slope',
      () => InsightsEngine.computeMomSlope(
        currTxns: currTxns,
        prevTxns: prevTxns,
        categoryMap: ctrl.categoryMap,
      ),
    );
    final tags = _memo('tags', () => InsightsEngine.computeTagAnalytics(currTxns));

    return Column(
      children: [
        _chartCard(
          p,
          title: 'CATEGORY & SUBCATEGORY TREEMAP',
          subtitle: 'Tile width scales with share of spending · Includes MoM %',
          child: CategoryTreemap(items: treemap, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'BIGGEST MONTH-OVER-MONTH MOVERS',
          subtitle: 'Grey dot = last cycle · Colored dot = this cycle',
          child: MomSlopeChart(items: slope, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: '#TAG SPENDING BREAKDOWN',
          subtitle: 'Cross-category totals & average ticket per tag',
          child: TagAnalyticsCardBody(tags: tags, fmt: fmt, hidden: hidden),
        ),
      ],
    );
  }

  Widget _buildWealth(
    LedgrPalette p,
    AppController ctrl,
    List<Txn> currTxns,
    String Function(double) fmt,
    bool hidden,
  ) {
    final nwHist = _memo(
      'nw_hist_6m',
      () => InsightsEngine.computeNetWorthHistory(
        accounts: ctrl.accounts,
        customGroups: ctrl.customAccountGroups,
        transactions: ctrl.transactions,
        anchorMonth: _month,
        monthStartDay: ctrl.monthStartDay,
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
          title: 'NET WORTH HISTORY (6M)',
          subtitle: 'Assets above zero, liabilities below · Reconstructed from current balance',
          child: NetWorthAreaChart(points: nwHist, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        _chartCard(
          p,
          title: 'MONTHLY NET WORTH BRIDGE',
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
          subtitle: 'Tick marks at 30% & 70% of credit limit',
          child: CardUtilizationList(items: util, fmt: fmt, hidden: hidden),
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

    final balanceCurve = selected == null
        ? const <BalanceCurvePoint>[]
        : _memo(
            'curve_${selected.id}',
            () => InsightsEngine.computeAccountRunningCurve(
              account: selected,
              customGroups: ctrl.customAccountGroups,
              transactions: ctrl.transactions,
            ),
          );
    final cardCycles = !isCard
        ? const <CycleBillPoint>[]
        : _memo(
            'cycles_${selected.id}',
            () => InsightsEngine.computeCardCycleHistory(
              card: selected,
              transactions: ctrl.transactions,
            ),
          );
    final merchants = selected == null
        ? const <MerchantMetric>[]
        : _memo(
            'merchants_${selected.id}',
            () => InsightsEngine.computeTopMerchants(
              accountId: selected.id,
              transactions: ctrl.transactions,
            ),
          );

    return Column(
      children: [
        _chartCard(
          p,
          title: 'BUDGET BULLET PACE & 6M MATRIX',
          subtitle: 'Vertical tick marks expected spend pace for today',
          child: BudgetBulletCardBody(data: budgetDive, fmt: fmt, hidden: hidden),
        ),
        const SizedBox(height: 12),
        if (selected != null) ...[
          _chartCard(
            p,
            title: 'ACCOUNT / CARD DEEP DIVE',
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
                  isCard ? 'RUNNING AMOUNT OWED (60D)' : 'RUNNING BALANCE (60D)',
                  style: microLabel(p.textTertiary, size: 9.2),
                ),
                const SizedBox(height: 6),
                RunningBalanceChart(points: balanceCurve, fmt: fmt, hidden: hidden),
                if (isCard) ...[
                  const SizedBox(height: 16),
                  Text('CLOSED BILL HISTORY (6 CYCLES)', style: microLabel(p.textTertiary, size: 9.2)),
                  const SizedBox(height: 6),
                  CycleBillHistoryChart(cycles: cardCycles, fmt: fmt, hidden: hidden),
                ],
                const SizedBox(height: 16),
                Text('TOP MERCHANTS / NOTES (90D)', style: microLabel(p.textTertiary, size: 9.2)),
                const SizedBox(height: 6),
                if (merchants.isEmpty)
                  Text('No labeled expenses in the last 90 days.', style: TextStyle(color: p.textTertiary, fontSize: 11.5))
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

  Widget _chartCard(
    LedgrPalette p, {
    required String title,
    required String subtitle,
    required Widget child,
  }) =>
      LedgrCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: microLabel(p.textSecondary, size: 9.8, spacing: 1.0)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(color: p.textTertiary, fontSize: 10.8)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );
}
