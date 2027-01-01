import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/charts.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/editorial_cover_shell.dart';
import '../widgets/expanded_bars_modal.dart';
import '../widgets/filter_sheet.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/ledgr_header_actions.dart';
import '../widgets/motion.dart';
import '../widgets/purchase_emi_panel.dart';
import '../widgets/tx_receipt_sheet.dart';
import '../widgets/tx_row.dart';
import 'add_tx_sheet.dart';
import 'budgets_sheet.dart';
import 'account_detail_screen.dart';

enum _TxViewMode { daily, calendar, monthly, total, notes }

const int _kMonthEpochPage = 12000;
final DateFormat _kTxDdFmt = DateFormat('dd');
final DateFormat _kTxMmmYyyyFmt = DateFormat('MMM yyyy');

String _dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({
    super.key,
    required this.ctrl,
    this.isVisible = true,
    this.onSubTabChanged,
  });

  final AppController ctrl;
  final bool isVisible;
  final ValueChanged<int>? onSubTabChanged;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  _TxViewMode _mode = _TxViewMode.daily;
  DateTime _selectedCalDay = DateTime.now();
  int _highlightedMonthlyIdx = DateTime.now().month - 1;
  int _lastResetTick = 0;
  late final DateTime _baseMonth;
  late final PageController _pageCtrl;
  final Set<String> _selectedIds = {};

  bool get _selecting => _selectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _baseMonth = DateTime(widget.ctrl.selectedMonth.year, widget.ctrl.selectedMonth.month);
    _lastResetTick = widget.ctrl.transResetTick;
    _pageCtrl = PageController(initialPage: _kMonthEpochPage);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _setMode(_TxViewMode next) {
    if (_mode == next) return;
    setState(() {
      _mode = next;
      _selectedIds.clear();
      if (next == _TxViewMode.monthly) {
        _highlightedMonthlyIdx = widget.ctrl.selectedMonth.month - 1;
      }
    });
    widget.ctrl.transSubTabIdx = next.index;
    widget.onSubTabChanged?.call(next.index);
  }

  void _toggleSelect(String txId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.contains(txId)) {
        _selectedIds.remove(txId);
      } else {
        _selectedIds.add(txId);
      }
    });
  }

  void _clearSelection() {
    if (_selectedIds.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIds.clear());
  }

  void _selectAllInMonth(List<Txn> monthTxns) {
    HapticFeedback.selectionClick();
    setState(() {
      final allSelected = monthTxns.isNotEmpty && monthTxns.every((t) => _selectedIds.contains(t.id));
      if (allSelected) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(monthTxns.map((t) => t.id));
      }
    });
  }

  Future<void> _deleteSelected(List<Txn> monthTxns) async {
    final targets = widget.ctrl.transactions.where((t) => _selectedIds.contains(t.id)).toList();
    if (targets.isEmpty) return;
    final ok = await confirmDelete(
      context,
      title: 'Delete ${targets.length} ${targets.length == 1 ? 'entry' : 'entries'}?',
      message: 'Remove the selected transactions? You can undo the entire batch for 30 seconds.',
      confirmLabel: 'Delete (${targets.length})',
    );
    if (!ok) return;
    setState(() => _selectedIds.clear());
    await widget.ctrl.deleteTransactionsBatch(targets);
  }

  DateTime _monthForPage(int page) =>
      DateTime(_baseMonth.year, _baseMonth.month + (page - _kMonthEpochPage));

  int _pageForMonth(DateTime m) =>
      _kMonthEpochPage + (m.year - _baseMonth.year) * 12 + (m.month - _baseMonth.month);

  void _jumpMonthBy(int delta) {
    final target = _pageForMonth(widget.ctrl.selectedMonth) + delta;
    _pageCtrl.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _syncPageIfNeeded() {
    if (widget.ctrl.transResetTick != _lastResetTick) {
      _lastResetTick = widget.ctrl.transResetTick;
      final today = DateTime.now();
      final fm = widget.ctrl.currentFinancialMonth;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _mode = _TxViewMode.daily;
          _selectedIds.clear();
          _selectedCalDay = today;
          _highlightedMonthlyIdx = fm.month - 1;
        });
        widget.ctrl.transSubTabIdx = 0;
        widget.onSubTabChanged?.call(0);
        if (_pageCtrl.hasClients) {
          final target = _pageForMonth(fm);
          _pageCtrl.animateToPage(
            target,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }
      });
      return;
    }
    if (!_pageCtrl.hasClients) return;
    final desired = _pageForMonth(widget.ctrl.selectedMonth);
    final current = _pageCtrl.page?.round() ?? desired;
    if (desired != current) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageCtrl.hasClients) _pageCtrl.jumpToPage(desired);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    _syncPageIfNeeded();

    final filter = ctrl.activeListFilter;
    final hasFilter = !filter.isEmpty;
    final monthTxnsRaw = ctrl.activeMonthTxns;
    final monthTxns = hasFilter ? ctrl.applyFilter(filter, source: monthTxnsRaw) : monthTxnsRaw;
    final totals = ctrl.totalsFor(monthTxns);
    final monthLabel = DateFormat('MMMM yyyy').format(ctrl.selectedMonth);
    final swipeMonth = ctrl.swipeMode == SwipeMode.monthSwitch;
    final expanded = ctrl.txHeaderExpanded;
    final allInMonthSelected =
        monthTxns.isNotEmpty && monthTxns.every((t) => _selectedIds.contains(t.id));

    final monthOnlyName = DateFormat('MMMM').format(ctrl.selectedMonth);
    final coverSpendPct = totals.income > 0
        ? (totals.expense / totals.income) * 100.0
        : (totals.expense > 0 ? 100.0 : 0.0);
    final coverBehavior = SpendingBehavior.forSpendPct(
      coverSpendPct,
      isPrivate: ctrl.hideBalances,
    );
    final coverMeta = ctrl.hideBalances
        ? 'IN ••••  ·  NET ••••'
        : 'IN ${ctrl.fmtCompact(totals.income)}  ·  NET ${ctrl.fmtCompact(totals.income - totals.expense)}';

    return PopScope(
      canPop: !(_selecting && widget.isVisible),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _clearSelection();
      },
      child: Scaffold(
        backgroundColor: p.scaffoldBg,
        body: EditorialCoverShell(
          enabled: p.isMono && ctrl.monoShowCover && !_selecting,
          eyebrow: 'EXPENSE  ·  $monthLabel',
          headingTop: 'Spent in',
          headingBottom: monthOnlyName,
          heroValue: totals.expense,
          heroFormatter: (v) => ctrl.fmt(v),
          heroPeriodKey: 'tx_${ctrl.selectedMonth.year}_${ctrl.selectedMonth.month}',
          behavior: coverBehavior,
          metaLine: coverMeta,
          isPrivate: ctrl.hideBalances,
          progressFraction: totals.income > 0
              ? (totals.expense / totals.income).clamp(0.0, 1.0)
              : null,
          compactLabel: 'SPENT  ·  ${monthLabel.toUpperCase()}',
          trailingAction: LedgrHeaderActions(ctrl: ctrl),
          browseChild: SafeArea(
            bottom: false,
            child: Column(
              children: [
              // Selection Mode Action Bar OR Standard Header Row
              if (_selecting)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.accent.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Cancel selection',
                        icon: Icon(Icons.close_rounded, color: p.textPrimary, size: 21),
                        onPressed: _clearSelection,
                      ),
                      Expanded(
                        child: Text(
                          '${_selectedIds.length} selected',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _selectAllInMonth(monthTxns),
                        child: Text(
                          allInMonthSelected ? 'Deselect' : 'Select All',
                          style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete selected',
                        icon: Icon(Icons.delete_rounded, color: p.expense, size: 22),
                        onPressed: () => _deleteSelected(monthTxns),
                      ),
                    ],
                  ),
                )
              else
              // Header Row: Month Switcher + Filter + Privacy + Settings
            LedgrGlassHeaderBar(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        LedgrGlassIconBtn(
                          size: 32,
                          radius: 10,
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Previous month',
                          onTap: () => _jumpMonthBy(-1),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _showMonthPicker(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  monthLabel,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 17.0,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (!expanded)
                                  Text(
                                    '+${ctrl.fmtCompact(totals.income)}  ·  -${ctrl.fmtCompact(totals.expense)}',
                                    style: numericStyle(color: p.textSecondary, size: 10.5, weight: FontWeight.w700),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                else if (ctrl.monthStartMode != MonthStartMode.fixedDay || ctrl.monthStartDay > 1)
                                  Builder(builder: (_) {
                                    final (ws, we) = ctrl.activeWindow;
                                    final endInc = we.subtract(const Duration(days: 1));
                                    return Text(
                                      '${DateFormat('d MMM').format(ws)} – ${DateFormat('d MMM').format(endInc)}',
                                      style: TextStyle(color: p.textTertiary, fontSize: 9.8, fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    );
                                  }),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        LedgrGlassIconBtn(
                          size: 32,
                          radius: 10,
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Next month',
                          onTap: () => _jumpMonthBy(1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Filter Button
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      LedgrGlassIconBtn(
                        size: 34,
                        radius: 11,
                        icon: Icons.tune_rounded,
                        active: hasFilter,
                        iconColor: hasFilter ? null : p.textSecondary,
                        tooltip: 'Filter transactions',
                        onTap: () async {
                          final next = await showTxFilterSheet(
                            context,
                            ctrl: ctrl,
                            initial: filter,
                            includeKeyword: true,
                          );
                          if (next != null) ctrl.setActiveListFilter(next);
                        },
                      ),
                      if (hasFilter)
                        Positioned(
                          right: 3,
                          top: 3,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 5),
                  // Privacy Eye
                  LedgrGlassIconBtn(
                    size: 34,
                    radius: 11,
                    icon: ctrl.hideBalances ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    iconColor: p.textSecondary,
                    tooltip: ctrl.hideBalances ? 'Show balances' : 'Hide balances',
                    onTap: () async {
                      final res = await ctrl.toggleHideBalancesWithAuth();
                      if (!res.toggled && res.error != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.error!)),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  LedgrHeaderActions(ctrl: ctrl),
                ],
              ),
            ),

            // Collapsible Summary Card + Last 30 Days Bar Graph (Expanded by Default!)
            // Bespoke visual language per Design System: Classic 3-col, Atelier 3D Bento, Mono Rule Matrix.
            AnimatedSize(
              duration: ledgrReducedMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: p.isAtelier
                          ? Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(p.cardRadius - 2),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              p.incCardStart ?? p.surface,
                                              p.incCardEnd ?? p.surfaceElevated,
                                            ],
                                          ),
                                          border: Border.all(
                                            color: p.income.withValues(alpha: p.isDark ? 0.34 : 0.28),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: p.income.withValues(alpha: p.isDark ? 0.18 : 0.14),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(Icons.south_west_rounded, size: 13, color: p.income),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'INCOME',
                                                  style: microLabel(p.income, size: 9.2, spacing: 1.1),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: AnimatedMoneyText(
                                                value: totals.income,
                                                formatter: (v) => ctrl.fmt(v),
                                                style: numericStyle(
                                                  fontFamily: p.displayFont,
                                                  color: p.textPrimary,
                                                  size: 18,
                                                  weight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(p.cardRadius - 2),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              p.expCardStart ?? p.surface,
                                              p.expCardEnd ?? p.surfaceElevated,
                                            ],
                                          ),
                                          border: Border.all(
                                            color: p.expense.withValues(alpha: p.isDark ? 0.34 : 0.28),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: p.expense.withValues(alpha: p.isDark ? 0.18 : 0.14),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(Icons.north_east_rounded, size: 13, color: p.expense),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'EXPENSE',
                                                  style: microLabel(p.expense, size: 9.2, spacing: 1.1),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: AnimatedMoneyText(
                                                value: totals.expense,
                                                formatter: (v) => ctrl.fmt(v),
                                                style: numericStyle(
                                                  fontFamily: p.displayFont,
                                                  color: p.textPrimary,
                                                  size: 18,
                                                  weight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 9),
                                LedgrCard(
                                  radius: p.cardRadius - 2,
                                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'NET BALANCE',
                                            style: microLabel(p.textTertiary, size: 9.2, spacing: 1.2),
                                          ),
                                          const Spacer(),
                                          AnimatedMoneyText(
                                            value: totals.total,
                                            formatter: (v) => ctrl.fmt(v, showSign: true),
                                            style: numericStyle(
                                              fontFamily: p.displayFont,
                                              color: totals.total >= 0 ? p.income : p.expense,
                                              size: 14.5,
                                              weight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Last30DaysBarChart(
                                        series: ctrl.last30DaysSeries(),
                                        formatter: (v) => ctrl.fmtCompact(v),
                                        height: 54,
                                        showIncome: ctrl.txBarShowIncome,
                                        showExpense: ctrl.txBarShowExpense,
                                        onToggleIncome: ctrl.setTxBarShowIncome,
                                        onToggleExpense: ctrl.setTxBarShowExpense,
                                        onEnlarge: () => showExpandedDailyBarsModal(context, ctrl: ctrl),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : p.isMono
                              ? LedgrCard(
                                  radius: p.cardRadius,
                                  color: p.surface,
                                  borderColor: p.borderStrong,
                                  padding: EdgeInsets.zero,
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'SPENT',
                                                    style: monoLabelStyle(p, size: 9.0, spacing: 1.4),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment: Alignment.centerLeft,
                                                    child: AnimatedMoneyText(
                                                      value: totals.expense,
                                                      formatter: (v) => ctrl.fmt(v),
                                                      style: numericStyle(
                                                        fontFamily: p.displayFont,
                                                        color: p.heroAccent,
                                                        size: 20,
                                                        weight: FontWeight.w800,
                                                        letterSpacing: -0.6,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Container(width: 1, height: 52, color: p.borderStrong),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'IN / NET',
                                                    style: monoLabelStyle(p, size: 9.0, spacing: 1.4),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment: Alignment.centerLeft,
                                                    child: Text(
                                                      ctrl.fmt(totals.income),
                                                      style: numericStyle(
                                                        fontFamily: p.monoFont,
                                                        color: p.textPrimary,
                                                        size: 12.2,
                                                        weight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment: Alignment.centerLeft,
                                                    child: Text(
                                                      'NET ${ctrl.fmt(totals.total, showSign: true)}',
                                                      style: numericStyle(
                                                        fontFamily: p.monoFont,
                                                        color: p.textSecondary,
                                                        size: 10.6,
                                                        weight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Divider(height: 1, color: p.borderStrong),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                                        child: Last30DaysBarChart(
                                          series: ctrl.last30DaysSeries(),
                                          formatter: (v) => ctrl.fmtCompact(v),
                                          height: 50,
                                          showIncome: ctrl.txBarShowIncome,
                                          showExpense: ctrl.txBarShowExpense,
                                          onToggleIncome: ctrl.setTxBarShowIncome,
                                          onToggleExpense: ctrl.setTxBarShowExpense,
                                          onEnlarge: () => showExpandedDailyBarsModal(context, ctrl: ctrl),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : LedgrCard(
                                  radius: 20,
                                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: p.isOled
                                        ? const [Color(0xFF0E0E14), Color(0xFF060609)]
                                        : (p.isDark
                                            ? const [Color(0xFF171722), Color(0xFF101017)]
                                            : const [Color(0xFFFFFFFF), Color(0xFFF3F4FA)]),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          _SummaryMetric(
                                            label: 'INCOME',
                                            value: totals.income,
                                            color: p.income,
                                            formatter: (v) => ctrl.fmt(v),
                                          ),
                                          Container(width: 1, height: 32, color: p.border),
                                          _SummaryMetric(
                                            label: 'EXPENSE',
                                            value: totals.expense,
                                            color: p.expense,
                                            formatter: (v) => ctrl.fmt(v),
                                          ),
                                          Container(width: 1, height: 32, color: p.border),
                                          _SummaryMetric(
                                            label: 'BALANCE',
                                            value: totals.total,
                                            color: totals.total >= 0 ? p.textPrimary : p.expense,
                                            formatter: (v) => ctrl.fmt(v, showSign: true),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Divider(height: 1, color: p.border),
                                      const SizedBox(height: 8),
                                      Last30DaysBarChart(
                                        series: ctrl.last30DaysSeries(),
                                        formatter: (v) => ctrl.fmtCompact(v),
                                        height: 54,
                                        showIncome: ctrl.txBarShowIncome,
                                        showExpense: ctrl.txBarShowExpense,
                                        onToggleIncome: ctrl.setTxBarShowIncome,
                                        onToggleExpense: ctrl.setTxBarShowExpense,
                                        onEnlarge: () => showExpandedDailyBarsModal(context, ctrl: ctrl),
                                      ),
                                    ],
                                  ),
                                ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Collapse / Expand Handle Bar
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                ctrl.setTxHeaderExpanded(!expanded);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: p.textTertiary,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      expanded ? 'Hide overview' : 'Show overview & 30d bars',
                      style: TextStyle(color: p.textTertiary, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),

            // Sub-View Mode Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SlidingSegmentedPill<_TxViewMode>(
                values: _TxViewMode.values,
                labels: const ['Daily', 'Calendar', 'Monthly', 'Total', 'Notes'],
                selected: _mode,
                height: 36,
                fontSize: 11.2,
                onChanged: _setMode,
              ),
            ),

            // Bookmarked Templates Strip
            // (tapping a template opens the prefilled edit sheet instead of committing directly;
            // Starred filtering lives in the Filters sheet.)
            if (ctrl.bookmarks.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (int bi = 0; bi < ctrl.bookmarks.length; bi++) ...[
                      if (bi > 0) const SizedBox(width: 7),
                      Builder(builder: (_) {
                        final bm = ctrl.bookmarks[bi];
                        final cat = bm.categoryId != null ? ctrl.categoryMap[bm.categoryId!] : null;
                        return BouncyTap(
                          onTap: () {
                            final prefill = Txn(
                              id: 'template_${bm.id}',
                              type: bm.type,
                              amount: bm.amount,
                              accountId: bm.accountId,
                              toAccountId: bm.toAccountId,
                              categoryId: bm.categoryId,
                              subcategory: bm.subcategory,
                              date: DateTime.now(),
                              note: bm.note.isEmpty ? bm.label : bm.note,
                            );
                            showAddTxSheet(context, ctrl: ctrl, prefillTemplate: prefill);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 18),
                              border: Border.all(color: p.isMono ? p.borderStrong : p.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bookmark_rounded,
                                  size: 12.5,
                                  color: p.isMono ? p.accent : (cat?.color ?? p.accent),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${bm.label} · ${ctrl.fmtCompact(bm.amount)}',
                                  style: TextStyle(
                                    fontFamily: p.monoFont,
                                    color: p.textPrimary,
                                    fontSize: p.monoFont != null ? 10.2 : 11.2,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),

            // Active Filter Chips Strip
            if (hasFilter)
              SizedBox(
                height: 38,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  scrollDirection: Axis.horizontal,
                  children: [
                    ActionChip(
                      label: Text('Clear (${filter.activeCount})', style: TextStyle(color: p.expense, fontSize: 11, fontWeight: FontWeight.w700)),
                      backgroundColor: p.expense.withValues(alpha: 0.12),
                      side: BorderSide(color: p.expense.withValues(alpha: 0.4)),
                      onPressed: () => ctrl.setActiveListFilter(const TxFilter()),
                    ),
                    if (filter.starredOnly) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, '★ Starred'),
                    ],
                    if (filter.type != null) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, filter.type!.name.toUpperCase()),
                    ],
                    if (filter.accountId != null) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, ctrl.accountMap[filter.accountId!]?.name ?? 'Account'),
                    ],
                    if (filter.categoryId != null) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, ctrl.categoryMap[filter.categoryId!]?.name ?? 'Category'),
                    ],
                    if (filter.subcategory != null) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, filter.subcategory!),
                    ],
                    if (filter.query.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _activeChip(p, '"${filter.query}"'),
                    ],
                    for (final tg in filter.tags) ...[
                      const SizedBox(width: 6),
                      InputChip(
                        label: Text('#$tg', style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                        backgroundColor: p.accent.withValues(alpha: 0.14),
                        side: BorderSide(color: p.accent.withValues(alpha: 0.38)),
                        deleteIconColor: p.accent,
                        visualDensity: VisualDensity.compact,
                        onDeleted: () {
                          final nextTags = filter.tags.where((x) => x.toLowerCase() != tg.toLowerCase()).toList();
                          ctrl.setActiveListFilter(filter.copyWith(tags: nextTags));
                        },
                      ),
                    ],
                  ],
                ),
              ),

            const SizedBox(height: 6),

            // Real Seamless Finger-Following Month PageView!
            // (Budget alerts are now rendered INSIDE _DailyListView so they scroll cleanly with entries.)
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                physics: swipeMonth && !_selecting ? const PageScrollPhysics() : const NeverScrollableScrollPhysics(),
                onPageChanged: (page) {
                  final nextMonth = _monthForPage(page);
                  ctrl.setSelectedMonth(nextMonth);
                  setState(() => _highlightedMonthlyIdx = nextMonth.month - 1);
                },
                itemBuilder: (context, page) {
                  final pageMonth = _monthForPage(page);
                  final (ws, we) = ctrl.cycleWindow(pageMonth.year, pageMonth.month);
                  final pageRaw = ctrl.transactionsInRange(ws, we);
                  final pageTxns = hasFilter ? ctrl.applyFilter(filter, source: pageRaw) : pageRaw;
                  final pageNotes = ctrl.quickNotes
                      .where((n) => !n.createdAt.isBefore(ws) && n.createdAt.isBefore(we))
                      .toList();

                  return switch (_mode) {
                    _TxViewMode.daily => _DailyListView(
                        ctrl: ctrl,
                        txns: pageTxns,
                        monthNotes: pageNotes,
                        onOpenNote: (n) => _showNoteSheet(context, n),
                        selectedIds: _selectedIds,
                        onToggleSelect: _toggleSelect,
                      ),
                    _TxViewMode.calendar => _CalendarView(
                        ctrl: ctrl,
                        month: pageMonth,
                        txns: pageTxns,
                        monthNotes: pageNotes,
                        selectedDay: _selectedCalDay,
                        onSelectDay: (d) => setState(() => _selectedCalDay = d),
                        onOpenNote: (n) => _showNoteSheet(context, n),
                        selectedIds: _selectedIds,
                        onToggleSelect: _toggleSelect,
                      ),
                    _TxViewMode.monthly => _MonthlyOverview(
                        ctrl: ctrl,
                        year: pageMonth.year,
                        highlightedMonthIndex: _highlightedMonthlyIdx,
                        onHighlightMonth: (idx) => setState(() => _highlightedMonthlyIdx = idx),
                        onOpenMonthInDaily: (m) {
                          ctrl.setSelectedMonth(m);
                          _setMode(_TxViewMode.daily);
                        },
                      ),
                    _TxViewMode.total => _SummaryTotalView(
                        ctrl: ctrl,
                        txns: pageTxns,
                      ),
                    _TxViewMode.notes => _NotesView(
                        ctrl: ctrl,
                        txns: pageTxns,
                        onOpenNote: (n) => _showNoteSheet(context, n),
                        selectedIds: _selectedIds,
                        onToggleSelect: _toggleSelect,
                      ),
                  };
                },
              ),
            ),
          ],
        ),
      ),
      ),
    ),
    );
  }

  Widget _activeChip(LedgrPalette p, String label) {
    return Chip(
      label: Text(label, style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
      backgroundColor: p.accent.withValues(alpha: 0.14),
      side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
      visualDensity: VisualDensity.compact,
    );
  }

  void _showMonthPicker(BuildContext context) {
    final p = context.p;
    final now = DateTime.now();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('JUMP TO MONTH', style: microLabel(p.textSecondary)),
                  TextButton(
                    onPressed: () {
                      widget.ctrl.setSelectedMonth(now);
                      Navigator.pop(context);
                    },
                    child: Text('This Month', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.0,
                ),
                itemCount: 12,
                itemBuilder: (_, i) {
                  final m = DateTime(widget.ctrl.selectedMonth.year, i + 1);
                  final active = m.month == widget.ctrl.selectedMonth.month;
                  return BouncyTap(
                    onTap: () {
                      widget.ctrl.setSelectedMonth(m);
                      setState(() => _highlightedMonthlyIdx = i);
                      Navigator.pop(context);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: active ? p.accent : p.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: active ? p.accent : p.border),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        DateFormat('MMM').format(m),
                        style: TextStyle(
                          color: active ? Colors.white : p.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNoteSheet(BuildContext context, QuickNote? existing) {
    final p = context.p;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.body ?? '');
    bool pinned = existing?.isPinned ?? false;
    DateTime noteDate = existing?.createdAt ?? DateTime.now();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(existing != null ? 'NOTE DETAILS' : 'NEW NOTE', style: microLabel(p.textSecondary)),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: noteDate,
                            firstDate: DateTime(2015),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setS(() => noteDate = DateTime(d.year, d.month, d.day, noteDate.hour, noteDate.minute));
                        },
                        icon: Icon(Icons.calendar_today_rounded, size: 14, color: p.accent),
                        label: Text(DateFormat('dd MMM').format(noteDate), style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      IconButton(
                        icon: Icon(
                          pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                          color: pinned ? p.warning : p.textSecondary,
                        ),
                        onPressed: () => setS(() => pinned = !pinned),
                      ),
                      if (existing != null)
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                          onPressed: () async {
                            final ok = await confirmDelete(
                              ctx,
                              title: 'Delete note?',
                              message: 'Remove "${existing.title}"? You can undo this for 30 seconds.',
                            );
                            if (!ok) return;
                            await widget.ctrl.deleteQuickNote(existing.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                ],
              ),
              TextField(
                controller: titleCtrl,
                style: TextStyle(color: p.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w700),
                decoration: InputDecoration(hintText: 'Title', hintStyle: TextStyle(color: p.textTertiary), border: InputBorder.none),
              ),
              TextField(
                controller: bodyCtrl,
                maxLines: 6,
                style: TextStyle(color: p.textSecondary, fontSize: 14, height: 1.45),
                decoration: InputDecoration(hintText: 'Write split details, checklist, or reminder...', hintStyle: TextStyle(color: p.textTertiary), border: InputBorder.none),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty && bodyCtrl.text.trim().isEmpty) return;
                    await widget.ctrl.saveQuickNote(QuickNote(
                      id: existing?.id ?? generateId('note'),
                      title: titleCtrl.text.trim().isEmpty ? 'Note' : titleCtrl.text.trim(),
                      body: bodyCtrl.text.trim(),
                      createdAt: noteDate,
                      isPinned: pinned,
                    ));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Note', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.color,
    required this.formatter,
  });

  final String label;
  final double value;
  final Color color;
  final String Function(double) formatter;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Expanded(
      child: Column(
        children: [
          Text(label, style: microLabel(p.textTertiary, size: 8.8, spacing: 1.1)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedMoneyText(
                value: value,
                formatter: formatter,
                style: numericStyle(color: color, size: 14.5, weight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetAlertsBanner extends StatefulWidget {
  const _BudgetAlertsBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_BudgetAlertsBanner> createState() => _BudgetAlertsBannerState();
}

class _BudgetAlertsBannerState extends State<_BudgetAlertsBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final alerts = ctrl.triggeredBudgetAlerts();
    if (alerts.isEmpty) return const SizedBox.shrink();

    final exceededCount = alerts.where((a) => a.isExceeded).length;
    final warningCount = alerts.length - exceededCount;
    final hasExceeded = exceededCount > 0;
    final accent = hasExceeded ? p.expense : p.warning;

    final summaryParts = <String>[
      if (exceededCount > 0) '$exceededCount Exceeded',
      if (warningCount > 0) '$warningCount Near Limit',
    ];
    final summaryTitle = summaryParts.join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
              accent.withValues(alpha: p.isDark ? 0.08 : 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                if (alerts.length == 1) {
                  showBudgetEditorSheet(context, ctrl: ctrl, existing: alerts.first.budget);
                } else {
                  setState(() => _expanded = !_expanded);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        hasExceeded ? Icons.warning_amber_rounded : Icons.notifications_active_rounded,
                        color: accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'BUDGET ALERTS (${alerts.length})',
                            style: microLabel(accent, size: 8.6, spacing: 1.1),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            summaryTitle,
                            style: numericStyle(
                              color: p.textPrimary,
                              size: 14.5,
                              weight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? '${alerts.first.label} · ${(alerts.first.pct * 100).round()}% (${ctrl.fmt(alerts.first.spent)} / ${ctrl.fmt(alerts.first.budget.limitAmount)})'
                                : alerts.map((a) => '${a.label} ${(a.pct * 100).round()}%').join(', '),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (alerts.length > 1)
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.keyboard_arrow_down_rounded, color: accent, size: 22),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: accent, size: 20),
                  ],
                ),
              ),
            ),
            if (alerts.length > 1)
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: !_expanded
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Column(
                          children: [
                            Divider(height: 1, color: accent.withValues(alpha: 0.25)),
                            const SizedBox(height: 8),
                            for (var i = 0; i < alerts.length; i++) ...[
                              Builder(builder: (_) {
                                final a = alerts[i];
                                final col = a.isExceeded ? p.expense : p.warning;
                                final pctText = '${(a.pct * 100).round()}%';
                                return InkWell(
                                  borderRadius: BorderRadius.circular(11),
                                  onTap: () => showBudgetEditorSheet(context, ctrl: ctrl, existing: a.budget),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                a.label,
                                                style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              a.isExceeded ? '+${ctrl.fmt(a.overAmount)}' : 'Near limit',
                                              style: TextStyle(color: col, fontSize: 10.6, fontWeight: FontWeight.w700),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(pctText, style: numericStyle(color: col, size: 12.5, weight: FontWeight.w900)),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(3),
                                          child: LinearProgressIndicator(
                                            value: a.pct.clamp(0.0, 1.0),
                                            minHeight: 4.5,
                                            backgroundColor: p.surfaceElevated,
                                            valueColor: AlwaysStoppedAnimation(col),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${ctrl.fmt(a.spent)} of ${ctrl.fmt(a.budget.limitAmount)}',
                                          style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                              if (i != alerts.length - 1) Divider(height: 1, color: p.border),
                            ],
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LowBalanceAlertsBanner extends StatefulWidget {
  const _LowBalanceAlertsBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_LowBalanceAlertsBanner> createState() => _LowBalanceAlertsBannerState();
}

class _LowBalanceAlertsBannerState extends State<_LowBalanceAlertsBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final alerts = ctrl.lowBalanceAlerts();
    if (alerts.isEmpty) return const SizedBox.shrink();

    final accent = p.warning;
    final totalShortfall = alerts.fold<double>(0, (s, a) => s + a.shortfall);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.17 : 0.11),
              accent.withValues(alpha: p.isDark ? 0.07 : 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                if (alerts.length == 1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: alerts.first.account.id),
                    ),
                  );
                } else {
                  setState(() => _expanded = !_expanded);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.account_balance_rounded, color: accent, size: 19),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alerts.length == 1
                                ? 'MIN BALANCE ALERT'
                                : 'MIN BALANCE ALERTS (${alerts.length})',
                            style: microLabel(accent, size: 8.6, spacing: 1.1),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? alerts.first.account.name
                                : 'Need ${ctrl.fmt(totalShortfall)} across ${alerts.length} accounts',
                            style: numericStyle(
                              color: p.textPrimary,
                              size: 14,
                              weight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? 'Bal ${ctrl.fmt(alerts.first.account.balance)} · Add ${ctrl.fmt(alerts.first.shortfall)} to reach ${ctrl.fmt(alerts.first.minBalance)}'
                                : alerts.map((a) => '${a.account.name} (-${ctrl.fmt(a.shortfall)})').join(', '),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (alerts.length > 1)
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.keyboard_arrow_down_rounded, color: accent, size: 22),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: accent, size: 20),
                  ],
                ),
              ),
            ),
            if (alerts.length > 1)
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: !_expanded
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Column(
                          children: [
                            Divider(height: 1, color: accent.withValues(alpha: 0.25)),
                            const SizedBox(height: 8),
                            for (var i = 0; i < alerts.length; i++) ...[
                              Builder(builder: (_) {
                                final a = alerts[i];
                                final pct = (a.minBalance > 0 ? a.account.balance / a.minBalance : 0.0).clamp(0.0, 1.0);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(11),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.account.id),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                a.account.name,
                                                style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              'Add ${ctrl.fmt(a.shortfall)}',
                                              style: TextStyle(color: accent, fontSize: 10.8, fontWeight: FontWeight.w800),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(3),
                                          child: LinearProgressIndicator(
                                            value: pct,
                                            minHeight: 4.5,
                                            backgroundColor: p.surfaceElevated,
                                            valueColor: AlwaysStoppedAnimation(accent),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Current ${ctrl.fmt(a.account.balance)} · Required ${ctrl.fmt(a.minBalance)}',
                                          style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                              if (i != alerts.length - 1) Divider(height: 1, color: p.border),
                            ],
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UrgentCardAlertsBanner extends StatefulWidget {
  const _UrgentCardAlertsBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_UrgentCardAlertsBanner> createState() => _UrgentCardAlertsBannerState();
}

class _UrgentCardAlertsBannerState extends State<_UrgentCardAlertsBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final alerts = ctrl.urgentCardAlerts(maxDaysLeft: 5);
    if (alerts.isEmpty) return const SizedBox.shrink();

    final hasOverdue = alerts.any((a) => a.isOverdue);
    final accent = hasOverdue ? p.expense : const Color(0xFFFF6B4A);
    final totalBilled = alerts.fold<double>(0, (s, a) => s + a.billed);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.19 : 0.12),
              accent.withValues(alpha: p.isDark ? 0.08 : 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                if (alerts.length == 1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: alerts.first.card.id),
                    ),
                  );
                } else {
                  setState(() => _expanded = !_expanded);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.credit_card_rounded, color: accent, size: 19),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasOverdue
                                ? 'CARD BILL OVERDUE (${alerts.length})'
                                : 'URGENT CARD DUE (${alerts.length})',
                            style: microLabel(accent, size: 8.6, spacing: 1.1),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? '${alerts.first.card.name} · ${alerts.first.statusText}'
                                : '${ctrl.fmt(totalBilled)} due across ${alerts.length} cards',
                            style: numericStyle(
                              color: p.textPrimary,
                              size: 14,
                              weight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? 'Billed ${ctrl.fmt(alerts.first.billed)} · Due ${DateFormat('d MMM').format(alerts.first.statementDue)} · Pay urgently'
                                : alerts.map((a) => '${a.card.name} (${a.statusText})').join(', '),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (alerts.length > 1)
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.keyboard_arrow_down_rounded, color: accent, size: 22),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: accent, size: 20),
                  ],
                ),
              ),
            ),
            if (alerts.length > 1)
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: !_expanded
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Column(
                          children: [
                            Divider(height: 1, color: accent.withValues(alpha: 0.25)),
                            const SizedBox(height: 8),
                            for (var i = 0; i < alerts.length; i++) ...[
                              Builder(builder: (_) {
                                final a = alerts[i];
                                final col = a.isOverdue ? p.expense : const Color(0xFFFF6B4A);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(11),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.card.id),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                a.card.name,
                                                style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                'Due ${DateFormat('d MMM').format(a.statementDue)}',
                                                style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              ctrl.fmt(a.billed),
                                              style: numericStyle(color: p.textPrimary, size: 12.5, weight: FontWeight.w800),
                                            ),
                                            Text(
                                              a.statusText,
                                              style: TextStyle(color: col, fontSize: 10.4, fontWeight: FontWeight.w800),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                              if (i != alerts.length - 1) Divider(height: 1, color: p.border),
                            ],
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UrgentLoanAlertsBanner extends StatefulWidget {
  const _UrgentLoanAlertsBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_UrgentLoanAlertsBanner> createState() => _UrgentLoanAlertsBannerState();
}

class _UrgentLoanAlertsBannerState extends State<_UrgentLoanAlertsBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final alerts = ctrl.urgentLoanAlerts();
    if (alerts.isEmpty) return const SizedBox.shrink();

    final hasOverdue = alerts.any((a) => a.isOverdue);
    final accent = hasOverdue ? p.expense : p.transfer;
    final totalEmi = alerts.fold<double>(0, (s, a) => s + a.emiAmount);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.18 : 0.11),
              accent.withValues(alpha: p.isDark ? 0.07 : 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                if (alerts.length == 1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: alerts.first.loan.id),
                    ),
                  );
                } else {
                  setState(() => _expanded = !_expanded);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.account_balance_rounded, color: accent, size: 19),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasOverdue
                                ? 'LOAN EMI OVERDUE (${alerts.length})'
                                : 'UPCOMING LOAN EMI (${alerts.length})',
                            style: microLabel(accent, size: 8.6, spacing: 1.1),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? '${alerts.first.loan.name} · ${alerts.first.statusText}'
                                : '${ctrl.fmt(totalEmi)} due across ${alerts.length} loans',
                            style: numericStyle(
                              color: p.textPrimary,
                              size: 14,
                              weight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            alerts.length == 1
                                ? 'EMI ${ctrl.fmt(alerts.first.emiAmount)} · Due ${DateFormat('d MMM').format(alerts.first.dueDate)}'
                                : alerts.map((a) => '${a.loan.name} (${a.statusText})').join(', '),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (alerts.length > 1)
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.keyboard_arrow_down_rounded, color: accent, size: 22),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: accent, size: 20),
                  ],
                ),
              ),
            ),
            if (alerts.length > 1)
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: !_expanded
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Column(
                          children: [
                            Divider(height: 1, color: accent.withValues(alpha: 0.25)),
                            const SizedBox(height: 8),
                            for (var i = 0; i < alerts.length; i++) ...[
                              Builder(builder: (_) {
                                final a = alerts[i];
                                final col = a.isOverdue ? p.expense : p.transfer;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(11),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.loan.id),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                a.loan.name,
                                                style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                'Due ${DateFormat('d MMM').format(a.dueDate)}',
                                                style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              ctrl.fmt(a.emiAmount),
                                              style: numericStyle(color: p.textPrimary, size: 12.5, weight: FontWeight.w800),
                                            ),
                                            Text(
                                              a.statusText,
                                              style: TextStyle(color: col, fontSize: 10.4, fontWeight: FontWeight.w800),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                              if (i != alerts.length - 1) Divider(height: 1, color: p.border),
                            ],
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OngoingPurchaseEmisBanner extends StatefulWidget {
  const _OngoingPurchaseEmisBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_OngoingPurchaseEmisBanner> createState() => _OngoingPurchaseEmisBannerState();
}

class _OngoingPurchaseEmisBannerState extends State<_OngoingPurchaseEmisBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final emis = ctrl.allOngoingPurchaseEmis();
    if (emis.isEmpty) return const SizedBox.shrink();

    final accent = p.accent;
    final totalGrand = emis.fold<double>(0, (s, e) => s + e.breakdown.grandTotal);
    final totalLeft = emis.fold<double>(0, (s, e) => s + e.status.totalPayableLeft);
    final totalPaid = (totalGrand - totalLeft).clamp(0.0, totalGrand);
    final overallPct = totalGrand > 0 ? (totalPaid / totalGrand).clamp(0.0, 1.0) : 0.0;
    final maxMonthsLeft = emis.fold<int>(0, (m, e) => e.status.monthsLeft > m ? e.status.monthsLeft : m);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.17 : 0.10),
              accent.withValues(alpha: p.isDark ? 0.06 : 0.03),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.42), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                if (emis.length == 1) {
                  final e = emis.first;
                  showPurchaseEmiDetailSheet(
                    context,
                    ctrl: ctrl,
                    account: e.account,
                    plan: e.plan,
                    breakdown: e.breakdown,
                    status: e.status,
                  );
                } else {
                  setState(() => _expanded = !_expanded);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(Icons.credit_score_rounded, color: accent, size: 19),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                emis.length == 1
                                    ? 'ONGOING EMI · ${emis.first.account.name.toUpperCase()}'
                                    : 'ONGOING EMIS (${emis.length})',
                                style: microLabel(accent, size: 8.6, spacing: 1.0),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                emis.length == 1
                                    ? '${emis.first.plan.title} · ${ctrl.fmt(totalLeft)} left'
                                    : '${ctrl.fmt(totalLeft)} left across ${emis.length} EMIs',
                                style: numericStyle(
                                  color: p.textPrimary,
                                  size: 13.8,
                                  weight: FontWeight.w900,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                '${(overallPct * 100).toStringAsFixed(0)}% paid · up to ${maxMonthsLeft}m left',
                                style: TextStyle(color: p.textSecondary, fontSize: 11.0, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        if (emis.length > 1)
                          AnimatedRotation(
                            turns: _expanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary, size: 22),
                          )
                        else
                          Icon(Icons.chevron_right_rounded, color: p.textSecondary, size: 20),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: overallPct,
                        minHeight: 5,
                        backgroundColor: p.bg.withValues(alpha: 0.45),
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (emis.length > 1)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: !_expanded
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Column(
                          children: [
                            Divider(height: 1, color: accent.withValues(alpha: 0.25)),
                            const SizedBox(height: 6),
                            for (var i = 0; i < emis.length; i++) ...[
                              Builder(builder: (_) {
                                final e = emis[i];
                                return InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => showPurchaseEmiDetailSheet(
                                    context,
                                    ctrl: ctrl,
                                    account: e.account,
                                    plan: e.plan,
                                    breakdown: e.breakdown,
                                    status: e.status,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    e.plan.title,
                                                    style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w800),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                  Text(
                                                    '${e.account.name} · ${e.status.monthsLeft}/${e.plan.tenureMonths} left'
                                                    '${e.status.nextEmiDate != null ? ' · Next ${DateFormat('d MMM').format(e.status.nextEmiDate!)}' : ''}',
                                                    style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              ctrl.fmt(e.status.totalPayableLeft),
                                              style: numericStyle(color: accent, size: 12.2, weight: FontWeight.w800),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(3),
                                          child: LinearProgressIndicator(
                                            value: e.status.progressPct,
                                            minHeight: 4,
                                            backgroundColor: p.bg.withValues(alpha: 0.4),
                                            valueColor: AlwaysStoppedAnimation(p.income),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                              if (i != emis.length - 1) Divider(height: 1, color: p.border),
                            ],
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InsufficientSipBalanceBanner extends StatefulWidget {
  const _InsufficientSipBalanceBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_InsufficientSipBalanceBanner> createState() => _InsufficientSipBalanceBannerState();
}

class _InsufficientSipBalanceBannerState extends State<_InsufficientSipBalanceBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final alerts = ctrl.insufficientSipBalanceAlerts();
    if (alerts.isEmpty) return const SizedBox.shrink();

    final accent = p.expense;
    final totalShortfall = alerts.fold<double>(0, (s, a) => s + a.shortfall);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.18 : 0.11),
              accent.withValues(alpha: p.isDark ? 0.06 : 0.03),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _expanded = !_expanded);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.savings_outlined, color: accent, size: 19),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alerts.length == 1
                                ? 'Low Balance for SIP · ${alerts.first.sourceAccount.name}'
                                : '${alerts.length} Accounts Short for SIPs',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            alerts.length == 1
                                ? 'Need ${ctrl.fmt(alerts.first.requiredAmount)} · Bal ${ctrl.fmt(alerts.first.currentBalance)} · Short ${ctrl.fmt(alerts.first.shortfall)}'
                                : 'Total shortfall ${ctrl.fmt(totalShortfall)} for remaining SIPs this month',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: accent, fontSize: 11.2, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: p.textTertiary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              Divider(height: 1, color: accent.withValues(alpha: 0.22)),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 8, 13, 10),
                child: Column(
                  children: [
                    for (final a in alerts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.sourceAccount.id),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        a.sourceAccount.name,
                                        style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    Text(
                                      'Short ${ctrl.fmt(a.shortfall)}',
                                      style: TextStyle(color: accent, fontSize: 11.5, fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Required ${ctrl.fmt(a.requiredAmount)} · Available ${ctrl.fmt(a.currentBalance)}',
                                  style: TextStyle(color: p.textSecondary, fontSize: 10.8),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  a.sips
                                      .map((s) => '${s.title} → ${s.fundName} (${ctrl.fmt(s.amount)} on ${DateFormat('d MMM').format(s.dueDate)})')
                                      .join(' · '),
                                  style: TextStyle(color: p.textTertiary, fontSize: 10.3),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UpcomingSipsBanner extends StatefulWidget {
  const _UpcomingSipsBanner({required this.ctrl});
  final AppController ctrl;

  @override
  State<_UpcomingSipsBanner> createState() => _UpcomingSipsBannerState();
}

class _UpcomingSipsBannerState extends State<_UpcomingSipsBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final sips = ctrl.upcomingSipsThisMonth();
    if (sips.isEmpty) return const SizedBox.shrink();

    final accent = p.income;
    final totalAmt = sips.fold<double>(0, (s, x) => s + x.amount);
    final uniqueFunds = sips.map((s) => s.fundAccount.id).toSet().length;
    final nextDue = sips.first.dueDate;
    final lastDue = sips.last.dueDate;
    final dateRangeText = sips.length == 1
        ? DateFormat('d MMM').format(nextDue)
        : (nextDue.month == lastDue.month && nextDue.year == lastDue.year
            ? '${DateFormat('d').format(nextDue)}–${DateFormat('d MMM').format(lastDue)}'
            : '${DateFormat('d MMM').format(nextDue)}–${DateFormat('d MMM').format(lastDue)}');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: p.isDark ? 0.16 : 0.10),
              accent.withValues(alpha: p.isDark ? 0.05 : 0.03),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.38), width: 1.1),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _expanded = !_expanded);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.trending_up_rounded, color: accent, size: 19),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sips.length == 1
                                ? '1 Upcoming SIP This Month'
                                : '${sips.length} Upcoming SIPs · $uniqueFunds ${uniqueFunds == 1 ? 'fund' : 'funds'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${ctrl.fmt(totalAmt)} total · $dateRangeText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textSecondary, fontSize: 11.2, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: p.textTertiary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              Divider(height: 1, color: accent.withValues(alpha: 0.22)),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 8, 13, 10),
                child: Column(
                  children: [
                    for (int i = 0; i < sips.length; i++) ...[
                      Builder(builder: (_) {
                        final s = sips[i];
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: s.fundAccount.id),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    DateFormat('d').format(s.dueDate),
                                    style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.plan.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '${s.sourceAccount.name} → ${s.fundAccount.name} · ${DateFormat('d MMM').format(s.dueDate)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  ctrl.fmt(s.amount),
                                  style: TextStyle(color: accent, fontSize: 12.2, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      if (i != sips.length - 1) Divider(height: 1, color: p.border),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DailyListView extends StatelessWidget {
  const _DailyListView({
    required this.ctrl,
    required this.txns,
    required this.monthNotes,
    required this.onOpenNote,
    required this.selectedIds,
    required this.onToggleSelect,
  });

  final AppController ctrl;
  final List<Txn> txns;
  final List<QuickNote> monthNotes;
  final ValueChanged<QuickNote?> onOpenNote;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final allowRowSwipe = ctrl.swipeMode == SwipeMode.rowActions;
    final selecting = selectedIds.isNotEmpty;

    // Group BOTH transactions AND notes by yyyy-MM-dd so notes appear INLINE on their date!
    final groupedTxns = <String, List<Txn>>{};
    final groupedNotes = <String, List<QuickNote>>{};
    final allKeys = <String>{};

    for (final tx in txns) {
      final k = _dayKey(tx.date);
      groupedTxns.putIfAbsent(k, () => []).add(tx);
      allKeys.add(k);
    }
    for (final n in monthNotes) {
      final k = _dayKey(n.createdAt);
      groupedNotes.putIfAbsent(k, () => []).add(n);
      allKeys.add(k);
    }

    if (allKeys.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 128),
        children: [
          if (ctrl.showBannerBudgetAlerts) _BudgetAlertsBanner(ctrl: ctrl),
          if (ctrl.showBannerLowBalance) _LowBalanceAlertsBanner(ctrl: ctrl),
          if (ctrl.showBannerInsufficientSip) _InsufficientSipBalanceBanner(ctrl: ctrl),
          if (ctrl.showBannerUrgentCards) _UrgentCardAlertsBanner(ctrl: ctrl),
          if (ctrl.showBannerUpcomingLoan) _UrgentLoanAlertsBanner(ctrl: ctrl),
          if (ctrl.showBannerOngoingEmis) _OngoingPurchaseEmisBanner(ctrl: ctrl),
          if (ctrl.showBannerUpcomingSips) _UpcomingSipsBanner(ctrl: ctrl),
          const SizedBox(height: 48),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.border),
                    ),
                    child: Icon(Icons.receipt_long_rounded, color: p.textTertiary, size: 28),
                  ),
                  const SizedBox(height: 12),
                  Text('No entries this month', style: TextStyle(color: p.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Swipe sideways to switch months or tap + to add.', style: TextStyle(color: p.textSecondary, fontSize: 12.2)),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final keys = allKeys.toList()..sort((a, b) => b.compareTo(a));

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 128),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      itemCount: keys.length + 1,
      itemBuilder: (context, rawIdx) {
        if (rawIdx == 0) {
          return RepaintBoundary(
            child: Column(
              children: [
                if (ctrl.showBannerBudgetAlerts) _BudgetAlertsBanner(ctrl: ctrl),
                if (ctrl.showBannerLowBalance) _LowBalanceAlertsBanner(ctrl: ctrl),
                if (ctrl.showBannerInsufficientSip) _InsufficientSipBalanceBanner(ctrl: ctrl),
                if (ctrl.showBannerUrgentCards) _UrgentCardAlertsBanner(ctrl: ctrl),
                if (ctrl.showBannerUpcomingLoan) _UrgentLoanAlertsBanner(ctrl: ctrl),
                if (ctrl.showBannerOngoingEmis) _OngoingPurchaseEmisBanner(ctrl: ctrl),
                if (ctrl.showBannerUpcomingSips) _UpcomingSipsBanner(ctrl: ctrl),
              ],
            ),
          );
        }
        final idx = rawIdx - 1;
        final k = keys[idx];
        final dayList = groupedTxns[k] ?? const [];
        final dayNotes = groupedNotes[k] ?? const [];
        final date = dayList.isNotEmpty ? dayList.first.date : dayNotes.first.createdAt;
        final totals = ctrl.totalsFor(dayList);

        return RepaintBoundary(
          child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: LedgrCard(
            padding: EdgeInsets.zero,
            radius: p.isClassic ? 20 : p.cardRadius,
            borderColor: p.isMono ? p.borderStrong : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(p.isClassic ? 19 : (p.cardRadius - 1).clamp(2.0, 28.0)),
              child: Column(
                children: [
                  // Distinctly tinted Day Header (always shows BOTH Income & Expense)
                  Container(
                    decoration: BoxDecoration(
                      color: p.isClassic
                          ? (p.isOled
                              ? const Color(0xFF14141C)
                              : (p.isDark ? p.surfaceElevated : const Color(0xFFF0F2FA)))
                          : p.surfaceElevated,
                      border: p.isMono
                          ? Border(bottom: BorderSide(color: p.borderStrong, width: 0.7))
                          : null,
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: isSameDay(date, DateTime.now())
                                ? p.accent.withValues(alpha: 0.22)
                                : p.bg.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 10),
                            border: Border.all(
                              color: isSameDay(date, DateTime.now()) ? p.accent.withValues(alpha: 0.45) : p.border,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _kTxDdFmt.format(date),
                            style: numericStyle(
                              fontFamily: p.displayFont,
                              color: isSameDay(date, DateTime.now()) ? p.accent : p.textPrimary,
                              size: 14.5,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                friendlyDayLabel(date),
                                style: TextStyle(
                                  fontFamily: p.displayFont,
                                  color: p.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _kTxMmmYyyyFmt.format(date),
                                style: TextStyle(
                                  fontFamily: p.monoFont,
                                  color: p.textTertiary,
                                  fontSize: p.monoFont != null ? 9.8 : 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          ctrl.fmt(totals.income, showSign: totals.income != 0),
                          style: numericStyle(
                            color: totals.income != 0 ? p.income : p.income.withValues(alpha: 0.45),
                            size: 11.8,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          totals.expense != 0 ? ctrl.fmt(-totals.expense) : ctrl.fmt(0),
                          style: numericStyle(
                            color: totals.expense != 0 ? p.expense : p.expense.withValues(alpha: 0.45),
                            size: 11.8,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.borderStrong),

                  // Inline Notes for THIS specific date!
                  for (final n in dayNotes)
                    InkWell(
                      onTap: () => onOpenNote(n),
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: n.isPinned ? p.warning.withValues(alpha: 0.1) : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: n.isPinned ? p.warning.withValues(alpha: 0.35) : p.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              n.isPinned ? Icons.push_pin_rounded : Icons.sticky_note_2_outlined,
                              size: 13.5,
                              color: n.isPinned ? p.warning : p.accent,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              n.title,
                              style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            if (n.body.trim().isNotEmpty) ...[
                              Text(' · ', style: TextStyle(color: p.textTertiary, fontSize: 12)),
                              Expanded(
                                child: Text(
                                  n.body.replaceAll('\n', ' '),
                                  style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ] else
                              const Spacer(),
                            Icon(Icons.open_in_full_rounded, size: 12, color: p.textTertiary),
                          ],
                        ),
                      ),
                    ),

                  // Transactions for THIS date
                  for (var i = 0; i < dayList.length; i++) ...[
                    Builder(builder: (_) {
                      final tx = dayList[i];
                      final isSel = selectedIds.contains(tx.id);
                      return TxRow(
                        tx: tx,
                        account: ctrl.accountMap[tx.accountId],
                        toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                        category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                        amountText: ctrl.fmt(tx.amount),
                        enableSwipeActions: allowRowSwipe && !selecting,
                        selectionMode: selecting,
                        isSelected: isSel,
                        onLongPress: () => onToggleSelect(tx.id),
                        onTap: selecting
                            ? () => onToggleSelect(tx.id)
                            : () => showTxReceiptSheet(context, ctrl: ctrl, tx: tx),
                        onDelete: () => ctrl.deleteTransaction(tx),
                        onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                      );
                    }),
                    if (i != dayList.length - 1)
                      Divider(height: 1, indent: 70, endIndent: 16, color: p.border),
                  ],
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
  }
}

class _CalendarView extends StatelessWidget {
  const _CalendarView({
    required this.ctrl,
    required this.month,
    required this.txns,
    required this.monthNotes,
    required this.selectedDay,
    required this.onSelectDay,
    required this.onOpenNote,
    required this.selectedIds,
    required this.onToggleSelect,
  });

  final AppController ctrl;
  final DateTime month;
  final List<Txn> txns;
  final List<QuickNote> monthNotes;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<QuickNote?> onOpenNote;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final selecting = selectedIds.isNotEmpty;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadBlanks = first.weekday % 7;

    final dailyTotals = <int, ({double inc, double exp})>{};
    final noteDays = <int>{};

    for (final t in txns) {
      if (t.date.year == month.year && t.date.month == month.month) {
        final prev = dailyTotals[t.date.day] ?? (inc: 0.0, exp: 0.0);
        if (t.type == TxnType.income) {
          dailyTotals[t.date.day] = (inc: prev.inc + t.amount, exp: prev.exp);
        } else if (t.type == TxnType.expense) {
          dailyTotals[t.date.day] = (inc: prev.inc, exp: prev.exp + t.amount);
        }
      }
    }
    // Dots strictly reflect standalone Notes (NOT transaction memos).
    for (final n in monthNotes) {
      if (n.createdAt.year == month.year && n.createdAt.month == month.month) {
        noteDays.add(n.createdAt.day);
      }
    }

    final selectedTxns = txns.where((t) => isSameDay(t.date, selectedDay)).toList();
    final selectedNotes = monthNotes.where((n) => isSameDay(n.createdAt, selectedDay)).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
      children: [
        LedgrCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT']
                    .map((d) => Expanded(
                          child: Center(
                            child: Text(d, style: microLabel(p.textTertiary, size: 9, spacing: 0.6)),
                          ),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.8,
                ),
                itemCount: leadBlanks + daysInMonth,
                itemBuilder: (_, i) {
                  if (i < leadBlanks) return const SizedBox.shrink();
                  final day = i - leadBlanks + 1;
                  final cellDate = DateTime(month.year, month.month, day);
                  final isSel = isSameDay(cellDate, selectedDay);
                  final isToday = isSameDay(cellDate, todayDate);
                  final isFuture = cellDate.isAfter(todayDate);
                  final tot = dailyTotals[day];
                  final hasNote = noteDays.contains(day);
                  final isNoSpend = !isFuture && (tot == null || tot.exp == 0);

                  final bgColor = isSel
                      ? p.accent.withValues(alpha: 0.22)
                      : (isNoSpend
                          ? p.income.withValues(alpha: p.isDark ? 0.11 : 0.13)
                          : (isToday ? p.surfaceElevated : Colors.transparent));
                  final borderColor = isSel
                      ? p.accent
                      : (isToday
                          ? p.borderStrong
                          : (isNoSpend
                              ? p.income.withValues(alpha: p.isDark ? 0.28 : 0.34)
                              : Colors.transparent));

                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelectDay(cellDate);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$day',
                                style: TextStyle(
                                  color: isSel
                                      ? p.accent
                                      : (isNoSpend ? p.income : p.textPrimary),
                                  fontSize: 11.2,
                                  fontWeight: isSel || isToday || isNoSpend ? FontWeight.w800 : FontWeight.w600,
                                ),
                              ),
                              if (hasNote) ...[
                                const SizedBox(width: 2.5),
                                Container(
                                  width: 4.5,
                                  height: 4.5,
                                  decoration: BoxDecoration(color: p.warning, shape: BoxShape.circle),
                                ),
                              ],
                            ],
                          ),
                          const Spacer(),
                          if (tot != null && tot.inc != 0)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ctrl.fmtCompact(tot.inc),
                                style: TextStyle(color: p.income, fontSize: 8.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          if (tot != null && tot.exp != 0)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ctrl.fmtCompact(tot.exp),
                                style: TextStyle(color: p.expense, fontSize: 8.5, fontWeight: FontWeight.w700),
                              ),
                            )
                          else if (isNoSpend && (tot == null || tot.inc == 0))
                            Icon(Icons.eco_rounded, size: 10, color: p.income.withValues(alpha: 0.7)),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: p.income.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: p.income.withValues(alpha: 0.45)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('No spend', style: TextStyle(color: p.textTertiary, fontSize: 10)),
                  const SizedBox(width: 12),
                  Container(width: 5, height: 5, decoration: BoxDecoration(color: p.warning, shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                  Text('Has note', style: TextStyle(color: p.textTertiary, fontSize: 10)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              DateFormat('dd MMM yyyy · EEEE').format(selectedDay).toUpperCase(),
              style: microLabel(p.textSecondary, size: 10),
            ),
            TextButton.icon(
              onPressed: () => showAddTxSheet(context, ctrl: ctrl, initialDate: selectedDay),
              icon: Icon(Icons.add_rounded, size: 16, color: p.accent),
              label: Text('Add', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ],
        ),
        for (final n in selectedNotes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LedgrCard(
              onTap: () => onOpenNote(n),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.sticky_note_2_outlined, size: 15, color: p.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${n.title}${n.body.isNotEmpty ? " · ${n.body.replaceAll("\n", " ")}" : ""}',
                      style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (selectedTxns.isEmpty && selectedNotes.isEmpty)
          LedgrCard(
            child: Center(
              child: Text('No entries on this day', style: TextStyle(color: p.textSecondary, fontSize: 13)),
            ),
          )
        else if (selectedTxns.isNotEmpty)
          LedgrCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: selectedTxns.map((tx) {
                return TxRow(
                  tx: tx,
                  account: ctrl.accountMap[tx.accountId],
                  toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                  category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                  amountText: ctrl.fmt(tx.amount),
                  enableSwipeActions: ctrl.swipeMode == SwipeMode.rowActions && !selecting,
                  selectionMode: selecting,
                  isSelected: selectedIds.contains(tx.id),
                  onLongPress: () => onToggleSelect(tx.id),
                  onTap: selecting
                      ? () => onToggleSelect(tx.id)
                      : () => showTxReceiptSheet(context, ctrl: ctrl, tx: tx),
                  onDelete: () => ctrl.deleteTransaction(tx),
                  onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _MonthlyOverview extends StatefulWidget {
  const _MonthlyOverview({
    required this.ctrl,
    required this.year,
    required this.highlightedMonthIndex,
    required this.onHighlightMonth,
    required this.onOpenMonthInDaily,
  });

  final AppController ctrl;
  final int year;
  final int highlightedMonthIndex;
  final ValueChanged<int> onHighlightMonth;
  final ValueChanged<DateTime> onOpenMonthInDaily;

  @override
  State<_MonthlyOverview> createState() => _MonthlyOverviewState();
}

class _MonthlyOverviewState extends State<_MonthlyOverview> {
  late int _viewYear;
  bool _showIncome = true;
  bool _showExpense = true;

  @override
  void initState() {
    super.initState();
    _viewYear = widget.year;
  }

  @override
  void didUpdateWidget(covariant _MonthlyOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year) {
      _viewYear = widget.year;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final series = ctrl.monthlySeriesForYear(_viewYear);
    final hiIdx = widget.highlightedMonthIndex.clamp(0, 11);
    final hiItem = series[hiIdx];
    final hiNet = hiItem.income - hiItem.expense;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
      children: [
        LedgrCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _viewYear--);
                    },
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.border),
                      ),
                      child: Icon(Icons.chevron_left_rounded, size: 17, color: p.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('$_viewYear', style: numericStyle(color: p.textPrimary, size: 13.5, weight: FontWeight.w800)),
                  const SizedBox(width: 7),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _viewYear++);
                    },
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.border),
                      ),
                      child: Icon(Icons.chevron_right_rounded, size: 17, color: p.textPrimary),
                    ),
                  ),
                  const Spacer(),
                  _SeriesToggleChip(
                    label: 'In',
                    color: p.income,
                    selected: _showIncome,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showIncome = !_showIncome);
                    },
                  ),
                  const SizedBox(width: 6),
                  _SeriesToggleChip(
                    label: 'Out',
                    color: p.expense,
                    selected: _showExpense,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showExpense = !_showExpense);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Text('${hiItem.label} $_viewYear', style: TextStyle(color: p.accent, fontSize: 12.5, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    if (_showIncome) ...[
                      Text(ctrl.fmtCompact(hiItem.income), style: numericStyle(color: p.income, size: 12)),
                      const SizedBox(width: 10),
                    ],
                    if (_showExpense) ...[
                      Text(ctrl.fmtCompact(hiItem.expense), style: numericStyle(color: p.expense, size: 12)),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      'Net ${ctrl.hideBalances ? '' : (hiNet >= 0 ? '+' : '')}${ctrl.fmtCompact(hiNet)}',
                      style: numericStyle(color: hiNet >= 0 ? p.textPrimary : p.expense, size: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              MonthlyPairedBarChart(
                series: series,
                selectedMonthIndex: hiIdx,
                onHighlightMonth: widget.onHighlightMonth,
                showIncome: _showIncome,
                showExpense: _showExpense,
              ),
              const SizedBox(height: 6),
              Text(
                'Tap or drag bars to scrub · Toggle In/Out to rescale · Tap a row below for Daily',
                style: TextStyle(color: p.textTertiary, fontSize: 10.2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LedgrCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: List.generate(12, (idx) {
              final rev = 11 - idx;
              final item = series[rev];
              final net = item.income - item.expense;
              final isHighlighted = rev == hiIdx;
              return InkWell(
                onTap: () => widget.onOpenMonthInDaily(DateTime(_viewYear, rev + 1)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  color: isHighlighted ? p.accent.withValues(alpha: 0.12) : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(item.label, style: TextStyle(color: isHighlighted ? p.accent : p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                      ),
                      Expanded(child: Text(ctrl.fmt(item.income), style: numericStyle(color: p.income, size: 12.5, weight: FontWeight.w600))),
                      Expanded(child: Text(ctrl.fmt(item.expense), style: numericStyle(color: p.expense, size: 12.5, weight: FontWeight.w600))),
                      SizedBox(
                        width: 82,
                        child: Text(
                          ctrl.fmt(net, showSign: true),
                          textAlign: TextAlign.right,
                          style: numericStyle(color: net >= 0 ? p.textPrimary : p.expense, size: 12.5, weight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 16, color: p.textTertiary),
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
}

class _SeriesToggleChip extends StatelessWidget {
  const _SeriesToggleChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : p.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? color : p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 13.5,
              color: selected ? color : p.textTertiary,
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                color: selected ? color : p.textTertiary,
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryTotalView extends StatelessWidget {
  const _SummaryTotalView({required this.ctrl, required this.txns});
  final AppController ctrl;
  final List<Txn> txns;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final totals = ctrl.totalsFor(txns);
    final savingsRate = totals.income > 0
        ? ((totals.income - totals.expense) / totals.income).clamp(-1.0, 1.0)
        : 0.0;
    final catMap = ctrl.categoryTotals(txns, TxnType.expense);
    final topCats = catMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final transferTotal = txns.where((t) => t.type == TxnType.transfer).fold<double>(0, (s, t) => s + t.amount);
    final ccSpend = txns
        .where((t) => t.type == TxnType.expense && ctrl.accountMap[t.accountId]?.group == AccountGroup.creditCard)
        .fold<double>(0, (s, t) => s + t.amount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
      children: [
        LedgrCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SAVINGS RATE', style: microLabel(p.textSecondary)),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${(savingsRate * 100).toStringAsFixed(1)}%',
                    style: numericStyle(color: savingsRate >= 0.2 ? p.income : (savingsRate >= 0 ? p.warning : p.expense), size: 32, weight: FontWeight.w800),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    savingsRate >= 0.3 ? 'Excellent cushion' : (savingsRate >= 0.15 ? 'Healthy pace' : 'Watch outflows'),
                    style: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: savingsRate.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: p.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation(savingsRate >= 0.2 ? p.income : p.warning),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: LedgrCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CREDIT CARD', style: microLabel(p.textTertiary, size: 9.5)),
                    const SizedBox(height: 6),
                    Text(ctrl.fmt(ccSpend), style: numericStyle(color: p.warning, size: 18)),
                    const SizedBox(height: 2),
                    Text('Spend this cycle', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LedgrCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TRANSFERS', style: microLabel(p.textTertiary, size: 9.5)),
                    const SizedBox(height: 6),
                    Text(ctrl.fmt(transferTotal), style: numericStyle(color: p.transfer, size: 18)),
                    const SizedBox(height: 2),
                    Text('Moved internally', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LedgrCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('TOP SPENDING CATEGORIES', style: microLabel(p.textSecondary)),
              const SizedBox(height: 12),
              if (topCats.isEmpty)
                Text('No expenses recorded this month.', style: TextStyle(color: p.textSecondary, fontSize: 13))
              else
                ...topCats.take(5).map((e) {
                  final cat = ctrl.categoryMap[e.key];
                  final pct = totals.expense > 0 ? (e.value / totals.expense).clamp(0.0, 1.0) : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(cat?.name ?? 'Other', style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600))),
                            Text('${ctrl.fmt(e.value)}  (${(pct * 100).round()}%)', style: numericStyle(color: p.textPrimary, size: 12.5)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(value: pct, minHeight: 6, backgroundColor: p.surfaceElevated, valueColor: AlwaysStoppedAnimation(cat?.color ?? p.expense)),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _NotesView extends StatelessWidget {
  const _NotesView({
    required this.ctrl,
    required this.txns,
    required this.onOpenNote,
    required this.selectedIds,
    required this.onToggleSelect,
  });

  final AppController ctrl;
  final List<Txn> txns;
  final ValueChanged<QuickNote?> onOpenNote;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final selecting = selectedIds.isNotEmpty;
    final notedTxns = txns.where((t) => t.note.trim().isNotEmpty).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('QUICK NOTES', style: microLabel(p.textSecondary)),
            TextButton.icon(
              onPressed: () => onOpenNote(null),
              icon: Icon(Icons.add_rounded, size: 16, color: p.accent),
              label: Text('New Note', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ],
        ),
        for (final n in ctrl.quickNotes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LedgrCard(
              onTap: () => onOpenNote(n),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (n.isPinned) ...[
                        Icon(Icons.push_pin_rounded, size: 14, color: p.warning),
                        const SizedBox(width: 6),
                      ],
                      Expanded(child: Text(n.title, style: TextStyle(color: p.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w700))),
                      Text(DateFormat('dd MMM').format(n.createdAt), style: TextStyle(color: p.textTertiary, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(n.body, style: TextStyle(color: p.textSecondary, fontSize: 12.8, height: 1.45)),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text('MEMOS FROM TRANSACTIONS', style: microLabel(p.textSecondary)),
        const SizedBox(height: 8),
        if (notedTxns.isEmpty)
          LedgrCard(child: Text('No memos in this month.', style: TextStyle(color: p.textSecondary, fontSize: 13)))
        else
          LedgrCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: notedTxns.map((tx) {
                return TxRow(
                  tx: tx,
                  account: ctrl.accountMap[tx.accountId],
                  toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                  category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                  amountText: ctrl.fmt(tx.amount),
                  showDate: true,
                  dateLabel: DateFormat('dd MMM').format(tx.date),
                  enableSwipeActions: ctrl.swipeMode == SwipeMode.rowActions && !selecting,
                  selectionMode: selecting,
                  isSelected: selectedIds.contains(tx.id),
                  onLongPress: () => onToggleSelect(tx.id),
                  onTap: selecting
                      ? () => onToggleSelect(tx.id)
                      : () => showTxReceiptSheet(context, ctrl: ctrl, tx: tx),
                  onDelete: () => ctrl.deleteTransaction(tx),
                  onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}
