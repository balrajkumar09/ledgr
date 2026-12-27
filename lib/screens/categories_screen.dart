import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/motion.dart';
import 'category_migration_screen.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  TxnType _tab = TxnType.expense;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final list = widget.ctrl.categoriesFor(_tab);
        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            title: const Text('Categories'),
            actions: [
              IconButton(
                tooltip: 'Migrate categories',
                icon: Icon(Icons.drive_file_move_outlined, color: p.textPrimary),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CategoryMigrationScreen(
                      ctrl: widget.ctrl,
                      initialType: _tab,
                    ),
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: _tab == TxnType.expense ? p.expense : p.income,
            onPressed: () => _openEditor(context, null),
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            label: const Text('New Category', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SlidingSegmentedPill<TxnType>(
                  values: const [TxnType.expense, TxnType.income],
                  labels: const ['Expense Categories', 'Income Categories'],
                  selected: _tab,
                  activeColor: _tab == TxnType.expense ? p.expense : p.income,
                  onChanged: (t) => setState(() => _tab = t),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final c = list[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LedgrCard(
                        onTap: () => _openEditor(context, c),
                        child: Row(
                          children: [
                            CategoryBadge(iconName: c.iconName, color: c.color, size: 42, radius: 13),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.name,
                                    style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
                                  ),
                                  if (c.subcategories.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 3,
                                        children: c.subcategories.take(6).map((s) {
                                          return Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              CategoryGlyph(iconName: c.iconForSub(s), size: 13, color: c.color),
                                              const SizedBox(width: 2.5),
                                              Text(s, style: TextStyle(color: p.textSecondary, fontSize: 11)),
                                            ],
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                          ],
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

  void _openEditor(BuildContext context, Category? existing) {
    final p = context.p;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final newSubCtrl = TextEditingController();
    String iconName = existing?.iconName ?? 'restaurant';
    String newSubIcon = iconName;
    int colorVal = existing?.colorValue ?? kAccentColors.first;
    final subs = List<String>.from(existing?.subcategories ?? const []);
    final subIcons = Map<String, String>.from(existing?.subcategoryIcons ?? const {});

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
          padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(ctx).viewInsets.bottom + 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(existing != null ? 'EDIT CATEGORY' : 'NEW CATEGORY', style: microLabel(p.textSecondary)),
                  const Spacer(),
                  if (existing != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                      onPressed: () async {
                        final ok = await confirmDelete(
                          ctx,
                          title: 'Delete category?',
                          message: 'Remove "${existing.name}"? You can undo for 30 seconds.',
                        );
                        if (!ok) return;
                        await widget.ctrl.deleteCategory(existing.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category Name + tappable big searchable Icon Picker badge
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () async {
                              final picked = await showIconPickerSheet(
                                ctx,
                                currentIcon: iconName,
                                accentColor: Color(colorVal),
                                title: 'CATEGORY ICON',
                              );
                              if (picked != null) setS(() => iconName = picked);
                            },
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CategoryBadge(iconName: iconName, color: Color(colorVal), size: 52, radius: 16),
                                Positioned(
                                  right: -3,
                                  bottom: -3,
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: p.surfaceElevated,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: p.borderStrong),
                                    ),
                                    child: Icon(Icons.edit_rounded, size: 11, color: p.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: nameCtrl,
                              style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
                              decoration: InputDecoration(
                                labelText: 'Category name',
                                filled: true,
                                fillColor: p.surfaceElevated,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text('COLOR', style: microLabel(p.textTertiary, size: 9.5)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kAccentColors.map((cv) {
                          final active = cv == colorVal;
                          return GestureDetector(
                            onTap: () => setS(() => colorVal = cv),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: Color(cv),
                                shape: BoxShape.circle,
                                border: active ? Border.all(color: Colors.white, width: 2.5) : null,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Text('SUBCATEGORIES & ICONS', style: microLabel(p.textTertiary, size: 9.5)),
                      const SizedBox(height: 8),
                      // One-handed add subcategory row with its own searchable icon picker!
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () async {
                              final picked = await showIconPickerSheet(
                                ctx,
                                currentIcon: newSubIcon,
                                accentColor: Color(colorVal),
                                title: 'SUBCATEGORY ICON',
                              );
                              if (picked != null) setS(() => newSubIcon = picked);
                            },
                            child: CategoryBadge(iconName: newSubIcon, color: Color(colorVal), size: 42, radius: 12),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: newSubCtrl,
                              style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                              decoration: InputDecoration(
                                hintText: 'Add subcategory (e.g. Coffee)',
                                filled: true,
                                fillColor: p.surfaceElevated,
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Color(colorVal),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () {
                              final s = newSubCtrl.text.trim();
                              if (s.isEmpty || subs.contains(s)) return;
                              HapticFeedback.selectionClick();
                              setS(() {
                                subs.add(s);
                                subIcons[s] = newSubIcon;
                                newSubCtrl.clear();
                              });
                            },
                            child: const Text('Add', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (subs.isNotEmpty)
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: subs.map((s) {
                            final ic = subIcons[s] ?? iconName;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: p.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GestureDetector(
                                    onTap: () async {
                                      final picked = await showIconPickerSheet(
                                        ctx,
                                        currentIcon: ic,
                                        accentColor: Color(colorVal),
                                        title: 'ICON FOR "$s"',
                                      );
                                      if (picked != null) setS(() => subIcons[s] = picked);
                                    },
                                    child: CategoryGlyph(iconName: ic, size: 18, color: Color(colorVal)),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(s, style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 4),
                                  GestureDetector(
                                    onTap: () => setS(() {
                                      subs.remove(s);
                                      subIcons.remove(s);
                                    }),
                                    child: Icon(Icons.close_rounded, size: 14, color: p.textTertiary),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Thumb-reachable pinned bottom Save button!
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Color(colorVal),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    // Also capture any unsaved subcategory text left in the box
                    final pendingSub = newSubCtrl.text.trim();
                    if (pendingSub.isNotEmpty && !subs.contains(pendingSub)) {
                      subs.add(pendingSub);
                      subIcons[pendingSub] = newSubIcon;
                    }
                    await widget.ctrl.saveCategory(Category(
                      id: existing?.id ?? generateId('cat'),
                      name: nameCtrl.text.trim(),
                      type: existing?.type ?? _tab,
                      iconName: iconName,
                      colorValue: colorVal,
                      sortOrder: existing?.sortOrder ?? widget.ctrl.categories.length,
                      subcategories: subs,
                      subcategoryIcons: subIcons,
                    ));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Category', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
