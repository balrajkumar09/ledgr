import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/entity_pickers.dart';
import '../widgets/motion.dart';

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final rules = ctrl.recurringRules;
        return Scaffold(
          backgroundColor: p.scaffoldBg,
          appBar: AppBar(
            title: const Text('Repeat & Auto-Log'),
            actions: [
              TextButton.icon(
                onPressed: () => _showRuleSheet(context, null),
                icon: Icon(Icons.add_rounded, color: p.accent, size: 19),
                label: Text('New', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          body: rules.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.repeat_rounded, color: p.textTertiary, size: 42),
                      const SizedBox(height: 12),
                      Text('No recurring entries yet', style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('Automate rent, salary, SIPs (e.g. 10th & 20th), and transfers.', style: TextStyle(color: p.textSecondary, fontSize: 12.6), textAlign: TextAlign.center),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                  itemCount: rules.length,
                  itemBuilder: (_, i) {
                    final r = rules[i];
                    final cat = r.categoryId != null ? ctrl.categoryMap[r.categoryId!] : null;
                    final acc = ctrl.accountMap[r.accountId];
                    final dst = r.toAccountId != null ? ctrl.accountMap[r.toAccountId!] : null;
                    final color = switch (r.type) {
                      TxnType.income => p.income,
                      TxnType.expense => p.expense,
                      TxnType.transfer => p.transfer,
                    };
                    final displayIcon = r.iconName ??
                        (r.type == TxnType.transfer
                            ? 'swap_horiz'
                            : (r.subcategory != null && cat != null ? cat.iconForSub(r.subcategory!) : (cat?.iconName ?? 'repeat')));
                    final accountText = r.type == TxnType.transfer
                        ? '${acc?.name ?? ''} → ${dst?.name ?? ''}'
                        : '${acc?.name ?? ''}${r.subcategory != null ? ' · ${r.subcategory}' : (cat != null ? ' · ${cat.name}' : '')}';
                    final linkedSip = ctrl.sipForRecurringRule(r.id);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _showRuleSheet(context, r),
                        child: LedgrCard(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  CategoryBadge(
                                    iconName: displayIcon,
                                    color: r.isActive ? (linkedSip != null ? const Color(0xFF10B981) : color) : p.textTertiary,
                                    size: 42,
                                    radius: 13,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                r.title,
                                                style: TextStyle(
                                                  color: r.isActive ? p.textPrimary : p.textTertiary,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (linkedSip != null) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF10B981).withValues(alpha: 0.18),
                                                  borderRadius: BorderRadius.circular(6),
                                                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.48)),
                                                ),
                                                child: const Text(
                                                  'SIP',
                                                  style: TextStyle(
                                                    color: Color(0xFF10B981),
                                                    fontSize: 9.2,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${r.scheduleLabel} · Next ${DateFormat('dd MMM yyyy').format(r.nextDueDate)}',
                                          style: TextStyle(color: p.accent, fontSize: 11.4, fontWeight: FontWeight.w700),
                                        ),
                                        Text(
                                          linkedSip != null
                                              ? '$accountText · #sip'
                                              : accountText,
                                          style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    ctrl.fmt(r.amount),
                                    style: numericStyle(color: r.isActive ? color : p.textTertiary, size: 15),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Divider(height: 1, color: p.border),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: () async {
                                      await ctrl.triggerRecurringNow(r);
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Logged "${r.title}" now')),
                                      );
                                    },
                                    icon: Icon(Icons.play_arrow_rounded, size: 17, color: p.accent),
                                    label: Text('Log Now', style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700)),
                                  ),
                                  TextButton(
                                    onPressed: () => ctrl.saveRecurringRule(r.copyWith(isActive: !r.isActive)),
                                    child: Text(
                                      r.isActive ? 'Pause' : 'Resume',
                                      style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _showRuleSheet(context, r),
                                    child: Text(
                                      'Edit',
                                      style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    icon: Icon(Icons.delete_outline_rounded, size: 19, color: p.expense),
                                    onPressed: () async {
                                      final ok = await confirmDelete(
                                        context,
                                        title: linkedSip != null ? 'Delete SIP schedule?' : 'Delete schedule?',
                                        message: linkedSip != null
                                            ? 'This rule is synced to SIP "${linkedSip.title}". Stop and remove it? Past transactions remain intact.'
                                            : 'Stop and remove "${r.title}"? You can undo for 30 seconds.',
                                      );
                                      if (ok) await ctrl.deleteRecurringRule(r.id);
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  void _showRuleSheet(BuildContext context, RecurringRule? existing) {
    final p = context.p;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amtCtrl = TextEditingController(
      text: existing != null
          ? existing.amount.toStringAsFixed(existing.amount == existing.amount.roundToDouble() ? 0 : 2)
          : '',
    );
    final feeCtrl = TextEditingController(
      text: (existing != null && existing.fee != 0) ? existing.fee.toStringAsFixed(0) : '',
    );
    TxnType type = existing?.type ?? TxnType.expense;
    RecurringFrequency freq = existing?.frequency ?? RecurringFrequency.monthly;
    final accPool = ctrl.activeAccounts.isNotEmpty ? ctrl.activeAccounts : ctrl.accounts;
    String accountId = existing?.accountId ?? accPool.first.id;
    String? toAccountId = existing?.toAccountId ??
        (accPool.length > 1
            ? accPool.firstWhere((a) => a.id != accountId, orElse: () => accPool.first).id
            : null);
    String? categoryId = existing?.categoryId ??
        (type == TxnType.transfer ? null : ctrl.categoriesFor(type).firstOrNull?.id);
    String? subcategory = existing?.subcategory;
    String iconName = existing?.iconName ??
        (type == TxnType.transfer ? 'swap_horiz' : 'repeat');
    List<int> monthDays = List<int>.from(existing?.monthDays ?? const []);
    DateTime nextDue = existing?.nextDueDate ?? DateTime.now().add(const Duration(days: 1));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final srcAcc = ctrl.accountMap[accountId];
          final dstAcc = toAccountId != null ? ctrl.accountMap[toAccountId!] : null;
          final cat = categoryId != null ? ctrl.categoryMap[categoryId!] : null;
          final activeColor = switch (type) {
            TxnType.income => p.income,
            TxnType.expense => p.expense,
            TxnType.transfer => p.transfer,
          };

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
              child: SingleChildScrollView(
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
                    Text(
                      existing != null ? 'EDIT RECURRING RULE' : 'NEW RECURRING RULE',
                      style: microLabel(p.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    SlidingSegmentedPill<TxnType>(
                      values: const [TxnType.income, TxnType.expense, TxnType.transfer],
                      labels: const ['Income', 'Expense', 'Transfer'],
                      selected: type,
                      activeColor: activeColor,
                      onChanged: (t) => setS(() {
                        type = t;
                        if (t == TxnType.transfer) {
                          categoryId = null;
                          subcategory = null;
                          if (iconName == 'repeat') iconName = 'swap_horiz';
                          toAccountId ??= accPool.length > 1
                              ? accPool.firstWhere((a) => a.id != accountId, orElse: () => accPool.first).id
                              : null;
                        } else {
                          final cats = ctrl.categoriesFor(t);
                          if (!cats.any((c) => c.id == categoryId)) {
                            categoryId = cats.firstOrNull?.id;
                            subcategory = null;
                          }
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final picked = await showIconPickerSheet(
                              ctx,
                              currentIcon: iconName,
                              accentColor: activeColor,
                              title: 'RECURRING ICON',
                            );
                            if (picked != null) setS(() => iconName = picked);
                          },
                          child: Stack(
                            children: [
                              CategoryBadge(iconName: iconName, color: activeColor, size: 52, radius: 14),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Icon(Icons.edit_rounded, size: 10, color: p.textPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: titleCtrl,
                            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              labelText: type == TxnType.transfer ? 'Title (e.g. Monthly SIP Transfer)' : 'Title (e.g. Rent, SIP, Netflix)',
                              labelStyle: TextStyle(color: p.textSecondary, fontSize: 12.5),
                              filled: true,
                              fillColor: p.surfaceElevated,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: amtCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              labelText: 'Amount (${currencySymbol(ctrl.primaryCurrency)})',
                              labelStyle: TextStyle(color: p.textSecondary, fontSize: 12.5),
                              filled: true,
                              fillColor: p.surfaceElevated,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                        if (type == TxnType.transfer) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 104,
                            child: TextField(
                              controller: feeCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                              style: TextStyle(color: p.textPrimary),
                              decoration: InputDecoration(
                                labelText: 'Fee (opt)',
                                labelStyle: TextStyle(color: p.textSecondary, fontSize: 12),
                                filled: true,
                                fillColor: p.surfaceElevated,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 2-Column Account & Destination / Category Pickers!
                    Row(
                      children: [
                        Expanded(
                          child: _pickerBox(
                            p: p,
                            label: type == TxnType.transfer ? 'FROM ACCOUNT' : 'ACCOUNT',
                            value: srcAcc?.name ?? 'Select',
                            leading: srcAcc != null ? AccountLogoBadge(account: srcAcc, size: 28, radius: 8) : null,
                            onTap: () async {
                              final picked = await showAccountPickerSheet(
                                ctx,
                                ctrl: ctrl,
                                selectedAccountId: accountId,
                                title: type == TxnType.transfer ? 'FROM ACCOUNT' : 'SELECT ACCOUNT',
                              );
                              if (picked != null) setS(() => accountId = picked);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: type == TxnType.transfer
                              ? _pickerBox(
                                  p: p,
                                  label: 'TO ACCOUNT',
                                  value: dstAcc?.name ?? 'Select',
                                  leading: dstAcc != null ? AccountLogoBadge(account: dstAcc, size: 28, radius: 8) : null,
                                  onTap: () async {
                                    final picked = await showAccountPickerSheet(
                                      ctx,
                                      ctrl: ctrl,
                                      selectedAccountId: toAccountId,
                                      title: 'TO ACCOUNT',
                                    );
                                    if (picked != null) setS(() => toAccountId = picked);
                                  },
                                )
                              : _pickerBox(
                                  p: p,
                                  label: 'CATEGORY',
                                  value: subcategory != null ? '${cat?.name ?? 'Select'} · $subcategory' : (cat?.name ?? 'Select'),
                                  leading: CategoryBadge(
                                    iconName: subcategory != null && cat != null
                                        ? cat.iconForSub(subcategory!)
                                        : (cat?.iconName ?? 'more_horiz'),
                                    color: cat?.color ?? activeColor,
                                    size: 28,
                                    radius: 8,
                                  ),
                                  onTap: () async {
                                    final picked = await showCategoryPickerSheet(
                                      ctx,
                                      ctrl: ctrl,
                                      type: type,
                                      selectedCategoryId: categoryId,
                                      selectedSubcategory: subcategory,
                                    );
                                    if (picked != null) {
                                      setS(() {
                                        categoryId = picked.categoryId;
                                        subcategory = picked.subcategory;
                                      });
                                    }
                                  },
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Text('FREQUENCY', style: microLabel(p.textTertiary, size: 9.2)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: RecurringFrequency.values.map((f) {
                        final active = f == freq;
                        return ChoiceChip(
                          label: Text(f.label),
                          selected: active,
                          selectedColor: p.accent.withValues(alpha: 0.2),
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(color: active ? p.accent : p.border),
                          labelStyle: TextStyle(
                            color: active ? p.accent : p.textSecondary,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => setS(() {
                            freq = f;
                            if (f == RecurringFrequency.customDays && monthDays.isEmpty) {
                              monthDays = [10, 20];
                            }
                          }),
                        );
                      }).toList(),
                    ),

                    // Multi-select specific days of month (e.g., 10th, 20th, 31st!)
                    if (freq == RecurringFrequency.customDays) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('SELECT DAYS OF MONTH (1–31)', style: microLabel(p.accent, size: 9.0)),
                          const Spacer(),
                          Text(
                            monthDays.isEmpty
                                ? 'Pick ≥1 day'
                                : (List<int>.from(monthDays)..sort()).map((d) => '$d').join(', '),
                            style: TextStyle(color: p.textSecondary, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Days 29–31 automatically use the last day of shorter months (Feb 28/29, Apr 30).',
                        style: TextStyle(color: p.textTertiary, fontSize: 10.4),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: List.generate(31, (idx) {
                          final day = idx + 1;
                          final sel = monthDays.contains(day);
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setS(() {
                                if (sel) {
                                  monthDays.remove(day);
                                } else {
                                  monthDays.add(day);
                                  monthDays.sort();
                                }
                              });
                            },
                            child: Container(
                              width: 34,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? p.accent : p.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: sel ? p.accent : p.border),
                              ),
                              child: Text(
                                '$day',
                                style: numericStyle(
                                  color: sel ? Colors.white : p.textSecondary,
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],

                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: nextDue,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setS(() => nextDue = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.event_rounded, size: 17, color: p.accent),
                            const SizedBox(width: 8),
                            Text('Next run date', style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                            const Spacer(),
                            Text(
                              DateFormat('dd MMM yyyy').format(nextDue),
                              style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: activeColor,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () async {
                          final amt = double.tryParse(amtCtrl.text.trim());
                          if (titleCtrl.text.trim().isEmpty || amt == null || amt == 0) return;
                          if (type == TxnType.transfer && (toAccountId == null || toAccountId == accountId)) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Choose a different destination account')),
                            );
                            return;
                          }
                          if (freq == RecurringFrequency.customDays && monthDays.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Select at least one day of the month')),
                            );
                            return;
                          }
                          final sortedDays = List<int>.from(monthDays)..sort();
                          await ctrl.saveRecurringRule(RecurringRule(
                            id: existing?.id ?? generateId('rec'),
                            title: titleCtrl.text.trim(),
                            type: type,
                            amount: amt,
                            accountId: accountId,
                            toAccountId: type == TxnType.transfer ? toAccountId : null,
                            fee: type == TxnType.transfer ? (double.tryParse(feeCtrl.text.trim()) ?? 0) : 0,
                            categoryId: type == TxnType.transfer ? null : categoryId,
                            subcategory: type == TxnType.transfer ? null : subcategory,
                            iconName: iconName,
                            frequency: freq,
                            monthDays: freq == RecurringFrequency.customDays ? sortedDays : const [],
                            nextDueDate: nextDue,
                            isActive: existing?.isActive ?? true,
                          ));
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text(
                          existing != null ? 'Update Rule' : 'Save Rule',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _pickerBox({
    required LedgrPalette p,
    required String label,
    required String value,
    required Widget? leading,
    required VoidCallback onTap,
  }) {
    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.97,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: microLabel(p.textTertiary, size: 8.2, spacing: 0.9)),
                  Text(
                    value,
                    style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
