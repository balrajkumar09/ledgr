import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/draft_models.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/attachment_viewer.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/motion.dart';
import 'add_tx_sheet.dart';
import 'voice_entry_screen.dart';

/// Displays locally cached unsaved drafts from Voice entry and shared Receipt OCR.
/// Drafts stay strictly on-device (`SharedPreferences`) and are excluded from backups.
class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  bool _savingAll = false;

  Future<void> _editDraft(PendingDraft item) async {
    HapticFeedback.selectionClick();
    final updated = await showAddTxSheet(
      context,
      ctrl: widget.ctrl,
      voiceDraft: item.toVoiceDraft(),
    );
    if (updated != null && mounted) {
      await widget.ctrl.upsertPendingDrafts([item.copyWithUpdatedDraft(updated)]);
    }
  }

  Txn _buildTxn(PendingDraft d) => Txn(
        id: generateId('tx'),
        type: d.type,
        amount: d.amount!,
        accountId: d.accountId!,
        toAccountId: d.type == TxnType.transfer ? d.toAccountId : null,
        categoryId: d.type == TxnType.transfer ? null : d.categoryId,
        subcategory: d.type == TxnType.transfer ? null : d.subcategory,
        date: d.date,
        note: d.note.trim(),
        receiptPath: d.receiptPath,
        createdAt: DateTime.now(),
      );

  Future<void> _saveSingle(PendingDraft item) async {
    if (!item.hasRequiredFields) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Missing: ${item.missingRequiredLabels.join(', ')} — tap Edit to complete'),
        ),
      );
      await _editDraft(item);
      return;
    }

    await widget.ctrl.addTransaction(_buildTxn(item));
    await widget.ctrl.recordLastTxDefaults(
      type: item.type,
      accountId: item.accountId!,
      categoryId: item.type == TxnType.transfer ? null : item.categoryId,
      subcategory: item.type == TxnType.transfer ? null : item.subcategory,
    );
    await widget.ctrl.removePendingDraft(item.id);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Draft saved to transactions')),
    );
  }

  Future<void> _saveAllReady() async {
    final ready = widget.ctrl.pendingDrafts.where((d) => d.hasRequiredFields).toList();
    if (ready.isEmpty) return;
    setState(() => _savingAll = true);
    try {
      for (final d in ready) {
        await widget.ctrl.addTransaction(_buildTxn(d));
        await widget.ctrl.removePendingDraft(d.id);
      }
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      final left = widget.ctrl.pendingDraftCount;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            left == 0
                ? 'Saved ${ready.length} ${ready.length == 1 ? 'draft' : 'drafts'}'
                : 'Saved ${ready.length} · $left still need details',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingAll = false);
    }
  }

  Future<void> _clearAll() async {
    final ok = await confirmDelete(
      context,
      title: 'Clear all drafts?',
      message: 'Removes ${widget.ctrl.pendingDraftCount} unsaved drafts permanently.',
      confirmLabel: 'Clear All',
    );
    if (ok && mounted) {
      await widget.ctrl.clearPendingDrafts();
    }
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return DateFormat('d MMM, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final drafts = ctrl.pendingDrafts;
        final readyCount = drafts.where((d) => d.hasRequiredFields).length;

        return Scaffold(
          backgroundColor: p.scaffoldBg,
          appBar: AppBar(
            backgroundColor: p.scaffoldBg,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              drafts.isEmpty ? 'Drafts' : 'Drafts (${drafts.length})',
              style: TextStyle(color: p.textPrimary, fontSize: 19, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (drafts.isNotEmpty)
                TextButton(
                  onPressed: _clearAll,
                  child: Text('Clear All', style: TextStyle(color: p.expense, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          body: drafts.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: p.border),
                          ),
                          child: Icon(Icons.notifications_none_rounded, size: 30, color: p.textTertiary),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'All caught up',
                          style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Unsaved voice entries and shared payment screenshots appear here until you save or delete them.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.textSecondary, fontSize: 12.6, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 13.5, color: p.textTertiary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Stored locally on this device only (excluded from backups).',
                              style: TextStyle(color: p.textTertiary, fontSize: 11.2, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: drafts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _buildCard(p, ctrl, drafts[i]),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        decoration: BoxDecoration(
                          color: p.surface,
                          border: Border(top: BorderSide(color: p.border)),
                        ),
                        child: Row(
                          children: [
                            if (readyCount < drafts.length)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text(
                                  '${drafts.length - readyCount} need details',
                                  style: TextStyle(color: p.warning, fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: readyCount > 0 ? p.accent : p.surfaceElevated,
                                  foregroundColor: readyCount > 0 ? Colors.white : p.textTertiary,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                onPressed: (readyCount > 0 && !_savingAll) ? _saveAllReady : null,
                                icon: _savingAll
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.done_all_rounded, size: 19),
                                label: Text(
                                  readyCount > 0
                                      ? 'Save All ($readyCount ready)'
                                      : 'Complete missing fields first',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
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
      },
    );
  }

  Widget _buildCard(LedgrPalette p, AppController ctrl, PendingDraft item) {
    final f = item.detectedFields;
    final isTransfer = item.type == TxnType.transfer;
    final typeColor = isTransfer
        ? p.transfer
        : (item.type == TxnType.income ? p.income : p.expense);
    final acc = item.accountId != null ? ctrl.accountMap[item.accountId!] : null;
    final toAcc = item.toAccountId != null ? ctrl.accountMap[item.toAccountId!] : null;
    final cat = item.categoryId != null ? ctrl.categoryMap[item.categoryId!] : null;
    final hasReceipt = item.receiptPath != null &&
        item.receiptPath!.isNotEmpty &&
        File(item.receiptPath!).existsSync();

    final now = DateTime.now();
    final isToday = isSameDay(item.date, now);
    final isYest = isSameDay(item.date, now.subtract(const Duration(days: 1)));
    final dateText = isToday
        ? 'Today'
        : (isYest ? 'Yesterday' : DateFormat('d MMM').format(item.date));

    return LedgrCard(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
      borderColor: item.hasRequiredFields ? p.border : p.warning.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: (item.source == DraftSource.localAi
                          ? p.warning
                          : (item.source == DraftSource.ocr ? p.accent : p.income))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.source == DraftSource.localAi
                          ? Icons.auto_awesome_rounded
                          : (item.source == DraftSource.ocr ? Icons.receipt_long_rounded : Icons.mic_rounded),
                      size: 11,
                      color: item.source == DraftSource.localAi
                          ? p.warning
                          : (item.source == DraftSource.ocr ? p.accent : p.income),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      item.source.label,
                      style: TextStyle(
                        color: item.source == DraftSource.localAi
                            ? p.warning
                            : (item.source == DraftSource.ocr ? p.accent : p.income),
                        fontSize: 9.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _relativeTime(item.createdAt),
                style: TextStyle(color: p.textTertiary, fontSize: 10.6, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  ctrl.removePendingDraft(item.id);
                },
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 17, color: p.textTertiary),
                ),
              ),
            ],
          ),
          if (item.statusWarning != null && item.statusWarning!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: p.expense.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.expense.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 14, color: p.expense),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.statusWarning!,
                      style: TextStyle(color: p.expense, fontSize: 10.8, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.rawText.isNotEmpty || hasReceipt) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasReceipt) ...[
                  GestureDetector(
                    onTap: () => showAttachmentViewer(
                      context,
                      filePath: item.receiptPath!,
                      title: 'Receipt Screenshot',
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(item.receiptPath!),
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                ],
                if (item.rawText.isNotEmpty)
                  Expanded(
                    child: Text(
                      item.rawText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.4,
                        fontStyle: item.source == DraftSource.voice ? FontStyle.italic : FontStyle.normal,
                        height: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 7,
            children: [
              DraftFieldPill(
                label: (item.amount != null && item.amount! > 0) ? ctrl.fmt(item.amount!) : 'Amount?',
                detected: f.amount && item.amount != null && item.amount! > 0,
                accent: typeColor,
                icon: (item.amount != null && item.amount! > 0) ? null : Icons.currency_rupee_rounded,
                onTap: () => _editDraft(item),
                isBold: true,
              ),
              DraftFieldPill(
                label: switch (item.type) {
                  TxnType.expense => 'Expense',
                  TxnType.income => 'Income',
                  TxnType.transfer => 'Transfer',
                },
                detected: f.type,
                accent: typeColor,
                icon: isTransfer
                    ? Icons.swap_horiz_rounded
                    : (item.type == TxnType.income ? Icons.south_west_rounded : Icons.north_east_rounded),
                onTap: () => _editDraft(item),
              ),
              if (isTransfer) ...[
                DraftFieldPill(
                  label: acc != null ? 'From ${acc.name}' : 'From Account?',
                  detected: f.account && acc != null,
                  accent: p.transfer,
                  leading: acc != null ? AccountLogoBadge(account: acc, size: 14, radius: 4) : null,
                  icon: acc == null ? Icons.account_balance_outlined : null,
                  onTap: () => _editDraft(item),
                ),
                DraftFieldPill(
                  label: toAcc != null ? 'To ${toAcc.name}' : 'To Account?',
                  detected: f.toAccount && toAcc != null,
                  accent: p.transfer,
                  leading: toAcc != null ? AccountLogoBadge(account: toAcc, size: 14, radius: 4) : null,
                  icon: toAcc == null ? Icons.arrow_forward_rounded : null,
                  onTap: () => _editDraft(item),
                ),
              ] else ...[
                DraftFieldPill(
                  label: acc?.name ?? 'Account?',
                  detected: f.account && acc != null,
                  accent: p.accent,
                  leading: acc != null ? AccountLogoBadge(account: acc, size: 14, radius: 4) : null,
                  icon: acc == null ? Icons.account_balance_wallet_outlined : null,
                  onTap: () => _editDraft(item),
                ),
                DraftFieldPill(
                  label: cat != null
                      ? (item.subcategory != null ? '${cat.name} · ${item.subcategory}' : cat.name)
                      : 'Category?',
                  detected: f.category && cat != null,
                  accent: cat?.color ?? p.accent,
                  leading: cat != null
                      ? CategoryGlyph(
                          iconName: item.subcategory != null ? cat.iconForSub(item.subcategory!) : cat.iconName,
                          color: cat.color,
                          size: 13,
                        )
                      : null,
                  icon: cat == null ? Icons.category_outlined : null,
                  onTap: () => _editDraft(item),
                ),
              ],
              DraftFieldPill(
                label: dateText,
                detected: true,
                subtle: !f.date && isToday,
                accent: f.date ? p.accent : p.textSecondary,
                icon: Icons.calendar_today_rounded,
                onTap: () => _editDraft(item),
              ),
              DraftFieldPill(
                label: item.note.isNotEmpty ? item.note : 'Note?',
                detected: f.note && item.note.isNotEmpty,
                accent: p.textPrimary,
                icon: Icons.notes_rounded,
                onTap: () => _editDraft(item),
              ),
            ],
          ),
          if (!isTransfer &&
              cat == null &&
              item.suggestedCategory != null &&
              item.suggestedCategory!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 13, color: p.accent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Suggested category: ${item.suggestedCategory}'
                    '${item.suggestedSubcategory != null && item.suggestedSubcategory!.isNotEmpty ? ' · ${item.suggestedSubcategory}' : ''}',
                    style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    side: BorderSide(color: p.borderStrong),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _editDraft(item),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('Edit', style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: item.hasRequiredFields ? p.income : p.warning,
                    foregroundColor: const Color(0xFF0A0F14),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _saveSingle(item),
                  icon: Icon(item.hasRequiredFields ? Icons.check_rounded : Icons.edit_rounded, size: 16),
                  label: Text(
                    item.hasRequiredFields ? 'Save' : 'Fix & Save',
                    style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
