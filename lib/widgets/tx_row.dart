import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../theme/ledgr_theme.dart';
import 'category_icon.dart';
import 'confirm_delete.dart';

class TxRow extends StatelessWidget {
  const TxRow({
    super.key,
    required this.tx,
    required this.account,
    required this.toAccount,
    required this.category,
    required this.amountText,
    required this.onTap,
    required this.onDelete,
    required this.onDuplicate,
    this.showDate = false,
    this.dateLabel,
    this.enableSwipeActions = false,
    this.balanceAfterText,
    this.amountColorOverride,
    this.amountPrefixOverride,
    this.selectionMode = false,
    this.isSelected = false,
    this.onLongPress,
  });

  final Txn tx;
  final Account? account;
  final Account? toAccount;
  final Category? category;
  final String amountText;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;
  final bool showDate;
  final String? dateLabel;
  /// When true (SwipeMode.rowActions), rows swipe right to duplicate and left to delete (with confirmation).
  final bool enableSwipeActions;
  /// Optional running balance shown right below the amount on single-account ledgers.
  final String? balanceAfterText;
  final Color? amountColorOverride;
  final String? amountPrefixOverride;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final isTransfer = tx.type == TxnType.transfer;
    final isIncome = tx.type == TxnType.income;
    final amountColor = amountColorOverride ?? (isTransfer ? p.transfer : (isIncome ? p.income : p.expense));

    final title = isTransfer
        ? '${account?.name ?? 'Account'} → ${toAccount?.name ?? 'Account'}'
        : (tx.note.isNotEmpty
            ? tx.note
            : (tx.subcategory ?? category?.name ?? 'Transaction'));

    final subtitleParts = <String>[];
    if (!isTransfer) {
      final catText = tx.subcategory != null
          ? '${category?.name ?? 'Other'} · ${tx.subcategory}'
          : (category?.name ?? 'Other');
      subtitleParts.add(catText);
    } else if (tx.note.isNotEmpty) {
      subtitleParts.add(tx.note);
    }
    if (account != null && !isTransfer) {
      subtitleParts.add(account!.name);
    }
    if (showDate && dateLabel != null) {
      subtitleParts.add(dateLabel!);
    }

    final isMasked = amountText.contains('•••');
    final needsGlyph = !p.isClassic &&
        !isMasked &&
        amountPrefixOverride == null &&
        !amountText.startsWith('↓') &&
        !amountText.startsWith('↑') &&
        !amountText.startsWith('⇄') &&
        !amountText.startsWith('-') &&
        !amountText.startsWith('+');
    final displayAmountText = needsGlyph
        ? (isTransfer ? '⇄ $amountText' : (isIncome ? '↓ $amountText' : amountText))
        : amountText;

    final rowContent = InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      onLongPress: onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              onLongPress!();
            },
      child: Container(
        decoration: BoxDecoration(
          color: isSelected ? p.accent.withValues(alpha: p.isDark ? 0.16 : 0.1) : Colors.transparent,
          border: p.useHairlineRows
              ? Border(bottom: BorderSide(color: p.border, width: 0.7))
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (selectionMode) ...[
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isSelected ? p.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? p.accent : p.textTertiary,
                    width: 1.8,
                  ),
                ),
                child: isSelected
                    ? Icon(Icons.check_rounded, size: 13.5, color: p.isMono ? p.accentInk : Colors.white)
                    : null,
              ),
              const SizedBox(width: 7),
            ],
            CategoryBadge(
              iconName: isTransfer
                  ? 'swap_horiz'
                  : (category != null && tx.subcategory != null
                      ? category!.iconForSub(tx.subcategory!)
                      : (category?.iconName ?? 'more_horiz')),
              color: isTransfer ? p.transfer : (category?.color ?? p.textSecondary),
              size: 32,
              radius: p.isSharpMono ? 6 : 10,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.15,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (tx.isStarred) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.star_rounded, size: 13.5, color: p.warning),
                      ],
                      if (tx.isRecurringInstance) ...[
                        const SizedBox(width: 5),
                        Icon(Icons.repeat_rounded, size: 12.5, color: p.textTertiary),
                      ],
                      if (tx.receiptPath != null && tx.receiptPath!.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.attach_file_rounded, size: 12.5, color: p.accent),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitleParts.join('  •  '),
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (tx.description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      tx.description,
                      style: TextStyle(
                        color: p.textTertiary,
                        fontSize: 10.6,
                        fontWeight: FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (tx.tag.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final tg in parseTags(tx.tag).take(4))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: p.isMono ? 0.10 : 0.14),
                              borderRadius: BorderRadius.circular(p.isSharpMono ? 3 : 5),
                              border: p.isMono
                                  ? Border.all(color: p.accent.withValues(alpha: 0.28), width: 0.7)
                                  : null,
                            ),
                            child: Text(
                              '#$tg',
                              style: TextStyle(
                                fontFamily: p.monoFont,
                                color: p.accent,
                                fontSize: p.monoFont != null ? 9.0 : 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (parseTags(tx.tag).length > 4)
                          Text(
                            '+${parseTags(tx.tag).length - 4}',
                            style: TextStyle(
                              fontFamily: p.monoFont,
                              color: p.textTertiary,
                              fontSize: 9.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  // Show minus ONLY when an explicit negative amount was entered (fmt preserves '-' on negative values).
                  displayAmountText,
                  style: numericStyle(
                    fontFamily: p.displayFont,
                    color: amountColor,
                    size: 14.5,
                    weight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                if (tx.currency != null && tx.originalAmount != null)
                  Text(
                    isMasked
                        ? '•••• ${tx.currency}'
                        : '${tx.originalAmount == tx.originalAmount!.roundToDouble() ? tx.originalAmount!.toStringAsFixed(0) : tx.originalAmount!.toStringAsFixed(2)} ${tx.currency}',
                    style: TextStyle(
                      fontFamily: p.monoFont,
                      color: p.warning,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (tx.fee > 0)
                  Text(
                    isMasked ? 'fee ••' : 'fee ${tx.fee.toStringAsFixed(0)}',
                    style: TextStyle(color: p.textTertiary, fontSize: 10.5),
                  ),
                if (balanceAfterText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Text(
                      'Bal $balanceAfterText',
                      style: numericStyle(
                        fontFamily: p.monoFont,
                        color: p.textTertiary,
                        size: 10.4,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    if (!enableSwipeActions) return rowContent;

    return Dismissible(
      key: ValueKey('dismiss_${tx.id}'),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: p.accent.withValues(alpha: 0.16),
        child: Row(
          children: [
            Icon(Icons.copy_rounded, color: p.accent, size: 19),
            const SizedBox(width: 6),
            Text('Duplicate', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: p.expense.withValues(alpha: 0.18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Delete', style: TextStyle(color: p.expense, fontWeight: FontWeight.w700, fontSize: 12.5)),
            const SizedBox(width: 6),
            Icon(Icons.delete_outline_rounded, color: p.expense, size: 20),
          ],
        ),
      ),
      confirmDismiss: (dir) async {
        HapticFeedback.mediumImpact();
        if (dir == DismissDirection.startToEnd) {
          onDuplicate();
          return false;
        }
        return confirmDelete(
          context,
          title: 'Delete transaction?',
          message: 'Remove "$title" ($amountText)? You can undo this for 30 seconds.',
        );
      },
      onDismissed: (_) => onDelete(),
      child: rowContent,
    );
  }
}
