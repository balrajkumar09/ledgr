import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/bank_card_widget.dart';
import '../widgets/brand_logos.dart';
import '../widgets/charts.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/expanded_bars_modal.dart';
import '../widgets/investment_panel.dart';
import '../widgets/loan_panel.dart';
import '../widgets/motion.dart';
import '../widgets/purchase_emi_panel.dart';
import '../widgets/tx_receipt_sheet.dart';
import '../widgets/tx_row.dart';
import 'account_form_sheet.dart';
import 'add_tx_sheet.dart';

const int _kPeriodEpochPage = 600;

class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.ctrl,
    required this.accountId,
  });

  final AppController ctrl;
  final String accountId;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  late final PageController _pageCtrl;
  int _currentPage = _kPeriodEpochPage;
  bool _chartExpanded = true;
  bool _chartShowIncome = true;
  bool _chartShowExpense = true;
  bool _chartDefaultsInit = false;
  final Set<String> _selectedIds = {};

  bool get _selecting => _selectedIds.isNotEmpty;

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

  void _selectAllInCycle(List<Txn> cycleTxns) {
    HapticFeedback.selectionClick();
    setState(() {
      final allSel = cycleTxns.isNotEmpty && cycleTxns.every((t) => _selectedIds.contains(t.id));
      if (allSel) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(cycleTxns.map((t) => t.id));
      }
    });
  }

  Future<void> _deleteSelected() async {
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

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(initialPage: _kPeriodEpochPage);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  /// Computes inclusive `[start, endExclusive)` window for [page]:
  /// - Credit Card: billing cycle shifted by `page - _kPeriodEpochPage` using `billingDay`.
  /// - Other Accounts: financial/calendar month shifted by `page - _kPeriodEpochPage` using `monthStartDay`.
  ({DateTime start, DateTime endExclusive, String title, String subtitle}) _windowForPage(
    int page, {
    required bool isCard,
    required Account account,
  }) {
    final offset = page - _kPeriodEpochPage;
    final now = DateTime.now();

    if (isCard) {
      final today = DateTime(now.year, now.month, now.day);
      final bDay = (account.billingDay ?? 15).clamp(1, 31);
      final thisMonthClose = clampedMonthDate(today.year, today.month, bDay);
      final baseClose = today.isAfter(thisMonthClose)
          ? clampedMonthDate(today.year, today.month + 1, bDay)
          : thisMonthClose;
      final closeDate = clampedMonthDate(baseClose.year, baseClose.month + offset, bDay);
      final prevClose = clampedMonthDate(closeDate.year, closeDate.month - 1, bDay);
      final start = DateTime(prevClose.year, prevClose.month, prevClose.day + 1);
      final endExclusive = DateTime(closeDate.year, closeDate.month, closeDate.day + 1);
      final sameYear = start.year == closeDate.year;
      final fmtStart = DateFormat(sameYear ? 'd MMM' : 'd MMM yyyy').format(start);
      final fmtEnd = DateFormat('d MMM yyyy').format(closeDate);
      final label = offset == 0
          ? 'CURRENT BILLING CYCLE'
          : (offset == -1 ? 'LAST BILLING CYCLE' : 'BILLING CYCLE');
      return (start: start, endExclusive: endExclusive, title: '$fmtStart – $fmtEnd', subtitle: label);
    }

    final targetMonth = DateTime(now.year, now.month + offset);
    final (start, endExclusive) = widget.ctrl.cycleWindow(
      targetMonth.year,
      targetMonth.month,
    );
    final endInclusive = endExclusive.subtract(const Duration(days: 1));
    final isStandard = widget.ctrl.monthStartMode == MonthStartMode.fixedDay &&
        widget.ctrl.monthStartDay == 1;
    final subtitle = isStandard
        ? (offset == 0 ? 'CURRENT MONTH' : 'MONTHLY LEDGER')
        : '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(endInclusive)}';
    return (
      start: start,
      endExclusive: endExclusive,
      title: DateFormat('MMMM yyyy').format(targetMonth),
      subtitle: subtitle,
    );
  }

  /// Opens a Year + 12-Month jump picker.
  /// For Credit Cards, jumps directly to the cycle whose **start date** falls in the chosen month.
  Future<void> _showMonthJumpPicker(
    BuildContext context, {
    required Account account,
    required bool isCard,
  }) async {
    final p = context.p;
    final currentWin = _windowForPage(_currentPage, isCard: isCard, account: account);
    int pickedYear = currentWin.start.year;
    final currentMonth = currentWin.start.month;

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
                    Text(
                      isCard ? 'JUMP TO CYCLE START MONTH' : 'JUMP TO MONTH',
                      style: microLabel(p.textSecondary),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pageCtrl.animateToPage(
                          _kPeriodEpochPage,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      child: Text('Current', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800)),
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
                    Text(
                      '$pickedYear',
                      style: numericStyle(color: p.textPrimary, size: 19, weight: FontWeight.w800),
                    ),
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
                    final active = pickedYear == currentWin.start.year && m == currentMonth;
                    return BouncyTap(
                      onTap: () {
                        final now = DateTime.now();
                        int targetPage;
                        if (isCard) {
                          final today = DateTime(now.year, now.month, now.day);
                          final bDay = (account.billingDay ?? 15).clamp(1, 31);
                          final thisMonthClose = clampedMonthDate(today.year, today.month, bDay);
                          final baseClose = today.isAfter(thisMonthClose)
                              ? clampedMonthDate(today.year, today.month + 1, bDay)
                              : thisMonthClose;
                          final prevBaseClose = clampedMonthDate(baseClose.year, baseClose.month - 1, bDay);
                          final baseStart = DateTime(prevBaseClose.year, prevBaseClose.month, prevBaseClose.day + 1);
                          final offset = (pickedYear - baseStart.year) * 12 + (m - baseStart.month);
                          targetPage = _kPeriodEpochPage + offset;
                        } else {
                          final offset = (pickedYear - now.year) * 12 + (m - now.month);
                          targetPage = _kPeriodEpochPage + offset;
                        }
                        Navigator.pop(ctx);
                        if (targetPage >= 0) {
                          HapticFeedback.selectionClick();
                          _pageCtrl.animateToPage(
                            targetPage,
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
                if (isCard) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Selects the cycle starting on day ${(account.billingDay ?? 15).clamp(1, 28)} of the chosen month.',
                    style: TextStyle(color: p.textTertiary, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editVerifyDaysDialog(BuildContext context, Account account) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    final daysCtrl = TextEditingController(
      text: (account.verifyValidDays ?? ctrl.defaultVerifyValidDays).toString(),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text('Verification Validity', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Keep green tick on "${account.name}" for this many days after verifying. '
              'Starting the next day, a pill shows "Verified Xd ago".',
              style: TextStyle(color: p.textSecondary, fontSize: 12.6, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [3, 6, 7, 14, 30].map((d) {
                final active = (account.verifyValidDays ?? ctrl.defaultVerifyValidDays) == d;
                return ChoiceChip(
                  label: Text('${d}d'),
                  selected: active,
                  selectedColor: p.income.withValues(alpha: 0.2),
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: active ? p.income : p.border),
                  labelStyle: TextStyle(color: active ? p.income : p.textPrimary, fontWeight: FontWeight.w700),
                  onSelected: (_) async {
                    Navigator.pop(ctx);
                    await ctrl.setAccountVerifyValidDays(account, d);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              style: TextStyle(color: p.textPrimary),
              decoration: InputDecoration(
                labelText: 'Custom days (1–365)',
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          if (account.verifyValidDays != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await ctrl.setAccountVerifyValidDays(account, null);
              },
              child: Text('Use Default (${ctrl.defaultVerifyValidDays}d)', style: TextStyle(color: p.textSecondary)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () async {
              final val = int.tryParse(daysCtrl.text.trim());
              if (val == null || val < 1) return;
              Navigator.pop(ctx);
              await ctrl.setAccountVerifyValidDays(account, val.clamp(1, 365));
            },
            child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteOrDisable(BuildContext context, Account account) async {
    final p = context.p;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          account.isDisabled ? 'Delete ${account.name}?' : 'Remove ${account.name}?',
          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800),
        ),
        content: Text(
          account.isDisabled
              ? 'Permanently delete this account record? Existing transactions stay in history.'
              : 'Disable hides it from Assets and new pickers while keeping all transactions intact (recommended). You can restore it anytime from Assets.',
          style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: Text('Delete Forever', style: TextStyle(color: p.expense, fontWeight: FontWeight.w700)),
          ),
          if (!account.isDisabled)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent),
              onPressed: () => Navigator.pop(ctx, 'disable'),
              child: const Text('Disable Account', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
    if (choice == 'disable') {
      await widget.ctrl.setAccountDisabled(account, true);
      if (context.mounted) Navigator.pop(context);
    } else if (choice == 'delete') {
      await widget.ctrl.deleteAccount(account.id);
      if (context.mounted) Navigator.pop(context);
    }
  }

  ({double inflow, double outflow}) _dayFlow(List<Txn> dayTxns, bool isLiab) {
    double inflow = 0;
    double outflow = 0;
    for (final tx in dayTxns) {
      switch (tx.type) {
        case TxnType.income:
          if (tx.accountId == widget.accountId) inflow += tx.amount;
        case TxnType.expense:
          if (tx.accountId == widget.accountId) outflow += tx.amount;
        case TxnType.transfer:
          if (tx.accountId == widget.accountId) {
            outflow += tx.amount + tx.fee;
          }
          if (tx.toAccountId == widget.accountId) {
            inflow += tx.amount;
          }
      }
    }
    return isLiab ? (inflow: outflow, outflow: inflow) : (inflow: inflow, outflow: outflow);
  }

  void _shiftPage(int delta) {
    HapticFeedback.selectionClick();
    _pageCtrl.animateToPage(
      _currentPage + delta,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    LedgrPalette p,
    AppController ctrl,
    Account account,
    bool isCard,
    ({double billed, double unbilled, DateTime lastBillDate, DateTime nextBillDate, DateTime nextDue})? split,
    ({bool isPaid, String pillText, bool isOverdue, bool isDueSoon, bool showBillCountdown, DateTime statementDue, int daysDelta})? status, {
    DateTime? paidDate,
  }) {
    final skin = kCardSkins[account.skinIndex.clamp(0, kCardSkins.length - 1)];
    final pillColor = status == null
        ? Colors.white
        : status.isOverdue
            ? const Color(0xFFFF5E73)
            : (!status.isPaid
                ? (status.isDueSoon ? const Color(0xFFFF6B7A) : const Color(0xFFFFB547))
                : (status.showBillCountdown ? const Color(0xFF7CA4FF) : const Color(0xFF00E5A0)));

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            skin[0],
            skin[1],
            skin[2],
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: skin[2].withValues(alpha: p.isDark ? 0.32 : 0.22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Oversized fading brand logo watermark in background (modern AI/fintech card feel!)
          Positioned(
            right: -18,
            bottom: -24,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.2,
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white, Colors.transparent],
                    stops: [0.15, 0.95],
                  ).createShader(bounds),
                  blendMode: BlendMode.dstIn,
                  child: AccountLogoBadge(account: account, size: 126, radius: 34),
                ),
              ),
            ),
          ),
          // Soft ambient top-right glow orb
          Positioned(
            top: -36,
            right: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Colors.white.withValues(alpha: 0.12), Colors.transparent],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${ctrl.groupShortLabel(account.groupKey).toUpperCase()}${(account.lastFour != null && account.lastFour!.isNotEmpty) ? ' · •••• ${account.lastFour}' : ''}',
                        style: microLabel(Colors.white.withValues(alpha: 0.62), size: 8.8, spacing: 1.2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isCard && status != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: pillColor.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: pillColor.withValues(alpha: 0.55)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (status.isPaid) ...[
                              Icon(Icons.check_circle_rounded, size: 10.5, color: pillColor),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              status.isPaid && !status.showBillCountdown && paidDate != null
                                  ? 'Bill paid · ${formatShortBillDate(paidDate)}'
                                  : status.pillText,
                              style: TextStyle(color: pillColor, fontSize: 9.5, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  account.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                    height: 1.08,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  ctrl.fmt(account.balance),
                  style: numericStyle(
                    color: Colors.white.withValues(alpha: 0.94),
                    size: 20,
                    weight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                if (account.currency != ctrl.primaryCurrency) ...[
                  const SizedBox(height: 2),
                  Text(
                    '≈ ${ctrl.fmtNativeFromPrimary(account.balance, account.currency)}  (${account.currency})',
                    style: numericStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      size: 12,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
                if (isCard && split != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Billed ${ctrl.fmtCompact(split.billed)}',
                        style: TextStyle(
                          color: split.billed > 0 ? const Color(0xFFFF8A98) : const Color(0xFF00E5A0),
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text('·', style: TextStyle(color: Colors.white.withValues(alpha: 0.4))),
                      Text(
                        'Unbilled ${ctrl.fmtCompact(split.unbilled)}',
                        style: const TextStyle(
                          color: Color(0xFFFFC971),
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (status != null && status.isPaid && status.showBillCountdown && paidDate != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 11, color: Color(0xFF00E5A0)),
                        const SizedBox(width: 4),
                        Text(
                          'Last bill paid on ${formatShortBillDate(paidDate)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 10.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final account = ctrl.accountMap[widget.accountId];
        if (account == null) {
          return Scaffold(
            backgroundColor: p.scaffoldBg,
            appBar: AppBar(),
            body: Center(child: Text('Account removed', style: TextStyle(color: p.textSecondary))),
          );
        }

        // Compute running balances across ALL transactions for this account so past cycles stay 100% accurate.
        final allTxns = ctrl.transactionsForAccount(widget.accountId);
        final runningBalances = ctrl.runningBalancesForAccount(widget.accountId, allTxns);
        final isCard = account.group == AccountGroup.creditCard && account.customGroupKey == null;
        final isLiab = ctrl.isGroupLiability(account.groupKey);
        if (!_chartDefaultsInit) {
          _chartDefaultsInit = true;
          // On credit cards, expenses dominate the chart cleanly; payments can still be toggled on!
          if (isCard) _chartShowIncome = false;
        }
        final split = isCard ? ctrl.cardSplit(account) : null;
        final status = (isCard && split != null)
            ? creditCardStatusInfo(card: account, split: split)
            : null;
        final paidDate = (isCard && status != null && status.isPaid)
            ? ctrl.cardLastPaidDate(account)
            : null;
        final defaultPayAcc = (isCard && account.defaultPayAccountId != null)
            ? ctrl.accountMap[account.defaultPayAccountId!]
            : null;
        final activeWin = _windowForPage(_currentPage, isCard: isCard, account: account);
        final activeWinTxns = allTxns
            .where((t) => !t.date.isBefore(activeWin.start) && t.date.isBefore(activeWin.endExclusive))
            .toList();
        final allInCycleSelected =
            activeWinTxns.isNotEmpty && activeWinTxns.every((t) => _selectedIds.contains(t.id));
        final barSeries = ctrl.dailyBarsForAccount(
          accountId: account.id,
          endDate: DateTime.now(),
          days: 30,
        );

        return PopScope(
          canPop: !_selecting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _selecting) _clearSelection();
          },
          child: Scaffold(
            backgroundColor: p.scaffoldBg,
            appBar: _selecting
                ? AppBar(
                    backgroundColor: p.accent.withValues(alpha: 0.14),
                    leading: IconButton(
                      tooltip: 'Cancel selection',
                      icon: Icon(Icons.close_rounded, color: p.textPrimary),
                      onPressed: _clearSelection,
                    ),
                    title: Text(
                      '${_selectedIds.length} selected',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => _selectAllInCycle(activeWinTxns),
                        child: Text(
                          allInCycleSelected ? 'Deselect' : 'Select All',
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
                    title: Text(account.name),
                    actions: [
                      IconButton(
                        tooltip: 'Edit account',
                        icon: Icon(Icons.edit_outlined, color: p.textPrimary),
                        onPressed: () => showAccountFormSheet(context, ctrl: ctrl, existing: account),
                      ),
                      IconButton(
                        tooltip: account.isDisabled ? 'Delete permanently' : 'Disable or delete',
                        icon: Icon(
                          account.isDisabled ? Icons.delete_outline_rounded : Icons.archive_outlined,
                          color: account.isDisabled ? p.expense : p.textSecondary,
                        ),
                        onPressed: () => _handleDeleteOrDisable(context, account),
                      ),
                    ],
                  ),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          floatingActionButton: _selecting
              ? null
              : BouncyTap(
                  scaleFactor: 0.9,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    showAddTxSheet(
                      context,
                      ctrl: ctrl,
                      initialType: TxnType.expense,
                      preselectedAccountId: account.id,
                    );
                  },
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.48),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
                  ),
                ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  children: [
                    if (account.isDisabled) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: p.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.warning.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.visibility_off_outlined, color: p.warning, size: 17),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Disabled · Hidden from Assets. History preserved.',
                                style: TextStyle(color: p.textPrimary, fontSize: 11.8, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: () => ctrl.setAccountDisabled(account, false),
                              child: Text('Restore', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _buildHeroCard(
                              context,
                              p,
                              ctrl,
                              account,
                              isCard,
                              split,
                              status,
                              paidDate: paidDate,
                            ),
                          ),
                          if (isCard) ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 80,
                              child: BouncyTap(
                                scaleFactor: 0.94,
                                onTap: () => showAddTxSheet(
                                  context,
                                  ctrl: ctrl,
                                  initialType: TxnType.transfer,
                                  preselectedAccountId: account.defaultPayAccountId,
                                  preselectedToAccountId: account.id,
                                  initialAmount: (split != null && split.billed > 0) ? split.billed : null,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: (split != null && split.billed > 0)
                                        ? p.accent
                                        : p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: (split != null && split.billed > 0)
                                          ? p.accent
                                          : p.borderStrong,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.payments_rounded,
                                        size: 22,
                                        color: (split != null && split.billed > 0)
                                            ? Colors.white
                                            : p.textPrimary,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        (split != null && split.billed > 0)
                                            ? 'Pay\nBill'
                                            : 'Pay\nCard',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: (split != null && split.billed > 0)
                                              ? Colors.white
                                              : p.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          height: 1.15,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ] else if (account.supportsBalanceVerification) ...[
                            const SizedBox(width: 8),
                            Builder(builder: (_) {
                              final vs = account.balanceVerificationStatus(
                                defaultValidDays: ctrl.defaultVerifyValidDays,
                              );
                              final vColor = vs.isValid
                                  ? p.income
                                  : (vs.isExpired ? p.warning : p.textSecondary);
                              final vTitle = !vs.hasEverVerified
                                  ? 'Not\nverified'
                                  : (vs.isValid
                                      ? (vs.daysSince == 0 ? 'Verified\ntoday' : 'Verified\n${vs.daysSince}d ago')
                                      : '${vs.daysSince}d\nago');
                              return SizedBox(
                                width: 84,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: vs.isValid
                                        ? p.income.withValues(alpha: 0.14)
                                        : (vs.isExpired
                                            ? p.warning.withValues(alpha: 0.14)
                                            : p.surfaceElevated),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: vs.isValid
                                          ? p.income.withValues(alpha: 0.45)
                                          : (vs.isExpired
                                              ? p.warning.withValues(alpha: 0.48)
                                              : p.borderStrong),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(19)),
                                          onTap: () async {
                                            HapticFeedback.mediumImpact();
                                            await ctrl.markAccountVerified(account);
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('${account.name} balance marked verified for ${vs.validDays} days'),
                                                duration: const Duration(seconds: 2),
                                              ),
                                            );
                                          },
                                          child: Center(
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    vs.isValid
                                                        ? Icons.verified_rounded
                                                        : (vs.isExpired ? Icons.schedule_rounded : Icons.verified_outlined),
                                                    size: 20,
                                                    color: vColor,
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    vTitle,
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      color: vs.hasEverVerified ? p.textPrimary : p.textSecondary,
                                                      fontSize: 10.2,
                                                      fontWeight: FontWeight.w800,
                                                      height: 1.12,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                                    decoration: BoxDecoration(
                                                      color: p.income,
                                                      borderRadius: BorderRadius.circular(7),
                                                    ),
                                                    child: const Text(
                                                      'Verify',
                                                      style: TextStyle(
                                                        color: Color(0xFF0A0F14),
                                                        fontSize: 9.8,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(19)),
                                        onTap: () => _editVerifyDaysDialog(context, account),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(vertical: 5),
                                          decoration: BoxDecoration(
                                            color: p.bg.withValues(alpha: 0.25),
                                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(19)),
                                          ),
                                          child: Text(
                                            'Valid ${vs.validDays}d',
                                            textAlign: TextAlign.center,
                                            style: numericStyle(color: p.textSecondary, size: 9.5, weight: FontWeight.w700),
                                          ),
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
                    if (isCard && defaultPayAcc != null) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => showAddTxSheet(
                          context,
                          ctrl: ctrl,
                          initialType: TxnType.transfer,
                          preselectedAccountId: defaultPayAcc.id,
                          preselectedToAccountId: account.id,
                          initialAmount: (split != null && split.billed > 0) ? split.billed : null,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            children: [
                              AccountLogoBadge(account: defaultPayAcc, size: 18, radius: 5),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Pay via ${defaultPayAcc.name}',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, size: 16, color: p.textTertiary),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (account.group == AccountGroup.loan && account.customGroupKey == null)
                      LoanSummaryPanel(
                        ctrl: ctrl,
                        account: account,
                        accountTxns: allTxns,
                      ),
                    if (ctrl.isInvestmentAccount(account))
                      InvestmentSummaryPanel(
                        ctrl: ctrl,
                        account: account,
                        accountTxns: allTxns,
                      ),
                    const SizedBox(height: 8),

                    // Collapsible Scoped Last 30 Days Activity Bar Chart + Enlarge Modal
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: _chartExpanded
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: LedgrCard(
                                radius: 16,
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                                child: Last30DaysBarChart(
                                  series: barSeries,
                                  title: isCard ? 'LAST 30 DAYS · CARD SPEND' : 'LAST 30 DAYS · FLOW',
                                  formatter: (v) => ctrl.fmtCompact(v),
                                  height: 46,
                                  showIncome: _chartShowIncome,
                                  showExpense: _chartShowExpense,
                                  onToggleIncome: (v) => setState(() => _chartShowIncome = v),
                                  onToggleExpense: (v) => setState(() => _chartShowExpense = v),
                                  onEnlarge: () => showExpandedDailyBarsModal(
                                    context,
                                    ctrl: ctrl,
                                    accountId: account.id,
                                    titleOverride: '${account.name} · HISTORY',
                                    defaultShowIncome: _chartShowIncome,
                                    defaultShowExpense: _chartShowExpense,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _chartExpanded = !_chartExpanded),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _chartExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                  size: 14,
                                  color: p.textTertiary,
                                ),
                                Text(
                                  _chartExpanded ? 'Hide chart' : 'Show 30d chart',
                                  style: TextStyle(color: p.textTertiary, fontSize: 9.8, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!(account.group == AccountGroup.loan && account.customGroupKey == null)) ...[
                          const SizedBox(width: 10),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              showPurchaseEmiSetupSheet(context, ctrl: ctrl, account: account);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.credit_score_rounded, size: 12.5, color: p.accent),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Log EMI',
                                    style: TextStyle(color: p.accent, fontSize: 10.0, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),

                    // Tappable Cycle / Month Switcher Bar (opens direct month jump picker!)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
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
                              onTap: () => _showMonthJumpPicker(
                                context,
                                account: account,
                                isCard: isCard,
                              ),
                              child: Column(
                                children: [
                                  Text(activeWin.subtitle, style: microLabel(p.textTertiary, size: 8.4, spacing: 1.0)),
                                  const SizedBox(height: 1),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          activeWin.title,
                                          style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w800),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Icon(Icons.arrow_drop_down_rounded, size: 17, color: p.textSecondary),
                                    ],
                                  ),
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
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Finger-following Swipeable PageView for Monthly (accounts) or Billing Cycle (cards)
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  physics: _selecting ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                  onPageChanged: (page) {
                    HapticFeedback.selectionClick();
                    setState(() => _currentPage = page);
                  },
                  itemBuilder: (_, page) {
                    final win = _windowForPage(page, isCard: isCard, account: account);
                    final pageTxns = allTxns
                        .where((t) => !t.date.isBefore(win.start) && t.date.isBefore(win.endExclusive))
                        .toList();
                    final cycleFlow = _dayFlow(pageTxns, isLiab);

                    final grouped = <String, List<Txn>>{};
                    for (final tx in pageTxns) {
                      final k = DateFormat('yyyy-MM-dd').format(tx.date);
                      grouped.putIfAbsent(k, () => []).add(tx);
                    }
                    final dayKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
                      children: [
                        if (!(account.group == AccountGroup.loan && account.customGroupKey == null))
                          PurchaseEmiBanner(ctrl: ctrl, account: account),
                        // Period summary pill (always displays both In & Out)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '${pageTxns.length} ${pageTxns.length == 1 ? 'ENTRY' : 'ENTRIES'}',
                                style: microLabel(p.textTertiary, size: 8.8),
                              ),
                              const Spacer(),
                              Text(
                                ctrl.fmt(cycleFlow.inflow),
                                style: numericStyle(
                                  color: cycleFlow.inflow != 0
                                      ? (isLiab ? p.expense : p.income)
                                      : p.textTertiary,
                                  size: 11.8,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                ctrl.fmt(cycleFlow.outflow),
                                style: numericStyle(
                                  color: cycleFlow.outflow != 0
                                      ? (isLiab ? p.income : p.expense)
                                      : p.textTertiary,
                                  size: 11.8,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (pageTxns.isEmpty)
                          LedgrCard(
                            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                            child: Column(
                              children: [
                                Icon(Icons.receipt_long_outlined, color: p.textTertiary, size: 30),
                                const SizedBox(height: 8),
                                Text(
                                  isCard ? 'No card transactions in this billing cycle.' : 'No transactions in this month.',
                                  style: TextStyle(color: p.textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isCard ? 'Swipe left/right to browse other cycles.' : 'Swipe left/right to browse other months.',
                                  style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                                ),
                              ],
                            ),
                          )
                        else
                          ...dayKeys.map((k) {
                            final dayList = grouped[k]!;
                            final date = dayList.first.date;
                            final flow = _dayFlow(dayList, isLiab);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: LedgrCard(
                                padding: EdgeInsets.zero,
                                radius: 20,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(19),
                                  child: Column(
                                    children: [
                                      // Distinctly tinted Day Header (always shows BOTH Income & Expense)
                                      Container(
                                        color: p.isOled
                                            ? const Color(0xFF14141C)
                                            : (p.isDark ? p.surfaceElevated : const Color(0xFFF0F2FA)),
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
                                              ctrl.fmt(flow.inflow),
                                              style: numericStyle(
                                                color: flow.inflow != 0
                                                    ? (isLiab ? p.expense : p.income)
                                                    : (isLiab ? p.expense : p.income).withValues(alpha: 0.45),
                                                size: 11.8,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              ctrl.fmt(flow.outflow),
                                              style: numericStyle(
                                                color: flow.outflow != 0
                                                    ? (isLiab ? p.income : p.expense)
                                                    : (isLiab ? p.income : p.expense).withValues(alpha: 0.45),
                                                size: 11.8,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Divider(height: 1, color: p.borderStrong),
                                      ...List.generate(dayList.length, (i) {
                                        final tx = dayList[i];
                                        final balAfter = runningBalances[tx.id];

                                        Color? colorOverride;
                                        if (tx.type == TxnType.transfer) {
                                          final isIncoming = tx.toAccountId == widget.accountId && tx.accountId != widget.accountId;
                                          colorOverride = isIncoming ? p.income : p.transfer;
                                        }

                                        return Column(
                                          children: [
                                            TxRow(
                                              tx: tx,
                                              account: ctrl.accountMap[tx.accountId],
                                              toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                                              category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                                              amountText: ctrl.fmt(tx.amount),
                                              amountColorOverride: colorOverride,
                                              balanceAfterText: balAfter != null ? ctrl.fmt(balAfter, showDecimals: false) : null,
                                              enableSwipeActions: ctrl.swipeMode == SwipeMode.rowActions && !_selecting,
                                              selectionMode: _selecting,
                                              isSelected: _selectedIds.contains(tx.id),
                                              onLongPress: () => _toggleSelect(tx.id),
                                              onTap: _selecting
                                                  ? () => _toggleSelect(tx.id)
                                                  : () => showTxReceiptSheet(
                                                        context,
                                                        ctrl: ctrl,
                                                        tx: tx,
                                                        balanceAfterText: balAfter != null ? ctrl.fmt(balAfter, showDecimals: false) : null,
                                                      ),
                                              onDelete: () => ctrl.deleteTransaction(tx),
                                              onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                                            ),
                                            if (i != dayList.length - 1)
                                              Divider(height: 1, indent: 70, endIndent: 16, color: p.border),
                                          ],
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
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
