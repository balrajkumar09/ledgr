import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/filter_sheet.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import '../widgets/tx_row.dart';
import 'add_tx_sheet.dart';
import 'more_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.ctrl,
    this.isEmbeddedTab = false,
  });
  final AppController ctrl;
  final bool isEmbeddedTab;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _queryCtrl = TextEditingController();
  final _queryFocus = FocusNode();
  int _lastSearchFocusTick = 0;
  TxFilter _filter = const TxFilter();

  @override
  void initState() {
    super.initState();
    _lastSearchFocusTick = widget.ctrl.searchFocusTick;
  }

  @override
  void dispose() {
    _queryFocus.dispose();
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFullFilters() async {
    final next = await showTxFilterSheet(
      context,
      ctrl: widget.ctrl,
      initial: _filter.copyWith(query: _queryCtrl.text.trim()),
      includeKeyword: false,
    );
    if (next != null) {
      setState(() => _filter = next.copyWith(query: _queryCtrl.text.trim()));
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
      initialDateRange: (_filter.customStart != null && _filter.customEnd != null)
          ? DateTimeRange(start: _filter.customStart!, end: _filter.customEnd!)
          : DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (picked != null) {
      setState(() => _filter = _filter.copyWith(
            period: FilterPeriodPreset.custom,
            customStart: picked.start,
            customEnd: picked.end,
          ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        if (widget.ctrl.searchFocusTick != _lastSearchFocusTick) {
          _lastSearchFocusTick = widget.ctrl.searchFocusTick;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _queryFocus.requestFocus();
          });
        }
        final effective = _filter.copyWith(query: _queryCtrl.text.trim());
        final list = widget.ctrl.applyFilter(effective);
        final totals = widget.ctrl.totalsFor(list);

        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            backgroundColor: glassOn ? Colors.transparent : p.bg,
            flexibleSpace: glassOn
                ? const LedgrGlassHeaderBar(
                    showBottomHairline: false,
                    useBackdrop: true,
                    child: SizedBox.expand(),
                  )
                : null,
            automaticallyImplyLeading: !widget.isEmbeddedTab,
            titleSpacing: widget.isEmbeddedTab ? 16 : 0,
            title: TextField(
              controller: _queryCtrl,
              focusNode: _queryFocus,
              autofocus: !widget.isEmbeddedTab,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: p.textPrimary, fontSize: 16),
              decoration: InputDecoration(
                hintText: 'Search notes, categories, amounts...',
                hintStyle: TextStyle(color: p.textTertiary),
                prefixIcon: widget.isEmbeddedTab
                    ? Icon(Icons.search_rounded, color: p.textTertiary, size: 20)
                    : null,
                prefixIconConstraints: widget.isEmbeddedTab
                    ? const BoxConstraints(minWidth: 32, minHeight: 24)
                    : null,
                border: InputBorder.none,
              ),
            ),
            actions: [
              if (_queryCtrl.text.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.close_rounded, color: p.textSecondary),
                  onPressed: () {
                    _queryCtrl.clear();
                    setState(() {});
                  },
                ),
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    tooltip: 'All filters',
                    icon: Icon(
                      Icons.tune_rounded,
                      color: !_filter.isEmpty ? p.accent : p.textPrimary,
                    ),
                    onPressed: _openFullFilters,
                  ),
                  if (_filter.activeCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                        child: Text(
                          '${_filter.activeCount}',
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: LedgrGlassIconBtn(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  iconColor: p.textSecondary,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => MoreScreen(ctrl: widget.ctrl)),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              // Quick Period Preset Strip (All, Week, Month, Year, Last 3 FYs, Custom)
              SizedBox(
                height: 40,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final preset in const [
                      FilterPeriodPreset.allTime,
                      FilterPeriodPreset.weekly,
                      FilterPeriodPreset.monthly,
                      FilterPeriodPreset.yearly,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(preset.label),
                          selected: _filter.period == preset,
                          selectedColor: p.accent.withValues(alpha: 0.2),
                          backgroundColor: p.surface,
                          side: BorderSide(color: _filter.period == preset ? p.accent : p.border),
                          labelStyle: TextStyle(color: _filter.period == preset ? p.accent : p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700),
                          onSelected: (_) => setState(() => _filter = _filter.copyWith(period: preset, clearFyYear: true)),
                        ),
                      ),
                    for (final fy in lastThreeFyStartYears())
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(financialYearLabelForYear(fy)),
                          selected: _filter.period == FilterPeriodPreset.financialYear && (_filter.fyStartYear ?? lastThreeFyStartYears().first) == fy,
                          selectedColor: p.accent.withValues(alpha: 0.2),
                          backgroundColor: p.surface,
                          side: BorderSide(color: (_filter.period == FilterPeriodPreset.financialYear && (_filter.fyStartYear ?? lastThreeFyStartYears().first) == fy) ? p.accent : p.border),
                          labelStyle: TextStyle(color: (_filter.period == FilterPeriodPreset.financialYear && (_filter.fyStartYear ?? lastThreeFyStartYears().first) == fy) ? p.accent : p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700),
                          onSelected: (_) => setState(() => _filter = _filter.copyWith(period: FilterPeriodPreset.financialYear, fyStartYear: fy)),
                        ),
                      ),
                    ChoiceChip(
                      label: Text(
                        _filter.period == FilterPeriodPreset.custom && _filter.customStart != null && _filter.customEnd != null
                            ? '${DateFormat('d MMM').format(_filter.customStart!)}–${DateFormat('d MMM').format(_filter.customEnd!)}'
                            : FilterPeriodPreset.custom.label,
                      ),
                      selected: _filter.period == FilterPeriodPreset.custom,
                      selectedColor: p.accent.withValues(alpha: 0.2),
                      backgroundColor: p.surface,
                      side: BorderSide(color: _filter.period == FilterPeriodPreset.custom ? p.accent : p.border),
                      labelStyle: TextStyle(color: _filter.period == FilterPeriodPreset.custom ? p.accent : p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700),
                      onSelected: (_) => _pickCustomRange(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Active parameter chips + Reset
              if (!_filter.isEmpty)
                SizedBox(
                  height: 36,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    children: [
                      ActionChip(
                        label: Text('Reset Filters', style: TextStyle(color: p.expense, fontSize: 11, fontWeight: FontWeight.w700)),
                        backgroundColor: p.expense.withValues(alpha: 0.12),
                        side: BorderSide(color: p.expense.withValues(alpha: 0.4)),
                        onPressed: () {
                          _queryCtrl.clear();
                          setState(() => _filter = const TxFilter());
                        },
                      ),
                      if (_filter.type != null) _pill(p, _filter.type!.name.toUpperCase()),
                      if (_filter.accountId != null) _pill(p, widget.ctrl.accountMap[_filter.accountId!]?.name ?? 'Account'),
                      if (_filter.categoryId != null) _pill(p, widget.ctrl.categoryMap[_filter.categoryId!]?.name ?? 'Category'),
                      if (_filter.subcategory != null) _pill(p, _filter.subcategory!),
                      if (_filter.minAmount != null || _filter.maxAmount != null)
                        _pill(p, 'Amt ${_filter.minAmount?.toStringAsFixed(0) ?? '-∞'}..${_filter.maxAmount?.toStringAsFixed(0) ?? '∞'}'),
                    ],
                  ),
                ),

              const SizedBox(height: 6),

              // Summary Strip
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LedgrCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  radius: 14,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${list.length} matches', style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                      Row(
                        children: [
                          Text('+${widget.ctrl.fmtCompact(totals.income)}', style: numericStyle(color: p.income, size: 12)),
                          const SizedBox(width: 10),
                          Text('-${widget.ctrl.fmtCompact(totals.expense)}', style: numericStyle(color: p.expense, size: 12)),
                          const SizedBox(width: 10),
                          Text(
                            widget.ctrl.fmtCompact(totals.total),
                            style: numericStyle(color: totals.total >= 0 ? p.textPrimary : p.expense, size: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: list.isEmpty
                    ? Center(child: Text('No matching entries.', style: TextStyle(color: p.textSecondary)))
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(0, 4, 0, widget.isEmbeddedTab ? 128 : 32),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => Divider(height: 1, indent: 70, endIndent: 16, color: p.border),
                        itemBuilder: (_, i) {
                          final tx = list[i];
                          return TxRow(
                            tx: tx,
                            account: widget.ctrl.accountMap[tx.accountId],
                            toAccount: tx.toAccountId != null ? widget.ctrl.accountMap[tx.toAccountId!] : null,
                            category: tx.categoryId != null ? widget.ctrl.categoryMap[tx.categoryId!] : null,
                            amountText: widget.ctrl.fmt(tx.amount),
                            showDate: true,
                            dateLabel: DateFormat('dd MMM yy').format(tx.date),
                            enableSwipeActions: widget.ctrl.swipeMode == SwipeMode.rowActions,
                            onTap: () => showAddTxSheet(context, ctrl: widget.ctrl, existing: tx),
                            onDelete: () => widget.ctrl.deleteTransaction(tx),
                            onDuplicate: () => copyTransactionWithPrompt(context, ctrl: widget.ctrl, source: tx),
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

  Widget _pill(LedgrPalette p, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Chip(
        label: Text(text, style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
        backgroundColor: p.accent.withValues(alpha: 0.14),
        side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
