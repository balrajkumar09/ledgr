import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/category_migration.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/entity_pickers.dart';
import '../widgets/motion.dart';
import '../widgets/tag_picker_sheet.dart';

enum _MigDatePreset { allTime, thisMonth, lastMonth, thisFy, lastFy, custom }

class CategoryMigrationScreen extends StatefulWidget {
  const CategoryMigrationScreen({
    super.key,
    required this.ctrl,
    this.initialType = TxnType.expense,
    this.initialSourceCategoryId,
    this.initialSourceSubcategory,
  });

  final AppController ctrl;
  final TxnType initialType;
  final String? initialSourceCategoryId;
  final String? initialSourceSubcategory;

  @override
  State<CategoryMigrationScreen> createState() => _CategoryMigrationScreenState();
}

class _CategoryMigrationScreenState extends State<CategoryMigrationScreen> {
  late TxnType _type = widget.initialType == TxnType.income ? TxnType.income : TxnType.expense;

  // Source
  String? _srcCatId;
  MigrationSubScope _subScope = MigrationSubScope.all;
  final Set<String> _srcSubs = {};

  // Target
  String? _dstCatId;
  MigrationTargetSubMode _dstSubMode = MigrationTargetSubMode.none;
  String? _dstSub;
  final _newSubCtrl = TextEditingController();

  // Tags
  MigrationTagAction _tagAction = MigrationTagAction.add;
  List<String> _tags = [];

  // Optional narrowing filters
  bool _filtersExpanded = false;
  _MigDatePreset _datePreset = _MigDatePreset.allTime;
  DateTime? _customStart;
  DateTime? _customEnd;
  final Set<String> _accountIds = {};
  final _minAmtCtrl = TextEditingController();
  final _maxAmtCtrl = TextEditingController();
  final _queryCtrl = TextEditingController();
  List<String> _filterTags = [];
  bool _onlyUntagged = false;

  // Related options
  bool _updateBookmarks = true;
  bool _updateRecurring = true;
  bool _moveBudgets = false;
  bool _copySubIcons = true;
  bool _deleteEmptySrcSubs = false;
  bool _deleteEmptySrcCat = false;

  bool _showPreviewList = false;
  bool _migrating = false;
  CategoryMigrationUndoState? _lastUndo;
  String? _lastSummary;

  @override
  void initState() {
    super.initState();
    _srcCatId = widget.initialSourceCategoryId;
    if (widget.initialSourceSubcategory != null && widget.initialSourceSubcategory!.isNotEmpty) {
      _subScope = MigrationSubScope.specific;
      _srcSubs.add(widget.initialSourceSubcategory!);
    }
    _ensureValidDefaults();
  }

  @override
  void dispose() {
    _newSubCtrl.dispose();
    _minAmtCtrl.dispose();
    _maxAmtCtrl.dispose();
    _queryCtrl.dispose();
    super.dispose();
  }

  void _ensureValidDefaults() {
    final cats = widget.ctrl.categoriesFor(_type);
    if (_srcCatId == null || !cats.any((c) => c.id == _srcCatId)) {
      _srcCatId = cats.isNotEmpty ? cats.first.id : null;
      _srcSubs.clear();
      _subScope = MigrationSubScope.all;
    }
    if (_dstCatId == null || !cats.any((c) => c.id == _dstCatId)) {
      final alt = cats.where((c) => c.id != _srcCatId).firstOrNull;
      _dstCatId = alt?.id ?? _srcCatId;
      _dstSub = null;
      _dstSubMode = MigrationTargetSubMode.none;
    }
  }

