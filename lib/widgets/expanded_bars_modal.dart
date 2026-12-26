import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'charts.dart';
import 'motion.dart';

/// Enlarged scrollable daily income/expense bar chart dialog.
/// Shows [windowDays] (default 30, customizable: 7 / 14 / 30 / 60 / 90) at a time
/// and lets you scroll/page seamlessly way back into any past date.
Future<void> showExpandedDailyBarsModal(
  BuildContext context, {
  required AppController ctrl,
  String? accountId,
  String? titleOverride,
  bool defaultShowIncome = true,
  bool defaultShowExpense = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ExpandedDailyBarsSheet(
      ctrl: ctrl,
      accountId: accountId,
      titleOverride: titleOverride,
      defaultShowIncome: defaultShowIncome,
      defaultShowExpense: defaultShowExpense,
    ),
  );
}

class _ExpandedDailyBarsSheet extends StatefulWidget {
  const _ExpandedDailyBarsSheet({
    required this.ctrl,
    this.accountId,
    this.titleOverride,
    this.defaultShowIncome = true,
    this.defaultShowExpense = true,
  });
  final AppController ctrl;
  final String? accountId;
  final String? titleOverride;
  final bool defaultShowIncome;
  final bool defaultShowExpense;

  @override
  State<_ExpandedDailyBarsSheet> createState() => _ExpandedDailyBarsSheetState();
}

class _ExpandedDailyBarsSheetState extends State<_ExpandedDailyBarsSheet> {
  static const _kWindowOptions = [7, 14, 30, 60, 90];
  static const _kLatestPage = 1000;

  int _windowDays = 30;
  int _selectedBarIdx = -1;
  late PageController _pager;
  int _currentPage = _kLatestPage;
  late bool _localShowIncome;
  late bool _localShowExpense;

  @override
  void initState() {
    super.initState();
    _pager = PageController(initialPage: _kLatestPage);
    _localShowIncome = widget.defaultShowIncome;
    _localShowExpense = widget.defaultShowExpense;
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  DateTime _endDateForPage(int page) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final backWindows = _kLatestPage - page;
    return today.subtract(Duration(days: backWindows * _windowDays));
  }

  void _setWindow(int days) {
    if (days == _windowDays) return;
    HapticFeedback.selectionClick();
    setState(() {
      _windowDays = days;
      _selectedBarIdx = -1;
      _currentPage = _kLatestPage;
    });
    _pager.jumpToPage(_kLatestPage);
  }

