import 'package:flutter/services.dart';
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

class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  bool _reordering = false;

  AppController get ctrl => widget.ctrl;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final list = ctrl.bookmarks;
        return Scaffold(
          backgroundColor: p.scaffoldBg,
          appBar: AppBar(
            title: const Text('Quick Templates'),
            actions: [
              if (list.length > 1)
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _reordering = !_reordering);
                  },
                  icon: Icon(
                    _reordering ? Icons.check_rounded : Icons.drag_indicator_rounded,
                    color: _reordering ? p.income : p.textSecondary,
                    size: 18,
                  ),
                  label: Text(
                    _reordering ? 'Done' : 'Order',
                    style: TextStyle(
                      color: _reordering ? p.income : p.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (!_reordering)
                TextButton.icon(
                  onPressed: () => _openEditor(context, null),
                  icon: Icon(Icons.add_rounded, color: p.accent, size: 19),
                  label: Text('New', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          body: list.isEmpty
              ? Center(
                  child: Text(
                    'No quick templates yet.\nStar any transaction to save it here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textSecondary, fontSize: 13.5),
                  ),
                )
              : Column(
                  children: [
                    if (_reordering)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 14, color: p.textTertiary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Drag handles to reorder — synced to Home bar & Quick-Tap Widget.',
                                style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: _reordering
                          ? ReorderableListView.builder(
                              buildDefaultDragHandles: false,
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                              itemCount: list.length,
                              onReorderItem: (oldI, newI) async {
                                final next = List<Bookmark>.from(list);
                                final moved = next.removeAt(oldI);
                                next.insert(newI, moved);
                                HapticFeedback.selectionClick();
                                await ctrl.reorderBookmarks(next);
                              },
                              itemBuilder: (_, i) => _buildTemplateTile(context, p, list[i], reorderIndex: i),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                              itemCount: list.length,
                              itemBuilder: (_, i) => _buildTemplateTile(context, p, list[i]),
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildTemplateTile(BuildContext context, LedgrPalette p, Bookmark bm, {int? reorderIndex}) {
    final cat = bm.categoryId != null ? ctrl.categoryMap[bm.categoryId!] : null;
    final acc = ctrl.accountMap[bm.accountId];
    final dst = bm.toAccountId != null ? ctrl.accountMap[bm.toAccountId!] : null;
    final color = switch (bm.type) {
      TxnType.income => p.income,
      TxnType.expense => cat?.color ?? p.expense,
      TxnType.transfer => p.transfer,
    };
    final subLabel = bm.type == TxnType.transfer
        ? '${acc?.name ?? ''} → ${dst?.name ?? ''}'
        : '${bm.subcategory != null ? '${cat?.name ?? ''} · ${bm.subcategory}' : (cat?.name ?? bm.type.name)} · ${acc?.name ?? ''}';

    final tile = Padding(
      key: ValueKey('bm_${bm.id}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: reorderIndex != null ? null : () => _openEditor(context, bm),
        child: LedgrCard(
          child: Row(
            children: [
              CategoryBadge(
                iconName: bm.type == TxnType.transfer
                    ? 'swap_horiz'
                    : (bm.subcategory != null && cat != null
                        ? cat.iconForSub(bm.subcategory!)
                        : (cat?.iconName ?? 'bolt')),
                color: color,
                size: 40,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(bm.label, style: TextStyle(color: p.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w700)),
                    Text(subLabel, style: TextStyle(color: p.textSecondary, fontSize: 11.8), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Text(ctrl.fmt(bm.amount), style: numericStyle(color: color, size: 14)),
              const SizedBox(width: 4),
              if (reorderIndex != null)
                ReorderableDragStartListener(
                  index: reorderIndex,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Icon(Icons.drag_handle_rounded, color: p.textSecondary, size: 22),
                  ),
                )
              else ...[
                IconButton(
                  tooltip: 'Log now',
                  icon: Icon(Icons.add_circle_rounded, color: p.accent),
                  onPressed: () async {
                    await ctrl.quickLogBookmark(bm);
                    HapticFeedback.mediumImpact();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Logged ${bm.label}')),
                    );
                  },
                ),
                IconButton(
                  icon: Icon(Icons.delete_outline_rounded, color: p.expense, size: 20),
                  onPressed: () async {
                    final ok = await confirmDelete(
                      context,
                      title: 'Delete template?',
                      message: 'Remove "${bm.label}"? You can undo for 30 seconds.',
                    );
                    if (ok) await ctrl.deleteBookmark(bm.id);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return tile;
  }

  void _openEditor(BuildContext context, Bookmark? existing) {
    final p = context.p;
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final amtCtrl = TextEditingController(
      text: existing != null
          ? existing.amount.toStringAsFixed(existing.amount == existing.amount.roundToDouble() ? 0 : 2)
          : '',
    );
    final accPool = ctrl.activeAccounts.isNotEmpty ? ctrl.activeAccounts : ctrl.accounts;
    TxnType type = existing?.type ?? TxnType.expense;
    String accId = existing?.accountId ?? accPool.first.id;
    String? toAccId = existing?.toAccountId ??
        (accPool.length > 1
            ? accPool.firstWhere((a) => a.id != accId, orElse: () => accPool.first).id
            : null);
    String? catId = existing?.categoryId ??
        (type == TxnType.transfer ? null : ctrl.categoriesFor(type).firstOrNull?.id);
    String? subcat = existing?.subcategory;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final srcAcc = ctrl.accountMap[accId];
          final dstAcc = toAccId != null ? ctrl.accountMap[toAccId!] : null;
          final cat = catId != null ? ctrl.categoryMap[catId!] : null;
          final activeColor = switch (type) {
            TxnType.income => p.income,
            TxnType.expense => p.expense,
            TxnType.transfer => p.transfer,
          };

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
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
                  Text(existing != null ? 'EDIT QUICK TEMPLATE' : 'NEW QUICK TEMPLATE', style: microLabel(p.textSecondary)),
                  const SizedBox(height: 12),
                  SlidingSegmentedPill<TxnType>(
                    values: const [TxnType.income, TxnType.expense, TxnType.transfer],
                    labels: const ['Income', 'Expense', 'Transfer'],
                    selected: type,
                    activeColor: activeColor,
                    onChanged: (t) => setS(() {
                      type = t;
                      if (t == TxnType.transfer) {
                        catId = null;
                        subcat = null;
                      } else {
                        final cats = ctrl.categoriesFor(t);
                        if (!cats.any((c) => c.id == catId)) {
                          catId = cats.firstOrNull?.id;
                          subcat = null;
                        }
                      }
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: labelCtrl,
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      labelText: 'Label (e.g. Morning Coffee)',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amtCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      labelText: 'Amount (${currencySymbol(ctrl.primaryCurrency)})',
                      filled: true,
                      fillColor: p.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: BouncyTap(
                          scaleFactor: 0.97,
                          onTap: () async {
                            final picked = await showAccountPickerSheet(
                              ctx,
                              ctrl: ctrl,
                              selectedAccountId: accId,
                              title: type == TxnType.transfer ? 'FROM ACCOUNT' : 'SELECT ACCOUNT',
                            );
                            if (picked != null) setS(() => accId = picked);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              color: p.surfaceElevated,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              children: [
                                if (srcAcc != null) ...[
                                  AccountLogoBadge(account: srcAcc, size: 28, radius: 8),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(type == TxnType.transfer ? 'FROM' : 'ACCOUNT', style: microLabel(p.textTertiary, size: 8.2)),
                                      Text(srcAcc?.name ?? 'Select', style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: BouncyTap(
                          scaleFactor: 0.97,
                          onTap: () async {
                            if (type == TxnType.transfer) {
                              final picked = await showAccountPickerSheet(
                                ctx,
                                ctrl: ctrl,
                                selectedAccountId: toAccId,
                                title: 'TO ACCOUNT',
                              );
                              if (picked != null) setS(() => toAccId = picked);
                            } else {
                              final picked = await showCategoryPickerSheet(
                                ctx,
                                ctrl: ctrl,
                                type: type,
                                selectedCategoryId: catId,
                                selectedSubcategory: subcat,
                              );
                              if (picked != null) {
                                setS(() {
                                  catId = picked.categoryId;
                                  subcat = picked.subcategory;
                                });
                              }
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              color: p.surfaceElevated,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              children: [
                                if (type == TxnType.transfer && dstAcc != null) ...[
                                  AccountLogoBadge(account: dstAcc, size: 28, radius: 8),
                                  const SizedBox(width: 8),
                                ] else if (type != TxnType.transfer) ...[
                                  CategoryBadge(
                                    iconName: subcat != null && cat != null ? cat.iconForSub(subcat!) : (cat?.iconName ?? 'more_horiz'),
                                    color: cat?.color ?? activeColor,
                                    size: 28,
                                    radius: 8,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(type == TxnType.transfer ? 'TO' : 'CATEGORY', style: microLabel(p.textTertiary, size: 8.2)),
                                      Text(
                                        type == TxnType.transfer
                                            ? (dstAcc?.name ?? 'Select')
                                            : (subcat != null ? '${cat?.name ?? 'Select'} · $subcat' : (cat?.name ?? 'Select')),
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
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: activeColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () async {
                        final amt = double.tryParse(amtCtrl.text.trim());
                        if (labelCtrl.text.trim().isEmpty || amt == null || amt == 0) return;
                        if (type == TxnType.transfer && (toAccId == null || toAccId == accId)) return;
                        await ctrl.saveBookmark(Bookmark(
                          id: existing?.id ?? generateId('bm'),
                          label: labelCtrl.text.trim(),
                          type: type,
                          amount: amt,
                          accountId: accId,
                          toAccountId: type == TxnType.transfer ? toAccId : null,
                          categoryId: type == TxnType.transfer ? null : catId,
                          subcategory: type == TxnType.transfer ? null : subcat,
                          note: labelCtrl.text.trim(),
                          sortOrder: existing?.sortOrder ?? ctrl.bookmarks.length,
                        ));
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(
                        existing != null ? 'Update Template' : 'Save Template',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
