import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/motion.dart';
import '../widgets/tx_row.dart';
import 'add_tx_sheet.dart';

/// Full-screen Tag Manager: create, search, rename, merge, delete tags,
/// and tap any tag to inspect all transactions carrying that tag.
class TagsScreen extends StatefulWidget {
  const TagsScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreateTagDialog() async {
    final p = context.p;
    final nameCtrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New Tag', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: 'e.g. GoaTrip, Reimbursable, Wedding',
            prefixIcon: Icon(Icons.tag_rounded, color: p.accent),
            filled: true,
            fillColor: p.surfaceElevated,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: const Text('Create', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (created == null || created.isEmpty) return;
    await widget.ctrl.addTag(created);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Tag "#${created.replaceFirst(RegExp(r'^#+'), '')}" ready')),
    );
  }

  Future<void> _showRenameDialog(String oldTag) async {
    final p = context.p;
    final nameCtrl = TextEditingController(text: oldTag);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Rename Tag', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: 'New tag name',
            prefixIcon: Icon(Icons.tag_rounded, color: p.accent),
            filled: true,
            fillColor: p.surfaceElevated,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (next == null || next.isEmpty || next == oldTag) return;
    final updatedCount = await widget.ctrl.renameTag(oldTag, next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Renamed "#$oldTag" → "#$next" ($updatedCount entries updated)')),
    );
  }

