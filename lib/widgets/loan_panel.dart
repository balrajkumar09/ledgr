import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/loan_models.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../services/loan_engine.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/entity_pickers.dart';
import '../widgets/motion.dart';

final DateFormat _kLoanDateFmt = DateFormat('d MMM yyyy');
final DateFormat _kLoanMonthYrFmt = DateFormat('MMM yyyy');

/// Dedicated Loan dashboard & smart actions rendered inside [AccountDetailScreen]
/// strictly for built-in `AccountGroup.loan` accounts. Zero impact on other accounts.
class LoanSummaryPanel extends StatefulWidget {
  const LoanSummaryPanel({
    super.key,
    required this.ctrl,
    required this.account,
    required this.accountTxns,
  });

  final AppController ctrl;
  final Account account;
  final List<Txn> accountTxns;

  @override
  State<LoanSummaryPanel> createState() => _LoanSummaryPanelState();
}

class _LoanSummaryPanelState extends State<LoanSummaryPanel> {
  bool _expanded = false;
  bool _simExpanded = false;
  final _lumpCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();

  @override
  void dispose() {
    _lumpCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final acc = widget.account;
    final meta = ctrl.loanMetaFor(acc.id);

    if (meta == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.accent.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.calculate_rounded, color: p.accent, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Smart Loan Tracking',
                      style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Track floating rates, auto-split EMIs, interest transfers & amortization schedule.',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onPressed: () => showLoanConfigSheet(context, ctrl: ctrl, account: acc),
                child: const Text('Setup', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      );
    }

    final summary = LoanEngine.summary(meta: meta, account: acc, accountTxns: widget.accountTxns);
    final rate = LoanEngine.activeRateOn(meta, DateTime.now());
    final due = LoanEngine.emiDueStatus(meta: meta, accountTxns: widget.accountTxns);
    final proj = LoanEngine.projectPayoff(meta: meta, outstandingBalance: summary.outstanding);

    final lump = double.tryParse(_lumpCtrl.text.trim()) ?? 0;
    final extra = double.tryParse(_extraCtrl.text.trim()) ?? 0;
    final cmp = (lump > 0 || extra > 0)
        ? LoanEngine.comparePrepayment(
            meta: meta,
            outstandingBalance: summary.outstanding,
            lumpSumPrepay: lump,
            extraMonthly: extra,
          )
        : null;

    final dueColor = due.isOverdue
        ? p.expense
        : (due.paidThisCycle ? p.income : (due.isDueSoon ? p.warning : p.accent));

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          if (summary.hasNegativeBalanceWarning)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.warning.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: p.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Built-in Loan accounts expect a positive owed amount so Net Worth subtracts it accurately.',
                      style: TextStyle(color: p.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      await ctrl.flipAccountBalancePositive(acc);
                    },
                    child: Text(
                      'Fix Sign',
                      style: TextStyle(color: p.warning, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.borderStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Collapsible Header (always shows status pill + % paid + expand chevron)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _expanded = !_expanded);
                  },
                  child: Row(
                    children: [
                      Text('LOAN TRACKER', style: microLabel(p.accent, size: 9.0, spacing: 1.1)),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: dueColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: dueColor.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          due.statusText,
                          style: TextStyle(color: dueColor, fontSize: 9.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const Spacer(),
                      if (!_expanded) ...[
                        Text(
                          '${(summary.progressPct * 100).toStringAsFixed(0)}%',
                          style: numericStyle(color: p.income, size: 11.2, weight: FontWeight.w800),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (_expanded)
                        BouncyTap(
                          onTap: () => showLoanConfigSheet(context, ctrl: ctrl, account: acc, existing: meta),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: p.surfaceElevated,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.tune_rounded, size: 13, color: p.textSecondary),
                                const SizedBox(width: 4),
                                Text('Edit', style: TextStyle(color: p.textSecondary, fontSize: 10.6, fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),

                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_expanded
                      ? const SizedBox(width: double.infinity, height: 0)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 10),
                            // Progress bar + Next EMI # indicator
                            Row(
                              children: [
                                Text(
                                  '${(summary.progressPct * 100).toStringAsFixed(1)}% paid off',
                                  style: numericStyle(color: p.textPrimary, size: 12.8, weight: FontWeight.w800),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Next #${summary.nextEmiNumber}',
                                    style: TextStyle(color: p.accent, fontSize: 9.6, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${ctrl.fmtCompact(summary.principalPaid)} / ${ctrl.fmtCompact(summary.totalDisbursed)}',
                                  style: TextStyle(color: p.textTertiary, fontSize: 10.6, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: LinearProgressIndicator(
                                value: summary.progressPct,
                                minHeight: 7,
                                backgroundColor: p.surfaceElevated,
                                valueColor: AlwaysStoppedAnimation(p.income),
                              ),
                            ),
                            if (summary.sanctionedAmount > 0 || summary.totalPrepayments > 0) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: p.border),
                                ),
                                child: Row(
                                  children: [
                                    if (summary.sanctionedAmount > 0) ...[
                                      Expanded(
                                        child: Text(
                                          'Sanctioned ${ctrl.fmtCompact(summary.sanctionedAmount)}',
                                          style: TextStyle(color: p.textSecondary, fontSize: 10.4, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'Disb. ${ctrl.fmtCompact(summary.totalDisbursed)}',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(color: p.accent, fontSize: 10.4, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'Undisb. ${ctrl.fmtCompact(summary.remainingToDisburse)}',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(color: p.warning, fontSize: 10.4, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ] else
                                      Expanded(
                                        child: Text(
                                          'Prepayments recorded: ${ctrl.fmt(summary.totalPrepayments)}',
                                          style: TextStyle(color: p.income, fontSize: 10.6, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (summary.sanctionedAmount > 0 && summary.totalPrepayments > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4, left: 2),
                                  child: Text(
                                    'Prepayments so far: ${ctrl.fmt(summary.totalPrepayments)}',
                                    style: TextStyle(color: p.income, fontSize: 10.2, fontWeight: FontWeight.w700),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 10),

                            // Metrics grid (2x2 compact)
                            Row(
                              children: [
                                Expanded(
                                  child: _metricTile(
                                    p,
                                    'RATE (${meta.interestMode.shortLabel.toUpperCase()})',
                                    meta.interestMode == LoanInterestMode.manualOnly ? 'Manual' : '${rate.toStringAsFixed(2)}% p.a.',
                                    p.accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _metricTile(
                                    p,
                                    'MONTHLY EMI',
                                    meta.emiAmount > 0 ? ctrl.fmt(meta.emiAmount) : 'Not set',
                                    p.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _metricTile(
                                    p,
                                    'INTEREST TRACKED',
                                    ctrl.fmt(summary.interestPaid),
                                    p.expense,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _metricTile(
                                    p,
                                    'EST. PAYOFF',
                                    proj.isNeverPayingOff
                                        ? 'EMI too low'
                                        : (proj.payoffDate != null
                                            ? '${_kLoanMonthYrFmt.format(proj.payoffDate!)} (${proj.monthsRemaining}m)'
                                            : 'Paid off'),
                                    proj.isNeverPayingOff ? p.warning : p.income,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 11),

                            // Primary Action Row (3 clean actions)
                            Row(
                              children: [
                                Expanded(
                                  child: _actionBtn(
                                    p,
                                    icon: Icons.payments_rounded,
                                    label: 'Log EMI',
                                    color: p.accent,
                                    filled: true,
                                    onTap: () => showLogLoanEmiSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: _actionBtn(
                                    p,
                                    icon: Icons.bolt_rounded,
                                    label: 'Prepay',
                                    color: p.income,
                                    onTap: () => showLoanPrepaymentSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: _actionBtn(
                                    p,
                                    icon: Icons.account_balance_wallet_outlined,
                                    label: 'Disburse',
                                    color: p.warning,
                                    onTap: () => showLoanDisbursementSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Secondary Action Row (compact subtle pills)
                            Row(
                              children: [
                                Expanded(
                                  child: _miniActionPill(
                                    p,
                                    icon: Icons.percent_rounded,
                                    label: 'Rate',
                                    color: p.accent,
                                    onTap: () => showLoanRateChangeSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _miniActionPill(
                                    p,
                                    icon: Icons.sync_rounded,
                                    label: 'Sync Bal.',
                                    color: p.textSecondary,
                                    onTap: () => showSyncLoanBalanceSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _miniActionPill(
                                    p,
                                    icon: Icons.swap_horiz_rounded,
                                    label: 'Interest',
                                    color: p.expense,
                                    onTap: () => showPostLoanInterestSheet(context, ctrl: ctrl, account: acc, meta: meta),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Full Amortization Schedule + Prepayment Simulator Popup Button
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: p.accent,
                                  side: BorderSide(color: p.accent.withValues(alpha: 0.45)),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.calendar_view_month_rounded, size: 17),
                                label: const Text(
                                  'EMI Schedule & Prepayment Simulator',
                                  style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800),
                                ),
                                onPressed: () => showLoanScheduleSheet(
                                  context,
                                  ctrl: ctrl,
                                  account: acc,
                                  meta: meta,
                                ),
                              ),
                            ),

                            // Quick inline Prepayment Simulator toggle
                            const SizedBox(height: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _simExpanded = !_simExpanded);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                                child: Row(
                                  children: [
                                    Icon(Icons.trending_down_rounded, size: 15, color: p.income),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Quick Prepay Check',
                                      style: TextStyle(color: p.textSecondary, fontSize: 11.4, fontWeight: FontWeight.w700),
                                    ),
                                    if (proj.totalRemainingInterest > 0) ...[
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '· Est. rem. int. ${ctrl.fmtCompact(proj.totalRemainingInterest)}',
                                          style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ] else
                                      const Spacer(),
                                    AnimatedRotation(
                                      turns: _simExpanded ? 0.5 : 0.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: p.textTertiary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: !_simExpanded
                                  ? const SizedBox(width: double.infinity, height: 0)
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextField(
                                                  controller: _lumpCtrl,
                                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                  onChanged: (_) => setState(() {}),
                                                  style: TextStyle(color: p.textPrimary, fontSize: 13),
                                                  decoration: _miniInputDeco(p, 'Lump-sum prepay'),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: TextField(
                                                  controller: _extraCtrl,
                                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                  onChanged: (_) => setState(() {}),
                                                  style: TextStyle(color: p.textPrimary, fontSize: 13),
                                                  decoration: _miniInputDeco(p, 'Extra / month'),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (cmp != null && cmp.valid) ...[
                                            const SizedBox(height: 8),
                                            Container(
                                              width: double.infinity,
                                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: p.income.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(11),
                                                border: Border.all(color: p.income.withValues(alpha: 0.35)),
                                              ),
                                              child: Text(
                                                'Saves ${ctrl.fmt(cmp.interestSaved)} in interest & ${cmp.monthsSaved} months'
                                                '${cmp.newPayoffDate != null ? ' · Done ${_kLoanMonthYrFmt.format(cmp.newPayoffDate!)}' : ''}',
                                                style: TextStyle(color: p.income, fontSize: 11.4, fontWeight: FontWeight.w800),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile(LedgrPalette p, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: microLabel(p.textTertiary, size: 7.8, spacing: 0.8), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            value,
            style: numericStyle(color: color, size: 12.6, weight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(
    LedgrPalette p, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return BouncyTap(
      scaleFactor: 0.95,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: filled ? color : color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: filled ? color : color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: filled ? Colors.white : color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: filled ? Colors.white : color,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniActionPill(
    LedgrPalette p, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return BouncyTap(
      scaleFactor: 0.96,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6.5, horizontal: 6),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: TextStyle(color: p.textPrimary, fontSize: 10.6, fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _miniInputDeco(LedgrPalette p, String label) => InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 11),
        isDense: true,
        filled: true,
        fillColor: p.surfaceElevated,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
      );
}

/// Fully customizable Loan configuration & floating rate-history sheet.
Future<void> showLoanConfigSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  LoanMeta? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LoanConfigSheet(ctrl: ctrl, account: account, existing: existing),
  );
}

class _LoanConfigSheet extends StatefulWidget {
  const _LoanConfigSheet({required this.ctrl, required this.account, this.existing});
  final AppController ctrl;
  final Account account;
  final LoanMeta? existing;

  @override
  State<_LoanConfigSheet> createState() => _LoanConfigSheetState();
}

class _LoanConfigSheetState extends State<_LoanConfigSheet> {
  late final TextEditingController _origCtrl;
  late final TextEditingController _sanctionedCtrl;
  late final TextEditingController _emiCtrl;
  late final TextEditingController _dueDayCtrl;
  late final TextEditingController _tenureCtrl;
  late final TextEditingController _emiOffsetCtrl;
  late final TextEditingController _alertDaysCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _startDate;
  late LoanInterestMode _mode;
  late bool _enableAlert;
  String? _defaultPayAccId;
  String? _disbAccId;
  String? _interestAccId;
  String? _intCatId;
  String? _intSub;
  late List<LoanRateChange> _rates;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    String initialOrigText;
    if (e != null) {
      initialOrigText = e.originalPrincipal > 0 ? e.originalPrincipal.toStringAsFixed(0) : '0';
    } else {
      final probeMeta = LoanMeta(accountId: widget.account.id, startDate: DateTime.now());
      double existingDisb = 0;
      for (final tx in widget.ctrl.transactionsForAccount(widget.account.id)) {
        if (LoanEngine.isDisbursementTxn(tx, probeMeta, widget.account.id)) {
          existingDisb += tx.amount;
        }
      }
      final preLedgr = (widget.account.balance - existingDisb).clamp(0.0, double.infinity);
      initialOrigText = preLedgr > 0 ? preLedgr.toStringAsFixed(0) : '0';
    }
    _origCtrl = TextEditingController(text: initialOrigText);
    _sanctionedCtrl = TextEditingController(
      text: e != null && e.sanctionedAmount > 0 ? e.sanctionedAmount.toStringAsFixed(0) : '',
    );
    _emiCtrl = TextEditingController(text: e != null && e.emiAmount > 0 ? e.emiAmount.toStringAsFixed(0) : '');
    _dueDayCtrl = TextEditingController(text: (e?.dueDay ?? 5).toString());
    _tenureCtrl = TextEditingController(text: e?.tenureMonths?.toString() ?? '');
    _emiOffsetCtrl = TextEditingController(
      text: e != null && e.paidEmiCountOffset > 0 ? e.paidEmiCountOffset.toString() : '',
    );
    _alertDaysCtrl = TextEditingController(text: (e?.alertDaysBefore ?? 5).toString());
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _startDate = e?.startDate ?? DateTime.now();
    _mode = e?.interestMode ?? LoanInterestMode.reducingMonthly;
    _enableAlert = e?.enableDueAlert ?? true;
    _defaultPayAccId = e?.defaultPayAccountId;
    _disbAccId = e?.disbursementAccountId;
    _interestAccId = e?.interestAccountId;
    _intCatId = e?.interestCategoryId ?? widget.ctrl.defaultLoanInterestCategoryId();
    _intSub = e?.interestSubcategory;
    _rates = e != null ? List<LoanRateChange>.from(e.sortedRates) : [];
  }

  @override
  void dispose() {
    _origCtrl.dispose();
    _sanctionedCtrl.dispose();
    _emiCtrl.dispose();
    _dueDayCtrl.dispose();
    _tenureCtrl.dispose();
    _emiOffsetCtrl.dispose();
    _alertDaysCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _addOrEditRate([int? idx]) async {
    final p = context.p;
    final curr = idx != null ? _rates[idx] : null;
    final rateCtrl = TextEditingController(text: curr != null ? curr.annualRatePct.toString() : '');
    final noteCtrl = TextEditingController(text: curr?.note ?? '');
    DateTime eff = curr?.effectiveDate ?? DateTime.now();

    final res = await showDialog<LoanRateChange>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: p.surface,
          title: Text(curr == null ? 'Add Interest Rate' : 'Edit Rate Change', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: rateCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(color: p.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Annual Interest Rate (% p.a.)',
                  filled: true,
                  fillColor: p.surfaceElevated,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.calendar_today_rounded, color: p.accent, size: 18),
                title: Text('Effective From', style: TextStyle(color: p.textSecondary, fontSize: 12)),
                trailing: Text(_kLoanDateFmt.format(eff), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: eff,
                    firstDate: DateTime(1995),
                    lastDate: DateTime(2040),
                  );
                  if (picked != null) setD(() => eff = picked);
                },
              ),
              TextField(
                controller: noteCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: p.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Note (optional, e.g. Repo hike)',
                  filled: true,
                  fillColor: p.surfaceElevated,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent),
              onPressed: () {
                final r = double.tryParse(rateCtrl.text.trim());
                if (r == null || r < 0) return;
                Navigator.pop(
                  ctx,
                  LoanRateChange(
                    effectiveDate: eff,
                    annualRatePct: r,
                    note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
    rateCtrl.dispose();
    noteCtrl.dispose();
    if (res != null) {
      setState(() {
        if (idx != null) {
          _rates[idx] = res;
        } else {
          _rates.add(res);
        }
        _rates.sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
      });
    }
  }

  Future<void> _save() async {
    final orig = double.tryParse(_origCtrl.text.trim()) ?? 0;
    final sanctioned = double.tryParse(_sanctionedCtrl.text.trim()) ?? 0;
    final emi = double.tryParse(_emiCtrl.text.trim()) ?? 0;
    final dueDay = (int.tryParse(_dueDayCtrl.text.trim()) ?? 5).clamp(1, 31);
    final tenure = int.tryParse(_tenureCtrl.text.trim());
    final emiOffset = (int.tryParse(_emiOffsetCtrl.text.trim()) ?? 0).clamp(0, 1000);
    final alertDays = (int.tryParse(_alertDaysCtrl.text.trim()) ?? 5).clamp(1, 15);

    final meta = LoanMeta(
      accountId: widget.account.id,
      originalPrincipal: orig,
      sanctionedAmount: sanctioned,
      startDate: _startDate,
      emiAmount: emi,
      dueDay: dueDay,
      defaultPayAccountId: _defaultPayAccId,
      disbursementAccountId: _disbAccId,
      interestAccountId: _interestAccId,
      interestCategoryId: _intCatId,
      interestSubcategory: _intSub,
      interestMode: _mode,
      tenureMonths: tenure != null && tenure > 0 ? tenure : null,
      paidEmiCountOffset: emiOffset,
      enableDueAlert: _enableAlert,
      alertDaysBefore: alertDays,
      rateHistory: _rates,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );
    await widget.ctrl.saveLoanMeta(meta);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final payAcc = _defaultPayAccId != null ? widget.ctrl.accountMap[_defaultPayAccId!] : null;
    final disbAcc = _disbAccId != null ? widget.ctrl.accountMap[_disbAccId!] : null;
    final interestAcc = _interestAccId != null ? widget.ctrl.accountMap[_interestAccId!] : null;
    final intCat = _intCatId != null ? widget.ctrl.categoryMap[_intCatId!] : null;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
            child: Row(
              children: [
                Text('CONFIGURE LOAN · ${widget.account.name.toUpperCase()}', style: microLabel(p.accent, size: 9.2)),
                const Spacer(),
                IconButton(icon: Icon(Icons.close_rounded, color: p.textSecondary), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 6, 20, MediaQuery.of(context).viewInsets.bottom + 24),
              children: [
                Text(
                  'Changes here never alter existing transactions — they only update estimates, projections & defaults.',
                  style: TextStyle(color: p.textTertiary, fontSize: 11.4),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _field(p, _sanctionedCtrl, 'Sanctioned limit (opt.)', num: true)),
                    const SizedBox(width: 10),
                    Expanded(child: _field(p, _origCtrl, 'Pre-Ledgr disbursed', num: true)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
                  child: Text(
                    'Keep "Pre-Ledgr disbursed" at 0 if you log every disbursement as a transaction (avoids double counting).',
                    style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(p, _emiCtrl, 'Monthly EMI', num: true)),
                    const SizedBox(width: 10),
                    Expanded(child: _field(p, _dueDayCtrl, 'EMI due day (1–31)', intOnly: true)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(p, _tenureCtrl, 'Tenure months (opt.)', intOnly: true)),
                    const SizedBox(width: 10),
                    Expanded(child: _field(p, _emiOffsetCtrl, 'EMIs paid earlier', intOnly: true)),
                  ],
                ),
                const SizedBox(height: 12),
                Text('INTEREST CALCULATION', style: microLabel(p.textTertiary, size: 9.2)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: LoanInterestMode.values
                      .map((m) => ChoiceChip(
                            label: Text(m.shortLabel),
                            selected: _mode == m,
                            selectedColor: p.accent.withValues(alpha: 0.2),
                            backgroundColor: p.surfaceElevated,
                            side: BorderSide(color: _mode == m ? p.accent : p.border),
                            labelStyle: TextStyle(
                              color: _mode == m ? p.accent : p.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.8,
                            ),
                            onSelected: (_) => setState(() => _mode = m),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),
                _pickerRow(
                  p,
                  label: 'Start Date',
                  value: _kLoanDateFmt.format(_startDate),
                  icon: Icons.calendar_today_rounded,
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _startDate,
                      firstDate: DateTime(1995),
                      lastDate: DateTime(2040),
                    );
                    if (d != null) setState(() => _startDate = d);
                  },
                ),
                const SizedBox(height: 8),
                _pickerRow(
                  p,
                  label: 'Default Bank for EMI',
                  value: payAcc?.name ?? 'Ask every time',
                  icon: Icons.account_balance_rounded,
                  onTap: () async {
                    final id = await showAccountPickerSheet(
                      context,
                      ctrl: widget.ctrl,
                      selectedAccountId: _defaultPayAccId,
                      title: 'DEFAULT EMI BANK ACCOUNT',
                    );
                    if (id != null) setState(() => _defaultPayAccId = id);
                  },
                ),
                const SizedBox(height: 8),
                _pickerRow(
                  p,
                  label: 'Default Disbursement Account',
                  value: disbAcc?.name ?? 'Same as EMI bank / ask',
                  icon: Icons.account_balance_wallet_outlined,
                  onClear: _disbAccId != null ? () => setState(() => _disbAccId = null) : null,
                  onTap: () async {
                    final id = await showAccountPickerSheet(
                      context,
                      ctrl: widget.ctrl,
                      selectedAccountId: _disbAccId,
                      title: 'DISBURSEMENT CREDIT ACCOUNT',
                    );
                    if (id != null && id != widget.account.id) setState(() => _disbAccId = id);
                  },
                ),
                const SizedBox(height: 8),
                _pickerRow(
                  p,
                  label: 'Interest Account (Transfer To)',
                  value: interestAcc?.name ?? 'Not set (logs as expense)',
                  icon: Icons.swap_horiz_rounded,
                  onClear: _interestAccId != null ? () => setState(() => _interestAccId = null) : null,
                  onTap: () async {
                    final id = await showAccountPickerSheet(
                      context,
                      ctrl: widget.ctrl,
                      selectedAccountId: _interestAccId,
                      title: 'INTEREST TRANSFER ACCOUNT',
                    );
                    if (id != null && id != widget.account.id) {
                      setState(() => _interestAccId = id);
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                  child: Text(
                    interestAcc != null
                        ? 'Interest logs as a Transfer: ${widget.account.name} → ${interestAcc.name}.'
                        : 'Pick a simple "Other" account to track loan interest via Transfer instead of Expense.',
                    style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                  ),
                ),
                const SizedBox(height: 8),
                _pickerRow(
                  p,
                  label: 'Fallback Interest Expense Category',
                  value: intCat != null
                      ? '${intCat.name}${_intSub != null ? ' · $_intSub' : ''}'
                      : 'Select category',
                  icon: Icons.category_rounded,
                  onTap: () async {
                    final res = await showCategoryPickerSheet(
                      context,
                      ctrl: widget.ctrl,
                      type: TxnType.expense,
                      selectedCategoryId: _intCatId,
                      selectedSubcategory: _intSub,
                    );
                    if (res != null) {
                      setState(() {
                        _intCatId = res.categoryId;
                        _intSub = res.subcategory;
                      });
                    }
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('FLOATING RATE HISTORY', style: microLabel(p.textTertiary, size: 9.2)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _addOrEditRate(),
                      icon: Icon(Icons.add_rounded, size: 16, color: p.accent),
                      label: Text('Add Rate', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ],
                ),
                if (_rates.isEmpty)
                  Text(
                    'No interest rate added yet. Tap "Add Rate" to track starting rate & future changes.',
                    style: TextStyle(color: p.textTertiary, fontSize: 11.4),
                  )
                else
                  for (var i = 0; i < _rates.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Text(
                            '${_rates[i].annualRatePct.toStringAsFixed(2)}%',
                            style: numericStyle(color: p.accent, size: 14, weight: FontWeight.w900),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'From ${_kLoanDateFmt.format(_rates[i].effectiveDate)}',
                                  style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                if (_rates[i].note != null)
                                  Text(_rates[i].note!, style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.edit_outlined, size: 17, color: p.textSecondary),
                            onPressed: () => _addOrEditRate(i),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.delete_outline_rounded, size: 17, color: p.expense),
                            onPressed: () => setState(() => _rates.removeAt(i)),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Home Screen EMI Due Alert', style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text('Show banner before EMI due date if unpaid', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                  value: _enableAlert,
                  activeThumbColor: p.accent,
                  onChanged: (v) => setState(() => _enableAlert = v),
                ),
                if (_enableAlert) ...[
                  const SizedBox(height: 6),
                  _field(p, _alertDaysCtrl, 'Alert lead days before due date (1–15)', intOnly: true),
                ],
                const SizedBox(height: 10),
                _field(p, _noteCtrl, 'Loan note / account reference (optional)'),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _save,
                  child: const Text('Save Loan Settings', style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
                if (widget.existing != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await widget.ctrl.deleteLoanMeta(widget.account.id);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text('Disable loan tracking (keeps history)', style: TextStyle(color: p.expense, fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(LedgrPalette p, TextEditingController c, String label, {bool num = false, bool intOnly = false}) => TextField(
        controller: c,
        keyboardType: intOnly
            ? TextInputType.number
            : (num ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text),
        textCapitalization: (!num && !intOnly) ? TextCapitalization.sentences : TextCapitalization.none,
        style: TextStyle(color: p.textPrimary, fontSize: 13.5),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: p.textSecondary, fontSize: 12),
          filled: true,
          fillColor: p.surfaceElevated,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
        ),
      );

  Widget _pickerRow(
    LedgrPalette p, {
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) =>
      InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: p.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
                    Text(value, style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Clear',
                  icon: Icon(Icons.close_rounded, color: p.textTertiary, size: 17),
                  onPressed: onClear,
                ),
              Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 19),
            ],
          ),
        ),
      );
}

/// Logs an EMI using customizable Principal + Interest split (two modes: split at bank vs single bank debit).
Future<void> showLogLoanEmiSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LogLoanEmiSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _LogLoanEmiSheet extends StatefulWidget {
  const _LogLoanEmiSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_LogLoanEmiSheet> createState() => _LogLoanEmiSheetState();
}

class _LogLoanEmiSheetState extends State<_LogLoanEmiSheet> {
  late DateTime _date;
  String? _bankId;
  String? _interestAccId;
  String? _catId;
  String? _sub;
  bool _singleBankDebit = true;
  late final TextEditingController _prinCtrl;
  late final TextEditingController _intCtrl;
  late final TextEditingController _noteCtrl;
  late int _emiNumber;

  @override
  void initState() {
    super.initState();
    _date = DateTime.now();
    _bankId = widget.meta.defaultPayAccountId ??
        widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id;
    _interestAccId = widget.meta.interestAccountId;
    _catId = widget.meta.interestCategoryId ?? widget.ctrl.defaultLoanInterestCategoryId();
    _sub = widget.meta.interestSubcategory;
    _emiNumber = LoanEngine.nextEmiNumber(
      widget.meta,
      widget.ctrl.transactionsForAccount(widget.account.id),
    );
    final split = LoanEngine.estimateEmiSplit(
      meta: widget.meta,
      outstandingBalance: widget.account.balance,
      paymentDate: _date,
    );
    _prinCtrl = TextEditingController(text: split.principal > 0 ? split.principal.toStringAsFixed(2) : '');
    _intCtrl = TextEditingController(text: split.interest > 0 ? split.interest.toStringAsFixed(2) : '');
    _noteCtrl = TextEditingController(text: '${widget.account.name} · EMI #$_emiNumber');
  }

  @override
  void dispose() {
    _prinCtrl.dispose();
    _intCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final bankId = _bankId;
    if (bankId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a bank account')));
      return;
    }
    final prin = double.tryParse(_prinCtrl.text.trim()) ?? 0;
    final intr = double.tryParse(_intCtrl.text.trim()) ?? 0;
    final total = prin + intr;
    if (total <= 0) return;
    final note = _noteCtrl.text.trim();
    final now = DateTime.now();
    final txns = <Txn>[];
    final intAccId = _interestAccId;

    if (_singleBankDebit) {
      // One full Bank -> Loan transfer (matches bank statement 1:1)
      txns.add(Txn(
        id: generateId('tx'),
        type: TxnType.transfer,
        amount: total,
        accountId: bankId,
        toAccountId: widget.account.id,
        date: _date,
        note: note.isEmpty ? '${widget.account.name} EMI' : note,
        createdAt: now,
      ));
      if (intr > 0) {
        if (intAccId != null && intAccId != widget.account.id) {
          // Interest recorded as Transfer: Loan -> Interest Account
          txns.add(Txn(
            id: generateId('tx'),
            type: TxnType.transfer,
            amount: intr,
            accountId: widget.account.id,
            toAccountId: intAccId,
            date: _date,
            note: '${widget.account.name} · EMI #$_emiNumber Interest',
            createdAt: now,
          ));
        } else {
          txns.add(Txn(
            id: generateId('tx'),
            type: TxnType.expense,
            amount: intr,
            accountId: widget.account.id,
            categoryId: _catId,
            subcategory: _sub,
            date: _date,
            note: '${widget.account.name} · EMI #$_emiNumber Interest',
            createdAt: now,
          ));
        }
      }
    } else {
      // Split at Bank: Transfer Principal + Interest Transfer (or Expense fallback)
      if (prin > 0) {
        txns.add(Txn(
          id: generateId('tx'),
          type: TxnType.transfer,
          amount: prin,
          accountId: bankId,
          toAccountId: widget.account.id,
          date: _date,
          note: note.isEmpty ? '${widget.account.name} · EMI #$_emiNumber Principal' : '$note (Principal)',
          createdAt: now,
        ));
      }
      if (intr > 0) {
        if (intAccId != null && intAccId != bankId) {
          txns.add(Txn(
            id: generateId('tx'),
            type: TxnType.transfer,
            amount: intr,
            accountId: bankId,
            toAccountId: intAccId,
            date: _date,
            note: note.isEmpty ? '${widget.account.name} · EMI #$_emiNumber Interest' : '$note (Interest)',
            createdAt: now,
          ));
        } else {
          txns.add(Txn(
            id: generateId('tx'),
            type: TxnType.expense,
            amount: intr,
            accountId: bankId,
            categoryId: _catId,
            subcategory: _sub,
            date: _date,
            note: note.isEmpty ? '${widget.account.name} · EMI #$_emiNumber Interest' : '$note (Interest)',
            createdAt: now,
          ));
        }
      }
    }
    await widget.ctrl.addTransactionsBatch(txns);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final prin = double.tryParse(_prinCtrl.text.trim()) ?? 0;
    final intr = double.tryParse(_intCtrl.text.trim()) ?? 0;
    final total = prin + intr;
    final bankAcc = _bankId != null ? widget.ctrl.accountMap[_bankId!] : null;
    final intAcc = _interestAccId != null ? widget.ctrl.accountMap[_interestAccId!] : null;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('LOG LOAN EMI · ${widget.account.name.toUpperCase()}', style: microLabel(p.accent)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('EMI #$_emiNumber', style: TextStyle(color: p.accent, fontSize: 10.6, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SlidingSegmentedPill<bool>(
              values: const [true, false],
              labels: const ['Single Bank Debit', 'Split at Bank'],
              selected: _singleBankDebit,
              height: 36,
              fontSize: 11.2,
              onChanged: (v) => setState(() => _singleBankDebit = v),
            ),
            const SizedBox(height: 6),
            Text(
              _singleBankDebit
                  ? (intAcc != null
                      ? 'Full EMI transfer (Bank → Loan) + Interest transfer (Loan → ${intAcc.name}).'
                      : 'Full EMI transfer (Bank → Loan) + Interest expense on Loan account.')
                  : (intAcc != null
                      ? 'Principal transfer (Bank → Loan) + Interest transfer (Bank → ${intAcc.name}).'
                      : 'Principal transfer (Bank → Loan) + Interest expense from Bank.'),
              style: TextStyle(color: p.textTertiary, fontSize: 10.8),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _prinCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: p.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Principal',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _intCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: p.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Interest',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: p.border),
              ),
              child: Text(
                'Total EMI: ${widget.ctrl.fmt(total)}  ·  New Est. Loan Bal: ${widget.ctrl.fmt((widget.account.balance - prin).clamp(0, double.infinity))}',
                style: numericStyle(color: p.textPrimary, size: 11.8, weight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_balance_rounded, color: p.accent, size: 19),
              title: Text('Bank Account', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(bankAcc?.name ?? 'Tap to select', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
              onTap: () async {
                final id = await showAccountPickerSheet(context, ctrl: widget.ctrl, selectedAccountId: _bankId, title: 'PAY EMI FROM');
                if (id != null) setState(() => _bankId = id);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.swap_horiz_rounded, color: p.expense, size: 19),
              title: Text('Interest Account (Transfer To)', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(
                intAcc?.name ?? 'Not set (logs as Expense)',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_interestAccId != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 17, color: p.textTertiary),
                      onPressed: () => setState(() => _interestAccId = null),
                    ),
                  Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                ],
              ),
              onTap: () async {
                final id = await showAccountPickerSheet(
                  context,
                  ctrl: widget.ctrl,
                  selectedAccountId: _interestAccId,
                  title: 'INTEREST TRANSFER ACCOUNT',
                );
                if (id != null && id != widget.account.id) setState(() => _interestAccId = id);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_rounded, color: p.accent, size: 18),
              title: Text('Payment Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(_kLoanDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime(2035));
                if (d != null) setState(() => _date = d);
              },
            ),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: p.textPrimary),
              decoration: InputDecoration(
                labelText: 'Note',
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _submit,
                child: Text('Record EMI (${widget.ctrl.fmt(total)})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reconciles tracked loan balance against real bank statement using a single non-destructive adjustment entry.
Future<void> showSyncLoanBalanceSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SyncLoanBalanceSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _SyncLoanBalanceSheet extends StatefulWidget {
  const _SyncLoanBalanceSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_SyncLoanBalanceSheet> createState() => _SyncLoanBalanceSheetState();
}

class _SyncLoanBalanceSheetState extends State<_SyncLoanBalanceSheet> {
  final _actualCtrl = TextEditingController();
  final _noteCtrl = TextEditingController(text: 'Interest / rate reconciliation');
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _actualCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final actual = double.tryParse(_actualCtrl.text.trim());
    final diff = actual != null ? (actual - widget.account.balance) : 0.0;
    final intAcc = widget.meta.interestAccountId != null
        ? widget.ctrl.accountMap[widget.meta.interestAccountId!]
        : null;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SYNC WITH BANK STATEMENT', style: microLabel(p.income)),
          const SizedBox(height: 6),
          Text(
            'Tracked balance: ${widget.ctrl.fmt(widget.account.balance)}. Enter the real outstanding balance from your bank app — Ledgr logs ONE adjustment entry without modifying history.',
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _actualCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              labelText: 'Actual balance in bank app',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 10),
          if (actual != null && diff.abs() > 0.01)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: (diff > 0 ? p.expense : p.income).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (diff > 0 ? p.expense : p.income).withValues(alpha: 0.4)),
              ),
              child: Text(
                diff > 0
                    ? (intAcc != null
                        ? 'Will log ${widget.ctrl.fmt(diff)} Transfer (${widget.account.name} → ${intAcc.name})'
                        : 'Will log ${widget.ctrl.fmt(diff)} Expense on Loan (accrued interest / fee)')
                    : (intAcc != null
                        ? 'Will log ${widget.ctrl.fmt(-diff)} Transfer (${intAcc.name} → ${widget.account.name})'
                        : 'Will log ${widget.ctrl.fmt(-diff)} credit/reduction on Loan'),
                style: TextStyle(color: diff > 0 ? p.expense : p.income, fontSize: 11.8, fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.calendar_today_rounded, color: p.income, size: 18),
            title: Text('Adjustment Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
            subtitle: Text(_kLoanDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime(2035));
              if (d != null) setState(() => _date = d);
            },
          ),
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              labelText: 'Adjustment note',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.income,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: (actual == null || diff.abs() <= 0.01)
                  ? null
                  : () async {
                      final note = _noteCtrl.text.trim().isEmpty
                          ? 'Balance sync adjustment'
                          : _noteCtrl.text.trim();
                      if (intAcc != null && intAcc.id != widget.account.id) {
                        await widget.ctrl.addTransaction(Txn(
                          id: generateId('tx'),
                          type: TxnType.transfer,
                          amount: diff.abs(),
                          accountId: diff > 0 ? widget.account.id : intAcc.id,
                          toAccountId: diff > 0 ? intAcc.id : widget.account.id,
                          date: _date,
                          note: note,
                          createdAt: DateTime.now(),
                        ));
                      } else {
                        // On Liability accounts: Expense increases outstanding owed; Income decreases it.
                        await widget.ctrl.addTransaction(Txn(
                          id: generateId('tx'),
                          type: diff > 0 ? TxnType.expense : TxnType.income,
                          amount: diff.abs(),
                          accountId: widget.account.id,
                          categoryId: diff > 0
                              ? (widget.meta.interestCategoryId ?? widget.ctrl.defaultLoanInterestCategoryId())
                              : null,
                          subcategory: diff > 0 ? widget.meta.interestSubcategory : null,
                          date: _date,
                          note: note,
                          createdAt: DateTime.now(),
                        ));
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Apply Sync Adjustment', style: TextStyle(color: Color(0xFF0A0F14), fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Posts estimated monthly accrued interest as Transfer (Loan -> Interest Account) when configured,
/// or as an Expense fallback otherwise.
Future<void> showPostLoanInterestSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PostLoanInterestSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _PostLoanInterestSheet extends StatefulWidget {
  const _PostLoanInterestSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_PostLoanInterestSheet> createState() => _PostLoanInterestSheetState();
}

class _PostLoanInterestSheetState extends State<_PostLoanInterestSheet> {
  late final TextEditingController _amtCtrl;
  late final TextEditingController _noteCtrl;
  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final est = LoanEngine.estimateMonthlyInterest(
      meta: widget.meta,
      outstandingBalance: widget.account.balance,
      asOf: _date,
    );
    _amtCtrl = TextEditingController(text: est > 0 ? est.toStringAsFixed(2) : '');
    _noteCtrl = TextEditingController(text: '${widget.account.name} Monthly Interest');
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final rate = LoanEngine.activeRateOn(widget.meta, _date);
    final intAcc = widget.meta.interestAccountId != null
        ? widget.ctrl.accountMap[widget.meta.interestAccountId!]
        : null;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('POST LOAN INTEREST', style: microLabel(p.expense)),
          const SizedBox(height: 6),
          Text(
            'Calculated using ${rate.toStringAsFixed(2)}% p.a. (${widget.meta.interestMode.shortLabel}). '
            '${intAcc != null ? 'Logs as Transfer: ${widget.account.name} → ${intAcc.name}.' : 'Tip: set an Interest Account in Loan Setup to log as Transfer.'}',
            style: TextStyle(color: p.textSecondary, fontSize: 11.8),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amtCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              labelText: 'Interest amount',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.calendar_today_rounded, color: p.expense, size: 18),
            title: Text('Interest Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
            subtitle: Text(_kLoanDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime(2035));
              if (d != null) {
                final prevRate = LoanEngine.activeRateOn(widget.meta, _date);
                final nextRate = LoanEngine.activeRateOn(widget.meta, d);
                setState(() {
                  _date = d;
                  if (prevRate != nextRate) {
                    final est = LoanEngine.estimateMonthlyInterest(
                      meta: widget.meta,
                      outstandingBalance: widget.account.balance,
                      asOf: d,
                    );
                    if (est > 0) _amtCtrl.text = est.toStringAsFixed(2);
                  }
                });
              }
            },
          ),
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              labelText: 'Note',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.expense,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () async {
                final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
                if (amt <= 0) return;
                final note = _noteCtrl.text.trim().isEmpty ? 'Loan interest' : _noteCtrl.text.trim();
                if (intAcc != null && intAcc.id != widget.account.id) {
                  await widget.ctrl.addTransaction(Txn(
                    id: generateId('tx'),
                    type: TxnType.transfer,
                    amount: amt,
                    accountId: widget.account.id,
                    toAccountId: intAcc.id,
                    date: _date,
                    note: note,
                    createdAt: DateTime.now(),
                  ));
                } else {
                  await widget.ctrl.addTransaction(Txn(
                    id: generateId('tx'),
                    type: TxnType.expense,
                    amount: amt,
                    accountId: widget.account.id,
                    categoryId: widget.meta.interestCategoryId ?? widget.ctrl.defaultLoanInterestCategoryId(),
                    subcategory: widget.meta.interestSubcategory,
                    date: _date,
                    note: note,
                    createdAt: DateTime.now(),
                  ));
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(
                intAcc != null ? 'Post Interest Transfer' : 'Post Interest Expense',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full Amortization Schedule Popup until loan payoff, with live interactive
/// Prepayment Simulator (lump-sum + extra monthly) and Baseline vs Prepay toggle.
Future<void> showLoanScheduleSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LoanScheduleSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _LoanScheduleSheet extends StatefulWidget {
  const _LoanScheduleSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_LoanScheduleSheet> createState() => _LoanScheduleSheetState();
}

class _LoanScheduleSheetState extends State<_LoanScheduleSheet> {
  final _lumpCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();
  bool _showSimulated = true;

  @override
  void dispose() {
    _lumpCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final bal = widget.account.balance > 0 ? widget.account.balance : 0.0;
    final lump = (double.tryParse(_lumpCtrl.text.trim()) ?? 0).clamp(0.0, bal);
    final extra = (double.tryParse(_extraCtrl.text.trim()) ?? 0).clamp(0.0, double.infinity);
    final hasSim = lump > 0 || extra > 0;

    final baseSched = LoanEngine.buildSchedule(meta: widget.meta, outstandingBalance: bal);
    final simSched = hasSim
        ? LoanEngine.buildSchedule(
            meta: widget.meta,
            outstandingBalance: bal,
            lumpSumPrepay: lump,
            extraMonthly: extra,
          )
        : baseSched;
    final activeSched = (hasSim && _showSimulated) ? simSched : baseSched;
    final cmp = hasSim
        ? LoanEngine.comparePrepayment(
            meta: widget.meta,
            outstandingBalance: bal,
            lumpSumPrepay: lump,
            extraMonthly: extra,
          )
        : null;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 10, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('EMI SCHEDULE · ${widget.account.name.toUpperCase()}', style: microLabel(p.accent, size: 9.0)),
                      const SizedBox(height: 2),
                      Text(
                        'Bal ${ctrl.fmt(bal)}  ·  EMI ${ctrl.fmt(widget.meta.emiAmount)}',
                        style: numericStyle(color: p.textSecondary, size: 11.4, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                IconButton(icon: Icon(Icons.close_rounded, color: p.textSecondary), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),

          // Prepayment Simulator inputs
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _lumpCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: p.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'Lump-sum prepay',
                          labelStyle: TextStyle(color: p.textSecondary, fontSize: 11),
                          isDense: true,
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _extraCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: p.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'Extra / month',
                          labelStyle: TextStyle(color: p.textSecondary, fontSize: 11),
                          isDense: true,
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (cmp != null && cmp.valid)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      color: p.income.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: p.income.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      'Saves ${ctrl.fmt(cmp.interestSaved)} interest & ${cmp.monthsSaved} months'
                      '${cmp.newPayoffDate != null ? ' · Done ${_kLoanMonthYrFmt.format(cmp.newPayoffDate!)}' : ''}',
                      style: TextStyle(color: p.income, fontSize: 11.4, fontWeight: FontWeight.w800),
                    ),
                  ),
                Row(
                  children: [
                    if (hasSim)
                      Expanded(
                        child: SlidingSegmentedPill<bool>(
                          values: const [true, false],
                          labels: const ['With Prepay', 'Baseline'],
                          selected: _showSimulated,
                          height: 32,
                          fontSize: 11.0,
                          onChanged: (v) => setState(() => _showSimulated = v),
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          '${activeSched.rows.length} EMIs left · Total Interest ${ctrl.fmt(activeSched.totalInterest)}',
                          style: numericStyle(color: p.textSecondary, size: 11.2, weight: FontWeight.w700),
                        ),
                      ),
                    if (hasSim) const SizedBox(width: 8),
                    if (hasSim)
                      Text(
                        '${activeSched.rows.length}m · Int ${ctrl.fmtCompact(activeSched.totalInterest)}',
                        style: numericStyle(color: p.textTertiary, size: 10.6, weight: FontWeight.w700),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Column Headers
          Container(
            color: p.surfaceElevated,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            child: Row(
              children: [
                SizedBox(width: 28, child: Text('#', style: microLabel(p.textTertiary, size: 8.2))),
                Expanded(flex: 3, child: Text('DATE / RATE', style: microLabel(p.textTertiary, size: 8.2))),
                Expanded(flex: 2, child: Text('PRINCIPAL', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                Expanded(flex: 2, child: Text('INTEREST', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                Expanded(flex: 2, child: Text('BAL.', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
              ],
            ),
          ),
          Divider(height: 1, color: p.borderStrong),

          // Scrollable Amortization Table
          Expanded(
            child: activeSched.isNeverPayingOff
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        widget.meta.emiAmount <= 0
                            ? 'Set a Monthly EMI in Loan Setup to generate the amortization schedule.'
                            : 'EMI is less than or equal to monthly interest — increase EMI or add extra monthly prepayment to see payoff.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.warning, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  )
                : activeSched.rows.isEmpty
                    ? Center(
                        child: Text(
                          'Loan is fully paid off!',
                          style: TextStyle(color: p.income, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: activeSched.rows.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                        itemBuilder: (_, i) {
                          final row = activeSched.rows[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '${row.monthNumber}',
                                    style: numericStyle(color: p.textTertiary, size: 11, weight: FontWeight.w700),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _kLoanMonthYrFmt.format(row.date),
                                        style: TextStyle(color: p.textPrimary, fontSize: 11.6, fontWeight: FontWeight.w700),
                                      ),
                                      if (widget.meta.interestMode != LoanInterestMode.manualOnly)
                                        Text(
                                          '${row.ratePct.toStringAsFixed(2)}% p.a.',
                                          style: TextStyle(color: p.textTertiary, fontSize: 9.8),
                                        ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    ctrl.fmt(row.principal, showDecimals: false),
                                    textAlign: TextAlign.right,
                                    style: numericStyle(color: p.income, size: 11.2, weight: FontWeight.w700),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    ctrl.fmt(row.interest, showDecimals: false),
                                    textAlign: TextAlign.right,
                                    style: numericStyle(color: p.expense, size: 11.2, weight: FontWeight.w700),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    ctrl.fmt(row.closingBalance, showDecimals: false),
                                    textAlign: TextAlign.right,
                                    style: numericStyle(color: p.textPrimary, size: 11.2, weight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// Logs a new loan tranche disbursement (Transfer `Loan -> Bank/Builder` or direct Expense on Loan).
/// Automatically updates Disbursed Amount, Remaining Sanctioned, Balance Owed, and Interest/Payoff projections.
Future<void> showLoanDisbursementSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LoanDisbursementSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _LoanDisbursementSheet extends StatefulWidget {
  const _LoanDisbursementSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_LoanDisbursementSheet> createState() => _LoanDisbursementSheetState();
}

class _LoanDisbursementSheetState extends State<_LoanDisbursementSheet> {
  final _amtCtrl = TextEditingController();
  late final TextEditingController _noteCtrl;
  DateTime _date = DateTime.now();
  String? _targetAccId;
  bool _directToBuilder = false;

  @override
  void initState() {
    super.initState();
    _targetAccId = widget.meta.disbursementAccountId ??
        widget.meta.defaultPayAccountId ??
        widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id;
    _noteCtrl = TextEditingController(text: '${widget.account.name} Disbursement');
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    if (amt <= 0) return;
    if (!_directToBuilder && (_targetAccId == null || _targetAccId == widget.account.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a destination account or toggle "Direct to builder"')),
      );
      return;
    }
    final note = _noteCtrl.text.trim().isEmpty
        ? '${widget.account.name} Disbursement'
        : _noteCtrl.text.trim();
    if (_directToBuilder) {
      await widget.ctrl.addTransaction(Txn(
        id: generateId('tx'),
        type: TxnType.expense,
        amount: amt,
        accountId: widget.account.id,
        date: _date,
        note: note,
        tag: 'disbursement',
        createdAt: DateTime.now(),
      ));
    } else {
      await widget.ctrl.addTransaction(Txn(
        id: generateId('tx'),
        type: TxnType.transfer,
        amount: amt,
        accountId: widget.account.id,
        toAccountId: _targetAccId!,
        date: _date,
        note: note,
        tag: 'disbursement',
        createdAt: DateTime.now(),
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final sum = LoanEngine.summary(
      meta: widget.meta,
      account: widget.account,
      accountTxns: ctrl.transactionsForAccount(widget.account.id),
    );
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    final targetAcc = _targetAccId != null ? ctrl.accountMap[_targetAccId!] : null;
    final newBal = (widget.account.balance > 0 ? widget.account.balance : 0.0) + amt;
    final newDisb = sum.totalDisbursed + amt;
    final remAfter = sum.sanctionedAmount > 0 ? (sum.sanctionedAmount - newDisb) : 0.0;
    final newMonthlyInt = LoanEngine.estimateMonthlyInterest(
      meta: widget.meta,
      outstandingBalance: newBal,
      asOf: _date,
    );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('RECORD DISBURSEMENT · ${widget.account.name.toUpperCase()}', style: microLabel(p.warning)),
            const SizedBox(height: 6),
            Text(
              sum.sanctionedAmount > 0
                  ? 'Disbursed ${ctrl.fmt(sum.totalDisbursed)} of ${ctrl.fmt(sum.sanctionedAmount)} (${ctrl.fmt(sum.remainingToDisburse)} remaining).'
                  : 'Increases Loan balance owed and updates all interest & payoff projections.',
              style: TextStyle(color: p.textSecondary, fontSize: 11.8),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amtCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                labelText: 'Disbursed amount',
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            if (amt > 0) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: p.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.warning.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'New Loan Bal: ${ctrl.fmt(newBal)}'
                  '${sum.sanctionedAmount > 0 ? ' · Undisbursed: ${ctrl.fmt(remAfter < 0 ? 0 : remAfter)}' : ''}'
                  '${newMonthlyInt > 0 ? '\nEst. Monthly Interest: ${ctrl.fmt(newMonthlyInt)}' : ''}',
                  style: TextStyle(color: p.textPrimary, fontSize: 11.4, fontWeight: FontWeight.w700, height: 1.35),
                ),
              ),
            ],
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Paid directly to builder / seller', style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text('Increases Loan balance without crediting any bank account', style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
              value: _directToBuilder,
              activeThumbColor: p.warning,
              onChanged: (v) => setState(() => _directToBuilder = v),
            ),
            if (!_directToBuilder)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.account_balance_rounded, color: p.warning, size: 19),
                title: Text('Credit To Account', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                subtitle: Text(targetAcc?.name ?? 'Tap to select', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                onTap: () async {
                  final id = await showAccountPickerSheet(
                    context,
                    ctrl: ctrl,
                    selectedAccountId: _targetAccId,
                    title: 'DISBURSE TO ACCOUNT',
                  );
                  if (id != null && id != widget.account.id) setState(() => _targetAccId = id);
                },
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_rounded, color: p.warning, size: 18),
              title: Text('Disbursement Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(_kLoanDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2005), lastDate: DateTime(2040));
                if (d != null) setState(() => _date = d);
              },
            ),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: p.textPrimary),
              decoration: InputDecoration(
                labelText: 'Note',
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.warning,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: amt <= 0 ? null : _submit,
                child: Text(
                  'Record Disbursement${amt > 0 ? ' (${ctrl.fmt(amt)})' : ''}',
                  style: const TextStyle(color: Color(0xFF0A0F14), fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Logs an extra part-prepayment toward principal (Transfer `Bank -> Loan`, tagged `prepayment`).
/// Shows instant Interest Saved, Months Saved & New Payoff Date preview.
Future<void> showLoanPrepaymentSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LoanPrepaymentSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _LoanPrepaymentSheet extends StatefulWidget {
  const _LoanPrepaymentSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_LoanPrepaymentSheet> createState() => _LoanPrepaymentSheetState();
}

class _LoanPrepaymentSheetState extends State<_LoanPrepaymentSheet> {
  final _amtCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _newEmiCtrl = TextEditingController();
  late final TextEditingController _noteCtrl;
  DateTime _date = DateTime.now();
  String? _bankId;
  bool _updateEmi = false;

  @override
  void initState() {
    super.initState();
    _bankId = widget.meta.defaultPayAccountId ??
        widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id;
    _noteCtrl = TextEditingController(text: '${widget.account.name} Prepayment');
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _feeCtrl.dispose();
    _newEmiCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;
    final bankId = _bankId;
    if (amt <= 0 || bankId == null || bankId == widget.account.id) return;
    final note = _noteCtrl.text.trim().isEmpty
        ? '${widget.account.name} Prepayment'
        : _noteCtrl.text.trim();
    await widget.ctrl.addTransaction(Txn(
      id: generateId('tx'),
      type: TxnType.transfer,
      amount: amt,
      fee: fee > 0 ? fee : 0,
      accountId: bankId,
      toAccountId: widget.account.id,
      date: _date,
      note: note,
      tag: 'prepayment',
      createdAt: DateTime.now(),
    ));
    if (_updateEmi) {
      final nextEmi = double.tryParse(_newEmiCtrl.text.trim()) ?? 0;
      if (nextEmi > 0) {
        await widget.ctrl.saveLoanMeta(widget.meta.copyWith(emiAmount: nextEmi));
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final bankAcc = _bankId != null ? ctrl.accountMap[_bankId!] : null;
    final bal = widget.account.balance > 0 ? widget.account.balance : 0.0;
    final amt = (double.tryParse(_amtCtrl.text.trim()) ?? 0).clamp(0.0, bal);
    final cmp = amt > 0
        ? LoanEngine.comparePrepayment(meta: widget.meta, outstandingBalance: bal, lumpSumPrepay: amt)
        : null;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('LOAN PREPAYMENT · ${widget.account.name.toUpperCase()}', style: microLabel(p.income)),
            const SizedBox(height: 6),
            Text(
              'Goes 100% toward principal (tagged #prepayment). Does not falsely mark this month\'s regular EMI as paid.',
              style: TextStyle(color: p.textSecondary, fontSize: 11.4),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _amtCtrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                    decoration: InputDecoration(
                      labelText: 'Prepayment amount',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _feeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Fee (opt.)',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                ),
              ],
            ),
            if (amt > 0) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: p.income.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.income.withValues(alpha: 0.38)),
                ),
                child: Text(
                  cmp != null && cmp.valid
                      ? 'New Bal: ${ctrl.fmt((bal - amt).clamp(0, double.infinity))} · Saves ${ctrl.fmt(cmp.interestSaved)} interest & ${cmp.monthsSaved} months'
                          '${cmp.newPayoffDate != null ? '\nNew Est. Payoff: ${_kLoanMonthYrFmt.format(cmp.newPayoffDate!)}' : ''}'
                      : 'New Loan Balance: ${ctrl.fmt((bal - amt).clamp(0, double.infinity))}',
                  style: TextStyle(color: p.income, fontSize: 11.4, fontWeight: FontWeight.w800, height: 1.35),
                ),
              ),
            ],
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_balance_rounded, color: p.income, size: 19),
              title: Text('Pay From Bank Account', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(bankAcc?.name ?? 'Tap to select', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
              onTap: () async {
                final id = await showAccountPickerSheet(context, ctrl: ctrl, selectedAccountId: _bankId, title: 'PREPAY FROM ACCOUNT');
                if (id != null && id != widget.account.id) setState(() => _bankId = id);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_rounded, color: p.income, size: 18),
              title: Text('Prepayment Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(_kLoanDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2005), lastDate: DateTime(2040));
                if (d != null) setState(() => _date = d);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Also update Monthly EMI', style: TextStyle(color: p.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w600)),
              subtitle: Text('Keep off to reduce tenure instead of EMI', style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
              value: _updateEmi,
              activeThumbColor: p.income,
              onChanged: (v) => setState(() => _updateEmi = v),
            ),
            if (_updateEmi) ...[
              TextField(
                controller: _newEmiCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(color: p.textPrimary),
                decoration: InputDecoration(
                  labelText: 'New Monthly EMI',
                  filled: true,
                  fillColor: p.surfaceElevated,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: p.textPrimary),
              decoration: InputDecoration(
                labelText: 'Note',
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.income,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: amt <= 0 ? null : _submit,
                child: Text(
                  'Record Prepayment${amt > 0 ? ' (${ctrl.fmt(amt)})' : ''}',
                  style: const TextStyle(color: Color(0xFF0A0F14), fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick RBI Repo / floating interest rate change sheet with instant monthly-interest & payoff impact preview.
Future<void> showLoanRateChangeSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required LoanMeta meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LoanRateChangeSheet(ctrl: ctrl, account: account, meta: meta),
  );
}

class _LoanRateChangeSheet extends StatefulWidget {
  const _LoanRateChangeSheet({required this.ctrl, required this.account, required this.meta});
  final AppController ctrl;
  final Account account;
  final LoanMeta meta;

  @override
  State<_LoanRateChangeSheet> createState() => _LoanRateChangeSheetState();
}

class _LoanRateChangeSheetState extends State<_LoanRateChangeSheet> {
  late final TextEditingController _rateCtrl;
  final _noteCtrl = TextEditingController(text: 'RBI repo rate change');
  DateTime _effectiveDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    final curr = LoanEngine.activeRateOn(widget.meta, _effectiveDate);
    _rateCtrl = TextEditingController(text: curr > 0 ? curr.toStringAsFixed(2) : '');
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final oldRate = LoanEngine.activeRateOn(widget.meta, DateTime.now());
    final newRate = double.tryParse(_rateCtrl.text.trim());
    final bal = widget.account.balance > 0 ? widget.account.balance : 0.0;
    final oldInt = LoanEngine.estimateMonthlyInterest(meta: widget.meta, outstandingBalance: bal, asOf: DateTime.now());
    LoanMeta? previewMeta;
    if (newRate != null && newRate >= 0) {
      previewMeta = widget.meta.copyWith(
        rateHistory: [
          ...widget.meta.rateHistory,
          LoanRateChange(effectiveDate: _effectiveDate, annualRatePct: newRate),
        ],
      );
    }
    final newInt = previewMeta != null
        ? LoanEngine.estimateMonthlyInterest(meta: previewMeta, outstandingBalance: bal, asOf: _effectiveDate)
        : oldInt;
    final oldProj = LoanEngine.projectPayoff(meta: widget.meta, outstandingBalance: bal);
    final newProj = previewMeta != null
        ? LoanEngine.projectPayoff(meta: previewMeta, outstandingBalance: bal)
        : oldProj;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('UPDATE INTEREST RATE · ${widget.account.name.toUpperCase()}', style: microLabel(p.accent)),
          const SizedBox(height: 6),
          Text(
            'Current rate: ${oldRate.toStringAsFixed(2)}% p.a. Past transactions remain untouched; future EMIs & schedules update immediately.',
            style: TextStyle(color: p.textSecondary, fontSize: 11.6),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rateCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              labelText: 'New annual rate (% p.a.)',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          if (newRate != null && newRate >= 0) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.accent.withValues(alpha: 0.35)),
              ),
              child: Text(
                'Monthly Interest: ${ctrl.fmt(oldInt)} → ${ctrl.fmt(newInt)}'
                '\nPayoff: ${oldProj.isNeverPayingOff ? 'EMI low' : '${oldProj.monthsRemaining}m'} → ${newProj.isNeverPayingOff ? 'EMI too low!' : '${newProj.monthsRemaining}m'}${newProj.payoffDate != null ? ' (${_kLoanMonthYrFmt.format(newProj.payoffDate!)})' : ''}',
                style: TextStyle(color: p.textPrimary, fontSize: 11.4, fontWeight: FontWeight.w700, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.calendar_today_rounded, color: p.accent, size: 18),
            title: Text('Effective From', style: TextStyle(color: p.textTertiary, fontSize: 11)),
            subtitle: Text(_kLoanDateFmt.format(_effectiveDate), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _effectiveDate, firstDate: DateTime(1995), lastDate: DateTime(2040));
              if (d != null) setState(() => _effectiveDate = d);
            },
          ),
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              labelText: 'Note (e.g. RBI Repo cut/hike)',
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: (newRate == null || newRate < 0)
                  ? null
                  : () async {
                      final updated = List<LoanRateChange>.from(widget.meta.rateHistory)
                        ..add(LoanRateChange(
                          effectiveDate: _effectiveDate,
                          annualRatePct: newRate,
                          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
                        ))
                        ..sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
                      await widget.ctrl.saveLoanMeta(widget.meta.copyWith(rateHistory: updated));
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Apply New Interest Rate', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}
