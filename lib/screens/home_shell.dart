import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import '../services/share_ocr_service.dart';
import '../services/smart_tx_parser.dart';
import '../services/widget_sync_service.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import '../widgets/undo_bar.dart';
import '../models/models.dart';
import 'accounts_screen.dart';
import 'add_tx_sheet.dart';
import 'insights_screen.dart';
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
  bool _processingShare = false;

  @override
  void initState() {
    super.initState();
    _checkWidgetLaunchAction();
    WidgetSyncService.listenActions(_handleWidgetAction);
    _checkPendingSharedImage();
    ShareOcrService.listenSharedImages(_handleSharedImagePath);
  }

  Future<void> _checkWidgetLaunchAction() async {
    final action = await WidgetSyncService.consumeLaunchAction();
    if (action != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleWidgetAction(action));
    }
  }

  Future<void> _checkPendingSharedImage() async {
    final path = await ShareOcrService.consumePendingSharedImage();
    if (path != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleSharedImagePath(path));
    }
  }

  Future<void> _handleSharedImagePath(String imagePath) async {
    if (!mounted || _processingShare) return;
    _processingShare = true;
    final useAi = widget.ctrl.localAiEnabled;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          useAi
              ? 'Parsing screenshot with Gemini Nano...'
              : 'Scanning screenshot offline...',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final result = await parseImageWithActiveMode(
        imagePath: imagePath,
        localAiEnabled: useAi,
        accounts: widget.ctrl.accounts,
        categories: widget.ctrl.categories,
        history: widget.ctrl.transactions,
        primaryCurrency: widget.ctrl.primaryCurrency,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VoiceReviewScreen(
            ctrl: widget.ctrl,
            initialTranscript: result.snippet,
            initialDrafts: result.drafts,
            source: result.source,
            initialTrace: result.trace,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not scan image: $e')),
        );
      }
    } finally {
      _processingShare = false;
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
      case 'voice_log':
        showVoiceEntrySheet(context, ctrl: widget.ctrl);
      case 'open_stats':
        setState(() => _tab = 1);
      case 'open_insights':
        setState(() => _tab = 2);
      case 'open_assets':
        setState(() => _tab = 4);
    }
  }

  void _handleTabTap(int idx) {
    HapticFeedback.selectionClick();
    if (_tab != idx) {
      // Clear soft keyboard when leaving Search tab.
      if (_tab == 3) FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _tab = idx);
    } else if (idx == 0) {
      setState(() => _transSubTab = 0);
      widget.ctrl.requestResetTransToToday();
    } else if (idx == 1) {
      setState(() => _statsSubTab = 0);
      widget.ctrl.requestResetStatsToToday();
    } else if (idx == 3) {
      // Second tap on Search tab brings up keyboard directly.
      widget.ctrl.requestFocusSearch();
    }
  }

  bool get _canPopShell {
    if (_tab == 0 && _transSubTab != 0) return false;
    if (_tab == 1 && _statsSubTab != 0) return false;
    if (_tab == 3) return false; // Back from Search returns to Trans.
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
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
      InsightsScreen(ctrl: widget.ctrl, isVisible: _tab == 2),
      SearchScreen(ctrl: widget.ctrl, isEmbeddedTab: true),
      AccountsScreen(ctrl: widget.ctrl, isVisible: _tab == 4),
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
        } else if (_tab == 3) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _tab = 0);
        }
      },
      child: Scaffold(
        backgroundColor: p.scaffoldBg,
        extendBody: true,
        body: Stack(
          children: [
            RepaintBoundary(
              child: IndexedStack(index: _tab, children: screens),
            ),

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

          // Floating bottom-right Mic button on Trans. tab (centered vertically over + button)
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
                        right: glassOn ? 22 : 26,
                        bottom: bottomY,
                        child: glassOn
                            ? GlassIconButton(
                                useOwnLayer: true,
                                size: 48,
                                iconSize: 22,
                                shape: GlassIconButtonShape.circle,
                                style: GlassButtonStyle.filled,
                                iconColor: p.accent,
                                icon: const Icon(Icons.mic_rounded),
                                semanticLabel: 'Speak to add transaction',
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  showVoiceEntrySheet(context, ctrl: widget.ctrl);
                                },
                              )
                            : BouncyTap(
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

          // Bottom Navigation Bar: iOS 27 Liquid Glass (swipeable sliding pill + edge refraction)
          // or classic flat pill dock when Liquid Glass is disabled in Settings.
          if (glassOn)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: GlassTabBar.bottom(
                  selectedIndex: _tab,
                  onTabSelected: _handleTabTap,
                  horizontalPadding: 14,
                  verticalPadding: 10,
                  barHeight: 62,
                  spacing: 8,
                  enableBlend: true,
                  blendAmount: 14,
                  settings: ledgrGlassSurfaceSettings(p, blur: 18),
                  selectedIconColor: p.accent,
                  unselectedIconColor: p.textSecondary,
                  selectedLabelColor: p.textPrimary,
                  unselectedLabelColor: p.textTertiary,
                  labelFontSize: 9.6,
                  iconSize: 21,
                  tabs: const [
                    GlassTab(
                      icon: Icon(Icons.receipt_long_outlined),
                      activeIcon: Icon(Icons.receipt_long_rounded),
                      label: 'Trans.',
                    ),
                    GlassTab(
                      icon: Icon(Icons.donut_large_outlined),
                      activeIcon: Icon(Icons.donut_large_rounded),
                      label: 'Stats',
                    ),
                    GlassTab(
                      icon: Icon(Icons.insights_outlined),
                      activeIcon: Icon(Icons.insights_rounded),
                      label: 'Insights',
                    ),
                    GlassTab(
                      icon: Icon(Icons.search_outlined),
                      activeIcon: Icon(Icons.search_rounded),
                      label: 'Search',
                    ),
                    GlassTab(
                      icon: Icon(Icons.account_balance_wallet_outlined),
                      activeIcon: Icon(Icons.account_balance_wallet_rounded),
                      label: 'Assets',
                    ),
                  ],
                  extraButton: GlassTabBarExtraButton(
                    size: 62,
                    label: 'Add transaction',
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      showAddTxSheet(context, ctrl: widget.ctrl);
                    },
                    icon: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: p.isClassic
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                              )
                            : null,
                        color: p.isClassic ? null : (p.fabBg ?? p.accent),
                        boxShadow: p.isSharpMono
                            ? null
                            : [
                                BoxShadow(
                                  color: (p.fabBg ?? p.accent).withValues(alpha: p.isDark ? 0.36 : 0.24),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: p.isClassic ? Colors.white : (p.fabInk ?? p.accentInk),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            // Classic Floating CRED/Slice/OLED Pill Dock with larger right-aligned overflowing + button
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
                        borderRadius: BorderRadius.circular(p.isSharpMono ? 10 : 28),
                        border: Border.all(color: p.borderStrong),
                        boxShadow: p.isSharpMono
                            ? null
                            : [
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
                          _dockItem(p, 2, Icons.insights_rounded, 'Insights'),
                          _dockItem(p, 3, Icons.search_rounded, 'Search'),
                          _dockItem(p, 4, Icons.account_balance_wallet_rounded, 'Assets'),
                        ],
                      ),
                    ),
                    Positioned(
                      right: -2,
                      top: -6,
                      child: BouncyTap(
                        scaleFactor: 0.88,
                        haptic: false,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          showAddTxSheet(context, ctrl: widget.ctrl);
                        },
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: p.isSharpMono ? BoxShape.rectangle : BoxShape.circle,
                            borderRadius: p.isSharpMono ? BorderRadius.circular(14) : null,
                            gradient: p.isClassic
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                                  )
                                : null,
                            color: p.isClassic ? null : (p.fabBg ?? p.accent),
                            border: Border.all(color: p.bg, width: 3),
                            boxShadow: p.isSharpMono
                                ? null
                                : [
                                    BoxShadow(
                                      color: (p.fabBg ?? p.accent).withValues(alpha: p.isDark ? 0.38 : 0.28),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            color: p.isClassic ? Colors.white : (p.fabInk ?? p.accentInk),
                            size: 34,
                          ),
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
    final reduce = ledgrReducedMotion(context);
    return Expanded(
      child: BouncyTap(
        scaleFactor: 0.90,
        onTap: () => _handleTabTap(idx),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: active ? p.accent.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(p.isSharpMono ? 6 : 14),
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
