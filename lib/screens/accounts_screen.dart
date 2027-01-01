import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/brand_logos.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import 'account_detail_screen.dart';
import '../widgets/ledgr_header_actions.dart';
import 'account_form_sheet.dart';
import 'add_tx_sheet.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({
    super.key,
    required this.ctrl,
    this.isVisible = true,
  });

  final AppController ctrl;
  final bool isVisible;

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  bool _reordering = false;
  bool _showDisabled = false;
  /// Always starts collapsed when the app opens.
  bool _netWorthExpanded = false;

  // Draft order state so Cancel or Android Back discards changes WITHOUT saving!
  List<String> _draftGroupOrder = const [];
  Map<String, List<Account>> _draftAccountsByGroup = const {};

  void _enterReorderMode() {
    HapticFeedback.selectionClick();
    final activeAccs = widget.ctrl.activeAccounts;
    final groups = widget.ctrl.accountGroupOrder
        .where((key) => activeAccs.any((a) => a.groupKey == key))
        .toList();
    final byGroup = <String, List<Account>>{
      for (final g in groups)
        g: activeAccs.where((a) => a.groupKey == g).toList(),
    };
    setState(() {
      _reordering = true;
      _draftGroupOrder = groups;
      _draftAccountsByGroup = byGroup;
    });
  }

  void _cancelReorderMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _reordering = false;
      _draftGroupOrder = const [];
      _draftAccountsByGroup = const {};
    });
  }

  Future<void> _saveReorderMode() async {
    HapticFeedback.mediumImpact();
    final groupsToSave = List<String>.from(_draftGroupOrder);
    final accountsToSave = Map<String, List<Account>>.from(_draftAccountsByGroup);
    setState(() {
      _reordering = false;
      _draftGroupOrder = const [];
      _draftAccountsByGroup = const {};
    });
    await widget.ctrl.reorderAccountGroups(groupsToSave);
    for (final e in accountsToSave.entries) {
      await widget.ctrl.reorderAccountsInGroup(e.key, e.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final activeAccs = ctrl.activeAccounts;
    final disabledAccs = ctrl.disabledAccounts;

    final orderedVisibleGroups = _reordering
        ? _draftGroupOrder
        : ctrl.accountGroupOrder
            .where((key) => activeAccs.any((a) => a.groupKey == key))
            .toList();

    return PopScope(
      canPop: !(_reordering && widget.isVisible),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _reordering) {
          _cancelReorderMode();
        }
      },
      child: Scaffold(
        backgroundColor: p.scaffoldBg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Static Pinned Header (never scrolls away)
              LedgrGlassHeaderBar(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Assets',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    if (_reordering) ...[
                      BouncyTap(
                        onTap: _cancelReorderMode,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.borderStrong),
                          ),
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      BouncyTap(
                        onTap: _saveReorderMode,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.income,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_rounded, color: Color(0xFF0A0F14), size: 16),
                              SizedBox(width: 4),
                              Text(
                                'Save',
                                style: TextStyle(color: Color(0xFF0A0F14), fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      BouncyTap(
                        onTap: _enterReorderMode,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.drag_indicator_rounded, color: p.textSecondary, size: 16),
                              const SizedBox(width: 4),
                              Text(
                                'Order',
                                style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      LedgrGlassIconBtn(
                        size: 36,
                        radius: 12,
                        icon: ctrl.hideBalances ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                        iconColor: p.textSecondary,
                        tooltip: ctrl.hideBalances ? 'Show balances' : 'Hide balances',
                        onTap: () async {
                          final res = await ctrl.toggleHideBalancesWithAuth();
                          if (!res.toggled && res.error != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(res.error!)),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      BouncyTap(
                        onTap: () => showAccountFormSheet(context, ctrl: ctrl),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.isMono ? (p.fabBg ?? p.accent) : p.accent,
                            borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.add_rounded,
                                color: p.isMono ? (p.fabInk ?? p.accentInk) : Colors.white,
                                size: 17,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Add',
                                style: TextStyle(
                                  fontFamily: p.displayFont,
                                  color: p.isMono ? (p.fabInk ?? p.accentInk) : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      LedgrHeaderActions(ctrl: ctrl),
                    ],
                  ],
                ),
              ),

              Expanded(
                child: CustomScrollView(
                  slivers: [
              if (_reordering)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 14),
                        border: Border.all(color: p.accent.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.swap_vert_rounded, color: p.accent, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Drag sections or accounts to rearrange. Tap Save to keep or Cancel / Back to discard.',
                              style: TextStyle(color: p.textPrimary, fontSize: 11.8, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              if (!_reordering && ctrl.showNetWorthCard)
                // Collapsible Net Worth Hero Card (collapsed by default on app open; toggleable in Settings)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        setState(() => _netWorthExpanded = !_netWorthExpanded);
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: _netWorthExpanded ? 18 : 13,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            p.isSharpMono ? 4 : (_netWorthExpanded ? p.heroRadius : 18),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [p.heroStart, p.heroEnd],
                          ),
                          border: Border.all(
                            color: p.isSharpMono
                                ? Colors.white.withValues(alpha: 0.24)
                                : Colors.white.withValues(alpha: p.isAtelier ? 0.16 : 0.08),
                          ),
                          boxShadow: p.isSharpMono
                              ? null
                              : [
                                  BoxShadow(
                                    color: p.accent.withValues(alpha: p.isAtelier ? 0.22 : (p.isDark ? 0.12 : 0.18)),
                                    blurRadius: p.isAtelier ? 26 : 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                        ),
                        child: AnimatedSize(
                          duration: ledgrReducedMotion(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _netWorthExpanded
                                        ? Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'TOTAL NET WORTH',
                                                style: microLabel(
                                                  Colors.white.withValues(alpha: 0.62),
                                                  fontFamily: p.monoFont,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              AnimatedMoneyText(
                                                value: ctrl.netWorth,
                                                formatter: (v) => ctrl.fmt(v),
                                                style: numericStyle(
                                                  fontFamily: p.displayFont,
                                                  color: Colors.white,
                                                  size: 30,
                                                  weight: FontWeight.w800,
                                                  letterSpacing: -0.9,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Row(
                                            children: [
                                              Text(
                                                'NET WORTH',
                                                style: microLabel(
                                                  Colors.white.withValues(alpha: 0.62),
                                                  size: 9.2,
                                                  fontFamily: p.monoFont,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: AnimatedMoneyText(
                                                  value: ctrl.netWorth,
                                                  formatter: (v) => ctrl.fmt(v),
                                                  style: numericStyle(
                                                    fontFamily: p.displayFont,
                                                    color: Colors.white,
                                                    size: 17.5,
                                                    weight: FontWeight.w800,
                                                    letterSpacing: -0.4,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                  AnimatedRotation(
                                    turns: _netWorthExpanded ? 0.5 : 0.0,
                                    duration: const Duration(milliseconds: 200),
                                    child: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: Colors.white.withValues(alpha: 0.7),
                                      size: 22,
                                    ),
                                  ),
                                ],
                              ),
                              if (_netWorthExpanded) ...[
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'ASSETS',
                                            style: microLabel(
                                              Colors.white.withValues(alpha: 0.55),
                                              size: 9.5,
                                              fontFamily: p.monoFont,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          AnimatedMoneyText(
                                            value: ctrl.totalAssets,
                                            formatter: (v) => ctrl.fmt(v),
                                            style: numericStyle(
                                              fontFamily: p.displayFont,
                                              color: p.isMono ? const Color(0xFF93C5FD) : const Color(0xFF00E5A0),
                                              size: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(width: 1, height: 30, color: Colors.white.withValues(alpha: 0.14)),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'LIABILITIES',
                                            style: microLabel(
                                              Colors.white.withValues(alpha: 0.55),
                                              size: 9.5,
                                              fontFamily: p.monoFont,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          AnimatedMoneyText(
                                            value: ctrl.totalLiabilities,
                                            formatter: (v) => ctrl.fmt(v),
                                            style: numericStyle(
                                              fontFamily: p.displayFont,
                                              color: p.isMono ? const Color(0xFFFCA5A5) : const Color(0xFFFF5E73),
                                              size: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              // Sections List
              if (_reordering)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 128),
                  sliver: SliverReorderableList(
                    itemCount: orderedVisibleGroups.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final next = List<String>.from(_draftGroupOrder);
                        final moved = next.removeAt(oldIndex);
                        next.insert(newIndex, moved);
                        _draftGroupOrder = next;
                      });
                      HapticFeedback.mediumImpact();
                    },
                    itemBuilder: (context, idx) {
                      final groupKey = orderedVisibleGroups[idx];
                      final items = _draftAccountsByGroup[groupKey] ?? const [];
                      return Padding(
                        key: ValueKey('sec_$groupKey'),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildGroupSection(
                          context,
                          groupKey,
                          items,
                          reordering: true,
                          sectionReorderIndex: idx,
                        ),
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, disabledAccs.isEmpty ? 128 : 14),
                  sliver: SliverList.builder(
                    itemCount: orderedVisibleGroups.length,
                    itemBuilder: (context, idx) {
                      final groupKey = orderedVisibleGroups[idx];
                      final items = activeAccs.where((a) => a.groupKey == groupKey).toList();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildGroupSection(context, groupKey, items, reordering: false),
                      );
                    },
                  ),
                ),

              if (!_reordering && disabledAccs.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 128),
                    child: Column(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _showDisabled = !_showDisabled);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                            child: Row(
                              children: [
                                AnimatedRotation(
                                  turns: _showDisabled ? 0.0 : -0.25,
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: p.textTertiary),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.visibility_off_outlined, size: 13.5, color: p.textTertiary),
                                const SizedBox(width: 6),
                                Text(
                                  'DISABLED ACCOUNTS (${disabledAccs.length})',
                                  style: microLabel(p.textTertiary, size: 9.8),
                                ),
                                const Spacer(),
                                Text(
                                  _showDisabled ? 'Hide' : 'Show',
                                  style: TextStyle(color: p.textTertiary, fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: !_showDisabled
                              ? const SizedBox(width: double.infinity, height: 0)
                              : LedgrCard(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(
                                    children: List.generate(disabledAccs.length, (i) {
                                      final a = disabledAccs[i];
                                      return Column(
                                        children: [
                                          ListTile(
                                            dense: true,
                                            leading: Opacity(
                                              opacity: 0.6,
                                              child: AccountLogoBadge(account: a, size: 32, radius: 9),
                                            ),
                                            title: Text(
                                              a.name,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            subtitle: Text(
                                              '${ctrl.groupShortLabel(a.groupKey)} · ${ctrl.fmt(a.balance)}',
                                              style: TextStyle(color: p.textTertiary, fontSize: 11),
                                            ),
                                            trailing: TextButton(
                                              onPressed: () => ctrl.setAccountDisabled(a, false),
                                              child: Text(
                                                'Restore',
                                                style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                            onTap: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.id),
                                              ),
                                            ),
                                          ),
                                          if (i != disabledAccs.length - 1)
                                            Divider(height: 1, indent: 60, endIndent: 14, color: p.border),
                                        ],
                                      );
                                    }),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupSection(
    BuildContext context,
    String groupKey,
    List<Account> items, {
    required bool reordering,
    int? sectionReorderIndex,
  }) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final isLiab = ctrl.isGroupLiability(groupKey);
    final isCardGroup = groupKey == AccountGroup.creditCard.name;
    final sum = items.fold<double>(0, (s, a) => s + a.balance);
    final collapsed = !reordering && ctrl.isGroupCollapsed(groupKey);

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: reordering
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  ctrl.toggleGroupCollapsed(groupKey);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            child: Row(
              children: [
                if (reordering && sectionReorderIndex != null) ...[
                  ReorderableDragStartListener(
                    index: sectionReorderIndex,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.drag_handle_rounded, size: 17, color: p.accent),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  AnimatedRotation(
                    turns: collapsed ? -0.25 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: p.textSecondary),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  ctrl.groupLabel(groupKey).toUpperCase(),
                  style: microLabel(reordering ? p.accent : p.textSecondary, size: 10),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    '${items.length}',
                    style: numericStyle(color: p.textTertiary, size: 9.5, weight: FontWeight.w700),
                  ),
                ),
                const Spacer(),
                if (isCardGroup) ...[
                  Builder(builder: (_) {
                    double totalBilled = 0;
                    double totalUnbilled = 0;
                    for (final c in items) {
                      final sp = ctrl.cardSplit(c);
                      totalBilled += sp.billed;
                      totalUnbilled += sp.unbilled;
                    }
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 74,
                            child: Text(
                              ctrl.fmt(totalBilled),
                              textAlign: TextAlign.right,
                              style: numericStyle(
                                color: totalBilled > 0 ? p.expense : p.income,
                                size: 11.6,
                                weight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 74,
                            child: Text(
                              ctrl.fmt(totalUnbilled),
                              textAlign: TextAlign.right,
                              style: numericStyle(
                                color: totalUnbilled > 0 ? p.warning : p.textTertiary,
                                size: 11.6,
                                weight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ] else
                  Text(
                    ctrl.fmt(sum),
                    style: numericStyle(
                      color: isLiab ? p.expense : p.textSecondary,
                      size: 12.2,
                      weight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: collapsed
              ? const SizedBox(width: double.infinity, height: 0)
              : LedgrCard(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  borderColor: reordering ? p.accent.withValues(alpha: 0.4) : p.border,
                  child: reordering
                      ? ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: items.length,
                          onReorderItem: (oldIdx, newIdx) {
                            setState(() {
                              final next = List<Account>.from(items);
                              final moved = next.removeAt(oldIdx);
                              next.insert(newIdx, moved);
                              _draftAccountsByGroup = {
                                ..._draftAccountsByGroup,
                                groupKey: next,
                              };
                            });
                            HapticFeedback.selectionClick();
                          },
                          itemBuilder: (_, i) {
                            final a = items[i];
                            return Container(
                              key: ValueKey('acc_${a.id}'),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              child: Row(
                                children: [
                                  AccountLogoBadge(account: a, size: 32, radius: 9),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      a.name,
                                      style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Icon(Icons.drag_indicator_rounded, color: p.textSecondary, size: 20),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        )
                      : Column(
                          children: [
                            // Single shared compact column header for Credit Cards (saves huge vertical space!)
                            if (isCardGroup)
                              Container(
                                padding: const EdgeInsets.fromLTRB(14, 6, 14, 5),
                                decoration: BoxDecoration(
                                  color: p.isOled
                                      ? const Color(0xFF111118)
                                      : p.surfaceElevated.withValues(alpha: 0.7),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                                  border: Border(bottom: BorderSide(color: p.border)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text('CARD', style: microLabel(p.textTertiary, size: 8.6, spacing: 0.9)),
                                    ),
                                    SizedBox(
                                      width: 74,
                                      child: Text(
                                        'BILLED',
                                        textAlign: TextAlign.right,
                                        style: microLabel(p.textTertiary, size: 8.6, spacing: 0.8),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 74,
                                      child: Text(
                                        'UNBILLED',
                                        textAlign: TextAlign.right,
                                        style: microLabel(p.textTertiary, size: 8.6, spacing: 0.8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ...List.generate(items.length, (i) {
                              final a = items[i];
                              final isCard = a.group == AccountGroup.creditCard && a.customGroupKey == null;
                              final split = isCard ? ctrl.cardSplit(a) : null;
                              final status = (isCard && split != null)
                                  ? creditCardStatusInfo(card: a, split: split)
                                  : null;

                              Color? cardRowBg;
                              if (isCard && status != null && status.isPaid) {
                                cardRowBg = p.income.withValues(alpha: p.isDark ? 0.045 : 0.055);
                              } else if (isCard && status != null && status.isOverdue) {
                                cardRowBg = p.expense.withValues(alpha: p.isDark ? 0.06 : 0.07);
                              }

                              final pillColor = status == null
                                  ? p.textTertiary
                                  : status.isOverdue
                                      ? p.expense
                                      : (!status.isPaid
                                          ? (status.isDueSoon ? p.expense : p.warning)
                                          : (status.showBillCountdown ? p.accent : p.income));

                              final paidDate = (isCard && status != null && status.isPaid)
                                  ? ctrl.cardLastPaidDate(a)
                                  : null;

                              return Column(
                                children: [
                                  InkWell(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => AccountDetailScreen(ctrl: ctrl, accountId: a.id),
                                      ),
                                    ),
                                    child: isCard && split != null && status != null
                                        // Ultra-compact single-row Credit Card item: card name gets full width,
                                        // status pill & paid date sit cleanly on a micro line inside the same 28px+ height.
                                        ? Container(
                                            color: cardRowBg,
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                            child: Row(
                                              children: [
                                                Opacity(
                                                  opacity: a.includeInTotal ? 1.0 : 0.55,
                                                  child: AccountLogoBadge(account: a, size: 28, radius: 8),
                                                ),
                                                const SizedBox(width: 9),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Flexible(
                                                            child: Text(
                                                              a.name,
                                                              style: TextStyle(
                                                                color: a.includeInTotal ? p.textPrimary : p.textTertiary,
                                                                fontSize: 13.0,
                                                                fontWeight: FontWeight.w700,
                                                                height: 1.12,
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                          if (!a.includeInTotal) ...[
                                                            const SizedBox(width: 4),
                                                            Icon(Icons.remove_circle_outline_rounded, size: 12, color: p.textTertiary),
                                                          ],
                                                        ],
                                                      ),
                                                      const SizedBox(height: 1.5),
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            status.isPaid
                                                                ? Icons.check_circle_rounded
                                                                : (status.isOverdue ? Icons.error_rounded : Icons.schedule_rounded),
                                                            size: 9.5,
                                                            color: status.isPaid && status.showBillCountdown ? p.income : pillColor,
                                                          ),
                                                          const SizedBox(width: 3),
                                                          Flexible(
                                                            child: Text(
                                                              status.isPaid
                                                                  ? (status.showBillCountdown
                                                                      ? (paidDate != null
                                                                          ? 'Paid ${formatShortBillDate(paidDate)} · ${status.pillText}'
                                                                          : status.pillText)
                                                                      : (paidDate != null
                                                                          ? 'Bill paid ${formatShortBillDate(paidDate)}'
                                                                          : status.pillText))
                                                                  : status.pillText,
                                                              style: TextStyle(
                                                                color: status.isPaid && !status.showBillCountdown
                                                                    ? p.income
                                                                    : pillColor,
                                                                fontSize: 9.0,
                                                                fontWeight: FontWeight.w800,
                                                                height: 1.1,
                                                                letterSpacing: 0.05,
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                GestureDetector(
                                                  behavior: HitTestBehavior.opaque,
                                                  onTap: split.billed > 0
                                                      ? () => showAddTxSheet(
                                                            context,
                                                            ctrl: ctrl,
                                                            initialType: TxnType.transfer,
                                                            preselectedToAccountId: a.id,
                                                            initialAmount: split.billed,
                                                          )
                                                      : null,
                                                  child: SizedBox(
                                                    width: 74,
                                                    child: Text(
                                                      a.balance < -0.005
                                                          ? ctrl.fmt(a.balance)
                                                          : ctrl.fmt(split.billed),
                                                      textAlign: TextAlign.right,
                                                      style: numericStyle(
                                                        color: !a.includeInTotal
                                                            ? p.textTertiary
                                                            : (split.billed > 0 ? p.expense : p.income),
                                                        size: 12.2,
                                                        weight: FontWeight.w800,
                                                      ),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                SizedBox(
                                                  width: 74,
                                                  child: Text(
                                                    ctrl.fmt(split.unbilled),
                                                    textAlign: TextAlign.right,
                                                    style: numericStyle(
                                                      color: !a.includeInTotal
                                                          ? p.textTertiary
                                                          : (split.unbilled > 0 ? p.warning : p.textTertiary),
                                                      size: 12.2,
                                                      weight: FontWeight.w700,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        // Regular Bank / Cash / Wallet / Investment row with real Logo, verification tick/pill & currency
                                        : Builder(builder: (_) {
                                            final vStatus = a.supportsBalanceVerification
                                                ? a.balanceVerificationStatus(defaultValidDays: ctrl.defaultVerifyValidDays)
                                                : null;
                                            final isForeign = a.currency != ctrl.primaryCurrency;
                                            return Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                              child: Row(
                                                children: [
                                                  Opacity(
                                                    opacity: a.includeInTotal ? 1.0 : 0.55,
                                                    child: AccountLogoBadge(account: a, size: 32, radius: 10),
                                                  ),
                                                  const SizedBox(width: 11),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                a.name,
                                                                style: TextStyle(
                                                                  color: a.includeInTotal ? p.textPrimary : p.textTertiary,
                                                                  fontSize: 13.8,
                                                                  fontWeight: FontWeight.w700,
                                                                ),
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                            if (vStatus != null && vStatus.isValid) ...[
                                                              const SizedBox(width: 5),
                                                              Tooltip(
                                                                message: vStatus.daysSince == 0
                                                                    ? 'Balance verified today'
                                                                    : 'Balance verified ${vStatus.daysSince}d ago',
                                                                child: Icon(
                                                                  Icons.verified_rounded,
                                                                  size: 14.5,
                                                                  color: p.income,
                                                                ),
                                                              ),
                                                            ] else if (vStatus != null && vStatus.isExpired) ...[
                                                              const SizedBox(width: 6),
                                                              Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                                decoration: BoxDecoration(
                                                                  color: p.warning.withValues(alpha: 0.14),
                                                                  borderRadius: BorderRadius.circular(6),
                                                                  border: Border.all(color: p.warning.withValues(alpha: 0.4)),
                                                                ),
                                                                child: Text(
                                                                  'Verified ${vStatus.daysSince}d ago',
                                                                  style: TextStyle(
                                                                    color: p.warning,
                                                                    fontSize: 8.6,
                                                                    fontWeight: FontWeight.w800,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                        if ((a.lastFour != null && a.lastFour!.isNotEmpty) || !a.includeInTotal)
                                                          Text(
                                                            [
                                                              if (a.lastFour != null && a.lastFour!.isNotEmpty) '•••• ${a.lastFour}',
                                                              if (!a.includeInTotal) 'Excluded from net worth',
                                                            ].join(' · '),
                                                            style: TextStyle(color: p.textTertiary, fontSize: 10.2),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Column(
                                                    crossAxisAlignment: CrossAxisAlignment.end,
                                                    children: [
                                                      Text(
                                                        ctrl.fmt(a.balance),
                                                        style: numericStyle(
                                                          color: !a.includeInTotal
                                                              ? p.textTertiary
                                                              : (isLiab && a.balance > 0 ? p.expense : p.textPrimary),
                                                          size: 13.8,
                                                          weight: FontWeight.w700,
                                                        ),
                                                      ),
                                                      if (isForeign)
                                                        Text(
                                                          ctrl.fmtNativeFromPrimary(a.balance, a.currency),
                                                          style: numericStyle(
                                                            color: p.textTertiary,
                                                            size: 10.2,
                                                            weight: FontWeight.w600,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),
                                  ),
                                  if (i != items.length - 1)
                                    Divider(height: 1, indent: isCard ? 52 : 57, endIndent: 14, color: p.border),
                                ],
                              );
                            }),
                          ],
                        ),
                ),
        ),
      ],
    );
  }
}
