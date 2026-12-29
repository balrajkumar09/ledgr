import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/widget_sync_service.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/motion.dart';
import '../widgets/undo_bar.dart';
import '../models/models.dart';
import 'accounts_screen.dart';
import 'add_tx_sheet.dart';
import 'insights_screen.dart';
import 'more_screen.dart';
import 'search_screen.dart';
import 'stats_screen.dart';
import 'transactions_screen.dart';
import 'voice_entry_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  int _transSubTab = 0;
  int _statsSubTab = 0;

  @override
  void initState() {
    super.initState();
    _checkWidgetLaunchAction();
    WidgetSyncService.listenActions(_handleWidgetAction);
  }

  Future<void> _checkWidgetLaunchAction() async {
    final action = await WidgetSyncService.consumeLaunchAction();
    if (action != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleWidgetAction(action));
    }
  }

  void _handleWidgetAction(String action) {
    if (!mounted) return;
    switch (action) {
      case 'add_expense':
        showAddTxSheet(context, ctrl: widget.ctrl, initialType: TxnType.expense);
      case 'add_income':
        showAddTxSheet(context, ctrl: widget.ctrl, initialType: TxnType.income);
      case 'add_transfer':
        showAddTxSheet(context, ctrl: widget.ctrl, initialType: TxnType.transfer);
      case 'open_stats':
        setState(() => _tab = 1);
      case 'open_assets':
        setState(() => _tab = 2);
      case 'open_insights':
        setState(() => _tab = 3);
    }
  }

  bool get _canPopShell {
    if (_tab == 0 && _transSubTab != 0) return false;
    if (_tab == 1 && _statsSubTab != 0) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final screens = [
      TransactionsScreen(
        ctrl: widget.ctrl,
        isVisible: _tab == 0,
        onSubTabChanged: (idx) {
          if (_transSubTab != idx && mounted) setState(() => _transSubTab = idx);
        },
      ),
      StatsScreen(
        ctrl: widget.ctrl,
        onSubTabChanged: (idx) {
          if (_statsSubTab != idx && mounted) setState(() => _statsSubTab = idx);
        },
      ),
      AccountsScreen(ctrl: widget.ctrl, isVisible: _tab == 2),
      InsightsScreen(ctrl: widget.ctrl, isVisible: _tab == 3),
      MoreScreen(ctrl: widget.ctrl),
    ];
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: _canPopShell,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        HapticFeedback.selectionClick();
        if (_tab == 0 && _transSubTab != 0) {
          setState(() => _transSubTab = 0);
          widget.ctrl.requestResetTransToToday();
        } else if (_tab == 1 && _statsSubTab != 0) {
          setState(() => _statsSubTab = 0);
          widget.ctrl.requestResetStatsToToday();
        }
      },
      child: Scaffold(
        backgroundColor: p.bg,
        extendBody: true,
        body: Stack(
          children: [
            IndexedStack(index: _tab, children: screens),

          // Global 30-second Animated Clock Undo Bar (floats above bottom dock)
          ListenableBuilder(
            listenable: widget.ctrl,
            builder: (context, _) {
              final undo = widget.ctrl.pendingUndo;
              return Positioned(
                left: 16,
                right: 16,
                bottom: bottomInset + 88,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: undo == null
                      ? const SizedBox.shrink(key: ValueKey('no_undo'))
                      : AnimatedUndoBar(
                          key: ValueKey('undo_${undo.token}'),
                          undo: undo,
                          onUndo: () => widget.ctrl.executeUndo(),
                          onDismiss: () => widget.ctrl.dismissUndo(),
                        ),
                ),
              );
            },
          ),

          // Floating bottom-right quick actions on Trans. tab:
          // Mic is centered vertically over the 72px + button (dock right 16 + (-2) + 36 = 50px -> 50 - 24 = 26).
          // Search sits cleanly beside Mic in the same one-handed thumb zone.
          if (_tab == 0)
            Positioned.fill(
              child: ListenableBuilder(
                listenable: widget.ctrl,
                builder: (context, _) {
                  final hasUndo = widget.ctrl.pendingUndo != null;
                  final bottomY = bottomInset + (hasUndo ? 156 : 94);
                  return Stack(
                    children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      right: 84,
                      bottom: bottomY,
                      child: BouncyTap(
                        scaleFactor: 0.9,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => SearchScreen(ctrl: widget.ctrl)),
                          );
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.surfaceElevated,
                            border: Border.all(color: p.borderStrong, width: 1.4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.14),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Icon(Icons.search_rounded, color: p.textPrimary, size: 22),
                        ),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      right: 26,
                      bottom: bottomY,
                      child: BouncyTap(
                        scaleFactor: 0.9,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          showVoiceEntrySheet(context, ctrl: widget.ctrl);
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.surfaceElevated,
                            border: Border.all(color: p.accent.withValues(alpha: 0.65), width: 1.6),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.14),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Icon(Icons.mic_rounded, color: p.accent, size: 22),
                        ),
                      ),
                    ),
                  ],
                );
                },
              ),
            ),

          // Floating CRED/Slice/OLED Pill Dock with larger right-aligned overflowing + button
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomInset + 12,
            child: SizedBox(
              height: 62,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerRight,
                children: [
                  Container(
                    height: 62,
                    padding: const EdgeInsets.only(left: 6, right: 70),
                    decoration: BoxDecoration(
                      color: p.dockBg,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: p.borderStrong),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.12),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        _dockItem(p, 0, Icons.receipt_long_rounded, 'Trans.'),
                        _dockItem(p, 1, Icons.donut_large_rounded, 'Stats'),
                        _dockItem(p, 2, Icons.account_balance_wallet_rounded, 'Assets'),
                        _dockItem(p, 3, Icons.insights_rounded, 'Insights'),
                        _dockItem(p, 4, Icons.grid_view_rounded, 'More'),
                      ],
                    ),
                  ),
                  Positioned(
                    right: -2,
                    top: -6,
                    child: BouncyTap(
                      scaleFactor: 0.88,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        showAddTxSheet(context, ctrl: widget.ctrl);
                      },
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                          ),
                          border: Border.all(color: p.bg, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: p.accent.withValues(alpha: 0.48),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 34),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }

  Widget _dockItem(LedgrPalette p, int idx, IconData icon, String label) {
    final active = _tab == idx;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          if (_tab != idx) {
            setState(() => _tab = idx);
          } else if (idx == 0) {
            setState(() => _transSubTab = 0);
            widget.ctrl.requestResetTransToToday();
          } else if (idx == 1) {
            setState(() => _statsSubTab = 0);
            widget.ctrl.requestResetStatsToToday();
          }
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: active ? p.accent.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                size: 20,
                color: active ? p.accent : p.textTertiary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? p.textPrimary : p.textTertiary,
                fontSize: 9.6,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