  (DateTime?, DateTime?) _resolvedDateBounds() {
    final ctrl = widget.ctrl;
    final fm = ctrl.currentFinancialMonth;
    switch (_datePreset) {
      case _MigDatePreset.allTime:
        return (null, null);
      case _MigDatePreset.thisMonth:
        final (s, e) = ctrl.cycleWindow(fm.year, fm.month);
        return (s, e);
      case _MigDatePreset.lastMonth:
        final prev = DateTime(fm.year, fm.month - 1, 1);
        final (s, e) = ctrl.cycleWindow(prev.year, prev.month);
        return (s, e);
      case _MigDatePreset.thisFy:
        final r = periodRangeForPreset(
          FilterPeriodPreset.financialYear,
          referenceDate: DateTime.now(),
          monthStartDay: ctrl.monthStartDay,
          monthStartMode: ctrl.monthStartMode,
        );
        return r == null ? (null, null) : (r.$1, r.$2);
      case _MigDatePreset.lastFy:
        final startY = lastThreeFyStartYears()[1];
        final r = periodRangeForPreset(
          FilterPeriodPreset.financialYear,
          fyStartYear: startY,
          monthStartDay: ctrl.monthStartDay,
          monthStartMode: ctrl.monthStartMode,
        );
        return r == null ? (null, null) : (r.$1, r.$2);
      case _MigDatePreset.custom:
        if (_customStart == null || _customEnd == null) return (null, null);
        final s = DateTime(_customStart!.year, _customStart!.month, _customStart!.day);
        final e = DateTime(_customEnd!.year, _customEnd!.month, _customEnd!.day + 1);
        return (s, e);
    }
  }

  CategoryMigrationPlan? _buildPlan() {
    if (_srcCatId == null || _dstCatId == null) return null;
    final (dStart, dEnd) = _resolvedDateBounds();
    final minAmt = double.tryParse(_minAmtCtrl.text.trim());
    final maxAmt = double.tryParse(_maxAmtCtrl.text.trim());
    final customNew = _newSubCtrl.text.trim();
    final targetSub = _dstSubMode == MigrationTargetSubMode.specific
        ? (customNew.isNotEmpty ? customNew : _dstSub)
        : null;

    return CategoryMigrationPlan(
      type: _type,
      sourceCategoryId: _srcCatId!,
      targetCategoryId: _dstCatId!,
      subScope: _subScope,
      sourceSubcategories: Set<String>.from(_srcSubs),
      targetSubMode: _dstSubMode,
      targetSubcategory: targetSub,
      tagAction: _tagAction,
      tags: List<String>.from(_tags),
      dateStart: dStart,
      dateEndExclusive: dEnd,
      accountIds: Set<String>.from(_accountIds),
      minAmount: minAmt,
      maxAmount: maxAmt,
      query: _queryCtrl.text.trim(),
      filterTags: List<String>.from(_filterTags),
      onlyUntagged: _onlyUntagged,
      updateBookmarks: _updateBookmarks,
      updateRecurring: _updateRecurring,
      moveBudgets: _moveBudgets && _type == TxnType.expense,
      copySubIcons: _copySubIcons,
      deleteSourceSubcategoriesIfEmpty:
          _deleteEmptySrcSubs && _subScope == MigrationSubScope.specific,
      deleteSourceCategoryIfEmpty:
          _deleteEmptySrcCat && _srcCatId != _dstCatId,
    );
  }

  int _activeFilterCount() {
    var c = 0;
    if (_datePreset != _MigDatePreset.allTime) c++;
    if (_accountIds.isNotEmpty) c++;
    if (_minAmtCtrl.text.trim().isNotEmpty || _maxAmtCtrl.text.trim().isNotEmpty) c++;
    if (_queryCtrl.text.trim().isNotEmpty) c++;
    if (_onlyUntagged || _filterTags.isNotEmpty) c++;
    return c;
  }

