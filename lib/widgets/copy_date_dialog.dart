import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../screens/add_tx_sheet.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/motion.dart';

/// Prompts whether to copy onto **Same Date**, **Today**, or any of the **Last 7 Dates**.
/// Remembers the user's last selection and highlights it automatically next time!
Future<void> copyTransactionWithPrompt(
  BuildContext context, {
  required AppController ctrl,
  required Txn source,
  bool closeCurrentFirst = false,
  double? alignFirstRowBottom,
}) async {
  final p = context.p;
  final now = DateTime.now();
  final lastKey = ctrl.lastCopyDateChoice;

  // Build last 7 dates excluding Today (yesterday down to 6 days ago -> total 7 recent dates incl. Today)
  final recentDays = List.generate(
    7,
    (i) => DateTime(now.year, now.month, now.day - i),
  );

  // Height of everything BELOW the first row (Same Date / Today):
  // 14 + ~12 label + 8 + ~62 strip + 12 + ~48 cancel + 12 bottom pad ≈ 168px.
  // Subtracting that from the Copy button's distance from screen bottom aligns
  // the Same Date / Today row directly over the Copy button's vertical position!
  const double belowFirstRowHeight = 168.0;
  final screenHeight = MediaQuery.of(context).size.height;
  final bottomInset = MediaQuery.of(context).padding.bottom;
  final double? floatBottomGap = alignFirstRowBottom != null
      ? (alignFirstRowBottom - belowFirstRowHeight).clamp(bottomInset + 12, screenHeight * 0.48)
      : null;

  final picked = await showModalBottomSheet<({String key, DateTime date})>(
    context: context,
    isScrollControlled: floatBottomGap != null,
    backgroundColor: floatBottomGap != null ? Colors.transparent : p.surface,
    builder: (ctx) {
      final sheetCard = Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: floatBottomGap != null
              ? BorderRadius.circular(26)
              : const BorderRadius.vertical(top: Radius.circular(26)),
          border: floatBottomGap != null ? Border.all(color: p.borderStrong) : null,
          boxShadow: floatBottomGap != null
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.16),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.fromLTRB(18, 12, 18, floatBottomGap != null ? 12 : 20),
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
            const SizedBox(height: 14),
            Text('COPY TRANSACTION TO DATE', style: microLabel(p.textSecondary)),
            const SizedBox(height: 4),
            Text(
              'Opens prefilled editor so you can adjust anything before saving.',
              style: TextStyle(color: p.textTertiary, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ChoicePill(
                    p: p,
                    label: 'Same Date',
                    sub: DateFormat('dd MMM yyyy').format(source.date),
                    highlighted: lastKey == 'same',
                    icon: Icons.history_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.pop(ctx, (key: 'same', date: source.date));
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ChoicePill(
                    p: p,
                    label: 'Today',
                    sub: DateFormat('dd MMM yyyy').format(now),
                    highlighted: lastKey == 'today',
                    icon: Icons.today_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.pop(ctx, (key: 'today', date: now));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('OR PICK FROM LAST 7 DAYS', style: microLabel(p.textTertiary, size: 9)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(recentDays.length, (i) {
                  final d = recentDays[i];
                  final k = i == 0 ? 'today' : 'ago_$i';
                  final active = lastKey == k;
                  return Padding(
                    padding: EdgeInsets.only(right: i == recentDays.length - 1 ? 0 : 7),
                    child: BouncyTap(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(
                          ctx,
                          (key: k, date: DateTime(d.year, d.month, d.day, source.date.hour, source.date.minute)),
                        );
                      },
                      child: Container(
                        width: 58,
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        decoration: BoxDecoration(
                          color: active ? p.accent.withValues(alpha: 0.2) : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? p.accent : p.border),
                        ),
                        child: Column(
                          children: [
                            Text(
                              i == 0 ? 'TOD' : (i == 1 ? 'YDA' : DateFormat('EEE').format(d).toUpperCase()),
                              style: TextStyle(
                                color: active ? p.accent : p.textTertiary,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              DateFormat('dd').format(d),
                              style: numericStyle(
                                color: active ? p.accent : p.textPrimary,
                                size: 15,
                                weight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              DateFormat('MMM').format(d),
                              style: TextStyle(color: active ? p.accent : p.textSecondary, fontSize: 9.2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: TextStyle(color: p.textSecondary, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      );

      if (floatBottomGap == null) {
        return SafeArea(child: sheetCard);
      }
      return Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, floatBottomGap),
        child: sheetCard,
      );
    },
  );

  if (picked == null || !context.mounted) return;
  await ctrl.setLastCopyDateChoice(picked.key);
  if (!context.mounted) return;
  final prefill = source.copyWith(date: picked.date);
  if (closeCurrentFirst) {
    Navigator.of(context).pop();
  }
  await showAddTxSheet(
    context,
    ctrl: ctrl,
    prefillTemplate: prefill,
  );
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.p,
    required this.label,
    required this.sub,
    required this.highlighted,
    required this.icon,
    required this.onTap,
  });

  final LedgrPalette p;
  final String label;
  final String sub;
  final bool highlighted;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.96,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: highlighted ? p.accent : p.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: highlighted ? p.accent : p.borderStrong),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: highlighted ? Colors.white : p.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: highlighted ? Colors.white : p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      color: highlighted ? Colors.white.withValues(alpha: 0.8) : p.textTertiary,
                      fontSize: 10.5,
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
