import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/entity_pickers.dart';
import '../widgets/motion.dart';

Future<void> showBudgetEditorSheet(
  BuildContext context, {
  required AppController ctrl,
  Budget? existing,
  String? initialCategoryId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.p.surface,
    builder: (_) => _BudgetEditor(
      ctrl: ctrl,
      existing: existing,
      initialCategoryId: initialCategoryId,
    ),
  );
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.ctrl, this.existing, this.initialCategoryId});
  final AppController ctrl;
  final Budget? existing;
  final String? initialCategoryId;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  String? _categoryId;
  String? _subcategory;
  late final TextEditingController _limitCtrl;
  late double _threshold;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.existing?.categoryId ?? widget.initialCategoryId;
    _subcategory = widget.existing?.subcategory;
    _limitCtrl = TextEditingController(
      text: widget.existing != null ? widget.existing!.limitAmount.toStringAsFixed(0) : '',
    );
    _threshold = widget.existing?.alertThreshold ?? 0.8;
  }

  @override
  void dispose() {
    _limitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final selectedCat = _categoryId != null ? widget.ctrl.categoryMap[_categoryId!] : null;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.existing != null ? 'EDIT BUDGET' : 'NEW BUDGET',
                  style: microLabel(p.textSecondary),
                ),
                if (widget.existing != null)
                  IconButton(
                    icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                    onPressed: () async {
                      final ok = await confirmDelete(
                        context,
                        title: 'Delete budget?',
                        message: 'Remove this monthly budget? You can undo for 30 seconds.',
                      );
                      if (!ok) return;
                      await widget.ctrl.deleteBudget(widget.existing!.id);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Overall'),
                  selected: _categoryId == null,
                  selectedColor: p.accent.withValues(alpha: 0.2),
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: _categoryId == null ? p.accent : p.border),
                  labelStyle: TextStyle(
                    color: _categoryId == null ? p.accent : p.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  onSelected: (_) => setState(() {
                    _categoryId = null;
                    _subcategory = null;
                  }),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Category / Subcategory'),
                  selected: _categoryId != null,
                  selectedColor: p.accent.withValues(alpha: 0.2),
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: _categoryId != null ? p.accent : p.border),
                  labelStyle: TextStyle(
                    color: _categoryId != null ? p.accent : p.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  onSelected: (_) async {
                    final picked = await showCategoryPickerSheet(
                      context,
                      ctrl: widget.ctrl,
                      type: TxnType.expense,
                      selectedCategoryId: _categoryId,
                      selectedSubcategory: _subcategory,
                    );
                    if (picked != null) {
                      setState(() {
                        _categoryId = picked.categoryId;
                        _subcategory = picked.subcategory;
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            BouncyTap(
              scaleFactor: 0.98,
              onTap: () async {
                final picked = await showCategoryPickerSheet(
                  context,
                  ctrl: widget.ctrl,
                  type: TxnType.expense,
                  selectedCategoryId: _categoryId,
                  selectedSubcategory: _subcategory,
                );
                if (picked != null) {
                  setState(() {
                    _categoryId = picked.categoryId;
                    _subcategory = picked.subcategory;
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _categoryId != null ? (selectedCat?.color ?? p.accent).withValues(alpha: 0.5) : p.border),
                ),
                child: Row(
                  children: [
                    CategoryBadge(
                      iconName: _categoryId == null
                          ? 'account_balance_wallet'
                          : (_subcategory != null && selectedCat != null
                              ? selectedCat.iconForSub(_subcategory!)
                              : (selectedCat?.iconName ?? 'more_horiz')),
                      color: _categoryId == null ? p.accent : (selectedCat?.color ?? p.accent),
                      size: 36,
                      radius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('BUDGET SCOPE', style: microLabel(p.textTertiary, size: 8.6)),
                          Text(
                            _categoryId == null
                                ? 'Overall Monthly Budget'
                                : (_subcategory != null
                                    ? '${selectedCat?.name ?? 'Category'} · $_subcategory'
                                    : (selectedCat?.name ?? 'Category')),
                            style: TextStyle(color: p.textPrimary, fontSize: 13.8, fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.textSecondary, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _limitCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                labelText: 'Monthly Limit (${currencySymbol(widget.ctrl.primaryCurrency)})',
                labelStyle: TextStyle(color: p.textSecondary),
                filled: true,
                fillColor: p.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.border),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Alert threshold', style: TextStyle(color: p.textSecondary, fontSize: 13)),
                Text('${(_threshold * 100).round()}%', style: numericStyle(color: p.warning, size: 13.5)),
              ],
            ),
            Slider(
              value: _threshold,
              min: 0.5,
              max: 1.0,
              divisions: 10,
              activeColor: p.warning,
              onChanged: (v) => setState(() => _threshold = v),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () async {
                  final limit = double.tryParse(_limitCtrl.text.trim());
                  if (limit == null || limit <= 0) return;
                  await widget.ctrl.saveBudget(Budget(
                    id: widget.existing?.id ?? generateId('b'),
                    categoryId: _categoryId,
                    subcategory: _categoryId != null ? _subcategory : null,
                    limitAmount: limit,
                    alertThreshold: _threshold,
                  ));
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Save Budget', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
