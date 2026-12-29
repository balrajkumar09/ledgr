import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/investment_models.dart';
import '../models/models.dart';
import '../screens/add_tx_sheet.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'category_icon.dart';
import 'copy_date_dialog.dart';
import 'entity_pickers.dart';
import 'motion.dart';
import 'tx_row.dart';

const Color _kInvestColor = Color(0xFF10B981);
final DateFormat _kInvDateFmt = DateFormat('d MMM yyyy');

/// Dedicated Investments dashboard rendered inside [AccountDetailScreen]
/// for built-in `AccountGroup.investment` AND any existing custom group named "Investments"/"Investment".
class InvestmentSummaryPanel extends StatefulWidget {
  const InvestmentSummaryPanel({
    super.key,
    required this.ctrl,
    required this.account,
    required this.accountTxns,
  });

  final AppController ctrl;
  final Account account;
  final List<Txn> accountTxns;

  @override
  State<InvestmentSummaryPanel> createState() => _InvestmentSummaryPanelState();
}

class _InvestmentSummaryPanelState extends State<InvestmentSummaryPanel> {
  bool _sipsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final acc = widget.account;
    final meta = ctrl.investmentMetaFor(acc.id);
    final sips = ctrl.sipsForAccount(acc.id);

    double totalIn = 0;
    double totalOut = 0;
    for (final tx in widget.accountTxns) {
      if (tx.type == TxnType.transfer && tx.toAccountId == acc.id) {
        totalIn += tx.amount;
      } else if (tx.type == TxnType.transfer && tx.accountId == acc.id) {
        totalOut += tx.amount;
      }
    }

    int activeSipCount = 0;
    int stoppedSipCount = 0;
    int totalSipInstallments = 0;
    double totalSipInvested = 0;
    final evaluated = sips.map((sip) {
      final m = ctrl.sipMetrics(sip);
      if (sip.isStopped) {
        stoppedSipCount++;
      } else if (m.rule?.isActive ?? false) {
        activeSipCount++;
      }
      totalSipInstallments += sip.isStopped ? (sip.stoppedAfterCount ?? m.count) : m.count;
      totalSipInvested += sip.isStopped ? (sip.stoppedTotalAmount ?? m.totalAmount) : m.totalAmount;
      return (sip: sip, metrics: m);
    }).toList();

