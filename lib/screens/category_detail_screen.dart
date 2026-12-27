import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/motion.dart';
import '../widgets/tx_row.dart';
import 'add_tx_sheet.dart';

const int _kCatEpochPage = 600;

enum _CatChartMode { months6, months12, days30 }

/// Full-screen Category Drilldown matching AccountDetailScreen:
/// - Modern hero card with fading category icon watermark
/// - Customisable, scrubbable & swipable bar graph (6M / 12M / 30D + enlarge full-history modal)
/// - Tappable Month switcher `< Month YYYY >` + finger-following `PageView` month swiping
/// - Clickable **multi-select** subcategory filter chips dynamically filtering both list & chart
/// - Date-grouped transaction list with long-press multi-select batch delete & 30s batch undo
class CategoryDetailScreen extends StatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.ctrl,
    required this.categoryId,
    required this.type,
    required this.initialMonth,
  });

  final AppController ctrl;
  final String categoryId;
  final TxnType type;
  final DateTime initialMonth;

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  late final PageController _pageCtrl;
  late final DateTime _baseMonth;
  int _currentPage = _kCatEpochPage;
  bool _chartExpanded = true;
  _CatChartMode _chartMode = _CatChartMode.months6;
  int? _scrubIdx;
  final Set<String> _selectedSubs = {};
  final Set<String> _selectedTxIds = {};

  bool get _selecting => _selectedTxIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _baseMonth = DateTime(widget.initialMonth.year, widget.initialMonth.month);
    _pageCtrl = PageController(initialPage: _kCatEpochPage);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) =>
      DateTime(_baseMonth.year, _baseMonth.month + (page - _kCatEpochPage));

  void _shiftPage(int delta) {
    HapticFeedback.selectionClick();
    _pageCtrl.animateToPage(
      _currentPage + delta,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleSub(String sub) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedSubs.contains(sub)) {
        _selectedSubs.remove(sub);
      } else {
        _selectedSubs.add(sub);
      }
      _scrubIdx = null;
    });
  }

  void _toggleTxSelect(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedTxIds.contains(id)) {
        _selectedTxIds.remove(id);
      } else {
        _selectedTxIds.add(id);
      }
    });
  }

  void _clearTxSelection() {
    if (_selectedTxIds.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedTxIds.clear());
  }

  void _selectAllVisible(List<Txn> list) {
    HapticFeedback.selectionClick();
    setState(() {
      final allSel = list.isNotEmpty && list.every((t) => _selectedTxIds.contains(t.id));
      if (allSel) {
        _selectedTxIds.clear();
      } else {
        _selectedTxIds
          ..clear()
          ..addAll(list.map((t) => t.id));
      }
    });
  }

  Future<void> _deleteSelected() async {
    final targets = widget.ctrl.transactions.where((t) => _selectedTxIds.contains(t.id)).toList();
    if (targets.isEmpty) return;
    final ok = await confirmDelete(
      context,
      title: 'Delete ${targets.length} ${targets.length == 1 ? 'entry' : 'entries'}?',
      message: 'Remove the selected transactions? You can undo the entire batch for 30 seconds.',
      confirmLabel: 'Delete (${targets.length})',
    );
    if (!ok) return;
    setState(() => _selectedTxIds.clear());
    await widget.ctrl.deleteTransactionsBatch(targets);
  }

  Future<void> _showMonthJumpPicker(BuildContext context, DateTime activeMonth) async {
    final p = context.p;
    int pickedYear = activeMonth.year;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text('JUMP TO MONTH', style: microLabel(p.textSecondary)),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        final now = DateTime.now();
                        final offset = (now.year - _baseMonth.year) * 12 + (now.month - _baseMonth.month);
                        Navigator.pop(ctx);
                        _pageCtrl.animateToPage(
                          _kCatEpochPage + offset,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      child: Text('This Month', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () => setS(() => pickedYear--),
                      icon: Icon(Icons.chevron_left_rounded, color: p.textPrimary),
                    ),
                    Text('$pickedYear', style: numericStyle(color: p.textPrimary, size: 19, weight: FontWeight.w800)),
                    IconButton(
                      onPressed: () => setS(() => pickedYear++),
                      icon: Icon(Icons.chevron_right_rounded, color: p.textPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.0,
                  ),
                  itemCount: 12,
                  itemBuilder: (_, i) {
                    final m = i + 1;
                    final active = pickedYear == activeMonth.year && m == activeMonth.month;
                    return BouncyTap(
                      onTap: () {
                        final offset = (pickedYear - _baseMonth.year) * 12 + (m - _baseMonth.month);
                        final target = _kCatEpochPage + offset;
                        Navigator.pop(ctx);
                        if (target >= 0) {
                          HapticFeedback.selectionClick();
                          _pageCtrl.animateToPage(
                            target,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                          );
                        }
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: active ? p.accent : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? p.accent : p.border),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          DateFormat('MMM').format(DateTime(pickedYear, m)),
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
      ),
    );
  }

  void _openEnlargedCategoryChart(
    BuildContext context,
    Category? cat,
    DateTime activeMonth,
    Color themeColor,
  ) {
    final p = context.p;
    final ctrl = widget.ctrl;
    int windowDays = 30;
    int offsetDays = 0;
    int? modalScrub;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          final now = DateTime.now();
          final endDate = DateTime(now.year, now.month, now.day).subtract(Duration(days: offsetDays));
          final series = ctrl.dailyBarsForCategory(
            categoryId: widget.categoryId,
            type: widget.type,
            endDate: endDate,
            days: windowDays,
            subcategories: _selectedSubs,
          );
          final maxV = series.fold<double>(1, (m, e) => math.max(m, e.amount));
          final totalWindow = series.fold<double>(0, (s, e) => s + e.amount);
          final activeIdx = (modalScrub ?? (series.length - 1)).clamp(0, series.length - 1);
          final activePt = series[activeIdx];

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${(cat?.name ?? 'Category').toUpperCase()} · HISTORY',
                              style: microLabel(themeColor, size: 9.2),
                            ),
                            Text(
                              '${series.first.label} – ${series.last.label} ${endDate.year}',
                              style: TextStyle(color: p.textSecondary, fontSize: 11.8, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        ctrl.fmt(totalWindow),
                        style: numericStyle(color: p.textPrimary, size: 15, weight: FontWeight.w800),
                      ),
                    ],
                  ),
                  if (_selectedSubs.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Filtered: ${_selectedSubs.join(', ')}',
                      style: TextStyle(color: themeColor, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Window size chips
                  Row(
                    children: [14, 30, 60, 90].map((d) {
                      final active = windowDays == d;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${d}D'),
                          selected: active,
                          selectedColor: themeColor.withValues(alpha: 0.2),
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(color: active ? themeColor : p.border),
                          labelStyle: TextStyle(
                            color: active ? themeColor : p.textSecondary,
                            fontSize: 11.2,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => setM(() {
                            windowDays = d;
                            modalScrub = null;
                          }),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  // Live corner scrub readout
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: [
                        Text(activePt.label, style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text(ctrl.fmt(activePt.amount), style: numericStyle(color: themeColor, size: 14, weight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (_, cons) {
                      final w = cons.maxWidth;
                      void scrub(double dx) {
                        final idx = ((dx / w) * series.length).floor().clamp(0, series.length - 1);
                        if (idx != modalScrub) {
                          HapticFeedback.selectionClick();
                          setM(() => modalScrub = idx);
                        }
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => scrub(d.localPosition.dx),
                        onHorizontalDragStart: (d) => scrub(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) => scrub(d.localPosition.dx),
                        child: SizedBox(
                          height: 150,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: List.generate(series.length, (i) {
                              final pt = series[i];
                              final frac = (pt.amount / maxV).clamp(0.0, 1.0);
                              final sel = i == activeIdx;
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 1),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 160),
                                      height: pt.amount <= 0 ? 3 : math.max(5, 146 * frac),
                                      decoration: BoxDecoration(
                                        color: sel ? themeColor : themeColor.withValues(alpha: modalScrub == null ? 0.65 : 0.35),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  // Swipe / scroll buttons to go way back in history
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setM(() {
                            offsetDays += windowDays;
                            modalScrub = null;
                          });
                        },
                        icon: const Icon(Icons.chevron_left_rounded, size: 17),
                        label: const Text('Older'),
                      ),
                      TextButton(
                        onPressed: offsetDays == 0
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                setM(() {
                                  offsetDays = 0;
                                  modalScrub = null;
                                });
                              },
                        child: const Text('Latest'),
                      ),
                      OutlinedButton.icon(
                        onPressed: offsetDays == 0
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                setM(() {
                                  offsetDays = math.max(0, offsetDays - windowDays);
                                  modalScrub = null;
                                });
                              },
                        icon: const Icon(Icons.chevron_right_rounded, size: 17),
                        label: const Text('Newer'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final isIncome = widget.type == TxnType.income;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cat = ctrl.categoryMap[widget.categoryId];
        final catColor = cat?.color ?? (isIncome ? p.income : p.expense);
        final activeMonth = _monthForPage(_currentPage);
        final (ws, we) = monthCycleWindow(activeMonth.year, activeMonth.month, ctrl.monthStartDay);
        final allMonthCatTxns = ctrl
            .transactionsInRange(ws, we)
            .where((t) => t.type == widget.type && (t.categoryId ?? 'other') == widget.categoryId)
            .toList();
        final visibleMonthTxns = _selectedSubs.isEmpty
            ? allMonthCatTxns
            : allMonthCatTxns.where((t) => _selectedSubs.contains(t.subcategory ?? 'General')).toList();
        final monthTotal = visibleMonthTxns.fold<double>(0, (s, t) => s + t.amount);
        final allVisibleSelected = visibleMonthTxns.isNotEmpty &&
            visibleMonthTxns.every((t) => _selectedTxIds.contains(t.id));

        // Collect subcategories present in this month (and sort by spend descending)
        final subTotals = <String, double>{};
        for (final t in allMonthCatTxns) {
          final k = t.subcategory ?? 'General';
          subTotals[k] = (subTotals[k] ?? 0) + t.amount;
        }
        for (final s in _selectedSubs) {
          subTotals.putIfAbsent(s, () => 0);
        }
        final subEntries = subTotals.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        // Chart data based on selected mode & active subcategory filter
        final List<({String label, double amount, DateTime? month})> bars;
        if (_chartMode == _CatChartMode.days30) {
          final endD = DateTime(activeMonth.year, activeMonth.month + 1, 0);
          final now = DateTime.now();
          final clampedEnd = endD.isAfter(now) ? DateTime(now.year, now.month, now.day) : endD;
          bars = ctrl
              .dailyBarsForCategory(
                categoryId: widget.categoryId,
                type: widget.type,
                endDate: clampedEnd,
                days: 30,
                subcategories: _selectedSubs,
              )
              .map((d) => (label: d.label, amount: d.amount, month: null))
              .toList();
        } else {
          final count = _chartMode == _CatChartMode.months12 ? 12 : 6;
          bars = ctrl
              .monthlyTrendForCategory(
                categoryId: widget.categoryId,
                type: widget.type,
                anchorMonth: activeMonth,
                months: count,
                subcategories: _selectedSubs,
              )
              .map((m) => (label: m.label, amount: m.amount, month: m.month))
              .toList();
        }
        final maxBar = bars.fold<double>(1, (m, e) => math.max(m, e.amount));
        final activeBarIdx = (_scrubIdx ?? (bars.length - 1)).clamp(0, math.max(0, bars.length - 1)).toInt();
        final activeBar = bars.isNotEmpty ? bars[activeBarIdx] : null;

        return PopScope(
          canPop: !_selecting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _selecting) _clearTxSelection();
          },
          child: Scaffold(
            backgroundColor: p.bg,
            appBar: _selecting
                ? AppBar(
                    backgroundColor: p.accent.withValues(alpha: 0.14),
                    leading: IconButton(
                      tooltip: 'Cancel selection',
                      icon: Icon(Icons.close_rounded, color: p.textPrimary),
                      onPressed: _clearTxSelection,
                    ),
                    title: Text(
                      '${_selectedTxIds.length} selected',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => _selectAllVisible(visibleMonthTxns),
                        child: Text(
                          allVisibleSelected ? 'Deselect' : 'Select All',
                          style: TextStyle(color: p.accent, fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete selected',
                        icon: Icon(Icons.delete_rounded, color: p.expense),
                        onPressed: _deleteSelected,
                      ),
                    ],
                  )
                : AppBar(
                    title: Text(cat?.name ?? 'Other'),
                  ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Column(
                    children: [
                      // Modern Hero Card with fading category icon watermark
                      Container(
                        width: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(catColor, const Color(0xFF0A0A12), 0.48)!,
                              Color.lerp(catColor, const Color(0xFF0A0A12), 0.78)!,
                            ],
                          ),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              right: -12,
                              bottom: -16,
                              child: IgnorePointer(
                                child: Opacity(
                                  opacity: 0.2,
                                  child: CategoryGlyph(
                                    iconName: cat?.iconName ?? 'more_horiz',
                                    size: 108,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${widget.type.name.toUpperCase()} · ${DateFormat('MMM yyyy').format(activeMonth).toUpperCase()}'
                                    '${_selectedSubs.isNotEmpty ? ' · ${_selectedSubs.length} SUB FILTER' : ''}',
                                    style: microLabel(Colors.white.withValues(alpha: 0.65), size: 8.8),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    cat?.name ?? 'Other',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        ctrl.fmt(monthTotal),
                                        style: numericStyle(color: Colors.white, size: 22, weight: FontWeight.w800),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '${visibleMonthTxns.length} ${visibleMonthTxns.length == 1 ? 'entry' : 'entries'}',
                                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11.5, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Collapsible Customisable & Scrubbable Category Bar Chart
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: !_chartExpanded
                            ? const SizedBox.shrink()
                            : LedgrCard(
                                radius: 16,
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        for (final m in _CatChartMode.values)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 5),
                                            child: GestureDetector(
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                setState(() {
                                                  _chartMode = m;
                                                  _scrubIdx = null;
                                                });
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: _chartMode == m ? catColor.withValues(alpha: 0.18) : p.surfaceElevated,
                                                  borderRadius: BorderRadius.circular(7),
                                                  border: Border.all(color: _chartMode == m ? catColor : p.border),
                                                ),
                                                child: Text(
                                                  switch (m) {
                                                    _CatChartMode.months6 => '6M',
                                                    _CatChartMode.months12 => '12M',
                                                    _CatChartMode.days30 => '30D',
                                                  },
                                                  style: TextStyle(
                                                    color: _chartMode == m ? catColor : p.textTertiary,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        const Spacer(),
                                        if (activeBar != null)
                                          Text(
                                            '${activeBar.label}: ${ctrl.fmtCompact(activeBar.amount)}',
                                            style: numericStyle(color: catColor, size: 10.8, weight: FontWeight.w800),
                                          ),
                                        const SizedBox(width: 6),
                                        GestureDetector(
                                          onTap: () => _openEnlargedCategoryChart(context, cat, activeMonth, catColor),
                                          child: Icon(Icons.open_in_full_rounded, size: 15, color: p.textSecondary),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    LayoutBuilder(
                                      builder: (_, cons) {
                                        final w = cons.maxWidth;
                                        void scrubAt(double dx) {
                                          if (bars.isEmpty || w <= 0) return;
                                          final idx = ((dx / w) * bars.length).floor().clamp(0, bars.length - 1);
                                          if (idx != _scrubIdx) {
                                            HapticFeedback.selectionClick();
                                            setState(() => _scrubIdx = idx);
                                          }
                                        }

                                        return GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTapDown: (d) => scrubAt(d.localPosition.dx),
                                          onHorizontalDragStart: (d) => scrubAt(d.localPosition.dx),
                                          onHorizontalDragUpdate: (d) => scrubAt(d.localPosition.dx),
                                          child: SizedBox(
                                            height: 62,
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: List.generate(bars.length, (i) {
                                                final b = bars[i];
                                                final frac = (b.amount / maxBar).clamp(0.0, 1.0);
                                                final isAct = i == activeBarIdx;
                                                final isMonthly = _chartMode != _CatChartMode.days30;
                                                return Expanded(
                                                  child: Padding(
                                                    padding: EdgeInsets.symmetric(horizontal: isMonthly ? 2.5 : 0.9),
                                                    child: Column(
                                                      mainAxisAlignment: MainAxisAlignment.end,
                                                      children: [
                                                        Expanded(
                                                          child: Align(
                                                            alignment: Alignment.bottomCenter,
                                                            child: AnimatedContainer(
                                                              duration: const Duration(milliseconds: 180),
                                                              height: b.amount <= 0 ? 3 : math.max(5, 44 * frac),
                                                              decoration: BoxDecoration(
                                                                color: isAct ? catColor : catColor.withValues(alpha: _scrubIdx == null ? 0.55 : 0.3),
                                                                borderRadius: BorderRadius.circular(3),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        if (isMonthly) ...[
                                                          const SizedBox(height: 3),
                                                          Text(
                                                            _chartMode == _CatChartMode.months12
                                                                ? b.label.substring(0, 1)
                                                                : b.label,
                                                            style: TextStyle(
                                                              fontSize: 8.6,
                                                              fontWeight: isAct ? FontWeight.w800 : FontWeight.w500,
                                                              color: isAct ? catColor : p.textTertiary,
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              }),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _chartExpanded = !_chartExpanded),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _chartExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                size: 14,
                                color: p.textTertiary,
                              ),
                              Text(
                                _chartExpanded ? 'Hide chart' : 'Show chart',
                                style: TextStyle(color: p.textTertiary, fontSize: 9.8, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),

                      // Tappable Month Switcher Bar
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.chevron_left_rounded, color: p.textPrimary, size: 20),
                              onPressed: () => _shiftPage(-1),
                            ),
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _showMonthJumpPicker(context, activeMonth),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      DateFormat('MMMM yyyy').format(activeMonth),
                                      style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(Icons.arrow_drop_down_rounded, size: 17, color: p.textSecondary),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.chevron_right_rounded, color: p.textPrimary, size: 20),
                              onPressed: () => _shiftPage(1),
                            ),
                          ],
                        ),
                      ),

                      // Clickable Multi-Select Subcategory Filter Chips!
                      if (subEntries.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 34,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _selectedSubs.clear();
                                      _scrubIdx = null;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: _selectedSubs.isEmpty ? catColor.withValues(alpha: 0.2) : p.surface,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: _selectedSubs.isEmpty ? catColor : p.border),
                                    ),
                                    child: Text(
                                      'All (${allMonthCatTxns.length})',
                                      style: TextStyle(
                                        color: _selectedSubs.isEmpty ? catColor : p.textSecondary,
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              for (final e in subEntries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    onTap: () => _toggleSub(e.key),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: _selectedSubs.contains(e.key)
                                            ? catColor.withValues(alpha: 0.2)
                                            : p.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: _selectedSubs.contains(e.key) ? catColor : p.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_selectedSubs.contains(e.key)) ...[
                                            Icon(Icons.check_rounded, size: 12.5, color: catColor),
                                            const SizedBox(width: 3),
                                          ],
                                          Text(
                                            '${e.key} · ${ctrl.fmtCompact(e.value)}',
                                            style: TextStyle(
                                              color: _selectedSubs.contains(e.key) ? catColor : p.textPrimary,
                                              fontSize: 11.2,
                                              fontWeight: FontWeight.w600,
                                            ),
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
                const SizedBox(height: 6),

                // Swipeable Date-Grouped Month PageView
                Expanded(
                  child: PageView.builder(
                    controller: _pageCtrl,
                    physics: _selecting ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                    onPageChanged: (page) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _currentPage = page;
                        _scrubIdx = null;
                      });
                    },
                    itemBuilder: (_, page) {
                      final pageMonth = _monthForPage(page);
                      final (pStart, pEnd) = monthCycleWindow(pageMonth.year, pageMonth.month, ctrl.monthStartDay);
                      final pageTxns = ctrl
                          .transactionsInRange(pStart, pEnd)
                          .where((t) =>
                              t.type == widget.type &&
                              (t.categoryId ?? 'other') == widget.categoryId &&
                              (_selectedSubs.isEmpty || _selectedSubs.contains(t.subcategory ?? 'General')))
                          .toList();

                      final grouped = <String, List<Txn>>{};
                      for (final tx in pageTxns) {
                        final k = DateFormat('yyyy-MM-dd').format(tx.date);
                        grouped.putIfAbsent(k, () => []).add(tx);
                      }
                      final dayKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

                      if (pageTxns.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
                          children: [
                            LedgrCard(
                              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                              child: Column(
                                children: [
                                  Icon(Icons.receipt_long_outlined, color: p.textTertiary, size: 30),
                                  const SizedBox(height: 8),
                                  Text(
                                    _selectedSubs.isEmpty
                                        ? 'No entries in ${DateFormat('MMMM yyyy').format(pageMonth)}.'
                                        : 'No entries for selected subcategories.',
                                    style: TextStyle(color: p.textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Swipe left/right to browse other months.',
                                    style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 48),
                        itemCount: dayKeys.length,
                        itemBuilder: (_, idx) {
                          final k = dayKeys[idx];
                          final dayList = grouped[k]!;
                          final date = dayList.first.date;
                          final dayTotal = dayList.fold<double>(0, (s, t) => s + t.amount);

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LedgrCard(
                              padding: EdgeInsets.zero,
                              radius: 20,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(19),
                                child: Column(
                                  children: [
                                    Container(
                                      color: p.isOled
                                          ? const Color(0xFF14141C)
                                          : (p.isDark ? p.surfaceElevated : const Color(0xFFF0F2FA)),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: isSameDay(date, DateTime.now())
                                                  ? p.accent.withValues(alpha: 0.22)
                                                  : p.bg.withValues(alpha: 0.55),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(
                                                color: isSameDay(date, DateTime.now())
                                                    ? p.accent.withValues(alpha: 0.45)
                                                    : p.border,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              DateFormat('dd').format(date),
                                              style: numericStyle(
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
                                                  style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                                                ),
                                                Text(
                                                  DateFormat('MMM yyyy').format(date),
                                                  style: TextStyle(color: p.textTertiary, fontSize: 10.5),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            ctrl.fmt(dayTotal),
                                            style: numericStyle(
                                              color: isIncome ? p.income : p.expense,
                                              size: 12.2,
                                              weight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Divider(height: 1, color: p.borderStrong),
                                    for (var i = 0; i < dayList.length; i++) ...[
                                      Builder(builder: (_) {
                                        final tx = dayList[i];
                                        return TxRow(
                                          tx: tx,
                                          account: ctrl.accountMap[tx.accountId],
                                          toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                                          category: cat,
                                          amountText: ctrl.fmt(tx.amount),
                                          enableSwipeActions: ctrl.swipeMode == SwipeMode.rowActions && !_selecting,
                                          selectionMode: _selecting,
                                          isSelected: _selectedTxIds.contains(tx.id),
                                          onLongPress: () => _toggleTxSelect(tx.id),
                                          onTap: _selecting
                                              ? () => _toggleTxSelect(tx.id)
                                              : () => showAddTxSheet(context, ctrl: ctrl, existing: tx),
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
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
