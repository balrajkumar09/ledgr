import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/motion.dart';
import '../widgets/tag_picker_sheet.dart';

/// Full combinable filter modal with:
/// - **Last 3 Financial Years** buttons (`FY 2026–27`, `FY 2025–26`, `FY 2024–25`)
/// - **Two-column Account picker** (Type | Account)
/// - **Two-column Category picker** (Category | Subcategory) scoped to selected Type
///   (Income only shows Income categories, Expense only shows Expense categories, Transfer hides categories!)
Future<TxFilter?> showTxFilterSheet(
  BuildContext context, {
  required AppController ctrl,
  required TxFilter initial,
  bool includeKeyword = true,
}) {
  return showModalBottomSheet<TxFilter>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.p.surface,
    builder: (_) => _TxFilterSheet(
      ctrl: ctrl,
      initial: initial,
      includeKeyword: includeKeyword,
    ),
  );
}

class _TxFilterSheet extends StatefulWidget {
  const _TxFilterSheet({
    required this.ctrl,
    required this.initial,
    required this.includeKeyword,
  });

  final AppController ctrl;
  final TxFilter initial;
  final bool includeKeyword;

  @override
  State<_TxFilterSheet> createState() => _TxFilterSheetState();
}

class _TxFilterSheetState extends State<_TxFilterSheet> {
  late TxFilter _f;
  late final TextEditingController _queryCtrl;
  late final TextEditingController _minCtrl;
  late final TextEditingController _maxCtrl;

  @override
  void initState() {
    super.initState();
    _f = widget.initial;
    _queryCtrl = TextEditingController(text: _f.query);
    _minCtrl = TextEditingController(text: _f.minAmount != null ? _f.minAmount!.toStringAsFixed(0) : '');
    _maxCtrl = TextEditingController(text: _f.maxAmount != null ? _f.maxAmount!.toStringAsFixed(0) : '');
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
      initialDateRange: (_f.customStart != null && _f.customEnd != null)
          ? DateTimeRange(start: _f.customStart!, end: _f.customEnd!)
          : DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (picked == null) return;
    setState(() {
      _f = _f.copyWith(
        period: FilterPeriodPreset.custom,
        clearFyYear: true,
        customStart: picked.start,
        customEnd: picked.end,
      );
    });
  }

  void _setType(TxnType? next) {
    setState(() {
      var updated = next == null ? _f.copyWith(clearType: true) : _f.copyWith(type: next);
      // Clear category if it no longer matches the selected type (or if Transfer is selected)
      if (next == TxnType.transfer) {
        updated = updated.copyWith(clearCategory: true, clearSubcategory: true);
      } else if (next != null && updated.categoryId != null) {
        final cat = widget.ctrl.categoryMap[updated.categoryId!];
        if (cat != null && cat.type != next) {
          updated = updated.copyWith(clearCategory: true, clearSubcategory: true);
        }
      }
      _f = updated;
    });
  }

