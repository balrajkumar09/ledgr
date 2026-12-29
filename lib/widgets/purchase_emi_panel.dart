import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../models/purchase_emi_models.dart';
import '../screens/add_tx_sheet.dart';
import '../services/formatters.dart';
import '../services/purchase_emi_engine.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'copy_date_dialog.dart';
import 'entity_pickers.dart';
import 'motion.dart';
import 'tx_row.dart';

final DateFormat _kEmiDateFmt = DateFormat('d MMM yyyy');
final DateFormat _kEmiMonthYrFmt = DateFormat('MMM yyyy');

/// Collapsible, scrollable banner rendered strictly inside [AccountDetailScreen]
/// for cards & non-loan accounts that have Purchase EMI plans.
class PurchaseEmiBanner extends StatefulWidget {
  const PurchaseEmiBanner({
    super.key,
    required this.ctrl,
    required this.account,
  });

  final AppController ctrl;
  final Account account;

  @override
  State<PurchaseEmiBanner> createState() => _PurchaseEmiBannerState();
}

class _PurchaseEmiBannerState extends State<PurchaseEmiBanner> {
  bool _expanded = false;
  bool _showCompleted = false;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final plans = ctrl.purchaseEmiPlansForAccount(widget.account.id);
    if (plans.isEmpty) return const SizedBox.shrink();

    final evaluated = plans.map((plan) {
      final bd = PurchaseEmiEngine.calculate(
        principal: plan.principalAmount,
        annualRatePct: plan.annualRatePct,
        tenureMonths: plan.tenureMonths,
        firstEmiDate: plan.firstEmiDate,
        processingFee: plan.processingFee,
        gstRatePct: plan.gstRatePct,
        overrideMonthlyEmi: plan.monthlyEmi > 0 ? plan.monthlyEmi : null,
      );
      final st = PurchaseEmiEngine.statusFor(plan: plan, breakdownOverride: bd);
      return (plan: plan, bd: bd, st: st);
    }).toList();

    final ongoing = evaluated.where((e) => !e.st.isCompleted).toList();
    final completed = evaluated.where((e) => e.st.isCompleted).toList();
    final totalLeft = ongoing.fold<double>(0, (acc, e) => acc + e.st.totalPayableLeft);
    final maxMonthsLeft = ongoing.fold<int>(0, (acc, e) => e.st.monthsLeft > acc ? e.st.monthsLeft : acc);

