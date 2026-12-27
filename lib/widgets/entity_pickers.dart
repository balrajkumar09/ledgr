import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import 'brand_logos.dart';
import 'category_icon.dart';
import 'motion.dart';

/// Account picker with:
/// - Toggle between **2-Column** (Account Types left | Accounts right) and **Stacked** layout
/// - Inline **Reorder** mode for both account types and accounts within each type
Future<String?> showAccountPickerSheet(
  BuildContext context, {
  required AppController ctrl,
  required String? selectedAccountId,
  String title = 'SELECT ACCOUNT',
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: context.p.surface,
    isScrollControlled: true,
    builder: (_) => _AccountPickerBody(
      ctrl: ctrl,
      selectedAccountId: selectedAccountId,
      title: title,
    ),
  );
}

class _AccountPickerBody extends StatefulWidget {
  const _AccountPickerBody({
    required this.ctrl,
    required this.selectedAccountId,
    required this.title,
  });

  final AppController ctrl;
  final String? selectedAccountId;
  final String title;

  @override
  State<_AccountPickerBody> createState() => _AccountPickerBodyState();
}

class _AccountPickerBodyState extends State<_AccountPickerBody> {
  String? _activeGroupKey;
  bool _reordering = false;

  List<Account> get _selectableAccounts => widget.ctrl.accounts
      .where((a) => !a.isDisabled || a.id == widget.selectedAccountId)
      .toList();

  List<String> get _visibleGroups {
    final pool = _selectableAccounts;
    return widget.ctrl.accountGroupOrder
        .where((k) => pool.any((a) => a.groupKey == k))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    if (widget.selectedAccountId != null) {
      _activeGroupKey = widget.ctrl.accountMap[widget.selectedAccountId!]?.groupKey;
    }
    _activeGroupKey ??= _visibleGroups.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final groups = _visibleGroups;
        if (groups.isEmpty) {
          return const SafeArea(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No accounts available'),
            ),
          );
        }
        final activeKey = groups.contains(_activeGroupKey) ? _activeGroupKey! : groups.first;
        final activeAccounts = _selectableAccounts.where((a) => a.groupKey == activeKey).toList();
        final twoCol = widget.ctrl.twoColumnAccountPicker;