  Future<void> _openTwoColAccountPicker() async {
    final p = context.p;
    final groups = widget.ctrl.accountGroupOrder
        .where((k) => widget.ctrl.accounts.any((a) => a.groupKey == k))
        .toList();
    String? activeKey = _f.accountId != null
        ? widget.ctrl.accountMap[_f.accountId!]?.groupKey
        : groups.firstOrNull;

    final res = await showModalBottomSheet<({String? accountId, bool cleared})>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          final key = (activeKey != null && groups.contains(activeKey)) ? activeKey! : groups.first;
          final items = widget.ctrl.accounts.where((a) => a.groupKey == key).toList();
          return SafeArea(
            child: Container(
              height: MediaQuery.of(context).size.height * 0.56,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text('FILTER BY ACCOUNT', style: microLabel(p.textSecondary)),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, (accountId: null, cleared: true)),
                        child: Text('All Accounts', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Row(
                      children: [
                        SizedBox(
                          width: 132,
                          child: Container(
                            decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
                            child: ListView.builder(
                              itemCount: groups.length,
                              itemBuilder: (_, i) {
                                final k = groups[i];
                                final act = k == key;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setM(() => activeKey = k);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                    decoration: BoxDecoration(color: act ? p.accent.withValues(alpha: 0.16) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                                    child: Text(widget.ctrl.groupShortLabel(k), style: TextStyle(color: act ? p.accent : p.textPrimary, fontSize: 12.5, fontWeight: act ? FontWeight.w800 : FontWeight.w600)),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final a = items[i];
                              final sel = a.id == _f.accountId;
                              return BouncyTap(
                                onTap: () => Navigator.pop(ctx, (accountId: a.id, cleared: false)),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: sel ? p.accent.withValues(alpha: 0.16) : p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(color: sel ? p.accent : p.border),
                                  ),
                                  child: Row(
                                    children: [
                                      AccountLogoBadge(account: a, size: 32, radius: 9),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          a.isDisabled ? '${a.name} (disabled)' : a.name,
                                          style: TextStyle(color: a.isDisabled ? p.textSecondary : p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (sel) Icon(Icons.check_circle_rounded, color: p.accent, size: 17),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (res != null) {
      setState(() => _f = res.cleared ? _f.copyWith(clearAccount: true) : _f.copyWith(accountId: res.accountId));
    }
  }

  Future<void> _openTwoColCategoryPicker() async {
    final p = context.p;
    final cats = _f.type == TxnType.income
        ? widget.ctrl.categoriesFor(TxnType.income)
        : (_f.type == TxnType.expense
            ? widget.ctrl.categoriesFor(TxnType.expense)
            : widget.ctrl.categories);
    if (cats.isEmpty) return;
    String? activeCatId = _f.categoryId != null && cats.any((c) => c.id == _f.categoryId)
        ? _f.categoryId
        : cats.first.id;

    final res = await showModalBottomSheet<({String? catId, String? sub, bool cleared})>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          final activeCat = cats.where((c) => c.id == activeCatId).firstOrNull ?? cats.first;
          return SafeArea(
            child: Container(
              height: MediaQuery.of(context).size.height * 0.58,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        _f.type == null ? 'FILTER BY CATEGORY' : 'FILTER ${_f.type!.name.toUpperCase()} CATEGORIES',
                        style: microLabel(p.textSecondary),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, (catId: null, sub: null, cleared: true)),
                        child: Text('All Categories', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Row(
                      children: [
                        SizedBox(
                          width: 152,
                          child: Container(
                            decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
                            child: ListView.builder(
                              itemCount: cats.length,
                              itemBuilder: (_, i) {
                                final c = cats[i];
                                final act = c.id == activeCat.id;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setM(() => activeCatId = c.id);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
                                    decoration: BoxDecoration(color: act ? c.color.withValues(alpha: 0.16) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                                    child: Row(
                                      children: [
                                        CategoryGlyph(iconName: c.iconName, color: c.color, size: 18),
                                        const SizedBox(width: 7),
                                        Expanded(child: Text(c.name, style: TextStyle(color: act ? c.color : p.textPrimary, fontSize: 12.2, fontWeight: act ? FontWeight.w800 : FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ListView(
                            children: [
                              BouncyTap(
                                onTap: () => Navigator.pop(ctx, (catId: activeCat.id, sub: null, cleared: false)),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: (_f.categoryId == activeCat.id && _f.subcategory == null) ? activeCat.color.withValues(alpha: 0.16) : p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: (_f.categoryId == activeCat.id && _f.subcategory == null) ? activeCat.color : p.border),
                                  ),
                                  child: Text('All ${activeCat.name}', style: TextStyle(color: p.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w700)),
                                ),
                              ),
                              ...activeCat.subcategories.map((sub) {
                                final act = _f.categoryId == activeCat.id && _f.subcategory == sub;
                                return BouncyTap(
                                  onTap: () => Navigator.pop(ctx, (catId: activeCat.id, sub: sub, cleared: false)),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: act ? activeCat.color.withValues(alpha: 0.16) : p.surfaceElevated,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: act ? activeCat.color : p.border),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(child: Text(sub, style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w600))),
                                        if (act) Icon(Icons.check_circle_rounded, color: activeCat.color, size: 17),
                                      ],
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
                ],
              ),
            ),
          );
        },
      ),
    );
    if (res != null) {
      setState(() => _f = res.cleared
          ? _f.copyWith(clearCategory: true, clearSubcategory: true)
          : _f.copyWith(categoryId: res.catId, subcategory: res.sub, clearSubcategory: res.sub == null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final fyYears = lastThreeFyStartYears();
    final acc = _f.accountId != null ? widget.ctrl.accountMap[_f.accountId!] : null;
    final cat = _f.categoryId != null ? widget.ctrl.categoryMap[_f.categoryId!] : null;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('FILTER TRANSACTIONS', style: microLabel(p.textSecondary)),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    _queryCtrl.clear();
                    _minCtrl.clear();
                    _maxCtrl.clear();
                    setState(() => _f = const TxFilter());
                  },
                  child: Text('Reset All', style: TextStyle(color: p.expense, fontWeight: FontWeight.w700, fontSize: 12.5)),
                ),
              ],
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (widget.includeKeyword) ...[
                    TextField(
                      controller: _queryCtrl,
                      style: TextStyle(color: p.textPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Keyword (note, category, account)',
                        prefixIcon: Icon(Icons.search_rounded, color: p.textTertiary, size: 19),
                        filled: true,
                        fillColor: p.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  Text('PERIOD', style: microLabel(p.textTertiary, size: 9.5)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in const [
                        FilterPeriodPreset.allTime,
                        FilterPeriodPreset.weekly,
                        FilterPeriodPreset.monthly,
                        FilterPeriodPreset.yearly,
                        FilterPeriodPreset.custom,
                      ])
                        ChoiceChip(
                          label: Text(
                            preset == FilterPeriodPreset.custom && _f.customStart != null && _f.customEnd != null
                                ? '${DateFormat('d MMM').format(_f.customStart!)}–${DateFormat('d MMM').format(_f.customEnd!)}'
                                : preset.label,
                          ),
                          selected: _f.period == preset,
                          selectedColor: p.accent.withValues(alpha: 0.2),
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(color: _f.period == preset ? p.accent : p.border),
                          labelStyle: TextStyle(color: _f.period == preset ? p.accent : p.textSecondary, fontSize: 11.8, fontWeight: FontWeight.w600),
                          onSelected: (_) {
                            if (preset == FilterPeriodPreset.custom) {
                              _pickCustomRange();
                            } else {
                              setState(() => _f = _f.copyWith(period: preset, clearFyYear: true));
                            }
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('FINANCIAL YEARS (APR – MAR)', style: microLabel(p.textTertiary, size: 9)),
                  const SizedBox(height: 6),
                  Row(
                    children: fyYears.map((y) {
                      final active = _f.period == FilterPeriodPreset.financialYear && (_f.fyStartYear ?? fyYears.first) == y;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: BouncyTap(
                            onTap: () => setState(() => _f = _f.copyWith(period: FilterPeriodPreset.financialYear, fyStartYear: y)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: active ? p.accent.withValues(alpha: 0.2) : p.surfaceElevated,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: active ? p.accent : p.border),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                financialYearLabelForYear(y),
                                style: TextStyle(color: active ? p.accent : p.textSecondary, fontSize: 11.2, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  Text('TYPE', style: microLabel(p.textTertiary, size: 9.5)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _typeChip(p, 'All', null, p.accent),
                      _typeChip(p, 'Expense', TxnType.expense, p.expense),
                      _typeChip(p, 'Income', TxnType.income, p.income),
                      _typeChip(p, 'Transfer', TxnType.transfer, p.transfer),
                      FilterChip(
                        avatar: Icon(
                          _f.starredOnly ? Icons.star_rounded : Icons.star_border_rounded,
                          size: 16,
                          color: _f.starredOnly ? p.warning : p.textSecondary,
                        ),
                        label: const Text('Starred only'),
                        selected: _f.starredOnly,
                        selectedColor: p.warning.withValues(alpha: 0.2),
                        backgroundColor: p.surfaceElevated,
                        side: BorderSide(color: _f.starredOnly ? p.warning : p.border),
                        labelStyle: TextStyle(
                          color: _f.starredOnly ? p.warning : p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        showCheckmark: false,
                        onSelected: (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _f = _f.copyWith(starredOnly: v));
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Two-Column Account Picker Button
                  _pickerButton(
                    p: p,
                    label: 'ACCOUNT (2-COLUMN)',
                    value: acc?.name ?? 'All Accounts',
                    iconName: acc?.iconName ?? 'account_balance_wallet',
                    color: acc?.color ?? p.accent,
                    onTap: _openTwoColAccountPicker,
                  ),
                  const SizedBox(height: 10),

                  // Two-Column Category/Subcategory Picker Button (hidden for Transfers, scoped to Income/Expense!)
                  if (_f.type != TxnType.transfer)
                    _pickerButton(
                      p: p,
                      label: _f.type == TxnType.income
                          ? 'INCOME CATEGORY (2-COLUMN)'
                          : (_f.type == TxnType.expense ? 'EXPENSE CATEGORY (2-COLUMN)' : 'CATEGORY & SUBCATEGORY (2-COLUMN)'),
                      value: cat == null
                          ? 'All Categories'
                          : (_f.subcategory != null ? '${cat.name} · ${_f.subcategory}' : cat.name),
                      iconName: cat?.iconName ?? 'category',
                      color: cat?.color ?? (_f.type == TxnType.income ? p.income : p.expense),
                      onTap: _openTwoColCategoryPicker,
                    ),
                  const SizedBox(height: 10),
                  _pickerButton(
                    p: p,
                    label: 'TAGS (MULTI-SELECT)',
                    value: _f.tags.isEmpty
                        ? 'All Tags'
                        : _f.tags.map((t) => '#$t').join(', '),
                    iconName: 'sell',
                    color: _f.tags.isEmpty ? p.textSecondary : p.accent,
                    onTap: () async {
                      final picked = await showTagPickerSheet(
                        context,
                        ctrl: widget.ctrl,
                        initialSelected: _f.tags,
                        title: 'Filter by Tags',
                        allowCreate: false,
                      );
                      if (picked != null && mounted) {
                        setState(() => _f = _f.copyWith(tags: picked));
                      }
                    },
                  ),

                  const SizedBox(height: 12),
                  Text('AMOUNT RANGE (NEGATIVES ALLOWED)', style: microLabel(p.textTertiary, size: 9.5)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                          decoration: InputDecoration(labelText: 'Min', filled: true, fillColor: p.surfaceElevated, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(13))),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                          decoration: InputDecoration(labelText: 'Max', filled: true, fillColor: p.surfaceElevated, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(13))),
                        ),
                      ),
                    ],
                  ),
                ],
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
                onPressed: () {
                  final minVal = double.tryParse(_minCtrl.text.trim());
                  final maxVal = double.tryParse(_maxCtrl.text.trim());
                  Navigator.pop(
                    context,
                    _f.copyWith(
                      query: _queryCtrl.text.trim(),
                      minAmount: minVal,
                      clearMin: minVal == null,
                      maxAmount: maxVal,
                      clearMax: maxVal == null,
                    ),
                  );
                },
                child: const Text('Apply Filters', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pickerButton({
    required LedgrPalette p,
    required String label,
    required String value,
    required String iconName,
    required Color color,
    required VoidCallback onTap,
  }) {
    return BouncyTap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
        child: Row(
          children: [
            CategoryBadge(iconName: iconName, color: color, size: 34, radius: 10),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: microLabel(p.textTertiary, size: 8.5, spacing: 1.0)),
                  Text(value, style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textTertiary),
          ],
        ),
      ),
    );
  }

  Widget _typeChip(LedgrPalette p, String label, TxnType? type, Color color) {
    final active = _f.type == type;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      selectedColor: color.withValues(alpha: 0.2),
      backgroundColor: p.surfaceElevated,
      side: BorderSide(color: active ? color : p.border),
      labelStyle: TextStyle(color: active ? color : p.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
      onSelected: (_) => _setType(type),
    );
  }
}
