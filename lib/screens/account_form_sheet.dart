import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/bank_card_widget.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/entity_pickers.dart';

Future<void> showAccountFormSheet(
  BuildContext context, {
  required AppController ctrl,
  Account? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccountFormSheet(ctrl: ctrl, existing: existing),
  );
}

class _AccountFormSheet extends StatefulWidget {
  const _AccountFormSheet({required this.ctrl, this.existing});
  final AppController ctrl;
  final Account? existing;

  @override
  State<_AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends State<_AccountFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balCtrl;
  late final TextEditingController _last4Ctrl;
  late final TextEditingController _limitCtrl;
  late final TextEditingController _billDayCtrl;
  late final TextEditingController _dueDayCtrl;
  late final TextEditingController _verifyDaysCtrl;
  late final TextEditingController _minBalCtrl;

  late String _selectedGroupKey; // built-in name or 'custom:<id>'
  late String _currency;
  late int _colorValue;
  late String _iconName;
  late int _skinIndex;
  late bool _includeInTotal;
  late bool _isDisabled;
  String? _logoKey;
  String? _defaultPayAccountId;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _balCtrl = TextEditingController(
      text: e != null ? e.balance.toStringAsFixed(e.balance == e.balance.roundToDouble() ? 0 : 2) : '0',
    );
    _last4Ctrl = TextEditingController(text: e?.lastFour ?? '');
    _limitCtrl = TextEditingController(
      text: e?.creditLimit != null ? e!.creditLimit!.toStringAsFixed(0) : '',
    );
    _billDayCtrl = TextEditingController(text: e?.billingDay?.toString() ?? '15');
    _dueDayCtrl = TextEditingController(text: e?.paymentDueDay?.toString() ?? '5');
    _verifyDaysCtrl = TextEditingController(text: e?.verifyValidDays?.toString() ?? '');
    _minBalCtrl = TextEditingController(
      text: (e?.minBalance != null && e!.minBalance! > 0)
          ? e.minBalance!.toStringAsFixed(e.minBalance == e.minBalance!.roundToDouble() ? 0 : 2)
          : '',
    );
    _selectedGroupKey = e?.groupKey ?? AccountGroup.bank.name;
    _currency = e?.currency ?? widget.ctrl.primaryCurrency;
    _colorValue = e?.colorValue ?? kAccentColors[1];
    _iconName = e?.iconName ?? widget.ctrl.groupDefaultIcon(_selectedGroupKey);
    _skinIndex = e?.skinIndex ?? 0;
    _includeInTotal = e?.includeInTotal ?? true;
    _isDisabled = e?.isDisabled ?? false;
    _logoKey = e?.logoKey;
    _defaultPayAccountId = e?.defaultPayAccountId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balCtrl.dispose();
    _last4Ctrl.dispose();
    _limitCtrl.dispose();
    _billDayCtrl.dispose();
    _dueDayCtrl.dispose();
    _verifyDaysCtrl.dispose();
    _minBalCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an account name')),
      );
      return;
    }
    final isCustom = _selectedGroupKey.startsWith('custom:');
    final group = isCustom
        ? AccountGroup.other
        : AccountGroup.values.firstWhere((g) => g.name == _selectedGroupKey, orElse: () => AccountGroup.other);
    final isCard = !isCustom && group == AccountGroup.creditCard;
    final isLiab = widget.ctrl.isGroupLiability(_selectedGroupKey);
    final supportsVerify = !isCustom && (group == AccountGroup.bank || group == AccountGroup.wallet);

    final balance = double.tryParse(_balCtrl.text.trim()) ?? 0;
    final limit = double.tryParse(_limitCtrl.text.trim());
    final billDay = int.tryParse(_billDayCtrl.text.trim());
    final dueDay = int.tryParse(_dueDayCtrl.text.trim());
    final verifyDaysRaw = int.tryParse(_verifyDaysCtrl.text.trim());
    final minBalRaw = double.tryParse(_minBalCtrl.text.trim());
    final minBal = (!isLiab && minBalRaw != null && minBalRaw > 0) ? minBalRaw : null;

    final acc = Account(
      id: widget.existing?.id ?? generateId('acc'),
      name: name,
      group: group,
      customGroupKey: isCustom ? _selectedGroupKey : null,
      balance: balance,
      colorValue: _colorValue,
      iconName: _iconName,
      currency: _currency,
      lastFour: _last4Ctrl.text.trim().isEmpty ? null : _last4Ctrl.text.trim(),
      creditLimit: isCard ? limit : null,
      billingDay: isCard ? (billDay?.clamp(1, 31) ?? 15) : null,
      paymentDueDay: isCard ? (dueDay?.clamp(1, 31) ?? 5) : null,
      includeInTotal: _includeInTotal,
      isDisabled: _isDisabled,
      logoKey: _logoKey,
      defaultPayAccountId: isCard ? _defaultPayAccountId : null,
      openingBalance: widget.existing?.openingBalance ?? 0,
      lastVerifiedAt: widget.existing?.lastVerifiedAt,
      verifyValidDays: supportsVerify && verifyDaysRaw != null && verifyDaysRaw >= 1
          ? verifyDaysRaw.clamp(1, 365)
          : null,
      minBalance: minBal,
      note: widget.existing?.note,
      skinIndex: _skinIndex,
      sortOrder: widget.existing?.sortOrder ?? widget.ctrl.accounts.length,
    );
    await widget.ctrl.saveAccount(acc);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _createCustomType() async {
    final p = context.p;
    final nameCtrl = TextEditingController();
    bool isLiab = false;
    String icon = 'wallet';

    final created = await showDialog<CustomAccountGroup>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: p.surface,
          title: Text('New Account Type', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: TextStyle(color: p.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Type name (e.g. Crypto, Gold, PPF)',
                  filled: true,
                  fillColor: p.surfaceElevated,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Treat as Liability', style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: Text('Subtracts from Net Worth', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                value: isLiab,
                activeThumbColor: p.expense,
                onChanged: (v) => setD(() => isLiab = v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ['wallet', 'savings', 'trending_up', 'work', 'storefront', 'favorite', 'shield', 'devices']
                    .map((ic) => GestureDetector(
                          onTap: () => setD(() => icon = ic),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: icon == ic ? p.accent.withValues(alpha: 0.2) : p.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: icon == ic ? p.accent : p.border),
                            ),
                            child: Icon(iconForName(ic), size: 17, color: icon == ic ? p.accent : p.textSecondary),
                          ),
                        ))
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent),
              onPressed: () {
                final n = nameCtrl.text.trim();
                if (n.isEmpty) return;
                Navigator.pop(
                  ctx,
                  CustomAccountGroup(
                    id: generateId('cg'),
                    name: n,
                    iconName: icon,
                    isLiability: isLiab,
                  ),
                );
              },
              child: const Text('Add Type', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
    if (created != null) {
      await widget.ctrl.saveCustomAccountGroup(created);
      setState(() {
        _selectedGroupKey = created.storageKey;
        _iconName = created.iconName;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final isCustom = _selectedGroupKey.startsWith('custom:');
    final isCard = !isCustom && _selectedGroupKey == AccountGroup.creditCard.name;
    final isLiab = widget.ctrl.isGroupLiability(_selectedGroupKey);

    final preview = Account(
      id: 'preview',
      name: _nameCtrl.text.trim().isEmpty ? 'New Account' : _nameCtrl.text.trim(),
      group: isCustom
          ? AccountGroup.other
          : AccountGroup.values.firstWhere((g) => g.name == _selectedGroupKey, orElse: () => AccountGroup.other),
      customGroupKey: isCustom ? _selectedGroupKey : null,
      balance: double.tryParse(_balCtrl.text.trim()) ?? 0,
      colorValue: _colorValue,
      iconName: _iconName,
      lastFour: _last4Ctrl.text.trim().isEmpty ? null : _last4Ctrl.text.trim(),
      creditLimit: isCard ? double.tryParse(_limitCtrl.text.trim()) : null,
      includeInTotal: _includeInTotal,
      logoKey: _logoKey,
      skinIndex: _skinIndex,
    );

    final allGroupKeys = [
      ...AccountGroup.values.map((g) => g.name),
      ...widget.ctrl.customAccountGroups.map((c) => c.storageKey),
    ];

    final resolvedLogoKey = resolveAccountLogoKey(preview);
    final logoLabel = _logoKey == kForceGenericIconKey
        ? 'Generic Icon'
        : (brandLogoByKey(resolvedLogoKey)?.name ?? 'Auto (no match)');

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Text(
                  widget.existing != null ? 'EDIT ACCOUNT' : 'NEW ACCOUNT',
                  style: microLabel(p.textSecondary),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: p.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 6, 20, MediaQuery.of(context).viewInsets.bottom + 24),
              children: [
                Center(
                  child: SizedBox(
                    height: 150,
                    child: BankCardWidget(
                      account: preview,
                      balanceText: widget.ctrl.fmt(preview.balance, allowHide: false),
                      width: double.infinity,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('BANK / BRAND LOGO', style: microLabel(p.textTertiary, size: 9.5)),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    final picked = await showBrandLogoPickerSheet(
                      context,
                      currentLogoKey: _logoKey ?? resolvedLogoKey,
                      accountName: preview.name,
                    );
                    if (picked != null) {
                      setState(() => _logoKey = picked.isEmpty ? null : picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: [
                        AccountLogoBadge(account: preview, size: 36, radius: 10),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(logoLabel, style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700)),
                              Text(
                                'Tap to pick from 70+ Indian banks, cards, wallets & funds',
                                style: TextStyle(color: p.textTertiary, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.textSecondary, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('CARD SKIN', style: microLabel(p.textTertiary, size: 9.5)),
                const SizedBox(height: 8),
                Row(
                  children: List.generate(kCardSkins.length, (i) {
                    final active = _skinIndex == i;
                    return GestureDetector(
                      onTap: () => setState(() => _skinIndex = i),
                      child: Container(
                        width: 40,
                        height: 28,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(colors: [kCardSkins[i][0], kCardSkins[i][2]]),
                          border: Border.all(
                            color: active ? Colors.white : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('ACCOUNT TYPE', style: microLabel(p.textTertiary, size: 9.5)),
                    GestureDetector(
                      onTap: _createCustomType,
                      child: Text(
                        '+ Custom Type',
                        style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: allGroupKeys.map((key) {
                    final active = _selectedGroupKey == key;
                    final labelLower = widget.ctrl.groupLabel(key).trim().toLowerCase();
                    final isCardType = key == AccountGroup.creditCard.name;
                    final isLoanType = key == AccountGroup.loan.name;
                    final isInvestType = key == AccountGroup.investment.name ||
                        labelLower == 'investment' ||
                        labelLower == 'investments';
                    final Color? specialColor = isCardType
                        ? const Color(0xFFF59E0B)
                        : isLoanType
                            ? const Color(0xFFFF5E73)
                            : isInvestType
                                ? const Color(0xFF10B981)
                                : null;
                    final IconData? specialIcon = isCardType
                        ? Icons.credit_card_rounded
                        : isLoanType
                            ? Icons.account_balance_rounded
                            : isInvestType
                                ? Icons.trending_up_rounded
                                : null;
                    final tint = specialColor ?? p.accent;
                    return ChoiceChip(
                      avatar: specialIcon != null
                          ? Icon(specialIcon, size: 15, color: active ? tint : tint.withValues(alpha: 0.9))
                          : null,
                      label: Text(widget.ctrl.groupShortLabel(key)),
                      selected: active,
                      selectedColor: tint.withValues(alpha: specialColor != null ? 0.28 : 0.2),
                      backgroundColor: specialColor != null
                          ? specialColor.withValues(alpha: p.isDark ? 0.14 : 0.10)
                          : p.surfaceElevated,
                      labelStyle: TextStyle(
                        color: active
                            ? (specialColor ?? p.accent)
                            : (specialColor != null ? specialColor.withValues(alpha: 0.95) : p.textSecondary),
                        fontWeight: (active || specialColor != null) ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 12,
                      ),
                      side: BorderSide(
                        color: active
                            ? tint
                            : (specialColor != null ? specialColor.withValues(alpha: 0.48) : p.border),
                        width: (active || specialColor != null) ? 1.25 : 1.0,
                      ),
                      onSelected: (_) => setState(() {
                        _selectedGroupKey = key;
                        _iconName = widget.ctrl.groupDefaultIcon(key);
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                _input(p, _nameCtrl, 'Account name (e.g. HDFC Savings)', onChange: () => setState(() {})),
                const SizedBox(height: 10),
                _input(
                  p,
                  _balCtrl,
                  isLiab ? 'Current outstanding balance' : 'Current balance',
                  keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  onChange: () => setState(() {}),
                ),
                const SizedBox(height: 10),
                _input(
                  p,
                  _last4Ctrl,
                  'Last 4 digits (optional)',
                  keyboard: TextInputType.number,
                  maxLen: 4,
                  onChange: () => setState(() {}),
                ),
                if (isCard) ...[
                  const SizedBox(height: 10),
                  _input(
                    p,
                    _limitCtrl,
                    'Credit limit',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    onChange: () => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _input(p, _billDayCtrl, 'Bill day (1–31)', keyboard: TextInputType.number)),
                      const SizedBox(width: 10),
                      Expanded(child: _input(p, _dueDayCtrl, 'Due day (1–31)', keyboard: TextInputType.number)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('DEFAULT BILL-PAYMENT ACCOUNT', style: microLabel(p.textTertiary, size: 9.5)),
                  const SizedBox(height: 6),
                  Builder(builder: (_) {
                    final payAcc = _defaultPayAccountId != null
                        ? widget.ctrl.accountMap[_defaultPayAccountId!]
                        : null;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final picked = await showAccountPickerSheet(
                          context,
                          ctrl: widget.ctrl,
                          selectedAccountId: _defaultPayAccountId,
                          title: 'DEFAULT PAYMENT ACCOUNT',
                        );
                        if (picked != null) {
                          setState(() => _defaultPayAccountId = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: payAcc != null ? p.accent.withValues(alpha: 0.45) : p.border),
                        ),
                        child: Row(
                          children: [
                            if (payAcc != null)
                              AccountLogoBadge(account: payAcc, size: 32, radius: 9)
                            else
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: p.surface,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: p.border),
                                ),
                                child: Icon(Icons.account_balance_outlined, size: 17, color: p.textTertiary),
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    payAcc?.name ?? 'None selected (ask every time)',
                                    style: TextStyle(
                                      color: payAcc != null ? p.textPrimary : p.textSecondary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    'Auto-selected when paying this card bill',
                                    style: TextStyle(color: p.textTertiary, fontSize: 10.6),
                                  ),
                                ],
                              ),
                            ),
                            if (payAcc != null)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.close_rounded, size: 17, color: p.textTertiary),
                                onPressed: () => setState(() => _defaultPayAccountId = null),
                              )
                            else
                              Icon(Icons.chevron_right_rounded, color: p.textSecondary, size: 19),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 14),
                Text('DEFAULT CURRENCY / UNIT', style: microLabel(p.textTertiary, size: 9.5)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: widget.ctrl.availableCurrencies.map((c) {
                    final active = _currency == c.code;
                    return ChoiceChip(
                      label: Text('${c.symbol} ${c.code}'),
                      selected: active,
                      selectedColor: p.accent.withValues(alpha: 0.2),
                      backgroundColor: p.surfaceElevated,
                      labelStyle: TextStyle(
                        color: active ? p.accent : p.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.8,
                      ),
                      side: BorderSide(color: active ? p.accent : p.border),
                      onSelected: (_) => setState(() => _currency = c.code),
                    );
                  }).toList(),
                ),
                if (!isLiab) ...[
                  const SizedBox(height: 12),
                  _input(
                    p,
                    _minBalCtrl,
                    'Minimum balance to maintain (blank = no alert)',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ],
                if (!isCustom && (_selectedGroupKey == AccountGroup.bank.name || _selectedGroupKey == AccountGroup.wallet.name)) ...[
                  const SizedBox(height: 12),
                  _input(
                    p,
                    _verifyDaysCtrl,
                    'Balance verify valid days (blank = ${widget.ctrl.defaultVerifyValidDays}d default)',
                    keyboard: TextInputType.number,
                    maxLen: 3,
                  ),
                ],
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Include in Net Worth', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: Text('Count this account toward total assets/liabilities', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                  value: _includeInTotal,
                  activeThumbColor: p.accent,
                  onChanged: (v) => setState(() => _includeInTotal = v),
                ),
                if (widget.existing != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Disable / Archive Account', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'Hide from Assets & pickers; all transactions stay preserved',
                      style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                    ),
                    value: _isDisabled,
                    activeThumbColor: p.warning,
                    onChanged: (v) => setState(() => _isDisabled = v),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: Text(
                      widget.existing != null ? 'Save Changes' : 'Create Account',
                      style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _input(
    LedgrPalette p,
    TextEditingController ctrl,
    String label, {
    TextInputType? keyboard,
    int? maxLen,
    VoidCallback? onChange,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      maxLength: maxLen,
      onChanged: onChange != null ? (_) => onChange() : null,
      style: TextStyle(color: p.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 13),
        filled: true,
        fillColor: p.surfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accent, width: 1.4),
        ),
      ),
    );
  }
}