    final accentColor = ongoing.isNotEmpty ? p.warning : p.income;
    final visible = _showCompleted ? evaluated : (ongoing.isNotEmpty ? ongoing : completed);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          // Compact Collapsible Header
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.credit_score_rounded, size: 16, color: accentColor),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ongoing.isNotEmpty
                              ? '${ongoing.length} ONGOING ${ongoing.length == 1 ? 'EMI' : 'EMIS'}'
                              : '${completed.length} COMPLETED ${completed.length == 1 ? 'EMI' : 'EMIS'}',
                          style: microLabel(accentColor, size: 8.6, spacing: 0.9),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          ongoing.isNotEmpty
                              ? '${ctrl.fmt(totalLeft)} left · up to ${maxMonthsLeft}m remaining'
                              : 'All purchase EMIs finished · Tap to review',
                          style: numericStyle(color: p.textPrimary, size: 11.8, weight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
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
            child: !_expanded
                ? const SizedBox(width: double.infinity, height: 0)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Column(
                      children: [
                        Divider(height: 1, color: p.border),
                        const SizedBox(height: 8),
                        for (final item in visible) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => showPurchaseEmiDetailSheet(
                              context,
                              ctrl: ctrl,
                              account: widget.account,
                              plan: item.plan,
                              breakdown: item.bd,
                              status: item.st,
                            ),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 7),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.plan.title,
                                          style: TextStyle(color: p.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w800),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: (item.st.isCompleted ? p.income : p.warning).withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(7),
                                        ),
                                        child: Text(
                                          item.st.isCompleted
                                              ? 'Done'
                                              : '${item.st.monthsLeft}/${item.plan.tenureMonths} left',
                                          style: TextStyle(
                                            color: item.st.isCompleted ? p.income : p.warning,
                                            fontSize: 9.8,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: item.st.progressPct,
                                      minHeight: 5,
                                      backgroundColor: p.bg.withValues(alpha: 0.5),
                                      valueColor: AlwaysStoppedAnimation(item.st.isCompleted ? p.income : p.accent),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      Text(
                                        item.st.isCompleted
                                            ? 'Total ${ctrl.fmt(item.bd.grandTotal)}'
                                            : 'Left ${ctrl.fmt(item.st.totalPayableLeft)}',
                                        style: numericStyle(color: p.textSecondary, size: 11.0, weight: FontWeight.w700),
                                      ),
                                      const Spacer(),
                                      if (!item.st.isCompleted && item.st.nextEmiDate != null)
                                        Text(
                                          'Next ${_kEmiDateFmt.format(item.st.nextEmiDate!)}',
                                          style: TextStyle(color: p.textTertiary, fontSize: 10.4),
                                        ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.chevron_right_rounded, size: 15, color: p.textTertiary),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (ongoing.isNotEmpty && completed.isNotEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                              ),
                              onPressed: () => setState(() => _showCompleted = !_showCompleted),
                              child: Text(
                                _showCompleted
                                    ? 'Hide completed (${completed.length})'
                                    : 'Show completed (${completed.length})',
                                style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Opens the Purchase EMI setup sheet (only available inside an account/card detail view).
Future<void> showPurchaseEmiSetupSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PurchaseEmiSetupSheet(ctrl: ctrl, account: account),
  );
}

class _PurchaseEmiSetupSheet extends StatefulWidget {
  const _PurchaseEmiSetupSheet({required this.ctrl, required this.account});
  final AppController ctrl;
  final Account account;

  @override
  State<_PurchaseEmiSetupSheet> createState() => _PurchaseEmiSetupSheetState();
}

class _PurchaseEmiSetupSheetState extends State<_PurchaseEmiSetupSheet> {
  final _titleCtrl = TextEditingController();
  final _principalCtrl = TextEditingController();
  final _rateCtrl = TextEditingController(text: '15');
  final _tenureCtrl = TextEditingController(text: '6');
  final _emiOverrideCtrl = TextEditingController();
  final _feeCtrl = TextEditingController(text: '0');
  final _gstCtrl = TextEditingController(text: '18');
  final _extraTagCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  DateTime _purchaseDate = DateTime.now();
  DateTime _firstEmiDate = DateTime.now();
  bool _manualEmi = false;
  bool _previewExpanded = false;
  bool _saving = false;

  String? _catId;
  String? _sub;
  String? _chargesCatId;
  String? _chargesSub;

  @override
  void initState() {
    super.initState();
    final exp = widget.ctrl.categories.where((c) => c.type == TxnType.expense).toList();
    if (exp.isNotEmpty) {
      _catId = exp.first.id;
      for (final kw in const ['shopping', 'electronics', 'gadget', 'phone', 'appliance']) {
        final match = exp.where((c) => c.name.toLowerCase().contains(kw)).firstOrNull;
        if (match != null) {
          _catId = match.id;
          break;
        }
      }
    }
    _chargesCatId = widget.ctrl.defaultPurchaseEmiChargesCategoryId();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _principalCtrl.dispose();
    _rateCtrl.dispose();
    _tenureCtrl.dispose();
    _emiOverrideCtrl.dispose();
    _feeCtrl.dispose();
    _gstCtrl.dispose();
    _extraTagCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  PurchaseEmiBreakdown _computePreview() {
    final principal = double.tryParse(_principalCtrl.text.trim()) ?? 0;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 0;
    final tenure = (int.tryParse(_tenureCtrl.text.trim()) ?? 6).clamp(1, 120);
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;
    final gst = double.tryParse(_gstCtrl.text.trim()) ?? 18;
    final overrideEmi = _manualEmi ? double.tryParse(_emiOverrideCtrl.text.trim()) : null;
    return PurchaseEmiEngine.calculate(
      principal: principal,
      annualRatePct: rate,
      tenureMonths: tenure,
      firstEmiDate: _firstEmiDate,
      processingFee: fee,
      gstRatePct: gst,
      overrideMonthlyEmi: overrideEmi,
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    final principal = double.tryParse(_principalCtrl.text.trim()) ?? 0;
    final title = _titleCtrl.text.trim();
    if (principal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter converted EMI principal amount')));
      return;
    }
    final tenure = (int.tryParse(_tenureCtrl.text.trim()) ?? 6).clamp(1, 120);
    final rate = (double.tryParse(_rateCtrl.text.trim()) ?? 0).clamp(0.0, 200.0);
    final fee = (double.tryParse(_feeCtrl.text.trim()) ?? 0).clamp(0.0, double.infinity);
    final gst = (double.tryParse(_gstCtrl.text.trim()) ?? 18).clamp(0.0, 100.0);
    final bd = _computePreview();

    final plan = PurchaseEmiPlan(
      id: generateId('emi'),
      accountId: widget.account.id,
      title: title.isEmpty ? 'EMI Purchase' : title,
      principalAmount: principal,
      annualRatePct: rate,
      tenureMonths: tenure,
      monthlyEmi: bd.usedEmi,
      processingFee: fee,
      gstRatePct: gst,
      purchaseDate: _purchaseDate,
      firstEmiDate: _firstEmiDate,
      categoryId: _catId,
      subcategory: _sub,
      chargesCategoryId: _chargesCatId,
      chargesSubcategory: _chargesSub,
      extraTag: _extraTagCtrl.text.trim().isEmpty ? null : _extraTagCtrl.text.trim(),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      createdAt: DateTime.now(),
    );

    final txns = PurchaseEmiEngine.generateTransactions(plan: plan, breakdown: bd);
    setState(() => _saving = true);
    await widget.ctrl.createPurchaseEmi(plan, txns);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Logged ${txns.length} EMI transactions for "${plan.title}" (#emi)'),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final bd = _computePreview();
    final principal = double.tryParse(_principalCtrl.text.trim()) ?? 0;
    final cat = _catId != null ? ctrl.categoryMap[_catId!] : null;
    final chargesCat = _chargesCatId != null ? ctrl.categoryMap[_chargesCatId!] : null;
    final txnCount = principal > 0 ? bd.expectedTransactionCount : 0;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.94),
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
                      Text('LOG PURCHASE EMI · ${widget.account.name.toUpperCase()}', style: microLabel(p.accent, size: 9.0)),
                      const SizedBox(height: 1),
                      Text(
                        'Auto-logs principal, interest, GST & processing fee (#emi)',
                        style: TextStyle(color: p.textTertiary, fontSize: 10.8),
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
                _field(p, _titleCtrl, 'Item / Purchase name (e.g. iPhone 16 Pro)'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(p, _principalCtrl, 'Converted principal', num: true, onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 8),
                    Expanded(child: _field(p, _rateCtrl, 'Interest (% p.a.)', num: true, onChanged: (_) => setState(() {}))),
                  ],
                ),
                const SizedBox(height: 10),
                Text('DURATION (MONTHS)', style: microLabel(p.textTertiary, size: 8.8)),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in const [3, 6, 9, 12, 18, 24])
                      ChoiceChip(
                        label: Text('${m}m'),
                        selected: int.tryParse(_tenureCtrl.text.trim()) == m,
                        selectedColor: p.accent.withValues(alpha: 0.2),
                        backgroundColor: p.surfaceElevated,
                        side: BorderSide(color: int.tryParse(_tenureCtrl.text.trim()) == m ? p.accent : p.border),
                        labelStyle: TextStyle(
                          color: int.tryParse(_tenureCtrl.text.trim()) == m ? p.accent : p.textSecondary,
                          fontWeight: FontWeight.w800,
                          fontSize: 11.4,
                        ),
                        onSelected: (_) => setState(() => _tenureCtrl.text = '$m'),
                      ),
                    SizedBox(
                      width: 78,
                      child: _field(p, _tenureCtrl, 'Other', intOnly: true, dense: true, onChanged: (_) => setState(() {})),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(p, _feeCtrl, 'Processing fee', num: true, onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 8),
                    Expanded(child: _field(p, _gstCtrl, 'GST % (on int/fee)', num: true, onChanged: (_) => setState(() {}))),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('GST Presets:', style: TextStyle(color: p.textTertiary, fontSize: 10.6)),
                    const SizedBox(width: 6),
                    for (final g in const [0, 18])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$g%', style: TextStyle(color: p.textPrimary, fontSize: 10.8, fontWeight: FontWeight.w700)),
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(color: p.border),
                          onPressed: () => setState(() => _gstCtrl.text = '$g'),
                        ),
                      ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() {
                        _manualEmi = !_manualEmi;
                        if (_manualEmi && _emiOverrideCtrl.text.trim().isEmpty && bd.computedEmi > 0) {
                          _emiOverrideCtrl.text = bd.computedEmi.toStringAsFixed(2);
                        }
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text(
                          _manualEmi ? 'Use auto EMI' : 'Override EMI',
                          style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_manualEmi) ...[
                  const SizedBox(height: 6),
                  _field(
                    p,
                    _emiOverrideCtrl,
                    'Bank monthly EMI (auto: ${ctrl.fmt(bd.computedEmi)})',
                    num: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                if (bd.hasBalloonFinalMonth) ...[
                  const SizedBox(height: 8),
                  _warnBanner(p, 'Manual EMI is lower than reducing balance — the final month absorbs the remaining principal.'),
                ],
                if (bd.clearsEarly && _manualEmi) ...[
                  const SizedBox(height: 8),
                  _warnBanner(p, 'Manual EMI clears the principal before the final month — trailing months will be zero.'),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _dateTile(
                        p,
                        label: 'Fee / Purchase Date',
                        value: _kEmiDateFmt.format(_purchaseDate),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _purchaseDate,
                            firstDate: DateTime(2015),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _purchaseDate = d);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _dateTile(
                        p,
                        label: 'First EMI Date',
                        value: _kEmiDateFmt.format(_firstEmiDate),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _firstEmiDate,
                            firstDate: DateTime(2015),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _firstEmiDate = d);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _pickerRow(
                  p,
                  label: 'Principal Category',
                  value: cat != null ? '${cat.name}${_sub != null ? ' · $_sub' : ''}' : 'Select category',
                  icon: Icons.shopping_bag_outlined,
                  onTap: () async {
                    final res = await showCategoryPickerSheet(
                      context,
                      ctrl: ctrl,
                      type: TxnType.expense,
                      selectedCategoryId: _catId,
                      selectedSubcategory: _sub,
                    );
                    if (res != null) {
                      setState(() {
                        _catId = res.categoryId;
                        _sub = res.subcategory;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                _pickerRow(
                  p,
                  label: 'Interest / Fee / GST Category',
                  value: chargesCat != null
                      ? '${chargesCat.name}${_chargesSub != null ? ' · $_chargesSub' : ''}'
                      : 'Same as principal',
                  icon: Icons.receipt_outlined,
                  onClear: _chargesCatId != null ? () => setState(() { _chargesCatId = null; _chargesSub = null; }) : null,
                  onTap: () async {
                    final res = await showCategoryPickerSheet(
                      context,
                      ctrl: ctrl,
                      type: TxnType.expense,
                      selectedCategoryId: _chargesCatId,
                      selectedSubcategory: _chargesSub,
                    );
                    if (res != null) {
                      setState(() {
                        _chargesCatId = res.categoryId;
                        _chargesSub = res.subcategory;
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(p, _extraTagCtrl, 'Extra tag (opt., besides #emi)')),
                    const SizedBox(width: 8),
                    Expanded(child: _field(p, _noteCtrl, 'Note (opt.)')),
                  ],
                ),
                const SizedBox(height: 12),

                // Live Calculation Preview
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('CALCULATION PREVIEW', style: microLabel(p.accent, size: 8.6)),
                          const Spacer(),
                          Text(
                            'EMI ${ctrl.fmt(bd.usedEmi)}/mo',
                            style: numericStyle(color: p.textPrimary, size: 12.2, weight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _previewRow(p, 'Converted Principal', ctrl.fmt(bd.totalPrincipal), p.textPrimary),
                      _previewRow(p, 'Total Interest', ctrl.fmt(bd.totalInterest), p.expense),
                      _previewRow(p, 'Processing Fee', ctrl.fmt(bd.processingFee), p.warning),
                      _previewRow(
                        p,
                        'Total GST (Fee ${ctrl.fmt(bd.processingFeeGst)} + Int ${ctrl.fmt(bd.totalInterestGst)})',
                        ctrl.fmt(bd.totalGst),
                        p.warning,
                      ),
                      Divider(height: 12, color: p.borderStrong),
                      _previewRow(p, 'Grand Total Payable', ctrl.fmt(bd.grandTotal), p.accent, bold: true),
                      if (principal > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Will log $txnCount expense transactions tagged #emi'
                          '${_extraTagCtrl.text.trim().isNotEmpty ? ' #${_extraTagCtrl.text.trim().replaceFirst(RegExp(r'^#+'), '')}' : ''}',
                          style: TextStyle(color: p.textTertiary, fontSize: 10.6, fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (principal > 0 && bd.rows.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _previewExpanded = !_previewExpanded),
                          child: Row(
                            children: [
                              Text(
                                _previewExpanded ? 'Hide monthly breakdown' : 'Preview monthly breakdown',
                                style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w800),
                              ),
                              Icon(
                                _previewExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: p.accent,
                              ),
                            ],
                          ),
                        ),
                        if (_previewExpanded) ...[
                          const SizedBox(height: 6),
                          for (final row in bd.rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2.5),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 68,
                                    child: Text(
                                      '#${row.monthNumber} ${_kEmiMonthYrFmt.format(row.date)}',
                                      style: TextStyle(color: p.textSecondary, fontSize: 10.2, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      'P ${ctrl.fmt(row.principal, showDecimals: false)} · I ${ctrl.fmt(row.interest, showDecimals: false)} · G ${ctrl.fmt(row.gstOnInterest, showDecimals: false)}',
                                      style: numericStyle(color: p.textPrimary, size: 10.0, weight: FontWeight.w600),
                                    ),
                                  ),
                                  Text(
                                    ctrl.fmt(row.totalMonthlyOutflow, showDecimals: false),
                                    style: numericStyle(color: p.accent, size: 10.4, weight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: (principal <= 0 || _saving) ? null : _submit,
                  child: Text(
                    _saving
                        ? 'Logging...'
                        : 'Log All $txnCount EMI Transactions',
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

  Widget _warnBanner(LedgrPalette p, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: p.warning.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.warning.withValues(alpha: 0.45)),
        ),
        child: Text(text, style: TextStyle(color: p.warning, fontSize: 10.8, fontWeight: FontWeight.w700)),
      );

  Widget _previewRow(LedgrPalette p, String label, String value, Color color, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: bold ? p.textPrimary : p.textSecondary,
                  fontSize: bold ? 12.2 : 11.2,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            Text(
              value,
              style: numericStyle(color: color, size: bold ? 13.0 : 11.6, weight: bold ? FontWeight.w900 : FontWeight.w700),
            ),
          ],
        ),
      );

  Widget _dateTile(LedgrPalette p, {required String label, required String value, required VoidCallback onTap}) =>
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: p.textTertiary, fontSize: 9.8)),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded, size: 13, color: p.accent),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      value,
                      style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _field(
    LedgrPalette p,
    TextEditingController c,
    String label, {
    bool num = false,
    bool intOnly = false,
    bool dense = false,
    ValueChanged<String>? onChanged,
  }) =>
      TextField(
        controller: c,
        onChanged: onChanged,
        keyboardType: intOnly
            ? TextInputType.number
            : (num ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text),
        textCapitalization: (!num && !intOnly) ? TextCapitalization.sentences : TextCapitalization.none,
        style: TextStyle(color: p.textPrimary, fontSize: dense ? 12.2 : 13.2),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: p.textSecondary, fontSize: 11.4),
          isDense: dense,
          filled: true,
          fillColor: p.surfaceElevated,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.border)),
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
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: p.accent),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(color: p.textTertiary, fontSize: 10)),
                    Text(
                      value,
                      style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 16, color: p.textTertiary),
                  onPressed: onClear,
                ),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.textTertiary),
            ],
          ),
        ),
      );
}

/// Detail sheet for a Purchase EMI plan: shows complete summary, month-by-month
/// schedule (Principal/Interest/GST/Closing Bal), and exact filtered linked transactions.
Future<void> showPurchaseEmiDetailSheet(
  BuildContext context, {
  required AppController ctrl,
  required Account account,
  required PurchaseEmiPlan plan,
  required PurchaseEmiBreakdown breakdown,
  required PurchaseEmiStatus status,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PurchaseEmiDetailSheet(
      ctrl: ctrl,
      account: account,
      plan: plan,
      breakdown: breakdown,
      status: status,
    ),
  );
}

class _PurchaseEmiDetailSheet extends StatefulWidget {
  const _PurchaseEmiDetailSheet({
    required this.ctrl,
    required this.account,
    required this.plan,
    required this.breakdown,
    required this.status,
  });
  final AppController ctrl;
  final Account account;
  final PurchaseEmiPlan plan;
  final PurchaseEmiBreakdown breakdown;
  final PurchaseEmiStatus status;

  @override
  State<_PurchaseEmiDetailSheet> createState() => _PurchaseEmiDetailSheetState();
}

class _PurchaseEmiDetailSheetState extends State<_PurchaseEmiDetailSheet> {
  int _tab = 0; // 0 = Schedule, 1 = Linked Txns

  Future<void> _confirmDelete() async {
    final p = context.p;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text('Delete "${widget.plan.title}"?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: Text(
          'Choose whether to remove only the EMI tracker plan or also batch-delete all ${widget.plan.linkedTxnIds.length} logged transactions (with 30s Undo).',
          style: TextStyle(color: p.textSecondary, fontSize: 12.6, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'plan_only'),
            child: Text('Plan Only', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.expense),
            onPressed: () => Navigator.pop(ctx, 'plan_and_txns'),
            child: const Text('Delete All', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    await widget.ctrl.deletePurchaseEmi(
      widget.plan.id,
      deleteTransactions: choice == 'plan_and_txns',
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final bd = widget.breakdown;
    final st = widget.status;
    final idSet = widget.plan.linkedTxnIds.toSet();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final linkedTxns = ctrl.transactions
            .where((t) => idSet.contains(t.id))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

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
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.plan.title,
                            style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w900),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${widget.account.name} · ${widget.plan.annualRatePct.toStringAsFixed(2)}% p.a. · ${widget.plan.tenureMonths}m · GST ${widget.plan.gstRatePct.toStringAsFixed(0)}%',
                            style: TextStyle(color: p.textTertiary, fontSize: 11.2),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete EMI plan',
                      icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                      onPressed: _confirmDelete,
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: p.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Summary stats card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _statCol(p, 'PRINCIPAL', ctrl.fmt(bd.totalPrincipal, showDecimals: false), p.textPrimary),
                          _statCol(p, 'INTEREST', ctrl.fmt(bd.totalInterest, showDecimals: false), p.expense),
                          _statCol(p, 'FEE + GST', ctrl.fmt(bd.processingFee + bd.totalGst, showDecimals: false), p.warning),
                          _statCol(p, 'LEFT', ctrl.fmt(st.totalPayableLeft, showDecimals: false), st.isCompleted ? p.income : p.accent),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: st.progressPct,
                          minHeight: 6,
                          backgroundColor: p.bg.withValues(alpha: 0.5),
                          valueColor: AlwaysStoppedAnimation(st.isCompleted ? p.income : p.accent),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Text(
                            '${st.monthsElapsed}/${widget.plan.tenureMonths} months elapsed',
                            style: TextStyle(color: p.textSecondary, fontSize: 10.6, fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Text(
                            'Grand Total ${ctrl.fmt(bd.grandTotal)}',
                            style: numericStyle(color: p.textTertiary, size: 10.6, weight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SlidingSegmentedPill<int>(
                  values: const [0, 1],
                  labels: ['Schedule (${bd.rows.length}m)', 'Txns (${linkedTxns.length})'],
                  selected: _tab,
                  height: 36,
                  fontSize: 11.4,
                  onChanged: (v) => setState(() => _tab = v),
                ),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: _tab == 0
                    ? ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          if (bd.processingFee > 0 || bd.processingFeeGst > 0)
                            Container(
                              margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: p.warning.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: p.warning.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.receipt_long_rounded, size: 15, color: p.warning),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Upfront (${_kEmiDateFmt.format(widget.plan.purchaseDate)}): Fee ${ctrl.fmt(bd.processingFee)} + GST ${ctrl.fmt(bd.processingFeeGst)}',
                                      style: TextStyle(color: p.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            color: p.surfaceElevated,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                            child: Row(
                              children: [
                                SizedBox(width: 26, child: Text('#', style: microLabel(p.textTertiary, size: 8.2))),
                                Expanded(flex: 3, child: Text('DATE', style: microLabel(p.textTertiary, size: 8.2))),
                                Expanded(flex: 2, child: Text('PRIN.', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                                Expanded(flex: 2, child: Text('INT.', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                                Expanded(flex: 2, child: Text('GST', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                                Expanded(flex: 2, child: Text('TOTAL', textAlign: TextAlign.right, style: microLabel(p.textTertiary, size: 8.2))),
                              ],
                            ),
                          ),
                          for (final row in bd.rows) ...[
                            Builder(builder: (_) {
                              final rowDay = DateTime(row.date.year, row.date.month, row.date.day);
                              final done = !rowDay.isAfter(todayOnly);
                              return Container(
                                color: done ? p.income.withValues(alpha: 0.06) : Colors.transparent,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 26,
                                      child: Text(
                                        '${row.monthNumber}',
                                        style: numericStyle(
                                          color: done ? p.income : p.textTertiary,
                                          size: 10.8,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        _kEmiMonthYrFmt.format(row.date),
                                        style: TextStyle(color: p.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        ctrl.fmt(row.principal, showDecimals: false),
                                        textAlign: TextAlign.right,
                                        style: numericStyle(color: p.textPrimary, size: 10.8, weight: FontWeight.w600),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        ctrl.fmt(row.interest, showDecimals: false),
                                        textAlign: TextAlign.right,
                                        style: numericStyle(color: p.expense, size: 10.8, weight: FontWeight.w600),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        ctrl.fmt(row.gstOnInterest, showDecimals: false),
                                        textAlign: TextAlign.right,
                                        style: numericStyle(color: p.warning, size: 10.8, weight: FontWeight.w600),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        ctrl.fmt(row.totalMonthlyOutflow, showDecimals: false),
                                        textAlign: TextAlign.right,
                                        style: numericStyle(color: p.accent, size: 11.0, weight: FontWeight.w800),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            Divider(height: 1, color: p.border),
                          ],
                        ],
                      )
                    : linkedTxns.isEmpty
                        ? Center(
                            child: Text(
                              'No linked transactions found.',
                              style: TextStyle(color: p.textSecondary, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: linkedTxns.length,
                            separatorBuilder: (_, _) => Divider(height: 1, indent: 70, endIndent: 16, color: p.border),
                            itemBuilder: (_, i) {
                              final tx = linkedTxns[i];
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

  Widget _statCol(LedgrPalette p, String label, String value, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: microLabel(p.textTertiary, size: 7.6, spacing: 0.7)),
            const SizedBox(height: 2),
            Text(
              value,
              style: numericStyle(color: color, size: 12.2, weight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
}
