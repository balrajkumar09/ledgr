import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../screens/add_tx_sheet.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'attachment_viewer.dart';
import 'brand_logos.dart';
import 'category_icon.dart';
import 'confirm_delete.dart';
import 'copy_date_dialog.dart';

import 'motion.dart';

/// Opens a full-detail, receipt-styled modal sheet when tapping any transaction row.
///
/// Features:
/// - Smooth container-morph entrance (gentle scale + slide + fade, zero duration
///   when system reduced motion is enabled) with swipe-down dismissal.
/// - Large editorial typography with auto-scaling hero amount (`FittedBox`) so even
///   huge numbers never clip or truncate.
/// - Zero truncation across note, detailed description, accounts, categories, dates,
///   tags, fees, foreign currency, and receipt attachments.
/// - Tapping the **amount** OR **Edit** transitions cleanly into [showAddTxSheet].
/// - **Copy** opens [copyTransactionWithPrompt] aligned cleanly with the button height.
/// - **Delete** prompts [confirmDelete] before deleting (retaining the 30s undo bar).
Future<void> showTxReceiptSheet(
  BuildContext context, {
  required AppController ctrl,
  required Txn tx,
  String? balanceAfterText,
}) async {
  final reduce = ledgrReducedMotion(context);
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Dismiss receipt',
    barrierColor: Colors.black.withValues(alpha: 0.56),
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, _) {
      return SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            type: MaterialType.transparency,
            child: _SwipeDismissReceiptHost(
              child: TxReceiptSheet(
                ctrl: ctrl,
                tx: tx,
                balanceAfterText: balanceAfterText,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, secondaryAnim, child) {
      if (reduce) return child;
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final scale = Tween<double>(begin: 0.93, end: 1.0).animate(curved);
      final slide = Tween<Offset>(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(curved);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: slide,
          child: ScaleTransition(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      );
    },
  );
}

class _SwipeDismissReceiptHost extends StatefulWidget {
  const _SwipeDismissReceiptHost({required this.child});
  final Widget child;

  @override
  State<_SwipeDismissReceiptHost> createState() => _SwipeDismissReceiptHostState();
}

class _SwipeDismissReceiptHostState extends State<_SwipeDismissReceiptHost> {
  double _dragY = 0;

  @override
  Widget build(BuildContext context) {
    final reduce = ledgrReducedMotion(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (d) {
        if (d.delta.dy > 0 || _dragY > 0) {
          setState(() => _dragY = (_dragY + d.delta.dy).clamp(0.0, 420.0));
        }
      },
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_dragY > 96 || v > 650) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dragY = 0);
        }
      },
      onVerticalDragCancel: () => setState(() => _dragY = 0),
      child: AnimatedContainer(
        duration: _dragY > 0 || reduce
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _dragY, 0),
        child: widget.child,
      ),
    );
  }
}

class TxReceiptSheet extends StatefulWidget {
  const TxReceiptSheet({
    super.key,
    required this.ctrl,
    required this.tx,
    this.balanceAfterText,
  });

  final AppController ctrl;
  final Txn tx;
  final String? balanceAfterText;

  @override
  State<TxReceiptSheet> createState() => _TxReceiptSheetState();
}

class _TxReceiptSheetState extends State<TxReceiptSheet> {
  final _copyKey = GlobalKey();