  List<({DateTime date, String label, double income, double expense})> _seriesFor(DateTime endDate) {
    if (widget.accountId != null) {
      return widget.ctrl.dailyBarsForAccount(
        accountId: widget.accountId!,
        endDate: endDate,
        days: _windowDays,
      );
    }
    return widget.ctrl.dailyBarsForWindow(endDate: endDate, days: _windowDays);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final isScoped = widget.accountId != null;
    final endDate = _endDateForPage(_currentPage);
    final startDate = endDate.subtract(Duration(days: _windowDays - 1));
    final series = _seriesFor(endDate);
    final totalIn = series.fold<double>(0, (s, e) => s + e.income);
    final totalOut = series.fold<double>(0, (s, e) => s + e.expense);
    final avgOut = totalOut / math.max(1, _windowDays);
    final rangeLabel = '${DateFormat('d MMM yy').format(startDate)} – ${DateFormat('d MMM yy').format(endDate)}';

    final focused = (_selectedBarIdx >= 0 && _selectedBarIdx < series.length)
        ? series[_selectedBarIdx]
        : null;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: p.borderStrong)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text((widget.titleOverride ?? 'CASH FLOW HISTORY').toUpperCase(), style: microLabel(p.textSecondary)),
                        const SizedBox(height: 2),
                        Text(
                          rangeLabel,
                          style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                        ),
                      ],
                    ),
                  ),
                  if (_currentPage < _kLatestPage)
                    TextButton(
                      onPressed: () {
                        _pager.animateToPage(
                          _kLatestPage,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      child: Text('Today', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Window size customizer (7d / 14d / 30d / 60d / 90d)
              Row(
                children: [
                  ..._kWindowOptions.map((d) {
                    final active = _windowDays == d;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: BouncyTap(
                          onTap: () => _setWindow(d),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: active ? p.accent : p.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: active ? p.accent : p.border),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${d}d',
                              style: TextStyle(
                                color: active ? Colors.white : p.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 12),

              // Summary stats row
              LedgrCard(
                radius: 16,
                color: p.surfaceElevated,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    _miniStat(p, isScoped ? 'INFLOW' : 'INCOME', ctrl.fmtCompact(totalIn), p.income),
                    _miniStat(p, isScoped ? 'OUTFLOW' : 'EXPENSE', ctrl.fmtCompact(totalOut), p.expense),
                    _miniStat(p, 'NET', ctrl.fmtCompact(totalIn - totalOut), (totalIn - totalOut) >= 0 ? p.textPrimary : p.expense),
                    _miniStat(p, 'AVG / DAY', ctrl.fmtCompact(avgOut), p.warning),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Swipeable Historical Pager (drag chart to go way back to any date!)
              Expanded(
                child: LedgrCard(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                  child: Column(
                    children: [
                      // Scrubbing hint / focused bar badge
                      Row(
                        children: [
                          Icon(Icons.chevron_left_rounded, size: 16, color: p.textTertiary),
                          Text('Older', style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
                          const Spacer(),
                          if (focused != null)
                            Text(
                              '${focused.label}: +${ctrl.fmt(focused.income)} / -${ctrl.fmt(focused.expense)}',
                              style: numericStyle(color: p.textPrimary, size: 11, weight: FontWeight.w700),
                            )
                          else
                            Text(
                              'Swipe chart or use arrows to browse history',
                              style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                            ),
                          const Spacer(),
                          Text('Newer', style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
                          Icon(Icons.chevron_right_rounded, size: 16, color: p.textTertiary),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: PageView.builder(
                          controller: _pager,
                          itemCount: _kLatestPage + 1,
                          onPageChanged: (page) {
                            setState(() {
                              _currentPage = page;
                              _selectedBarIdx = -1;
                            });
                          },
                          itemBuilder: (_, page) {
                            final pageEnd = _endDateForPage(page);
                            final pageSeries = _seriesFor(pageEnd);
                            return ListenableBuilder(
                              listenable: ctrl,
                              builder: (_, _) => Last30DaysBarChart(
                                series: pageSeries,
                                title: '$_windowDays-DAY WINDOW',
                                formatter: (v) => ctrl.fmtCompact(v),
                                height: 190,
                                showIncome: isScoped ? _localShowIncome : ctrl.txBarShowIncome,
                                showExpense: isScoped ? _localShowExpense : ctrl.txBarShowExpense,
                                onToggleIncome: (v) {
                                  if (isScoped) {
                                    setState(() => _localShowIncome = v);
                                  } else {
                                    ctrl.setTxBarShowIncome(v);
                                  }
                                },
                                onToggleExpense: (v) {
                                  if (isScoped) {
                                    setState(() => _localShowExpense = v);
                                  } else {
                                    ctrl.setTxBarShowExpense(v);
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Quick < / > Window Navigation Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: p.borderStrong),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        if (_currentPage > 0) {
                          _pager.animateToPage(_currentPage - 1, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
                        }
                      },
                      icon: Icon(Icons.arrow_back_rounded, size: 16, color: p.textPrimary),
                      label: Text('Previous ${_windowDays}d', style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: p.borderStrong),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _currentPage < _kLatestPage
                          ? () => _pager.animateToPage(_currentPage + 1, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic)
                          : null,
                      icon: Icon(Icons.arrow_forward_rounded, size: 16, color: _currentPage < _kLatestPage ? p.textPrimary : p.textTertiary),
                      label: Text('Next ${_windowDays}d', style: TextStyle(color: _currentPage < _kLatestPage ? p.textPrimary : p.textTertiary, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniStat(LedgrPalette p, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: microLabel(p.textTertiary, size: 8.2, spacing: 0.8)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: numericStyle(color: color, size: 13.5, weight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
