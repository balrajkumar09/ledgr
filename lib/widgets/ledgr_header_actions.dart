import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../screens/drafts_screen.dart';
import '../screens/more_screen.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'ledgr_glass.dart';

/// Unified top-right header action group used across Transactions, Stats,
/// Insights, Search, and Assets so every main tab renders identical icon
/// sizing, corner radius, color, opacity, and spacing.
///
/// Includes:
/// - **Drafts Bell Icon** (shows an amber/accent dot when unsaved voice/OCR drafts exist)
/// - **Settings Gear Icon**
class LedgrHeaderActions extends StatelessWidget {
  const LedgrHeaderActions({
    super.key,
    required this.ctrl,
    this.showDraftsBell = true,
  });

  final AppController ctrl;
  final bool showDraftsBell;

  static const double buttonSize = 34;
  static const double buttonRadius = 11;
  static const double gap = 6;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final draftCount = ctrl.pendingDraftCount;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDraftsBell) ...[
              Stack(
                clipBehavior: Clip.none,
                children: [
                  LedgrGlassIconBtn(
                    size: buttonSize,
                    radius: buttonRadius,
                    icon: draftCount > 0
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    iconColor: draftCount > 0 ? p.warning : p.textSecondary,
                    tooltip: draftCount > 0 ? 'Drafts ($draftCount pending)' : 'Drafts',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => DraftsScreen(ctrl: ctrl)),
                      );
                    },
                  ),
                  if (draftCount > 0)
                    Positioned(
                      right: 5,
                      top: 5,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: p.warning,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.bg, width: 1.4),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: gap),
            ],
            LedgrGlassIconBtn(
              size: buttonSize,
              radius: buttonRadius,
              icon: Icons.settings_outlined,
              iconColor: p.textSecondary,
              tooltip: 'Settings',
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MoreScreen(ctrl: ctrl)),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