  Future<void> _showMergeSheet(String sourceTag, List<String> allTags) async {
    final p = context.p;
    final candidates = allTags.where((t) => t.toLowerCase() != sourceTag.toLowerCase()).toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create another tag first to merge into.')),
      );
      return;
    }
    final target = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MERGE "#$sourceTag" INTO...', style: microLabel(p.textSecondary)),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.45),
                child: ListView(
                  shrinkWrap: true,
                  children: candidates
                      .map((t) => ListTile(
                            leading: Icon(Icons.tag_rounded, color: p.accent, size: 20),
                            title: Text('#$t', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                            onTap: () => Navigator.pop(ctx, t),
                          ))
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (target == null) return;
    final count = await widget.ctrl.renameTag(sourceTag, target);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Merged "#$sourceTag" into "#$target" ($count entries updated)')),
    );
  }

  Future<void> _confirmDeleteTag(String tag, int usageCount) async {
    final p = context.p;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "#$tag"?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: Text(
          usageCount == 0
              ? 'This removes the unused tag from your list.'
              : 'Removes "#$tag" from $usageCount transaction${usageCount == 1 ? '' : 's'}. Transactions themselves will NOT be deleted.',
          style: TextStyle(color: p.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.ctrl.deleteTag(tag);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted tag "#$tag"')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final all = ctrl.allTags;
        final stats = ctrl.tagStats();
        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = q.isEmpty ? all : all.where((t) => t.toLowerCase().contains(q)).toList();

        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            title: const Text('Manage Tags'),
            actions: [
              IconButton(
                tooltip: 'New tag',
                icon: Icon(Icons.add_rounded, color: p.accent),
                onPressed: _showCreateTagDialog,
              ),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: BouncyTap(
            scaleFactor: 0.9,
            onTap: _showCreateTagDialog,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                ),
                boxShadow: [
                  BoxShadow(
                    color: p.accent.withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 30),
            ),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: p.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search ${all.length} tags...',
                    hintStyle: TextStyle(color: p.textTertiary, fontSize: 13),
                    prefixIcon: Icon(Icons.search_rounded, color: p.textTertiary, size: 19),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close_rounded, color: p.textTertiary, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: p.surface,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.border),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.sell_outlined, color: p.textTertiary, size: 42),
                              const SizedBox(height: 10),
                              Text(
                                all.isEmpty ? 'No tags yet' : 'No matching tags',
                                style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                all.isEmpty
                                    ? 'Create tags like #GoaTrip, #Office, or #Reimbursable to group spending across categories.'
                                    : 'Try a different keyword.',
                                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final tag = filtered[idx];
                          final st = stats[tag] ?? (count: 0, expense: 0.0, income: 0.0);
                          return LedgrCard(
                            radius: 16,
                            padding: EdgeInsets.zero,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TagTransactionsScreen(ctrl: ctrl, tag: tag),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: p.accent.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(Icons.tag_rounded, color: p.accent, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '#$tag',
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${st.count} ${st.count == 1 ? 'entry' : 'entries'}',
                                            style: TextStyle(color: p.textTertiary, fontSize: 11.2),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        if (st.expense > 0)
                                          Text(
                                            ctrl.fmtCompact(st.expense),
                                            style: numericStyle(color: p.expense, size: 12.2, weight: FontWeight.w800),
                                          ),
                                        if (st.income > 0)
                                          Text(
                                            ctrl.fmtCompact(st.income),
                                            style: numericStyle(color: p.income, size: 11.2, weight: FontWeight.w700),
                                          ),
                                      ],
                                    ),
                                    PopupMenuButton<String>(
                                      icon: Icon(Icons.more_vert_rounded, color: p.textSecondary, size: 19),
                                      color: p.surfaceElevated,
                                      onSelected: (action) {
                                        switch (action) {
                                          case 'view':
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => TagTransactionsScreen(ctrl: ctrl, tag: tag),
                                              ),
                                            );
                                          case 'rename':
                                            _showRenameDialog(tag);
                                          case 'merge':
                                            _showMergeSheet(tag, all);
                                          case 'delete':
                                            _confirmDeleteTag(tag, st.count);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(value: 'view', child: Text('View entries')),
                                        const PopupMenuItem(value: 'rename', child: Text('Rename')),
                                        const PopupMenuItem(value: 'merge', child: Text('Merge into...')),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete', style: TextStyle(color: p.expense)),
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
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Date-grouped transaction list scoped to a single [tag].
class TagTransactionsScreen extends StatelessWidget {
  const TagTransactionsScreen({super.key, required this.ctrl, required this.tag});
  final AppController ctrl;
  final String tag;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final list = ctrl.applyFilter(TxFilter(tags: [tag]));
        final totals = ctrl.totalsFor(list);
        final grouped = <String, List<Txn>>{};
        for (final tx in list) {
          final k = DateFormat('yyyy-MM-dd').format(tx.date);
          grouped.putIfAbsent(k, () => []).add(tx);
        }
        final keys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            title: Text('#$tag'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: LedgrCard(
                  radius: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ENTRIES', style: microLabel(p.textTertiary, size: 9)),
                            Text('${list.length}', style: numericStyle(color: p.textPrimary, size: 16, weight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('EXPENSE', style: microLabel(p.textTertiary, size: 9)),
                            Text(ctrl.fmt(totals.expense), style: numericStyle(color: p.expense, size: 14.5, weight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('INCOME', style: microLabel(p.textTertiary, size: 9)),
                            Text(ctrl.fmt(totals.income), style: numericStyle(color: p.income, size: 14.5, weight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          'No transactions tagged "#$tag" yet.',
                          style: TextStyle(color: p.textTertiary, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                        itemCount: keys.length,
                        itemBuilder: (_, idx) {
                          final dayList = grouped[keys[idx]]!;
                          final d = dayList.first.date;
                          final dTot = ctrl.totalsFor(dayList);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LedgrCard(
                              radius: 18,
                              padding: EdgeInsets.zero,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(17),
                                child: Column(
                                  children: [
                                    Container(
                                      color: p.isOled
                                          ? const Color(0xFF14141C)
                                          : (p.isDark ? p.surfaceElevated : const Color(0xFFF0F2FA)),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      child: Row(
                                        children: [
                                          Text(
                                            DateFormat('d MMM yyyy · E').format(d),
                                            style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                                          ),
                                          const Spacer(),
                                          Text(ctrl.fmt(dTot.expense), style: numericStyle(color: dTot.expense != 0 ? p.expense : p.textTertiary, size: 11.2, weight: FontWeight.w700)),
                                          const SizedBox(width: 10),
                                          Text(ctrl.fmt(dTot.income), style: numericStyle(color: dTot.income != 0 ? p.income : p.textTertiary, size: 11.2, weight: FontWeight.w700)),
                                        ],
                                      ),
                                    ),
                                    ...List.generate(dayList.length, (j) {
                                      final tx = dayList[j];
                                      return Column(
                                        children: [
                                          if (j > 0) Divider(height: 1, indent: 58, color: p.border),
                                          TxRow(
                                            tx: tx,
                                            account: ctrl.accountMap[tx.accountId],
                                            toAccount: tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null,
                                            category: tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null,
                                            amountText: ctrl.fmt(tx.amount),
                                            onTap: () => showAddTxSheet(context, ctrl: ctrl, existing: tx),
                                            onDuplicate: () => copyTransactionWithPrompt(context, ctrl: ctrl, source: tx),
                                            onDelete: () async {
                                              final ok = await confirmDelete(
                                                context,
                                                title: 'Delete transaction?',
                                                message: 'Remove "${tx.note.isEmpty ? 'entry' : tx.note}" (${ctrl.fmt(tx.amount)})?',
                                              );
                                              if (ok) await ctrl.deleteTransaction(tx);
                                            },
                                          ),
                                        ],
                                      );
                                    }),
                                  ],
                                ),
                              ),
                            ),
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
}