  Future<void> _pickCategory({required bool isSource}) async {
    final currentId = isSource ? _srcCatId : _dstCatId;
    final res = await showCategoryPickerSheet(
      context,
      ctrl: widget.ctrl,
      type: _type,
      selectedCategoryId: currentId,
      selectedSubcategory: isSource
          ? (_srcSubs.length == 1 ? _srcSubs.first : null)
          : _dstSub,
    );
    if (res == null || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (isSource) {
        _srcCatId = res.categoryId;
        _srcSubs.clear();
        if (res.subcategory != null && res.subcategory!.isNotEmpty) {
          _subScope = MigrationSubScope.specific;
          _srcSubs.add(res.subcategory!);
        } else {
          _subScope = MigrationSubScope.all;
        }
      } else {
        _dstCatId = res.categoryId;
        _newSubCtrl.clear();
        if (res.subcategory != null && res.subcategory!.isNotEmpty) {
          _dstSubMode = MigrationTargetSubMode.specific;
          _dstSub = res.subcategory;
        } else {
          _dstSub = null;
          if (_dstSubMode == MigrationTargetSubMode.specific) {
            _dstSubMode = MigrationTargetSubMode.none;
          }
        }
      }
    });
  }

  Future<void> _pickTags({required bool forFilter}) async {
    final picked = await showTagPickerSheet(
      context,
      ctrl: widget.ctrl,
      initialSelected: forFilter ? _filterTags : _tags,
      title: forFilter ? 'FILTER BY EXISTING TAGS' : 'CHOOSE TAGS TO APPLY',
      allowCreate: !forFilter,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (forFilter) {
        _filterTags = picked;
        if (picked.isNotEmpty) _onlyUntagged = false;
      } else {
        _tags = picked;
      }
    });
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2010),
      lastDate: DateTime(now.year + 2),
      initialDateRange: (_customStart != null && _customEnd != null)
          ? DateTimeRange(start: _customStart!, end: _customEnd!)
          : DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (range == null || !mounted) return;
    setState(() {
      _datePreset = _MigDatePreset.custom;
      _customStart = range.start;
      _customEnd = range.end;
    });
  }

  Future<void> _confirmAndRun(CategoryMigrationPlan plan, List<TxMigrationChange> preview) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    final src = ctrl.categoryMap[plan.sourceCategoryId];
    final dst = ctrl.categoryMap[plan.targetCategoryId];
    if (src == null || dst == null) return;

    final srcSubDesc = switch (plan.subScope) {
      MigrationSubScope.all => 'All subcategories',
      MigrationSubScope.onlyNone => 'Main category only (no sub)',
      MigrationSubScope.specific => plan.sourceSubcategories.join(', '),
    };
    final dstSubDesc = switch (plan.targetSubMode) {
      MigrationTargetSubMode.none => 'Main category only',
      MigrationTargetSubMode.keepOriginal => 'Keep original subcategory',
      MigrationTargetSubMode.specific => plan.targetSubcategory ?? 'Main category only',
    };
    final tagDesc = switch (plan.tagAction) {
      MigrationTagAction.keep => 'Keep existing tags',
      MigrationTagAction.add =>
        plan.tags.isEmpty ? 'No new tags' : 'Add ${plan.tags.map((t) => '#$t').join(', ')}',
      MigrationTagAction.replace =>
        plan.tags.isEmpty ? 'Clear all tags' : 'Replace with ${plan.tags.map((t) => '#$t').join(', ')}',
      MigrationTagAction.remove =>
        plan.tags.isEmpty ? 'No tags removed' : 'Remove ${plan.tags.map((t) => '#$t').join(', ')}',
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surfaceElevated,
        title: Text('Migrate ${preview.length} ${preview.length == 1 ? 'transaction' : 'transactions'}?',
            style: TextStyle(color: p.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _confirmRow(p, 'From', '${src.name} ($srcSubDesc)'),
            _confirmRow(p, 'To', '${dst.name} ($dstSubDesc)'),
            _confirmRow(p, 'Tags', tagDesc),
            if (plan.updateBookmarks) _confirmRow(p, 'Templates', 'Update matching bookmarks'),
            if (plan.updateRecurring) _confirmRow(p, 'Recurring', 'Update matching auto-log rules'),
            if (plan.moveBudgets) _confirmRow(p, 'Budgets', 'Move / merge matching budgets'),
            if (plan.deleteSourceCategoryIfEmpty)
              _confirmRow(p, 'Cleanup', 'Delete "${src.name}" if empty'),
            if (plan.deleteSourceSubcategoriesIfEmpty)
              _confirmRow(p, 'Cleanup', 'Remove empty source subcategories'),
            const SizedBox(height: 8),
            Text(
              'Account balances are never affected. You can undo immediately after.',
              style: TextStyle(color: p.textTertiary, fontSize: 11.2),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: p.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Migrate Now', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _migrating = true);
    try {
      final result = await ctrl.executeCategoryMigration(plan);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      final parts = <String>[
        'Moved ${result.txCount} ${result.txCount == 1 ? 'entry' : 'entries'}',
        if (result.bookmarkCount > 0) '${result.bookmarkCount} templates',
        if (result.recurringCount > 0) '${result.recurringCount} recurring',
        if (result.budgetCount > 0) 'budgets updated',
        if (result.removedSubCount > 0) '${result.removedSubCount} subs removed',
        if (result.deletedSourceCategory) 'source deleted',
      ];
      final summary = parts.join(' · ');
      setState(() {
        _lastUndo = result.undoState;
        _lastSummary = summary;
        _ensureValidDefaults();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(summary),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: _undoLast,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _migrating = false);
    }
  }

  Future<void> _undoLast() async {
    final undo = _lastUndo;
    if (undo == null) return;
    setState(() => _migrating = true);
    try {
      await widget.ctrl.undoCategoryMigration(undo);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _lastUndo = null;
        _lastSummary = null;
        _ensureValidDefaults();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Migration undone — all original values restored')),
      );
    } finally {
      if (mounted) setState(() => _migrating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        _ensureValidDefaults();
        final tint = _type == TxnType.expense ? p.expense : p.income;
        final srcCat = _srcCatId != null ? ctrl.categoryMap[_srcCatId!] : null;
        final dstCat = _dstCatId != null ? ctrl.categoryMap[_dstCatId!] : null;
        final plan = _buildPlan();
        final preview = plan == null
            ? const <TxMigrationChange>[]
            : previewCategoryMigration(plan: plan, transactions: ctrl.transactions);
        final totalAmt = preview.fold<double>(0, (s, c) => s + c.tx.amount);

        // Count per subcategory in the source category (unfiltered) for helpful chip labels
        final subCounts = <String, int>{};
        var noneCount = 0;
        var allCount = 0;
        if (srcCat != null) {
          for (final t in ctrl.transactions) {
            if (t.type == _type && t.categoryId == srcCat.id) {
              allCount++;
              final sub = t.subcategory?.trim() ?? '';
              if (sub.isEmpty) {
                noneCount++;
              } else {
                subCounts[sub] = (subCounts[sub] ?? 0) + 1;
              }
            }
          }
        }
        final allSrcSubNames = <String>{
          if (srcCat != null) ...srcCat.subcategories,
          ...subCounts.keys,
        }.toList()
          ..sort();

        final filterCount = _activeFilterCount();
        final canRun = !_migrating &&
            plan != null &&
            preview.isNotEmpty &&
            (_subScope != MigrationSubScope.specific || _srcSubs.isNotEmpty);

        return Scaffold(
          backgroundColor: p.scaffoldBg,
          appBar: AppBar(title: const Text('Migrate Categories')),
          body: Column(
            children: [
              // Pinned Expense / Income switch
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: SlidingSegmentedPill<TxnType>(
                  values: const [TxnType.expense, TxnType.income],
                  labels: const ['Expense', 'Income'],
                  selected: _type,
                  activeColor: tint,
                  onChanged: (t) {
                    setState(() {
                      _type = t;
                      _srcCatId = null;
                      _dstCatId = null;
                      _srcSubs.clear();
                      _dstSub = null;
                      _newSubCtrl.clear();
                      _subScope = MigrationSubScope.all;
                      _moveBudgets = false;
                      _ensureValidDefaults();
                    });
                  },
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  children: [
                    if (_lastSummary != null && _lastUndo != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: p.income.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.income.withValues(alpha: 0.42)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_rounded, color: p.income, size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _lastSummary!,
                                style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton(
                              onPressed: _migrating ? null : _undoLast,
                              child: Text('UNDO', style: TextStyle(color: p.warning, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // 1. FROM (SOURCE)
                    LedgrCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FROM · SOURCE CATEGORY', style: microLabel(p.textSecondary)),
                          const SizedBox(height: 10),
                          _categorySelectorRow(
                            p,
                            cat: srcCat,
                            placeholder: 'Choose source category',
                            onTap: () => _pickCategory(isSource: true),
                          ),
                          if (srcCat != null) ...[
                            const SizedBox(height: 12),
                            Text('SUBCATEGORY SCOPE', style: microLabel(p.textTertiary, size: 8.8)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _scopeChip(
                                  p,
                                  tint: tint,
                                  label: 'All ($allCount)',
                                  selected: _subScope == MigrationSubScope.all,
                                  onTap: () => setState(() {
                                    _subScope = MigrationSubScope.all;
                                    _srcSubs.clear();
                                  }),
                                ),
                                _scopeChip(
                                  p,
                                  tint: tint,
                                  label: 'Main only ($noneCount)',
                                  selected: _subScope == MigrationSubScope.onlyNone,
                                  onTap: () => setState(() {
                                    _subScope = MigrationSubScope.onlyNone;
                                    _srcSubs.clear();
                                  }),
                                ),
                                for (final sub in allSrcSubNames)
                                  _scopeChip(
                                    p,
                                    tint: tint,
                                    iconName: srcCat.iconForSub(sub),
                                    iconColor: srcCat.color,
                                    label: '$sub (${subCounts[sub] ?? 0})',
                                    selected: _subScope == MigrationSubScope.specific && _srcSubs.contains(sub),
                                    onTap: () => setState(() {
                                      _subScope = MigrationSubScope.specific;
                                      if (!_srcSubs.remove(sub)) _srcSubs.add(sub);
                                      if (_srcSubs.isEmpty) _subScope = MigrationSubScope.all;
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    Center(
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.borderStrong),
                        ),
                        child: Icon(Icons.arrow_downward_rounded, size: 16, color: p.accent),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. TO (DESTINATION)
                    LedgrCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TO · DESTINATION CATEGORY', style: microLabel(p.textSecondary)),
                          const SizedBox(height: 10),
                          _categorySelectorRow(
                            p,
                            cat: dstCat,
                            placeholder: 'Choose destination category',
                            onTap: () => _pickCategory(isSource: false),
                          ),
                          if (dstCat != null) ...[
                            const SizedBox(height: 12),
                            Text('TARGET SUBCATEGORY', style: microLabel(p.textTertiary, size: 8.8)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _scopeChip(
                                  p,
                                  tint: p.accent,
                                  label: 'Main only',
                                  selected: _dstSubMode == MigrationTargetSubMode.none,
                                  onTap: () => setState(() {
                                    _dstSubMode = MigrationTargetSubMode.none;
                                    _dstSub = null;
                                    _newSubCtrl.clear();
                                  }),
                                ),
                                _scopeChip(
                                  p,
                                  tint: p.accent,
                                  label: 'Keep original',
                                  selected: _dstSubMode == MigrationTargetSubMode.keepOriginal,
                                  onTap: () => setState(() {
                                    _dstSubMode = MigrationTargetSubMode.keepOriginal;
                                    _dstSub = null;
                                    _newSubCtrl.clear();
                                  }),
                                ),
                                for (final sub in dstCat.subcategories)
                                  _scopeChip(
                                    p,
                                    tint: p.accent,
                                    iconName: dstCat.iconForSub(sub),
                                    iconColor: dstCat.color,
                                    label: sub,
                                    selected: _dstSubMode == MigrationTargetSubMode.specific &&
                                        _newSubCtrl.text.trim().isEmpty &&
                                        _dstSub == sub,
                                    onTap: () => setState(() {
                                      _dstSubMode = MigrationTargetSubMode.specific;
                                      _dstSub = sub;
                                      _newSubCtrl.clear();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _newSubCtrl,
                              onChanged: (v) {
                                setState(() {
                                  if (v.trim().isNotEmpty) {
                                    _dstSubMode = MigrationTargetSubMode.specific;
                                  }
                                });
                              },
                              style: TextStyle(color: p.textPrimary, fontSize: 13),
                              decoration: InputDecoration(
                                hintText: 'Or type a new subcategory name to create...',
                                hintStyle: TextStyle(color: p.textTertiary, fontSize: 12),
                                prefixIcon: Icon(Icons.add_circle_outline_rounded, size: 18, color: p.accent),
                                filled: true,
                                fillColor: p.surfaceElevated,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.border)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 3. TAG OPTIONS
                    LedgrCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TAGS · OPTIONAL', style: microLabel(p.textSecondary)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final act in MigrationTagAction.values)
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(right: act == MigrationTagAction.remove ? 0 : 5),
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _tagAction = act);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 7),
                                        decoration: BoxDecoration(
                                          color: _tagAction == act ? p.accent.withValues(alpha: 0.18) : p.surfaceElevated,
                                          borderRadius: BorderRadius.circular(9),
                                          border: Border.all(color: _tagAction == act ? p.accent : p.border),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          switch (act) {
                                            MigrationTagAction.keep => 'Keep',
                                            MigrationTagAction.add => 'Add',
                                            MigrationTagAction.replace => 'Replace',
                                            MigrationTagAction.remove => 'Remove',
                                          },
                                          style: TextStyle(
                                            color: _tagAction == act ? p.accent : p.textSecondary,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (_tagAction != MigrationTagAction.keep) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final t in _tags)
                                  InputChip(
                                    label: Text('#$t', style: TextStyle(color: p.accent, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                    backgroundColor: p.accent.withValues(alpha: 0.14),
                                    side: BorderSide(color: p.accent.withValues(alpha: 0.4)),
                                    deleteIconColor: p.accent,
                                    visualDensity: VisualDensity.compact,
                                    onDeleted: () => setState(() => _tags.remove(t)),
                                  ),
                                ActionChip(
                                  avatar: Icon(Icons.sell_outlined, size: 15, color: p.textPrimary),
                                  label: Text(_tags.isEmpty ? 'Pick or create tag' : 'Edit tags',
                                      style: TextStyle(color: p.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  backgroundColor: p.surfaceElevated,
                                  side: BorderSide(color: p.borderStrong),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _pickTags(forFilter: false),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 4. COLLAPSIBLE FILTERS
                    LedgrCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  Icon(Icons.filter_list_rounded, size: 18, color: filterCount > 0 ? p.accent : p.textSecondary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      filterCount > 0
                                          ? 'REFINE TRANSACTIONS ($filterCount active)'
                                          : 'REFINE TRANSACTIONS (optional)',
                                      style: microLabel(filterCount > 0 ? p.accent : p.textSecondary),
                                    ),
                                  ),
                                  Icon(
                                    _filtersExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                    color: p.textTertiary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_filtersExpanded) ...[
                            Divider(height: 1, color: p.border),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('DATE RANGE', style: microLabel(p.textTertiary, size: 8.6)),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _scopeChip(p, tint: p.accent, label: 'All Time', selected: _datePreset == _MigDatePreset.allTime, onTap: () => setState(() => _datePreset = _MigDatePreset.allTime)),
                                      _scopeChip(p, tint: p.accent, label: 'This Month', selected: _datePreset == _MigDatePreset.thisMonth, onTap: () => setState(() => _datePreset = _MigDatePreset.thisMonth)),
                                      _scopeChip(p, tint: p.accent, label: 'Last Month', selected: _datePreset == _MigDatePreset.lastMonth, onTap: () => setState(() => _datePreset = _MigDatePreset.lastMonth)),
                                      _scopeChip(p, tint: p.accent, label: 'This FY', selected: _datePreset == _MigDatePreset.thisFy, onTap: () => setState(() => _datePreset = _MigDatePreset.thisFy)),
                                      _scopeChip(p, tint: p.accent, label: 'Last FY', selected: _datePreset == _MigDatePreset.lastFy, onTap: () => setState(() => _datePreset = _MigDatePreset.lastFy)),
                                      _scopeChip(
                                        p,
                                        tint: p.accent,
                                        label: _datePreset == _MigDatePreset.custom && _customStart != null && _customEnd != null
                                            ? '${DateFormat('d MMM').format(_customStart!)} – ${DateFormat('d MMM').format(_customEnd!)}'
                                            : 'Custom',
                                        selected: _datePreset == _MigDatePreset.custom,
                                        onTap: _pickCustomDateRange,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text('ACCOUNTS', style: microLabel(p.textTertiary, size: 8.6)),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _scopeChip(p, tint: p.accent, label: 'All Accounts', selected: _accountIds.isEmpty, onTap: () => setState(() => _accountIds.clear())),
                                      for (final a in ctrl.accounts.where((x) => !x.isDisabled))
                                        _scopeChip(
                                          p,
                                          tint: p.accent,
                                          leading: AccountLogoBadge(account: a, size: 14, radius: 4),
                                          label: a.name,
                                          selected: _accountIds.contains(a.id),
                                          onTap: () => setState(() {
                                            if (!_accountIds.remove(a.id)) _accountIds.add(a.id);
                                          }),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _minAmtCtrl,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          onChanged: (_) => setState(() {}),
                                          style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                                          decoration: _compactInput(p, 'Min amount'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _maxAmtCtrl,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          onChanged: (_) => setState(() {}),
                                          style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                                          decoration: _compactInput(p, 'Max amount'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _queryCtrl,
                                    onChanged: (_) => setState(() {}),
                                    style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                                    decoration: _compactInput(p, 'Contains note, description, or tag...'),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      _scopeChip(
                                        p,
                                        tint: p.accent,
                                        label: 'Only untagged',
                                        selected: _onlyUntagged,
                                        onTap: () => setState(() {
                                          _onlyUntagged = !_onlyUntagged;
                                          if (_onlyUntagged) _filterTags.clear();
                                        }),
                                      ),
                                      ActionChip(
                                        label: Text(
                                          _filterTags.isEmpty
                                              ? 'Has tag...'
                                              : 'Tags: ${_filterTags.map((t) => '#$t').join(', ')}',
                                          style: TextStyle(color: p.textPrimary, fontSize: 11),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        backgroundColor: p.surfaceElevated,
                                        side: BorderSide(color: p.border),
                                        onPressed: () => _pickTags(forFilter: true),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 5. OPTIONS & CLEANUP
                    LedgrCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                            child: Text('OPTIONS & CLEANUP', style: microLabel(p.textSecondary)),
                          ),
                          _checkTile(p, 'Update matching quick templates (bookmarks)', _updateBookmarks, (v) => setState(() => _updateBookmarks = v)),
                          _checkTile(p, 'Update matching recurring / auto-log rules', _updateRecurring, (v) => setState(() => _updateRecurring = v)),
                          if (_type == TxnType.expense)
                            _checkTile(p, 'Move / merge matching budgets', _moveBudgets, (v) => setState(() => _moveBudgets = v)),
                          _checkTile(p, 'Copy subcategory icon(s) to destination', _copySubIcons, (v) => setState(() => _copySubIcons = v)),
                          if (_subScope == MigrationSubScope.specific)
                            _checkTile(p, 'Delete source subcategory if empty after move', _deleteEmptySrcSubs, (v) => setState(() => _deleteEmptySrcSubs = v)),
                          if (_srcCatId != null && _srcCatId != _dstCatId)
                            _checkTile(p, 'Delete source category if empty after move', _deleteEmptySrcCat, (v) => setState(() => _deleteEmptySrcCat = v)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 6. EXPANDABLE PREVIEW
                    if (preview.isNotEmpty)
                      LedgrCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => setState(() => _showPreviewList = !_showPreviewList),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                child: Row(
                                  children: [
                                    Icon(Icons.preview_rounded, size: 18, color: p.income),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'PREVIEW (${preview.length} matches · ${ctrl.fmt(totalAmt)})',
                                        style: microLabel(p.textSecondary),
                                      ),
                                    ),
                                    Icon(
                                      _showPreviewList ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                      color: p.textTertiary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showPreviewList) ...[
                              Divider(height: 1, color: p.border),
                              for (final ch in preview.take(15))
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              ch.tx.note.isNotEmpty ? ch.tx.note : (ch.oldSubcategory ?? srcCat?.name ?? 'Entry'),
                                              style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w700),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              '${DateFormat('d MMM yy').format(ch.tx.date)} · ${ch.oldSubcategory ?? srcCat?.name ?? ''} → ${dstCat?.name ?? ''}${ch.newSubcategory != null ? ' · ${ch.newSubcategory}' : ''}',
                                              style: TextStyle(color: p.textTertiary, fontSize: 10.3),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (ch.newTag != ch.oldTag)
                                              Text(
                                                'Tags: ${ch.newTag.isEmpty ? '(cleared)' : parseTags(ch.newTag).map((t) => '#$t').join(' ')}',
                                                style: TextStyle(color: p.accent, fontSize: 10, fontWeight: FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        ctrl.fmt(ch.tx.amount),
                                        style: numericStyle(color: tint, size: 12.2, weight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                              if (preview.length > 15)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    '+${preview.length - 15} more matching transactions',
                                    style: TextStyle(color: p.textTertiary, fontSize: 11),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // Pinned Bottom Action Bar
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border(top: BorderSide(color: p.border)),
                  ),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${preview.length} ${preview.length == 1 ? 'MATCH' : 'MATCHES'}',
                            style: microLabel(p.textTertiary, size: 8.6),
                          ),
                          Text(
                            ctrl.fmt(totalAmt),
                            style: numericStyle(color: p.textPrimary, size: 14.5, weight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canRun ? p.accent : p.surfaceElevated,
                            foregroundColor: canRun ? Colors.white : p.textTertiary,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          ),
                          onPressed: canRun ? () => _confirmAndRun(plan, preview) : null,
                          child: _migrating
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(
                                  preview.isEmpty
                                      ? 'No matching entries'
                                      : 'Migrate ${preview.length} ${preview.length == 1 ? 'Entry' : 'Entries'}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _categorySelectorRow(
    LedgrPalette p, {
    required Category? cat,
    required String placeholder,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: p.borderStrong),
        ),
        child: Row(
          children: [
            if (cat != null)
              CategoryBadge(iconName: cat.iconName, color: cat.color, size: 32, radius: 10)
            else
              Icon(Icons.category_outlined, color: p.textTertiary, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                cat?.name ?? placeholder,
                style: TextStyle(
                  color: cat != null ? p.textPrimary : p.textTertiary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _scopeChip(
    LedgrPalette p, {
    required Color tint,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    String? iconName,
    Color? iconColor,
    Widget? leading,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
        decoration: BoxDecoration(
          color: selected ? tint.withValues(alpha: 0.18) : p.surfaceElevated,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? tint : p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading,
              const SizedBox(width: 5),
            ] else if (iconName != null) ...[
              CategoryGlyph(iconName: iconName, color: iconColor ?? tint, size: 13),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? tint : p.textSecondary,
                fontSize: 11.2,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _compactInput(LedgrPalette p, String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: p.textTertiary, fontSize: 11.8),
        filled: true,
        fillColor: p.surfaceElevated,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
      );

  Widget _checkTile(LedgrPalette p, String label, bool value, ValueChanged<bool> onChanged) {
    return CheckboxListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: p.accent,
      title: Text(label, style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w600)),
      value: value,
      onChanged: (v) => onChanged(v ?? false),
    );
  }

  Widget _confirmRow(LedgrPalette p, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Text(k, style: TextStyle(color: p.textTertiary, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: Text(v, style: TextStyle(color: p.textPrimary, fontSize: 11.8, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