    final bannerAccent = activeSipCount > 0
        ? _kInvestColor
        : (stoppedSipCount > 0 ? p.textSecondary : p.warning);
    final bannerTitle = () {
      if (activeSipCount > 0 && stoppedSipCount > 0) {
        return '$activeSipCount ACTIVE · $stoppedSipCount STOPPED SIP';
      }
      if (activeSipCount > 0) {
        return '$activeSipCount ACTIVE ${activeSipCount == 1 ? 'SIP' : 'SIPS'} · #SIP';
      }
      if (stoppedSipCount > 0) {
        return '$stoppedSipCount STOPPED ${stoppedSipCount == 1 ? 'SIP' : 'SIPS'} · HISTORY';
      }
      return '${evaluated.length} ${evaluated.length == 1 ? 'SIP' : 'SIPS'} (PAUSED)';
    }();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          // Action Bar (always crisp & 1-tap reachable: SIP · Lumpsum · Withdraw + Defaults gear)
          Row(
            children: [
              Expanded(
                child: _actionBtn(
                  p,
                  icon: Icons.autorenew_rounded,
                  label: 'SIP',
                  color: _kInvestColor,
                  filled: true,
                  onTap: () => showInvestmentSipFormSheet(
                    context,
                    ctrl: ctrl,
                    account: acc,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _actionBtn(
                  p,
                  icon: Icons.add_card_rounded,
                  label: 'Lumpsum',
                  color: p.accent,
                  onTap: () => showInvestmentTransferSheet(
                    context,
                    ctrl: ctrl,
                    account: acc,
                    isWithdraw: false,
                    meta: meta,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _actionBtn(
                  p,
                  icon: Icons.call_made_rounded,
                  label: 'Withdraw',
                  color: p.warning,
                  onTap: () => showInvestmentTransferSheet(
                    context,
                    ctrl: ctrl,
                    account: acc,
                    isWithdraw: true,
                    meta: meta,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              BouncyTap(
                scaleFactor: 0.94,
                onTap: () => showInvestmentDefaultsSheet(
                  context,
                  ctrl: ctrl,
                  account: acc,
                  existing: meta,
                ),
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Icon(Icons.settings_outlined, size: 17, color: p.textSecondary),
                ),
              ),
            ],
          ),

          // Collapsible Ongoing & Stopped SIPs Banner (supports multiple SIPs!)
          if (evaluated.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: bannerAccent.withValues(alpha: 0.42)),
              ),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _sipsExpanded = !_sipsExpanded);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: bannerAccent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              activeSipCount > 0 ? Icons.autorenew_rounded : Icons.stop_circle_outlined,
                              size: 16,
                              color: bannerAccent,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bannerTitle,
                                  style: microLabel(bannerAccent, size: 8.6, spacing: 0.9),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '$totalSipInstallments txns · ${ctrl.fmt(totalSipInvested)} invested',
                                  style: numericStyle(color: p.textPrimary, size: 11.6, weight: FontWeight.w700),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: _sipsExpanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: !_sipsExpanded
                        ? const SizedBox(width: double.infinity, height: 0)
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                            child: Column(
                              children: [
                                Divider(height: 1, color: p.border),
                                const SizedBox(height: 6),
                                // Quick In/Out summary strip
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'In: ${ctrl.fmtCompact(totalIn)}',
                                          style: TextStyle(color: _kInvestColor, fontSize: 10.6, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'Out: ${ctrl.fmtCompact(totalOut)}',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(color: p.warning, fontSize: 10.6, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'Net: ${ctrl.fmtCompact(totalIn - totalOut)}',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(color: p.textPrimary, fontSize: 10.6, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                for (final item in evaluated) ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => showInvestmentSipDetailSheet(
                                      context,
                                      ctrl: ctrl,
                                      account: acc,
                                      sip: item.sip,
                                    ),
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 7),
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: p.surfaceElevated,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: p.border),
                                      ),
                                      child: Row(
                                        children: [
                                          CategoryBadge(
                                            iconName: item.sip.isStopped
                                                ? 'stop_circle'
                                                : (item.metrics.rule?.iconName ?? 'autorenew'),
                                            color: item.sip.isStopped
                                                ? p.textTertiary
                                                : ((item.metrics.rule?.isActive ?? false)
                                                    ? _kInvestColor
                                                    : p.warning),
                                            size: 36,
                                            radius: 10,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        item.sip.title,
                                                        style: TextStyle(
                                                          color: item.sip.isStopped ? p.textSecondary : p.textPrimary,
                                                          fontSize: 12.6,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    if (item.sip.isStopped) ...[
                                                      const SizedBox(width: 6),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                        decoration: BoxDecoration(
                                                          color: p.expense.withValues(alpha: 0.14),
                                                          borderRadius: BorderRadius.circular(5),
                                                        ),
                                                        child: Text('STOPPED', style: microLabel(p.expense, size: 7.4)),
                                                      ),
                                                    ] else if (!(item.metrics.rule?.isActive ?? false)) ...[
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        item.metrics.rule == null ? 'UNLINKED' : 'PAUSED',
                                                        style: microLabel(p.warning, size: 7.4),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 1),
                                                Text(
                                                  item.sip.isStopped
                                                      ? 'Stopped after ${item.sip.stoppedAfterCount ?? item.metrics.count} times'
                                                          '${item.sip.stoppedAt != null ? ' · ${_kInvDateFmt.format(item.sip.stoppedAt!)}' : ''}'
                                                      : (item.metrics.rule != null
                                                          ? '${item.metrics.rule!.scheduleLabel} · Next ${DateFormat('d MMM').format(item.metrics.rule!.nextDueDate)}'
                                                          : 'Recurring rule removed'),
                                                  style: TextStyle(
                                                    color: item.sip.isStopped ? p.textTertiary : _kInvestColor,
                                                    fontSize: 10.4,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                Text(
                                                  item.sip.isStopped
                                                      ? '${ctrl.fmt(item.sip.stoppedTotalAmount ?? item.metrics.totalAmount)} invested total'
                                                      : '${item.metrics.count} times · ${ctrl.fmt(item.metrics.totalAmount)} total',
                                                  style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              if (item.metrics.rule != null)
                                                Text(
                                                  ctrl.fmt(item.metrics.rule!.amount, showDecimals: false),
                                                  style: numericStyle(color: p.textPrimary, size: 12.4, weight: FontWeight.w800),
                                                ),
                                              Icon(Icons.chevron_right_rounded, size: 16, color: p.textTertiary),
                                            ],
                                          ),
                                        ],
                                      ),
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
  }) =>
      BouncyTap(
        scaleFactor: 0.95,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: filled ? color : color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: filled ? color : color.withValues(alpha: 0.42)),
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

/// Default bank accounts for Lumpsum/SIP source and Withdraw destination.
Future<void> showInvestmentDefaultsSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  InvestmentMeta? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _InvestmentDefaultsSheet(ctrl: ctrl, account: account, existing: existing),
  );
}

class _InvestmentDefaultsSheet extends StatefulWidget {
  const _InvestmentDefaultsSheet({required this.ctrl, required this.account, this.existing});
  final AppController ctrl;
  final Account account;
  final InvestmentMeta? existing;

  @override
  State<_InvestmentDefaultsSheet> createState() => _InvestmentDefaultsSheetState();
}

class _InvestmentDefaultsSheetState extends State<_InvestmentDefaultsSheet> {
  String? _srcId;
  String? _withdrawId;

  @override
  void initState() {
    super.initState();
    _srcId = widget.existing?.defaultSourceAccountId;
    _withdrawId = widget.existing?.defaultWithdrawAccountId;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final srcAcc = _srcId != null ? ctrl.accountMap[_srcId!] : null;
    final wdAcc = _withdrawId != null ? ctrl.accountMap[_withdrawId!] : null;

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
          Text('INVESTMENT DEFAULTS · ${widget.account.name.toUpperCase()}', style: microLabel(_kInvestColor)),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.account_balance_rounded, color: _kInvestColor, size: 19),
            title: Text('Default Source Bank (SIP / Lumpsum)', style: TextStyle(color: p.textTertiary, fontSize: 11)),
            subtitle: Text(srcAcc?.name ?? 'Ask every time', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
            onTap: () async {
              final id = await showAccountPickerSheet(
                context,
                ctrl: ctrl,
                selectedAccountId: _srcId,
                title: 'DEFAULT SOURCE ACCOUNT',
              );
              if (id != null && id != widget.account.id) setState(() => _srcId = id);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.call_made_rounded, color: p.warning, size: 19),
            title: Text('Default Withdraw Account', style: TextStyle(color: p.textTertiary, fontSize: 11)),
            subtitle: Text(wdAcc?.name ?? 'Ask every time', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
            onTap: () async {
              final id = await showAccountPickerSheet(
                context,
                ctrl: ctrl,
                selectedAccountId: _withdrawId,
                title: 'DEFAULT WITHDRAW ACCOUNT',
              );
              if (id != null && id != widget.account.id) setState(() => _withdrawId = id);
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _kInvestColor,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () async {
                await ctrl.saveInvestmentMeta(InvestmentMeta(
                  accountId: widget.account.id,
                  defaultSourceAccountId: _srcId,
                  defaultWithdrawAccountId: _withdrawId,
                ));
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save Defaults', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logs a Lumpsum / Add More (`Bank -> Investment`) or Withdraw (`Investment -> Bank`) transfer.
Future<void> showInvestmentTransferSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required bool isWithdraw,
  InvestmentMeta? meta,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _InvestmentTransferSheet(
      ctrl: ctrl,
      account: account,
      isWithdraw: isWithdraw,
      meta: meta,
    ),
  );
}

class _InvestmentTransferSheet extends StatefulWidget {
  const _InvestmentTransferSheet({
    required this.ctrl,
    required this.account,
    required this.isWithdraw,
    this.meta,
  });
  final AppController ctrl;
  final Account account;
  final bool isWithdraw;
  final InvestmentMeta? meta;

  @override
  State<_InvestmentTransferSheet> createState() => _InvestmentTransferSheetState();
}

class _InvestmentTransferSheetState extends State<_InvestmentTransferSheet> {
  final _amtCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  late final TextEditingController _noteCtrl;
  DateTime _date = DateTime.now();
  String? _bankId;

  @override
  void initState() {
    super.initState();
    _bankId = widget.isWithdraw
        ? (widget.meta?.defaultWithdrawAccountId ??
            widget.meta?.defaultSourceAccountId ??
            widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id)
        : (widget.meta?.defaultSourceAccountId ??
            widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id);
    _noteCtrl = TextEditingController(
      text: widget.isWithdraw ? '${widget.account.name} Withdrawal' : '${widget.account.name} Lumpsum',
    );
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;
    final bankId = _bankId;
    if (amt <= 0 || bankId == null || bankId == widget.account.id) return;
    final note = _noteCtrl.text.trim().isEmpty
        ? (widget.isWithdraw ? '${widget.account.name} Withdrawal' : '${widget.account.name} Lumpsum')
        : _noteCtrl.text.trim();

    await widget.ctrl.addTransaction(Txn(
      id: generateId('tx'),
      type: TxnType.transfer,
      amount: amt,
      fee: fee > 0 ? fee : 0,
      accountId: widget.isWithdraw ? widget.account.id : bankId,
      toAccountId: widget.isWithdraw ? bankId : widget.account.id,
      date: _date,
      note: note,
      createdAt: DateTime.now(),
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final bankAcc = _bankId != null ? ctrl.accountMap[_bankId!] : null;
    final accent = widget.isWithdraw ? p.warning : _kInvestColor;
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;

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
            Text(
              widget.isWithdraw
                  ? 'WITHDRAW · ${widget.account.name.toUpperCase()}'
                  : 'LUMPSUM / ADD MORE · ${widget.account.name.toUpperCase()}',
              style: microLabel(accent),
            ),
            const SizedBox(height: 6),
            Text(
              widget.isWithdraw
                  ? 'Transfer from ${widget.account.name} → ${bankAcc?.name ?? 'selected account'}.'
                  : 'Transfer from ${bankAcc?.name ?? 'selected bank'} → ${widget.account.name}.',
              style: TextStyle(color: p.textSecondary, fontSize: 11.6),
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
                    style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                    decoration: InputDecoration(
                      labelText: 'Amount',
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
                      labelText: widget.isWithdraw ? 'Exit load' : 'Charges',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_balance_rounded, color: accent, size: 19),
              title: Text(widget.isWithdraw ? 'Withdraw To Account' : 'Pay From Bank', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(bankAcc?.name ?? 'Tap to select', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
              onTap: () async {
                final id = await showAccountPickerSheet(
                  context,
                  ctrl: ctrl,
                  selectedAccountId: _bankId,
                  title: widget.isWithdraw ? 'WITHDRAW TO ACCOUNT' : 'SELECT SOURCE BANK',
                );
                if (id != null && id != widget.account.id) setState(() => _bankId = id);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_rounded, color: accent, size: 18),
              title: Text('Date', style: TextStyle(color: p.textTertiary, fontSize: 11)),
              subtitle: Text(_kInvDateFmt.format(_date), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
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
                  backgroundColor: accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: amt <= 0 ? null : _submit,
                child: Text(
                  widget.isWithdraw
                      ? 'Record Withdrawal${amt > 0 ? ' (${ctrl.fmt(amt)})' : ''}'
                      : 'Record Lumpsum${amt > 0 ? ' (${ctrl.fmt(amt)})' : ''}',
                  style: TextStyle(
                    color: widget.isWithdraw ? const Color(0xFF0A0F14) : Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Create or edit an SIP (synced 1:1 with a `RecurringRule`, full repeat options + Link Existing Rule option!).
Future<void> showInvestmentSipFormSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  InvestmentSipPlan? existingSip,
  RecurringRule? existingRule,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _InvestmentSipFormSheet(
      ctrl: ctrl,
      account: account,
      existingSip: existingSip,
      existingRule: existingRule,
    ),
  );
}

class _InvestmentSipFormSheet extends StatefulWidget {
  const _InvestmentSipFormSheet({
    required this.ctrl,
    required this.account,
    this.existingSip,
    this.existingRule,
  });
  final AppController ctrl;
  final Account account;
  final InvestmentSipPlan? existingSip;
  final RecurringRule? existingRule;

  @override
  State<_InvestmentSipFormSheet> createState() => _InvestmentSipFormSheetState();
}

class _InvestmentSipFormSheetState extends State<_InvestmentSipFormSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amtCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _noteCtrl;

  String? _srcBankId;
  late RecurringFrequency _freq;
  late List<int> _monthDays;
  late DateTime _nextDue;
  DateTime? _endDate;
  late bool _isActive;
  late String _iconName;

  @override
  void initState() {
    super.initState();
    final r = widget.existingRule;
    final s = widget.existingSip;
    final invMeta = widget.ctrl.investmentMetaFor(widget.account.id);

    _titleCtrl = TextEditingController(text: s?.title ?? r?.title ?? '${widget.account.name} SIP');
    _amtCtrl = TextEditingController(
      text: r != null ? r.amount.toStringAsFixed(r.amount == r.amount.roundToDouble() ? 0 : 2) : '',
    );
    _feeCtrl = TextEditingController(text: (r != null && r.fee > 0) ? r.fee.toStringAsFixed(2) : '');
    _noteCtrl = TextEditingController(text: r?.note ?? s?.note ?? '');
    _srcBankId = r?.accountId ??
        invMeta?.defaultSourceAccountId ??
        widget.ctrl.activeAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id;
    _freq = r?.frequency ?? RecurringFrequency.monthly;
    _monthDays = List<int>.from(r?.monthDays ?? const []);
    _nextDue = r?.nextDueDate ?? DateTime.now().add(const Duration(days: 1));
    _endDate = r?.endDate;
    _isActive = r?.isActive ?? true;
    _iconName = r?.iconName ?? 'trending_up';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amtCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    final srcId = _srcBankId;
    if (amt <= 0 || srcId == null || srcId == widget.account.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter SIP amount and select a source bank account')),
      );
      return;
    }
    if (_freq == RecurringFrequency.customDays && _monthDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one day of the month')),
      );
      return;
    }
    final title = _titleCtrl.text.trim().isEmpty ? '${widget.account.name} SIP' : _titleCtrl.text.trim();
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;
    final note = _noteCtrl.text.trim();

    final ruleId = widget.existingRule?.id ?? generateId('rec');
    final rule = RecurringRule(
      id: ruleId,
      title: title,
      type: TxnType.transfer,
      amount: amt,
      accountId: srcId,
      toAccountId: widget.account.id,
      fee: fee > 0 ? fee : 0,
      note: note.isEmpty ? '$title (#sip)' : note,
      frequency: _freq,
      nextDueDate: _nextDue,
      endDate: _endDate,
      isActive: _isActive,
      iconName: _iconName,
      monthDays: _freq == RecurringFrequency.customDays ? (List<int>.from(_monthDays)..sort()) : const [],
    );

    final plan = widget.existingSip?.copyWith(
          title: title,
          recurringRuleId: ruleId,
          note: note.isEmpty ? null : note,
        ) ??
        InvestmentSipPlan(
          id: generateId('sip'),
          accountId: widget.account.id,
          title: title,
          recurringRuleId: ruleId,
          note: note.isEmpty ? null : note,
          createdAt: DateTime.now(),
        );

    await widget.ctrl.saveSipPlanAndRule(plan: plan, rule: rule);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final srcAcc = _srcBankId != null ? ctrl.accountMap[_srcBankId!] : null;
    final unlinked = widget.existingSip == null
        ? ctrl.unlinkedRecurringRulesForAccount(widget.account.id)
        : const <RecurringRule>[];

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.93),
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
                      Text(
                        widget.existingSip != null ? 'EDIT SIP · SYNCED' : 'NEW SIP · ${widget.account.name.toUpperCase()}',
                        style: microLabel(_kInvestColor, size: 9.2),
                      ),
                      Text(
                        'Synced with Repeat & Auto-Log · Auto-tags #sip (upcoming only)',
                        style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                      ),
                    ],
                  ),
                ),
                IconButton(icon: Icon(Icons.close_rounded, color: p.textSecondary), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(18, 6, 18, MediaQuery.of(context).viewInsets.bottom + 24),
              children: [
                // Link existing Recurring Rule option (only when creating new SIP)
                if (unlinked.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(11),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: _kInvestColor.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _kInvestColor.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LINK EXISTING RECURRING RULE', style: microLabel(_kInvestColor, size: 8.6)),
                        const SizedBox(height: 4),
                        Text(
                          'Found ${unlinked.length} existing transfer rule(s) pointing to ${widget.account.name}. Tap to link instead of duplicating:',
                          style: TextStyle(color: p.textSecondary, fontSize: 10.8),
                        ),
                        const SizedBox(height: 6),
                        for (final r in unlinked)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () async {
                                await ctrl.linkExistingRecurringToSip(
                                  accountId: widget.account.id,
                                  rule: r,
                                );
                                if (context.mounted) Navigator.pop(context);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: p.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: p.border),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.link_rounded, size: 16, color: _kInvestColor),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${r.title} · ${r.scheduleLabel}',
                                        style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    Text(
                                      ctrl.fmt(r.amount, showDecimals: false),
                                      style: numericStyle(color: _kInvestColor, size: 12, weight: FontWeight.w800),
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

                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final picked = await showIconPickerSheet(context, currentIcon: _iconName);
                        if (picked != null) setState(() => _iconName = picked);
                      },
                      child: CategoryBadge(iconName: _iconName, color: _kInvestColor, size: 46, radius: 13),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _titleCtrl,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                          labelText: 'SIP name (e.g. Parag Parikh Flexi)',
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _amtCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                        decoration: InputDecoration(
                          labelText: 'SIP amount',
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
                        style: TextStyle(color: p.textPrimary, fontSize: 13),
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
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_balance_rounded, color: _kInvestColor, size: 19),
                  title: Text('Transfer From Bank', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                  subtitle: Text(srcAcc?.name ?? 'Tap to select', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                  onTap: () async {
                    final id = await showAccountPickerSheet(
                      context,
                      ctrl: ctrl,
                      selectedAccountId: _srcBankId,
                      title: 'SIP SOURCE BANK',
                    );
                    if (id != null && id != widget.account.id) setState(() => _srcBankId = id);
                  },
                ),
                const SizedBox(height: 4),
                Text('FREQUENCY', style: microLabel(p.textTertiary, size: 9.0)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: RecurringFrequency.values.map((f) {
                    final active = _freq == f;
                    return ChoiceChip(
                      label: Text(f.label),
                      selected: active,
                      selectedColor: _kInvestColor.withValues(alpha: 0.2),
                      backgroundColor: p.surfaceElevated,
                      side: BorderSide(color: active ? _kInvestColor : p.border),
                      labelStyle: TextStyle(
                        color: active ? _kInvestColor : p.textSecondary,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _freq = f),
                    );
                  }).toList(),
                ),
                if (_freq == RecurringFrequency.customDays) ...[
                  const SizedBox(height: 10),
                  Text('SELECT DAYS OF MONTH (1–31)', style: microLabel(p.textTertiary, size: 8.6)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: List.generate(31, (i) {
                      final d = i + 1;
                      final sel = _monthDays.contains(d);
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() {
                          if (sel) {
                            _monthDays.remove(d);
                          } else {
                            _monthDays.add(d);
                            _monthDays.sort();
                          }
                        }),
                        child: Container(
                          width: 34,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? _kInvestColor : p.surfaceElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: sel ? _kInvestColor : p.border),
                          ),
                          child: Text(
                            '$d',
                            style: TextStyle(
                              color: sel ? Colors.white : p.textSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_today_rounded, color: _kInvestColor, size: 17),
                        title: Text('Next Due Date', style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
                        subtitle: Text(_kInvDateFmt.format(_nextDue), style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 12.2)),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _nextDue,
                            firstDate: DateTime(2015),
                            lastDate: DateTime(2040),
                          );
                          if (d != null) setState(() => _nextDue = d);
                        },
                      ),
                    ),
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.event_busy_rounded, color: p.textSecondary, size: 17),
                        title: Text('End Date (opt.)', style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
                        subtitle: Text(
                          _endDate != null ? _kInvDateFmt.format(_endDate!) : 'Ongoing',
                          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 12.2),
                        ),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _endDate ?? _nextDue.add(const Duration(days: 365)),
                            firstDate: _nextDue,
                            lastDate: DateTime(2050),
                          );
                          setState(() => _endDate = d);
                        },
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Active (auto-log on due date)', style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                  value: _isActive,
                  activeThumbColor: _kInvestColor,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
                TextField(
                  controller: _noteCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: p.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Note (opt. · auto-tagged #sip)',
                    filled: true,
                    fillColor: p.surfaceElevated,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kInvestColor,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _save,
                  child: Text(
                    widget.existingSip != null ? 'Save SIP & Sync Schedule' : 'Create SIP Schedule',
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Detail sheet for a specific SIP: live metrics, Log Now, Edit/Change Amount,
/// Link Past Historical Transactions, Delete, and complete list of linked transactions.
Future<void> showInvestmentSipDetailSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required InvestmentSipPlan sip,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _InvestmentSipDetailSheet(ctrl: ctrl, account: account, sipId: sip.id),
  );
}

class _InvestmentSipDetailSheet extends StatelessWidget {
  const _InvestmentSipDetailSheet({
    required this.ctrl,
    required this.account,
    required this.sipId,
  });
  final AppController ctrl;
  final Account account;
  final String sipId;

  Future<void> _openHistoryLinker(BuildContext context, InvestmentSipPlan sip) async {
    final p = context.p;
    final candidates = ctrl
        .transactionsForAccount(account.id)
        .where((t) => t.type == TxnType.transfer && t.toAccountId == account.id)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final selected = sip.linkedHistoricalTxnIds.toSet();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.82),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('LINK PAST TRANSACTIONS', style: microLabel(_kInvestColor, size: 9.0)),
                          Text(
                            'Selected txns count toward "${sip.title}" & get #sip tag',
                            style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await ctrl.updateSipHistoricalTxns(sip.id, selected.toList());
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Save', style: TextStyle(color: _kInvestColor, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.border),
              Expanded(
                child: candidates.isEmpty
                    ? Center(child: Text('No incoming transfers found for this account.', style: TextStyle(color: p.textSecondary)))
                    : ListView.separated(
                        itemCount: candidates.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                        itemBuilder: (_, i) {
                          final tx = candidates[i];
                          final autoLinked = sip.recurringRuleId.isNotEmpty && tx.recurringRuleId == sip.recurringRuleId;
                          final checked = autoLinked || selected.contains(tx.id);
                          return CheckboxListTile(
                            value: checked,
                            activeColor: _kInvestColor,
                            onChanged: autoLinked
                                ? null
                                : (v) => setStateSafe(setS, () {
                                      if (v == true) {
                                        selected.add(tx.id);
                                      } else {
                                        selected.remove(tx.id);
                                      }
                                    }),
                            title: Text(
                              tx.note.isEmpty ? 'Transfer' : tx.note,
                              style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${_kInvDateFmt.format(tx.date)}${autoLinked ? ' · Auto-logged by rule' : ''}',
                              style: TextStyle(color: p.textTertiary, fontSize: 10.8),
                            ),
                            secondary: Text(
                              ctrl.fmt(tx.amount, showDecimals: false),
                              style: numericStyle(color: _kInvestColor, size: 13, weight: FontWeight.w800),
                            ),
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

  void setStateSafe(StateSetter setS, VoidCallback fn) => setS(fn);

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final sip = ctrl.investmentSipPlans.where((s) => s.id == sipId).firstOrNull;
        if (sip == null) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: p.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
            child: Center(child: Text('SIP removed', style: TextStyle(color: p.textSecondary))),
          );
        }
        final m = ctrl.sipMetrics(sip);
        final rule = m.rule;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sip.title, style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w900)),
                          Text(
                            sip.isStopped
                                ? 'Stopped after ${sip.stoppedAfterCount ?? m.count} times'
                                    '${sip.stoppedAt != null ? ' · ${_kInvDateFmt.format(sip.stoppedAt!)}' : ''}'
                                : (rule != null
                                    ? '${rule.scheduleLabel} · ${rule.isActive ? 'Active' : 'Paused'} · Next ${_kInvDateFmt.format(rule.nextDueDate)}'
                                    : 'No linked recurring rule'),
                            style: TextStyle(
                              color: sip.isStopped ? p.expense : _kInvestColor,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete SIP history entry',
                      icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                      onPressed: () async {
                        final choice = await showDialog<String>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: p.surface,
                            title: Text('Remove "${sip.title}"?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
                            content: Text(
                              'This removes the SIP card from the banner. Historical transactions are always preserved.',
                              style: TextStyle(color: p.textSecondary, fontSize: 12.6),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              TextButton(onPressed: () => Navigator.pop(ctx, 'sip_only'), child: const Text('Remove Card Only')),
                              if (rule != null)
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: p.expense),
                                  onPressed: () => Navigator.pop(ctx, 'both'),
                                  child: const Text('Remove & Delete Rule', style: TextStyle(color: Colors.white)),
                                ),
                            ],
                          ),
                        );
                        if (choice == null || !context.mounted) return;
                        await ctrl.deleteSipPlan(sip.id, deleteRecurring: choice == 'both');
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),
                    IconButton(icon: Icon(Icons.close_rounded, color: p.textSecondary), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ),
              if (sip.isStopped)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.expense.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: p.expense.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    'SIP stopped after ${sip.stoppedAfterCount ?? m.count} installment(s) (${ctrl.fmt(sip.stoppedTotalAmount ?? m.totalAmount)}). '
                    '${rule != null ? 'Recurring rule is paused — tap Resume anytime.' : 'Recurring rule deleted; history preserved.'}',
                    style: TextStyle(color: p.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w600),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      _stat(
                        p,
                        'TIMES DONE',
                        '${sip.isStopped ? (sip.stoppedAfterCount ?? m.count) : m.count}',
                        p.textPrimary,
                      ),
                      _stat(
                        p,
                        'TOTAL INVESTED',
                        ctrl.fmt(sip.isStopped ? (sip.stoppedTotalAmount ?? m.totalAmount) : m.totalAmount, showDecimals: false),
                        _kInvestColor,
                      ),
                      _stat(
                        p,
                        sip.isStopped ? 'STATUS' : 'CURRENT AMT',
                        sip.isStopped ? 'Stopped' : (rule != null ? ctrl.fmt(rule.amount, showDecimals: false) : '—'),
                        sip.isStopped ? p.expense : p.accent,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    if (sip.isStopped && rule != null) ...[
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _kInvestColor, padding: const EdgeInsets.symmetric(vertical: 9)),
                          icon: const Icon(Icons.play_arrow_rounded, size: 17, color: Colors.white),
                          label: const Text('Resume', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          onPressed: () async {
                            await ctrl.resumeSipPlan(sip.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Resumed SIP "${sip.title}"')),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 7),
                    ] else if (!sip.isStopped && rule != null) ...[
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _kInvestColor, padding: const EdgeInsets.symmetric(vertical: 9)),
                          icon: const Icon(Icons.play_arrow_rounded, size: 17, color: Colors.white),
                          label: const Text('Log Now', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          onPressed: () async {
                            await ctrl.triggerRecurringNow(rule);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Logged "${sip.title}" (#sip)')),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.accent,
                            side: BorderSide(color: p.accent.withValues(alpha: 0.45)),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Edit / Amt', style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800)),
                          onPressed: () => showInvestmentSipFormSheet(
                            context,
                            ctrl: ctrl,
                            account: account,
                            existingSip: sip,
                            existingRule: rule,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.textPrimary,
                          side: BorderSide(color: p.borderStrong),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                        icon: const Icon(Icons.history_rounded, size: 16),
                        label: const Text('Link Past', style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800)),
                        onPressed: () => _openHistoryLinker(context, sip),
                      ),
                    ),
                  ],
                ),
              ),
              if (!sip.isStopped)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.expense,
                        side: BorderSide(color: p.expense.withValues(alpha: 0.48)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      icon: const Icon(Icons.stop_circle_outlined, size: 17),
                      label: const Text('Stop SIP (Keep History)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      onPressed: () async {
                        final choice = await showDialog<String>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: p.surface,
                            title: Text('Stop "${sip.title}"?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
                            content: Text(
                              'This SIP will stay in the banner marked STOPPED after ${m.count} installment(s) (${ctrl.fmt(m.totalAmount)}).\n\n'
                              'Would you like to delete the recurring rule or pause it?',
                              style: TextStyle(color: p.textSecondary, fontSize: 12.6, height: 1.4),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              if (rule != null)
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, 'pause'),
                                  child: Text('Pause Rule', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                                ),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: p.expense),
                                onPressed: () => Navigator.pop(ctx, 'delete_rule'),
                                child: Text(
                                  rule != null ? 'Stop & Delete Rule' : 'Stop SIP',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        );
                        if (choice == null || !context.mounted) return;
                        await ctrl.stopSipPlan(sip.id, deleteRecurring: choice == 'delete_rule');
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                choice == 'delete_rule'
                                    ? 'Stopped "${sip.title}" & deleted recurring rule (history kept)'
                                    : 'Stopped "${sip.title}" & paused recurring rule',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Divider(height: 1, color: p.border),
              Expanded(
                child: m.linkedTxns.isEmpty
                    ? Center(
                        child: Text(
                          'No installments logged yet.\nTap "Log Now" or "Link Past" to include history.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.textSecondary, fontSize: 12.6),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: m.linkedTxns.length,
                        separatorBuilder: (_, _) => Divider(height: 1, indent: 70, endIndent: 16, color: p.border),
                        itemBuilder: (_, i) {
                          final tx = m.linkedTxns[i];
                          return TxRow(
                            tx: tx,
                            account: ctrl.accountMap[tx.accountId],
                            toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                            category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                            amountText: ctrl.fmt(tx.amount),
                            enableSwipeActions: false,
                            onTap: () => showAddTxSheet(context, ctrl: ctrl, existing: tx),
                            onDelete: () => ctrl.deleteTransaction(tx),
                            onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(LedgrPalette p, String label, String value, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: microLabel(p.textTertiary, size: 7.8)),
            const SizedBox(height: 2),
            Text(value, style: numericStyle(color: color, size: 13.0, weight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      );
}