        return SafeArea(
          child: Container(
            height: MediaQuery.of(context).size.height * 0.50,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(widget.title, style: microLabel(p.textSecondary)),
                    const Spacer(),
                    // Layout Toggle (2-Col vs Stacked)
                    _smallIconToggle(
                      p: p,
                      icon: twoCol ? Icons.view_column_rounded : Icons.view_agenda_rounded,
                      label: twoCol ? '2-Col' : 'Stack',
                      active: false,
                      onTap: () => widget.ctrl.setTwoColumnAccountPicker(!twoCol),
                    ),
                    const SizedBox(width: 6),
                    _smallIconToggle(
                      p: p,
                      icon: _reordering ? Icons.check_rounded : Icons.drag_indicator_rounded,
                      label: _reordering ? 'Done' : 'Order',
                      active: _reordering,
                      onTap: () => setState(() => _reordering = !_reordering),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: twoCol
                      ? Row(
                          children: [
                            // Left Column: Account Types
                            SizedBox(
                              width: 132,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: p.border),
                                ),
                                child: _reordering
                                    ? ReorderableListView.builder(
                                        buildDefaultDragHandles: false,
                                        itemCount: groups.length,
                                        onReorderItem: (oldI, newI) async {
                                          final next = List<String>.from(groups);
                                          final moved = next.removeAt(oldI);
                                          next.insert(newI, moved);
                                          HapticFeedback.selectionClick();
                                          await widget.ctrl.reorderAccountGroups(next);
                                        },
                                        itemBuilder: (_, i) => _groupTile(
                                          key: ValueKey('lg_${groups[i]}'),
                                          p: p,
                                          groupKey: groups[i],
                                          active: groups[i] == activeKey,
                                          reorderIndex: i,
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: groups.length,
                                        itemBuilder: (_, i) => _groupTile(
                                          p: p,
                                          groupKey: groups[i],
                                          active: groups[i] == activeKey,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Right Column: Accounts in selected type
                            Expanded(
                              child: _accountList(p, activeKey, activeAccounts),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Stacked mode: Type chips on top, accounts below
                            SizedBox(
                              height: 38,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: groups.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 6),
                                itemBuilder: (_, i) {
                                  final k = groups[i];
                                  final act = k == activeKey;
                                  return ChoiceChip(
                                    label: Text(widget.ctrl.groupShortLabel(k)),
                                    selected: act,
                                    selectedColor: p.accent.withValues(alpha: 0.2),
                                    backgroundColor: p.surfaceElevated,
                                    side: BorderSide(color: act ? p.accent : p.border),
                                    labelStyle: TextStyle(
                                      color: act ? p.accent : p.textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    onSelected: (_) => setState(() => _activeGroupKey = k),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 10),
                            Expanded(child: _accountList(p, activeKey, activeAccounts)),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _groupTile({
    Key? key,
    required LedgrPalette p,
    required String groupKey,
    required bool active,
    int? reorderIndex,
  }) {
    final content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _activeGroupKey = groupKey);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: active ? p.accent.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.ctrl.groupShortLabel(groupKey),
                style: TextStyle(
                  color: active ? p.accent : p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (reorderIndex != null)
              ReorderableDragStartListener(
                index: reorderIndex,
                child: Icon(Icons.drag_handle_rounded, size: 16, color: p.textSecondary),
              ),
          ],
        ),
      ),
    );
    return key != null ? KeyedSubtree(key: key, child: content) : content;
  }

  Widget _accountList(LedgrPalette p, String groupKey, List<Account> list) {
    if (_reordering) {
      return ReorderableListView.builder(
        buildDefaultDragHandles: false,
        itemCount: list.length,
        onReorderItem: (oldI, newI) async {
          final next = List<Account>.from(list);
          final moved = next.removeAt(oldI);
          next.insert(newI, moved);
          HapticFeedback.selectionClick();
          await widget.ctrl.reorderAccountsInGroup(groupKey, next);
        },
        itemBuilder: (_, i) {
          final a = list[i];
          return ListTile(
            key: ValueKey('ra_${a.id}'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            leading: AccountLogoBadge(account: a, size: 34, radius: 10),
            title: Text(a.name, style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700)),
            trailing: ReorderableDragStartListener(
              index: i,
              child: Icon(Icons.drag_indicator_rounded, color: p.textSecondary, size: 19),
            ),
          );
        },
      );
    }

    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final a = list[i];
        final sel = a.id == widget.selectedAccountId;
        return BouncyTap(
          onTap: () => Navigator.pop(context, a.id),
          scaleFactor: 0.97,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: sel ? p.accent.withValues(alpha: 0.14) : p.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: sel ? p.accent : p.border),
            ),
            child: Row(
              children: [
                AccountLogoBadge(account: a, size: 34, radius: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.name, style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(widget.ctrl.fmt(a.balance, allowHide: false), style: TextStyle(color: p.textSecondary, fontSize: 11)),
                    ],
                  ),
                ),
                if (sel) Icon(Icons.check_circle_rounded, color: p.accent, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Category & Subcategory picker with:
/// - Toggle between **2-Column** (Category left | Subcategory right) and **Stacked** layout
/// - Inline **+ Category** and **+ Subcategory** creation
/// - Inline **Reorder** mode for main categories and subcategories
Future<({String categoryId, String? subcategory})?> showCategoryPickerSheet(
  BuildContext context, {
  required AppController ctrl,
  required TxnType type,
  required String? selectedCategoryId,
  required String? selectedSubcategory,
}) {
  return showModalBottomSheet<({String categoryId, String? subcategory})>(
    context: context,
    backgroundColor: context.p.surface,
    isScrollControlled: true,
    builder: (_) => _CategoryPickerBody(
      ctrl: ctrl,
      type: type,
      selectedCategoryId: selectedCategoryId,
      selectedSubcategory: selectedSubcategory,
    ),
  );
}

class _CategoryPickerBody extends StatefulWidget {
  const _CategoryPickerBody({
    required this.ctrl,
    required this.type,
    required this.selectedCategoryId,
    required this.selectedSubcategory,
  });

  final AppController ctrl;
  final TxnType type;
  final String? selectedCategoryId;
  final String? selectedSubcategory;

  @override
  State<_CategoryPickerBody> createState() => _CategoryPickerBodyState();
}

class _CategoryPickerBodyState extends State<_CategoryPickerBody> {
  String? _activeCatId;
  bool _reordering = false;

  @override
  void initState() {
    super.initState();
    _activeCatId = widget.selectedCategoryId ?? widget.ctrl.categoriesFor(widget.type).firstOrNull?.id;
  }

  Future<void> _addCategoryInline() async {
    final p = context.p;
    final nameCtrl = TextEditingController();
    int color = kAccentColors[widget.ctrl.categories.length % kAccentColors.length];
    String iconName = widget.type == TxnType.income ? 'monetization_on' : 'restaurant';
    final created = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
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
                Text(
                  'NEW ${widget.type == TxnType.income ? "INCOME" : "EXPENSE"} CATEGORY',
                  style: microLabel(p.textSecondary),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final picked = await showIconPickerSheet(
                          ctx,
                          currentIcon: iconName,
                          accentColor: Color(color),
                          title: 'CATEGORY ICON',
                        );
                        if (picked != null) setS(() => iconName = picked);
                      },
                      child: CategoryBadge(iconName: iconName, color: Color(color), size: 50, radius: 14),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: nameCtrl,
                        autofocus: true,
                        style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                          labelText: 'Category name',
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: kAccentColors.take(8).map((cv) {
                    final active = cv == color;
                    return GestureDetector(
                      onTap: () => setS(() => color = cv),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color(cv),
                          shape: BoxShape.circle,
                          border: active ? Border.all(color: Colors.white, width: 2.2) : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Color(color)),
                        onPressed: () {
                          final n = nameCtrl.text.trim();
                          if (n.isEmpty) return;
                          Navigator.pop(
                            ctx,
                            Category(
                              id: generateId('cat'),
                              name: n,
                              type: widget.type,
                              iconName: iconName,
                              colorValue: color,
                              sortOrder: widget.ctrl.categoriesFor(widget.type).length,
                            ),
                          );
                        },
                        child: const Text('Create', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (created != null) {
      await widget.ctrl.saveCategory(created);
      setState(() => _activeCatId = created.id);
    }
  }

  Future<void> _addSubcategoryInline(Category cat) async {
    final p = context.p;
    final subCtrl = TextEditingController();
    String subIcon = cat.iconName;
    final res = await showModalBottomSheet<({String name, String icon})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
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
                Text('NEW SUBCATEGORY IN ${cat.name.toUpperCase()}', style: microLabel(p.textSecondary)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final picked = await showIconPickerSheet(
                          ctx,
                          currentIcon: subIcon,
                          accentColor: cat.color,
                          title: 'SUBCATEGORY ICON',
                        );
                        if (picked != null) setS(() => subIcon = picked);
                      },
                      child: CategoryBadge(iconName: subIcon, color: cat.color, size: 50, radius: 14),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: subCtrl,
                        autofocus: true,
                        style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                          labelText: 'Subcategory name',
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: cat.color),
                        onPressed: () {
                          final n = subCtrl.text.trim();
                          if (n.isEmpty) return;
                          Navigator.pop(ctx, (name: n, icon: subIcon));
                        },
                        child: const Text('Add', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (res != null && !cat.subcategories.contains(res.name)) {
      await widget.ctrl.saveCategory(
        cat.copyWith(
          subcategories: [...cat.subcategories, res.name],
          subcategoryIcons: {...cat.subcategoryIcons, res.name: res.icon},
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final cats = widget.ctrl.categoriesFor(widget.type);
        final activeCat = cats.where((c) => c.id == _activeCatId).firstOrNull ?? cats.firstOrNull;
        final twoCol = widget.ctrl.twoColumnCategoryPicker;

        return SafeArea(
          child: Container(
            height: MediaQuery.of(context).size.height * 0.50,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('CATEGORY', style: microLabel(p.textSecondary)),
                    const Spacer(),
                    _smallIconToggle(
                      p: p,
                      icon: Icons.add_rounded,
                      label: 'Cat',
                      active: false,
                      onTap: _addCategoryInline,
                    ),
                    const SizedBox(width: 5),
                    _smallIconToggle(
                      p: p,
                      icon: twoCol ? Icons.view_column_rounded : Icons.grid_view_rounded,
                      label: twoCol ? '2-Col' : 'Grid',
                      active: false,
                      onTap: () => widget.ctrl.setTwoColumnCategoryPicker(!twoCol),
                    ),
                    const SizedBox(width: 5),
                    _smallIconToggle(
                      p: p,
                      icon: _reordering ? Icons.check_rounded : Icons.drag_indicator_rounded,
                      label: _reordering ? 'Done' : 'Order',
                      active: _reordering,
                      onTap: () => setState(() => _reordering = !_reordering),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: twoCol
                      ? Row(
                          children: [
                            // Left Column: Main Categories
                            SizedBox(
                              width: 152,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: p.border),
                                ),
                                child: _reordering
                                    ? ReorderableListView.builder(
                                        buildDefaultDragHandles: false,
                                        itemCount: cats.length,
                                        onReorderItem: (oldI, newI) async {
                                          final next = List<Category>.from(cats);
                                          final moved = next.removeAt(oldI);
                                          next.insert(newI, moved);
                                          HapticFeedback.selectionClick();
                                          await widget.ctrl.reorderCategories(widget.type, next);
                                        },
                                        itemBuilder: (_, i) => _catLeftRow(
                                          key: ValueKey('mc_${cats[i].id}'),
                                          p: p,
                                          cat: cats[i],
                                          active: cats[i].id == activeCat?.id,
                                          reorderIndex: i,
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: cats.length,
                                        itemBuilder: (_, i) => _catLeftRow(
                                          p: p,
                                          cat: cats[i],
                                          active: cats[i].id == activeCat?.id,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Right Column: Subcategories
                            Expanded(
                              child: activeCat == null
                                  ? const SizedBox.shrink()
                                  : _subcatPanel(p, activeCat),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: GridView.builder(
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 0.92,
                                ),
                                itemCount: cats.length,
                                itemBuilder: (_, i) {
                                  final c = cats[i];
                                  final active = c.id == activeCat?.id;
                                  return BouncyTap(
                                    onTap: () => setState(() => _activeCatId = c.id),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: active ? c.color.withValues(alpha: 0.16) : p.surfaceElevated,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: active ? c.color : p.border, width: active ? 1.5 : 1),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          CategoryGlyph(iconName: c.iconName, color: c.color, size: 22),
                                          const SizedBox(height: 5),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            child: Text(
                                              c.name,
                                              style: TextStyle(color: p.textPrimary, fontSize: 10.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            if (activeCat != null) ...[
                              const SizedBox(height: 10),
                              SizedBox(height: 112, child: _subcatPanel(p, activeCat)),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _catLeftRow({
    Key? key,
    required LedgrPalette p,
    required Category cat,
    required bool active,
    int? reorderIndex,
  }) {
    final row = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _activeCatId = cat.id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: active ? cat.color.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            CategoryGlyph(iconName: cat.iconName, color: cat.color, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                cat.name,
                style: TextStyle(
                  color: active ? cat.color : p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (reorderIndex != null)
              ReorderableDragStartListener(
                index: reorderIndex,
                child: Icon(Icons.drag_handle_rounded, size: 16, color: p.textSecondary),
              ),
          ],
        ),
      ),
    );
    return key != null ? KeyedSubtree(key: key, child: row) : row;
  }

  Widget _subcatPanel(LedgrPalette p, Category cat) {
    final subs = cat.subcategories;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                cat.name.toUpperCase(),
                style: microLabel(cat.color, size: 9.5),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            GestureDetector(
              onTap: () => _addSubcategoryInline(cat),
              child: Text(
                '+ Sub',
                style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _reordering
              ? ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: subs.length,
                  onReorderItem: (oldI, newI) async {
                    final next = List<String>.from(subs);
                    final moved = next.removeAt(oldI);
                    next.insert(newI, moved);
                    HapticFeedback.selectionClick();
                    await widget.ctrl.saveCategory(cat.copyWith(subcategories: next));
                  },
                  itemBuilder: (_, i) => ListTile(
                    key: ValueKey('sc_${cat.id}_${subs[i]}'),
                    dense: true,
                    leading: CategoryBadge(iconName: cat.iconForSub(subs[i]), color: cat.color, size: 28, radius: 8),
                    title: Text(subs[i], style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: Icon(Icons.drag_indicator_rounded, color: p.textSecondary, size: 18),
                    ),
                  ),
                )
              : ListView(
                  children: [
                    // Option to select main category directly without subcategory
                    BouncyTap(
                      onTap: () => Navigator.pop(context, (categoryId: cat.id, subcategory: null)),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        decoration: BoxDecoration(
                          color: (widget.selectedCategoryId == cat.id && widget.selectedSubcategory == null)
                              ? cat.color.withValues(alpha: 0.16)
                              : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (widget.selectedCategoryId == cat.id && widget.selectedSubcategory == null)
                                ? cat.color
                                : p.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            CategoryBadge(iconName: cat.iconName, color: cat.color, size: 26, radius: 8),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${cat.name} (General)',
                                style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w700),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ...subs.map((sub) {
                      final active = widget.selectedCategoryId == cat.id && widget.selectedSubcategory == sub;
                      return BouncyTap(
                        onTap: () => Navigator.pop(context, (categoryId: cat.id, subcategory: sub)),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          decoration: BoxDecoration(
                            color: active ? cat.color.withValues(alpha: 0.16) : p.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: active ? cat.color : p.border),
                          ),
                          child: Row(
                            children: [
                              CategoryBadge(iconName: cat.iconForSub(sub), color: cat.color, size: 26, radius: 8),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  sub,
                                  style: TextStyle(color: p.textPrimary, fontSize: 12.6, fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (active) Icon(Icons.check_circle_rounded, color: cat.color, size: 17),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Quick picker to browse and load saved bookmarked templates right inside AddTxSheet.
Future<Bookmark?> showBookmarkPickerSheet(BuildContext context, {required AppController ctrl}) {
  final p = context.p;
  return showModalBottomSheet<Bookmark>(
    context: context,
    backgroundColor: p.surface,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('BOOKMARKED TEMPLATES', style: microLabel(p.textSecondary)),
            const SizedBox(height: 10),
            if (ctrl.bookmarks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text('No bookmarks yet. Tap the bookmark icon on any entry to save it.', style: TextStyle(color: p.textSecondary, fontSize: 13), textAlign: TextAlign.center),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: ctrl.bookmarks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final bm = ctrl.bookmarks[i];
                    final cat = bm.categoryId != null ? ctrl.categoryMap[bm.categoryId!] : null;
                    final acc = ctrl.accountMap[bm.accountId];
                    return ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      tileColor: p.surfaceElevated,
                      leading: CategoryBadge(iconName: cat?.iconName ?? 'bolt', color: cat?.color ?? p.warning, size: 36, radius: 10),
                      title: Text(bm.label, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                      subtitle: Text('${cat?.name ?? bm.type.name} · ${acc?.name ?? ''}', style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                      trailing: Text(ctrl.fmt(bm.amount, allowHide: false), style: numericStyle(color: p.textPrimary, size: 13.5)),
                      onTap: () => Navigator.pop(context, bm),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _smallIconToggle({
  required LedgrPalette p,
  required IconData icon,
  required String label,
  required bool active,
  required VoidCallback onTap,
}) {
  return BouncyTap(
    onTap: onTap,
    scaleFactor: 0.94,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: active ? p.accent.withValues(alpha: 0.18) : p.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: active ? p.accent : p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: active ? p.accent : p.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: active ? p.accent : p.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