  void _openEdit() {
    HapticFeedback.lightImpact();
    final hostCtx = Navigator.of(context, rootNavigator: true).context;
    final ctrl = widget.ctrl;
    final tx = widget.tx;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!hostCtx.mounted || ctrl.isLocked) return;
      showAddTxSheet(hostCtx, ctrl: ctrl, existing: tx);
    });
  }

  Future<void> _handleCopy() async {
    double? copyBtnFromBottom;
    final box = _copyKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null) {
      final pos = box.localToGlobal(Offset.zero);
      final screenH = MediaQuery.of(context).size.height;
      copyBtnFromBottom = screenH - (pos.dy + box.size.height);
    }
    await copyTransactionWithPrompt(
      context,
      ctrl: widget.ctrl,
      source: widget.tx,
      closeCurrentFirst: true,
      alignFirstRowBottom: copyBtnFromBottom,
    );
  }

  Future<void> _handleDelete() async {
    final title = widget.tx.note.trim().isNotEmpty
        ? 'Delete "${widget.tx.note.trim()}"?'
        : 'Delete transaction?';
    final ok = await confirmDelete(
      context,
      title: title,
      message: 'This entry will be removed. You can undo for 30 seconds.',
    );
    if (!ok || !mounted) return;
    final ctrl = widget.ctrl;
    final tx = widget.tx;
    Navigator.of(context).pop();
    await ctrl.deleteTransaction(tx);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final tx = widget.tx;
    final acc = ctrl.accountMap[tx.accountId];
    final toAcc = tx.toAccountId != null ? ctrl.accountMap[tx.toAccountId!] : null;
    final cat = tx.categoryId != null ? ctrl.categoryMap[tx.categoryId!] : null;
    final tags = parseTags(tx.tag);
    final hidden = ctrl.hideBalances;

    final Color typeColor = switch (tx.type) {
      TxnType.income => p.income,
      TxnType.expense => p.expense,
      TxnType.transfer => p.transfer,
    };
    final String typeLabel = switch (tx.type) {
      TxnType.income => 'INCOME',
      TxnType.expense => 'EXPENSE',
      TxnType.transfer => 'TRANSFER',
    };
    final IconData typeIcon = switch (tx.type) {
      TxnType.income => Icons.south_west_rounded,
      TxnType.expense => Icons.north_east_rounded,
      TxnType.transfer => Icons.swap_horiz_rounded,
    };

    final amountStr = ctrl.fmt(tx.amount);
    final hasReceipt = tx.receiptPath != null && tx.receiptPath!.trim().isNotEmpty;
    final receiptExists = hasReceipt && File(tx.receiptPath!).existsSync();
    final isPdf = hasReceipt && tx.receiptPath!.toLowerCase().endsWith('.pdf');

    final fullDate = DateFormat('EEEE, d MMMM yyyy').format(tx.date);
    final hasExplicitTime = tx.date.hour != 0 || tx.date.minute != 0;
    final timeStr = hasExplicitTime ? DateFormat('h:mm a').format(tx.date) : null;
    final recordedStr = DateFormat('d MMM yyyy · h:mm a').format(tx.createdAt ?? tx.date);

    final primaryHeading = tx.note.trim().isNotEmpty
        ? tx.note.trim()
        : (tx.type == TxnType.transfer
            ? '${acc?.name ?? 'Account'} → ${toAcc?.name ?? 'Account'}'
            : (cat?.name ?? typeLabel));

    final double? origAmt = tx.originalAmount;
    final String? foreignLine = (tx.currency != null && origAmt != null)
        ? (hidden
            ? '•••• ${tx.currency}'
            : '${origAmt == origAmt.roundToDouble() ? origAmt.toStringAsFixed(0) : origAmt.toStringAsFixed(2)} ${tx.currency}')
        : null;

    final String? feeLine = tx.fee > 0
        ? (hidden ? ctrl.fmt(tx.fee) : ctrl.fmt(tx.fee, showDecimals: tx.fee != tx.fee.roundToDouble()))
        : null;

    final bottomPad = MediaQuery.of(context).padding.bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(p.isSharpMono ? 10 : 30)),
          border: Border.all(color: p.borderStrong.withValues(alpha: 0.7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.16),
              blurRadius: 32,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag Handle
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.textTertiary.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),

            // Header bar: Receipt badge + flags + Close
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: p.isMono ? p.surfaceElevated : typeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 99),
                      border: Border.all(
                        color: p.isMono ? p.borderStrong : typeColor.withValues(alpha: 0.32),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeIcon, size: 13.5, color: typeColor),
                        const SizedBox(width: 5),
                        Text(
                          typeLabel,
                          style: TextStyle(
                            fontFamily: p.monoFont,
                            color: typeColor,
                            fontSize: p.monoFont != null ? 10.0 : 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    p.isMono ? 'Receipt' : 'RECEIPT',
                    style: p.isMono
                        ? editorialSerifStyle(p, size: 17, color: p.textSecondary)
                        : TextStyle(
                            color: p.textTertiary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                  ),
                  if (tx.isStarred) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.star_rounded, size: 18, color: p.warning),
                  ],
                  if (tx.isRecurringInstance) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Auto-logged recurring entry',
                      child: Icon(Icons.repeat_rounded, size: 16, color: p.accent),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: p.textSecondary, size: 22),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Scrollable receipt body (zero truncation anywhere)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hero Amount — tappable to jump straight into Edit screen!
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 22),
                        onTap: _openEdit,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                          decoration: BoxDecoration(
                            gradient: p.isAtelier
                                ? RadialGradient(
                                    center: Alignment.center,
                                    radius: 1.1,
                                    colors: [
                                      typeColor.withValues(alpha: p.isDark ? 0.24 : 0.16),
                                      p.surfaceElevated.withValues(alpha: 0.4),
                                    ],
                                  )
                                : null,
                            color: p.isAtelier
                                ? null
                                : (p.isMono
                                    ? p.surfaceElevated
                                    : typeColor.withValues(alpha: p.isDark ? 0.10 : 0.07)),
                            borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 22),
                            border: Border.all(
                              color: p.isMono
                                  ? p.borderStrong
                                  : typeColor.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Column(
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.center,
                                  child: Text(
                                    amountStr,
                                    maxLines: 1,
                                    style: numericStyle(
                                      color: typeColor,
                                      size: 46,
                                      weight: FontWeight.w800,
                                      letterSpacing: -1.4,
                                    ),
                                  ),
                                ),
                              ),
                              if (foreignLine != null) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: p.warning.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'Original: $foreignLine',
                                    style: numericStyle(
                                      color: p.warning,
                                      size: 12.5,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.edit_outlined, size: 12.5, color: p.textTertiary),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Tap amount to edit',
                                    style: TextStyle(
                                      color: p.textTertiary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Perforated Receipt Tear Divider
                    _DashedReceiptDivider(color: p.borderStrong),

                    const SizedBox(height: 16),

                    // Large Primary Note / Title (never truncated!)
                    Text(
                      primaryHeading,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        height: 1.25,
                      ),
                    ),

                    if (tx.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          tx.description.trim(),
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 14.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Structured Receipt Rows
                    Container(
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        children: [
                          // Account / Transfer Accounts
                          _ReceiptRow(
                            label: tx.type == TxnType.transfer ? 'FROM ACCOUNT' : 'ACCOUNT',
                            leading: acc != null
                                ? AccountLogoBadge(account: acc, size: 34, radius: 10)
                                : Icon(Icons.account_balance_wallet_rounded, size: 22, color: p.textSecondary),
                            value: acc != null
                                ? '${acc.name}${(acc.lastFour ?? '').trim().isNotEmpty ? ' ••${acc.lastFour!.trim()}' : ''}'
                                : 'Unknown account',
                            subtitle: acc?.group.label,
                          ),
                          if (tx.type == TxnType.transfer) ...[
                            Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                            _ReceiptRow(
                              label: 'TO ACCOUNT',
                              leading: toAcc != null
                                  ? AccountLogoBadge(account: toAcc, size: 34, radius: 10)
                                  : Icon(Icons.account_balance_rounded, size: 22, color: p.textSecondary),
                              value: toAcc != null
                                  ? '${toAcc.name}${(toAcc.lastFour ?? '').trim().isNotEmpty ? ' ••${toAcc.lastFour!.trim()}' : ''}'
                                  : 'Unknown account',
                              subtitle: toAcc?.group.label,
                            ),
                          ],

                          // Category & Subcategory (for Income / Expense)
                          if (tx.type != TxnType.transfer) ...[
                            Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                            _ReceiptRow(
                              label: 'CATEGORY',
                              leading: CategoryBadge(
                                iconName: cat != null
                                    ? (tx.subcategory != null ? cat.iconForSub(tx.subcategory!) : cat.iconName)
                                    : 'category',
                                color: cat?.color ?? p.textSecondary,
                                size: 34,
                                radius: 10,
                              ),
                              value: cat?.name ?? 'Uncategorized',
                              subtitle: (tx.subcategory ?? '').trim().isNotEmpty ? tx.subcategory!.trim() : null,
                            ),
                          ],

                          // Date & Time
                          Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                          _ReceiptRow(
                            label: 'DATE & TIME',
                            leading: _MonoIconTile(icon: Icons.calendar_today_rounded, color: p.accent),
                            value: fullDate,
                            subtitle: timeStr,
                          ),

                          // Transfer Fee
                          if (feeLine != null) ...[
                            Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                            _ReceiptRow(
                              label: 'TRANSFER FEE',
                              leading: _MonoIconTile(icon: Icons.percent_rounded, color: p.expense),
                              value: feeLine,
                            ),
                          ],

                          // Running Balance After (when opened from an account ledger)
                          if (widget.balanceAfterText != null && widget.balanceAfterText!.isNotEmpty) ...[
                            Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                            _ReceiptRow(
                              label: 'BALANCE AFTER',
                              leading: _MonoIconTile(icon: Icons.account_balance_wallet_outlined, color: p.income),
                              value: widget.balanceAfterText!,
                            ),
                          ],

                          // Tags
                          if (tags.isNotEmpty) ...[
                            Divider(height: 1, indent: 16, endIndent: 16, color: p.border),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TAGS',
                                    style: TextStyle(
                                      color: p.textTertiary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: tags
                                        .map((tg) => Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                              decoration: BoxDecoration(
                                                color: p.accent.withValues(alpha: 0.13),
                                                borderRadius: BorderRadius.circular(99),
                                                border: Border.all(color: p.accent.withValues(alpha: 0.30)),
                                              ),
                                              child: Text(
                                                '#$tg',
                                                style: TextStyle(
                                                  color: p.accent,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ))
                                        .toList(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Receipt Attachment Thumbnail (tap to inspect full-screen)
                    if (hasReceipt) ...[
                      const SizedBox(height: 14),
                      Material(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => showAttachmentViewer(
                            context,
                            filePath: tx.receiptPath!,
                            title: primaryHeading,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: (!isPdf && receiptExists)
                                      ? Image.file(
                                          File(tx.receiptPath!),
                                          width: 56,
                                          height: 56,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => _MonoIconTile(
                                            icon: Icons.broken_image_outlined,
                                            color: p.textTertiary,
                                            size: 56,
                                          ),
                                        )
                                      : _MonoIconTile(
                                          icon: isPdf ? Icons.picture_as_pdf_rounded : Icons.receipt_long_rounded,
                                          color: isPdf ? p.expense : p.accent,
                                          size: 56,
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Attached Receipt',
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        receiptExists ? 'Tap to view full screen' : 'File not found on device',
                                        style: TextStyle(
                                          color: receiptExists ? p.accent : p.textTertiary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.open_in_full_rounded, size: 18, color: p.textSecondary),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Subtle receipt footer metadata
                    Center(
                      child: Text(
                        'Logged $recordedStr',
                        style: TextStyle(
                          color: p.textTertiary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Pinned Bottom Actions: Delete · Copy · Edit
            Container(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomPad),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ReceiptActionBtn(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      color: p.expense,
                      filled: false,
                      onTap: _handleDelete,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ReceiptActionBtn(
                      key: _copyKey,
                      icon: Icons.copy_rounded,
                      label: 'Copy',
                      color: p.textPrimary,
                      filled: false,
                      onTap: _handleCopy,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 1,
                    child: _ReceiptActionBtn(
                      icon: Icons.edit_rounded,
                      label: 'Edit',
                      color: p.accent,
                      filled: true,
                      onTap: _openEdit,
                    ),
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

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.leading,
    required this.value,
    this.subtitle,
  });

  final String label;
  final Widget leading;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: p.textTertiary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonoIconTile extends StatelessWidget {
  const _MonoIconTile({required this.icon, required this.color, this.size = 34});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: size * 0.52, color: color),
    );
  }
}

class _DashedReceiptDivider extends StatelessWidget {
  const _DashedReceiptDivider({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 10).floor().clamp(8, 80);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: 5,
              height: 1.4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptActionBtn extends StatelessWidget {
  const _ReceiptActionBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.filled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final fg = filled
        ? (p.isMono && color == p.accent ? p.accentInk : Colors.white)
        : color;
    final radius = p.isSharpMono ? 6.0 : 16.0;
    return BouncyTap(
      scaleFactor: 0.94,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: filled ? color : p.surfaceElevated,
          borderRadius: BorderRadius.circular(radius),
          border: filled ? null : Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
