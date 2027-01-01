import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/export_service.dart';
import '../services/formatters.dart';
import '../services/voice_transaction_parser.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/attachment_viewer.dart';
import '../widgets/brand_logos.dart';
import '../widgets/calc_keypad.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/copy_date_dialog.dart';
import '../widgets/entity_pickers.dart';
import '../widgets/motion.dart';
import '../widgets/tag_picker_sheet.dart';

enum _EntryMode { income, expense, transfer, note }

Future<VoiceTxDraft?> showAddTxSheet(
  BuildContext context, {
  required AppController ctrl,
  Txn? existing,
  Txn? prefillTemplate,
  VoiceTxDraft? voiceDraft,
  TxnType initialType = TxnType.expense,
  String? preselectedAccountId,
  String? preselectedToAccountId,
  DateTime? initialDate,
  double? initialAmount,
  bool startInNoteMode = false,
}) {
  return showModalBottomSheet<VoiceTxDraft?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AddTxSheet(
      ctrl: ctrl,
      existing: existing,
      prefillTemplate: prefillTemplate,
      voiceDraft: voiceDraft,
      initialType: initialType,
      preselectedAccountId: preselectedAccountId,
      preselectedToAccountId: preselectedToAccountId,
      initialDate: initialDate,
      initialAmount: initialAmount,
      startInNoteMode: startInNoteMode,
    ),
  );
}

class AddTxSheet extends StatefulWidget {
  const AddTxSheet({
    super.key,
    required this.ctrl,
    this.existing,
    this.prefillTemplate,
    this.voiceDraft,
    this.initialType = TxnType.expense,
    this.preselectedAccountId,
    this.preselectedToAccountId,
    this.initialDate,
    this.initialAmount,
    this.startInNoteMode = false,
  });

  final AppController ctrl;
  final Txn? existing;
  final Txn? prefillTemplate;
  /// When provided, the sheet acts in `voiceReviewDraft` edit mode: saving validates
  /// fields and pops the updated [VoiceTxDraft] back to the Review UI without writing to DB.
  final VoiceTxDraft? voiceDraft;
  final TxnType initialType;
  final String? preselectedAccountId;
  final String? preselectedToAccountId;
  final DateTime? initialDate;
  final double? initialAmount;
  final bool startInNoteMode;

  @override
  State<AddTxSheet> createState() => _AddTxSheetState();
}

class _AddTxSheetState extends State<AddTxSheet> {
  late _EntryMode _mode;
  late String _expr;
  late DateTime _date;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String? _subcategory;
  String? _receiptPath;
  bool _showKeypad = true;
  bool _replaceOnNextDigit = false;
  bool _showFeeField = false;
  bool _saveAsBookmark = false;
  bool _isStarred = false;
  bool _notePinned = false;
  RecurringFrequency? _repeatFreq;
  List<int> _repeatMonthDays = [];
  List<String> _tags = [];
  late String _txCurrency;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _noteTitleCtrl;
  late final TextEditingController _noteBodyCtrl;
  late final TextEditingController _feeCtrl;
  final FocusNode _noteFocus = FocusNode();
  final FocusNode _descFocus = FocusNode();
  final LayerLink _noteLayerLink = LayerLink();
  final GlobalKey _copyBtnKey = GlobalKey();
  OverlayEntry? _noteOverlay;
  List<String> _noteSuggestions = const [];

  TxnType get _type => switch (_mode) {
        _EntryMode.income => TxnType.income,
        _EntryMode.transfer => TxnType.transfer,
        _ => TxnType.expense,
      };

  bool get _isForeignCurrency => _txCurrency != widget.ctrl.primaryCurrency;

  double get _currencyRate => widget.ctrl.rateToPrimaryFor(_txCurrency);

  @override
  void initState() {
    super.initState();
    final vd = widget.voiceDraft;
    final seed = widget.existing ?? widget.prefillTemplate;
    final useRemembered = seed == null &&
        vd == null &&
        widget.preselectedAccountId == null &&
        widget.preselectedToAccountId == null &&
        !widget.startInNoteMode &&
        widget.initialType == TxnType.expense;

    if (vd != null) {
      _mode = switch (vd.type) {
        TxnType.income => _EntryMode.income,
        TxnType.expense => _EntryMode.expense,
        TxnType.transfer => _EntryMode.transfer,
      };
    } else if (widget.startInNoteMode && seed == null) {
      _mode = _EntryMode.note;
    } else {
      final t = seed?.type ?? (useRemembered ? widget.ctrl.lastTxType : widget.initialType);
      _mode = switch (t) {
        TxnType.income => _EntryMode.income,
        TxnType.expense => _EntryMode.expense,
        TxnType.transfer => _EntryMode.transfer,
      };
    }

    _txCurrency = seed?.currency ?? widget.ctrl.primaryCurrency;
    if (vd != null) {
      if (vd.amount != null && vd.amount != 0) {
        final a = vd.amount!;
        _expr = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);
      } else {
        _expr = '';
      }
    } else if (seed != null) {
      final raw = seed.originalAmount ?? seed.amount;
      final whole = raw == raw.roundToDouble();
      _expr = whole ? raw.toStringAsFixed(0) : raw.toStringAsFixed(2);
    } else if (widget.initialAmount != null && widget.initialAmount != 0) {
      final a = widget.initialAmount!;
      _expr = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);
    } else {
      _expr = '';
    }
    _date = vd?.date ?? seed?.date ?? widget.initialDate ?? DateTime.now();
    final accPool = widget.ctrl.activeAccounts.isNotEmpty ? widget.ctrl.activeAccounts : widget.ctrl.accounts;

    // Auto-select default bill-payment account when paying a credit card!
    String? cardDefaultPay;
    if (vd == null && seed == null && widget.preselectedToAccountId != null && widget.preselectedAccountId == null) {
      final dstCard = widget.ctrl.accountMap[widget.preselectedToAccountId!];
      if (dstCard?.defaultPayAccountId != null &&
          widget.ctrl.accountMap.containsKey(dstCard!.defaultPayAccountId!)) {
        cardDefaultPay = dstCard.defaultPayAccountId;
      }
    }

    final rememberedAcc = (useRemembered &&
            widget.ctrl.lastTxAccountId != null &&
            accPool.any((a) => a.id == widget.ctrl.lastTxAccountId))
        ? widget.ctrl.lastTxAccountId
        : null;

    if (vd != null) {
      _accountId = vd.accountId;
      _toAccountId = vd.toAccountId;
      _categoryId = vd.categoryId;
      _subcategory = vd.subcategory;
    } else {
      _accountId = seed?.accountId ??
          widget.preselectedAccountId ??
          cardDefaultPay ??
          rememberedAcc ??
          (accPool.isNotEmpty ? accPool.first.id : null);
      if (seed == null && _accountId != null) {
        final accCurr = widget.ctrl.accountMap[_accountId!]?.currency;
        if (accCurr != null && widget.ctrl.availableCurrencies.any((c) => c.code == accCurr)) {
          _txCurrency = accCurr;
        }
      }
      _toAccountId = seed?.toAccountId ??
          widget.preselectedToAccountId ??
          (accPool.length > 1
              ? accPool.firstWhere((a) => a.id != _accountId, orElse: () => accPool.first).id
              : null);

      _categoryId = seed?.categoryId;
      _subcategory = seed?.subcategory;
      if (_categoryId == null && useRemembered && _mode != _EntryMode.transfer && _mode != _EntryMode.note) {
        final cats = widget.ctrl.categoriesFor(_type);
        if (widget.ctrl.lastTxCategoryId != null && cats.any((c) => c.id == widget.ctrl.lastTxCategoryId)) {
          _categoryId = widget.ctrl.lastTxCategoryId;
          _subcategory = widget.ctrl.lastTxSubcategory;
        }
      }
    }
    _receiptPath = vd?.receiptPath ?? widget.existing?.receiptPath;
    _isStarred = seed?.isStarred ?? false;
    _tags = List<String>.from(parseTags(seed?.tag ?? ''));
    _noteCtrl = TextEditingController(text: vd?.note ?? seed?.note ?? '');
    _descCtrl = TextEditingController(text: seed?.description ?? '');
    _noteTitleCtrl = TextEditingController();
    _noteBodyCtrl = TextEditingController();
    _feeCtrl = TextEditingController(
      text: (seed != null && seed.fee != 0) ? seed.fee.toStringAsFixed(seed.fee == seed.fee.roundToDouble() ? 0 : 2) : '',
    );
    _showFeeField = seed != null && seed.fee != 0;

    if (vd == null && _mode != _EntryMode.transfer && _mode != _EntryMode.note && _categoryId == null) {
      final cats = widget.ctrl.categoriesFor(_type);
      if (cats.isNotEmpty) _categoryId = cats.first.id;
    }

    // Start pre-populated amounts in "selected / overwrite" mode (like a text editor):
    // typing a digit replaces the value instead of appending, while operators keep it.
    if ((widget.existing != null || widget.voiceDraft != null || widget.prefillTemplate != null) &&
        _expr.isNotEmpty) {
      _replaceOnNextDigit = true;
    }
  }

  void _removeNoteOverlay() {
    _noteOverlay?.remove();
    _noteOverlay = null;
  }

  void _updateNoteOverlay(List<String> suggestions) {
    _noteSuggestions = suggestions;
    if (suggestions.isEmpty || !mounted) {
      _removeNoteOverlay();
      return;
    }
    if (_noteOverlay != null) {
      _noteOverlay!.markNeedsBuild();
      return;
    }
    _noteOverlay = OverlayEntry(
      builder: (overlayCtx) {
        final p = context.p;
        final maxW = (MediaQuery.of(context).size.width - 76).clamp(200.0, 340.0);
        return Stack(
          children: [
            // Dismiss layer when tapping outside
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  _removeNoteOverlay();
                  if (mounted) setState(() => _noteSuggestions = const []);
                },
              ),
            ),
            CompositedTransformFollower(
              link: _noteLayerLink,
              showWhenUnlinked: false,
              offset: const Offset(0, -8),
              targetAnchor: Alignment.topLeft,
              followerAnchor: Alignment.bottomLeft,
              child: Material(
                elevation: 10,
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: maxW,
                  constraints: const BoxConstraints(maxHeight: 230),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _modeColor.withValues(alpha: 0.45)),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: _noteSuggestions.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                    itemBuilder: (_, i) {
                      final s = _noteSuggestions[i];
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _noteCtrl.text = s;
                          _noteCtrl.selection = TextSelection.fromPosition(TextPosition(offset: s.length));
                          _removeNoteOverlay();
                          if (mounted) setState(() => _noteSuggestions = const []);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          child: Row(
                            children: [
                              Icon(Icons.history_rounded, size: 14, color: p.textTertiary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s,
                                  style: TextStyle(color: p.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(Icons.north_west_rounded, size: 13, color: p.textTertiary),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_noteOverlay!);
  }

  @override
  void dispose() {
    _removeNoteOverlay();
    _noteCtrl.dispose();
    _descCtrl.dispose();
    _noteTitleCtrl.dispose();
    _noteBodyCtrl.dispose();
    _feeCtrl.dispose();
    _noteFocus.dispose();
    _descFocus.dispose();
    super.dispose();
  }

  Color get _modeColor {
    final p = context.p;
    return switch (_mode) {
      _EntryMode.income => p.income,
      _EntryMode.expense => p.expense,
      _EntryMode.transfer => p.transfer,
      _EntryMode.note => p.warning,
    };
  }

  bool get _hasOperator =>
      _expr.contains('+') ||
      _expr.contains('×') ||
      _expr.contains('÷') ||
      (_expr.length > 1 && _expr.substring(1).contains('-'));

  void _onKey(String k) {
    setState(() {
      const ops = ['+', '-', '×', '÷'];
      if (_replaceOnNextDigit) {
        _replaceOnNextDigit = false;
        if (!ops.contains(k)) {
          if (k == '.') {
            _expr = '0.';
          } else if (k == '00') {
            _expr = '0';
          } else {
            _expr = k;
          }
          return;
        }
      }
      if (ops.contains(k)) {
        if (_expr.isEmpty) {
          if (k == '-') _expr = '-';
          return;
        }
        if (_expr == '-') return;
        if (ops.contains(_expr[_expr.length - 1])) {
          _expr = _expr.substring(0, _expr.length - 1) + k;
          return;
        }
      }
      if (k == '.') {
        final parts = _expr.split(RegExp(r'[+\-×÷]'));
        if (parts.isNotEmpty && parts.last.contains('.')) return;
        if (_expr.isEmpty || _expr == '-' || ops.contains(_expr[_expr.length - 1])) {
          _expr += '0.';
          return;
        }
      }
      if (k == '00' && (_expr.isEmpty || _expr == '-')) return;
      if (_expr.length >= 24) return;
      _expr += k;
    });
  }

  void _onToggleNegative() {
    setState(() {
      _replaceOnNextDigit = false;
      _expr = _expr.startsWith('-') ? _expr.substring(1) : '-$_expr';
    });
  }

  void _onBackspace() {
    if (_expr.isEmpty) return;
    setState(() {
      if (_replaceOnNextDigit) {
        _replaceOnNextDigit = false;
        _expr = '';
      } else {
        _expr = _expr.substring(0, _expr.length - 1);
      }
    });
  }

  void _evaluate() {
    final val = evaluateExpression(_expr);
    if (val == null || !val.isFinite) return;
    setState(() {
      _replaceOnNextDigit = false;
      _expr = (val - val.roundToDouble()).abs() < 0.005
          ? val.round().toString()
          : val.toStringAsFixed(2);
    });
  }

  void _changeMode(_EntryMode next) {
    if (next == _mode) return;
    _removeNoteOverlay();
    setState(() {
      _mode = next;
      _noteSuggestions = const [];
      if (next == _EntryMode.income || next == _EntryMode.expense) {
        final cats = widget.ctrl.categoriesFor(_type);
        if (!cats.any((c) => c.id == _categoryId)) {
          _categoryId = cats.isNotEmpty ? cats.first.id : null;
          _subcategory = null;
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
    );
    if (d == null) return;
    setState(() {
      _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute);
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (t == null) return;
    setState(() {
      _date = DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);
    });
  }

  Future<void> _attachReceipt() async {
    widget.ctrl.suppressNextAutoLock = true;
    final path = await ExportService.pickAndStoreReceipt();
    if (path != null && mounted) setState(() => _receiptPath = path);
  }

  Future<void> _openBookmarks() async {
    _removeNoteOverlay();
    final bm = await showBookmarkPickerSheet(context, ctrl: widget.ctrl);
    if (bm == null || !mounted) return;
    setState(() {
      _mode = switch (bm.type) {
        TxnType.income => _EntryMode.income,
        TxnType.expense => _EntryMode.expense,
        TxnType.transfer => _EntryMode.transfer,
      };
      _expr = bm.amount == bm.amount.roundToDouble()
          ? bm.amount.toStringAsFixed(0)
          : bm.amount.toStringAsFixed(2);
      _txCurrency = widget.ctrl.primaryCurrency;
      _accountId = bm.accountId;
      _toAccountId = bm.toAccountId;
      _categoryId = bm.categoryId;
      _subcategory = bm.subcategory;
      _noteCtrl.text = bm.note.isEmpty ? bm.label : bm.note;
      _noteSuggestions = const [];
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _pickTxCurrency() async {
    _removeNoteOverlay();
    final p = context.p;
    final options = widget.ctrl.availableCurrencies;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SELECT CURRENCY / UNIT', style: microLabel(p.textSecondary)),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final o = options[i];
                    final active = o.code == _txCurrency;
                    final primarySym = widget.ctrl.symbolForCurrency(widget.ctrl.primaryCurrency);
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: active ? p.accent : p.border),
                      ),
                      tileColor: active ? p.accent.withValues(alpha: 0.14) : p.surfaceElevated,
                      leading: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (active ? p.accent : p.textSecondary).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(o.symbol, style: TextStyle(color: active ? p.accent : p.textPrimary, fontWeight: FontWeight.w800, fontSize: 13)),
                      ),
                      title: Text('${o.code} · ${o.name}', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                      subtitle: Text(
                        o.isCustom
                            ? '1 ${o.code} = $primarySym${o.rateToPrimary.toStringAsFixed(4)}'
                            : 'Primary currency (1:1)',
                        style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                      ),
                      trailing: active ? Icon(Icons.check_circle_rounded, color: p.accent, size: 20) : null,
                      onTap: () => Navigator.pop(ctx, o.code),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() => _txCurrency = picked);
    }
  }

  Future<void> _saveNote() async {
    _removeNoteOverlay();
    final title = _noteTitleCtrl.text.trim();
    final body = _noteBodyCtrl.text.trim();
    if (title.isEmpty && body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write a title or note body first')),
      );
      return;
    }
    await widget.ctrl.saveQuickNote(QuickNote(
      id: generateId('note'),
      title: title.isEmpty ? 'Note' : title,
      body: body,
      createdAt: _date,
      isPinned: _notePinned,
    ));
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Note saved for ${DateFormat('dd MMM').format(_date)}')),
    );
  }

  Future<void> _save({bool keepOpen = false}) async {
    _removeNoteOverlay();
    final val = evaluateExpression(_expr);
    if (val == null || !val.isFinite || val == 0) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a non-zero amount (negatives allowed)')),
      );
      return;
    }
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select an account')));
      return;
    }
    if (_mode == _EntryMode.transfer && (_toAccountId == null || _toAccountId == _accountId)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a different destination account')));
      return;
    }

    final isForeign = _isForeignCurrency;
    final rate = isForeign ? _currencyRate : 1.0;
    final primaryAmount = val * rate;
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;

    // In voice review draft edit mode, return the resolved draft straight back to the Review UI
    // without writing to the database or discarding sibling draft cards.
    if (widget.voiceDraft != null) {
      final vd = widget.voiceDraft!;
      final cleanNote = _noteCtrl.text.trim();
      final updated = vd.copyWith(
        amount: primaryAmount,
        type: _type,
        accountId: _accountId,
        toAccountId: _mode == _EntryMode.transfer ? _toAccountId : null,
        clearToAccountId: _mode != _EntryMode.transfer,
        categoryId: _mode == _EntryMode.transfer ? null : _categoryId,
        clearCategoryId: _mode == _EntryMode.transfer,
        subcategory: _mode == _EntryMode.transfer ? null : _subcategory,
        clearSubcategory: _mode == _EntryMode.transfer,
        note: cleanNote,
        date: _date,
        receiptPath: _receiptPath,
        clearReceiptPath: _receiptPath == null,
        detectedFields: VoiceDetectedFields(
          amount: true,
          type: true,
          account: _accountId != null,
          toAccount: _mode == _EntryMode.transfer && _toAccountId != null,
          category: _mode != _EntryMode.transfer && _categoryId != null,
          note: cleanNote.isNotEmpty,
          date: true,
        ),
      );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      Navigator.of(context).pop(updated);
      return;
    }

    final tx = Txn(
      id: widget.existing?.id ?? generateId('tx'),
      type: _type,
      amount: primaryAmount,
      currency: isForeign ? _txCurrency : null,
      originalAmount: isForeign ? val : null,
      accountId: _accountId!,
      toAccountId: _mode == _EntryMode.transfer ? _toAccountId : null,
      fee: _mode == _EntryMode.transfer ? fee : 0,
      categoryId: _mode == _EntryMode.transfer ? null : _categoryId,
      subcategory: _mode == _EntryMode.transfer ? null : _subcategory,
      date: _date,
      note: _noteCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      tag: joinTags(_tags),
      receiptPath: _receiptPath,
      isRecurringInstance: widget.existing?.isRecurringInstance ?? false,
      recurringRuleId: widget.existing?.recurringRuleId,
      isStarred: _isStarred,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    if (widget.existing != null) {
      await widget.ctrl.updateTransaction(widget.existing!, tx);
    } else {
      await widget.ctrl.addTransaction(tx);
      await widget.ctrl.recordLastTxDefaults(
        type: _type,
        accountId: _accountId!,
        categoryId: _mode == _EntryMode.transfer ? null : _categoryId,
        subcategory: _mode == _EntryMode.transfer ? null : _subcategory,
      );
    }

    if (_saveAsBookmark && widget.existing == null) {
      final cat = _categoryId != null ? widget.ctrl.categoryMap[_categoryId!] : null;
      await widget.ctrl.saveBookmark(Bookmark(
        id: generateId('bm'),
        label: _noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : (_subcategory ?? cat?.name ?? 'Quick'),
        type: _type,
        amount: primaryAmount,
        accountId: _accountId!,
        toAccountId: _mode == _EntryMode.transfer ? _toAccountId : null,
        categoryId: _mode == _EntryMode.transfer ? null : _categoryId,
        subcategory: _mode == _EntryMode.transfer ? null : _subcategory,
        note: _noteCtrl.text.trim(),
      ));
    }

    if (_repeatFreq != null && widget.existing == null) {
      final cat = _categoryId != null ? widget.ctrl.categoryMap[_categoryId!] : null;
      final sortedDays = _repeatFreq == RecurringFrequency.customDays
          ? (List<int>.from(_repeatMonthDays)..sort())
          : const <int>[];
      await widget.ctrl.saveRecurringRule(RecurringRule(
        id: generateId('rec'),
        title: _noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : (_subcategory ?? cat?.name ?? 'Recurring'),
        type: _type,
        amount: primaryAmount,
        accountId: _accountId!,
        toAccountId: _mode == _EntryMode.transfer ? _toAccountId : null,
        fee: _mode == _EntryMode.transfer ? fee : 0,
        categoryId: _mode == _EntryMode.transfer ? null : _categoryId,
        subcategory: _mode == _EntryMode.transfer ? null : _subcategory,
        note: _noteCtrl.text.trim(),
        frequency: _repeatFreq!,
        monthDays: sortedDays,
        nextDueDate: nextRecurringDate(_date, _repeatFreq!, monthDays: sortedDays),
      ));
    }

    HapticFeedback.mediumImpact();
    if (!mounted) return;
    if (keepOpen) {
      setState(() {
        _expr = '';
        _txCurrency = widget.ctrl.primaryCurrency;
        _noteCtrl.clear();
        _descCtrl.clear();
        _feeCtrl.clear();
        _showFeeField = false;
        _noteSuggestions = const [];
        _receiptPath = null;
        _saveAsBookmark = false;
        _isStarred = false;
        _tags = [];
        _repeatFreq = null;
        _repeatMonthDays = [];
        _showKeypad = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved · Ready for next entry')));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<List<int>?> _pickRepeatMonthDays(LedgrPalette p) {
    final draft = List<int>.from(_repeatMonthDays.isEmpty ? [_date.day.clamp(1, 31)] : _repeatMonthDays);
    return showModalBottomSheet<List<int>>(
      context: context,
      backgroundColor: p.surface,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('REPEAT ON DAYS OF MONTH (1–31)', style: microLabel(p.accent, size: 9.5)),
                    const Spacer(),
                    Text(
                      draft.isEmpty ? 'None' : (List<int>.from(draft)..sort()).join(', '),
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Days 29–31 automatically log on the last day of shorter months (e.g. Feb 28/29, Apr 30).',
                  style: TextStyle(color: p.textTertiary, fontSize: 11),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(31, (idx) {
                    final day = idx + 1;
                    final sel = draft.contains(day);
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setM(() {
                          if (sel) {
                            draft.remove(day);
                          } else {
                            draft.add(day);
                            draft.sort();
                          }
                        });
                      },
                      child: Container(
                        width: 40,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: sel ? p.accent : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: sel ? p.accent : p.border),
                        ),
                        child: Text(
                          '$day',
                          style: numericStyle(
                            color: sel ? Colors.white : p.textSecondary,
                            size: 12.5,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: draft.isEmpty ? null : () => Navigator.pop(ctx, List<int>.from(draft)..sort()),
                    child: const Text('Apply Days', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateStrip(LedgrPalette p, {bool includeRepeatAndReceipt = true}) {
    final now = DateTime.now();
    final yday = now.subtract(const Duration(days: 1));
    final feeVal = double.tryParse(_feeCtrl.text.trim()) ?? 0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FormChip(icon: Icons.calendar_today_rounded, label: DateFormat('dd MMM yyyy').format(_date), onTap: _pickDate),
          const SizedBox(width: 6),
          _MiniTag(
            label: 'Today',
            active: isSameDay(_date, now),
            onTap: () => setState(() => _date = DateTime(now.year, now.month, now.day, _date.hour, _date.minute)),
          ),
          const SizedBox(width: 5),
          _MiniTag(
            label: 'Yesterday',
            active: isSameDay(_date, yday),
            onTap: () => setState(() => _date = DateTime(yday.year, yday.month, yday.day, _date.hour, _date.minute)),
          ),
          if (includeRepeatAndReceipt) ...[
            if (_mode == _EntryMode.transfer) ...[
              const SizedBox(width: 6),
              _FormChip(
                icon: Icons.percent_rounded,
                label: feeVal != 0 ? 'Fee: ${widget.ctrl.fmtCompact(feeVal, allowHide: false)}' : 'Fee',
                highlight: _showFeeField || feeVal != 0,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _showFeeField = !_showFeeField;
                    if (_showFeeField) _showKeypad = false;
                  });
                },
              ),
            ],
            const SizedBox(width: 6),
            _FormChip(icon: Icons.schedule_rounded, label: DateFormat('hh:mm a').format(_date), onTap: _pickTime),
            if (widget.existing == null) ...[
              const SizedBox(width: 6),
              _FormChip(
                icon: Icons.repeat_rounded,
                label: _repeatFreq == null
                    ? 'Repeat'
                    : (_repeatFreq == RecurringFrequency.customDays && _repeatMonthDays.isNotEmpty
                        ? 'Days: ${(List<int>.from(_repeatMonthDays)..sort()).join(",")}'
                        : _repeatFreq!.label),
                highlight: _repeatFreq != null,
                onTap: () async {
                  _removeNoteOverlay();
                  final picked = await showModalBottomSheet<RecurringFrequency?>(
                    context: context,
                    backgroundColor: p.surface,
                    builder: (_) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            title: Text('No repeat', style: TextStyle(color: p.textPrimary)),
                            onTap: () => Navigator.pop(context, null),
                          ),
                          ...RecurringFrequency.values.map((f) => ListTile(
                                leading: Icon(Icons.repeat_rounded, color: p.accent),
                                title: Text(f.label, style: TextStyle(color: p.textPrimary)),
                                trailing: _repeatFreq == f ? Icon(Icons.check_rounded, color: p.accent) : null,
                                onTap: () => Navigator.pop(context, f),
                              )),
                        ],
                      ),
                    ),
                  );
                  if (picked == RecurringFrequency.customDays && mounted) {
                    final days = await _pickRepeatMonthDays(p);
                    if (days != null && days.isNotEmpty) {
                      setState(() {
                        _repeatFreq = picked;
                        _repeatMonthDays = days;
                      });
                    }
                  } else {
                    setState(() {
                      _repeatFreq = picked;
                      if (picked != RecurringFrequency.customDays) _repeatMonthDays = [];
                    });
                  }
                },
              ),
            ],
            const SizedBox(width: 6),
            _FormChip(
              icon: _receiptPath != null ? Icons.check_circle_rounded : Icons.attach_file_rounded,
              label: _receiptPath != null ? 'Receipt' : 'Attach',
              highlight: _receiptPath != null,
              onTap: _attachReceipt,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final eval = evaluateExpression(_expr) ?? 0;
    final accMap = widget.ctrl.accountMap;
    final catMap = widget.ctrl.categoryMap;
    final srcAcc = _accountId != null ? accMap[_accountId!] : null;
    final dstAcc = _toAccountId != null ? accMap[_toAccountId!] : null;
    final cat = _categoryId != null ? catMap[_categoryId!] : null;
    final isNoteMode = _mode == _EntryMode.note;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    final activeSym = widget.ctrl.symbolForCurrency(_txCurrency);
    final convertedPrimary = eval * _currencyRate;

    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final isEditorialDarkHdr = p.isMono && !p.isDark;
        final hdrFg = isEditorialDarkHdr ? Colors.white : p.textPrimary;
        final hdrFgMuted = isEditorialDarkHdr ? Colors.white.withValues(alpha: 0.72) : p.textTertiary;

        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.94),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(p.isSharpMono ? 8 : 28)),
            border: Border(top: BorderSide(color: p.borderStrong)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(p.isSharpMono ? 8 : 28)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Theme-aware header stage: Classic flat, Atelier radial mode glow, Mono full-bleed tint
                Container(
                  decoration: p.isClassic
                      ? null
                      : BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: p.isMono
                                ? [
                                    p.entryHeaderStart ?? p.heroStart,
                                    p.entryHeaderEnd ?? p.surface,
                                  ]
                                : [
                                    _modeColor.withValues(alpha: p.isDark ? 0.24 : 0.16),
                                    p.surface,
                                  ],
                          ),
                          border: p.isMono
                              ? Border(bottom: BorderSide(color: p.borderStrong, width: 0.8))
                              : null,
                        ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isEditorialDarkHdr ? Colors.white.withValues(alpha: 0.36) : p.borderStrong,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),

                      // Top Quick Toolbar moved ABOVE amount (saves vertical space for one-hand reachability)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 10, 0),
                        child: Row(
                          children: [
                            Text(
                              isNoteMode
                                  ? 'ADD NOTE FOR DATE'
                                  : (widget.voiceDraft != null
                                      ? 'VOICE DRAFT'
                                      : (widget.existing != null
                                          ? 'EDIT'
                                          : (widget.prefillTemplate != null ? 'COPY' : 'NEW'))),
                              style: microLabel(hdrFgMuted, size: 9.5, fontFamily: p.monoFont),
                            ),
                            const Spacer(),
                            if (!isNoteMode) ...[
                              _toolIconBtn(
                                p: p,
                                icon: Icons.collections_bookmark_rounded,
                                tooltip: 'Find bookmarked templates',
                                color: isEditorialDarkHdr ? Colors.white : p.accent,
                                onTap: _openBookmarks,
                              ),
                              _toolIconBtn(
                                p: p,
                                icon: _isStarred ? Icons.star_rounded : Icons.star_border_rounded,
                                tooltip: _isStarred ? 'Starred (saved)' : 'Star this transaction',
                                color: _isStarred
                                    ? (isEditorialDarkHdr ? const Color(0xFFFDE68A) : p.warning)
                                    : (isEditorialDarkHdr ? Colors.white70 : p.textSecondary),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  setState(() => _isStarred = !_isStarred);
                                },
                              ),
                              if (widget.existing == null)
                                _toolIconBtn(
                                  p: p,
                                  icon: _saveAsBookmark ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                                  tooltip: _saveAsBookmark ? 'Will save as template' : 'Save as quick template',
                                  color: _saveAsBookmark
                                      ? (isEditorialDarkHdr ? const Color(0xFF6EE7B7) : p.income)
                                      : (isEditorialDarkHdr ? Colors.white70 : p.textSecondary),
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    setState(() => _saveAsBookmark = !_saveAsBookmark);
                                  },
                                ),
                            ] else
                              _toolIconBtn(
                                p: p,
                                icon: _notePinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                tooltip: 'Pin note',
                                color: _notePinned ? p.warning : (isEditorialDarkHdr ? Colors.white70 : p.textSecondary),
                                onTap: () => setState(() => _notePinned = !_notePinned),
                              ),
                            _toolIconBtn(
                              p: p,
                              icon: Icons.close_rounded,
                              tooltip: 'Close',
                              color: isEditorialDarkHdr ? Colors.white70 : p.textSecondary,
                              onTap: () {
                                _removeNoteOverlay();
                                Navigator.pop(context);
                              },
                            ),
                          ],
                        ),
                      ),

                      if (!isNoteMode)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _removeNoteOverlay();
                            FocusScope.of(context).unfocus();
                            setState(() => _showKeypad = true);
                          },
                          child: Container(
                            width: double.infinity,
                            color: Colors.transparent,
                            padding: EdgeInsets.fromLTRB(18, p.isClassic ? 2 : 6, 18, p.isClassic ? 4 : 10),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    // Compact currency / reward-points selector pill
                                    BouncyTap(
                                      onTap: _pickTxCurrency,
                                      scaleFactor: 0.94,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        margin: const EdgeInsets.only(right: 6),
                                        decoration: BoxDecoration(
                                          color: isEditorialDarkHdr
                                              ? Colors.white.withValues(alpha: 0.16)
                                              : (_isForeignCurrency
                                                  ? p.warning.withValues(alpha: 0.16)
                                                  : p.surfaceElevated),
                                          borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 10),
                                          border: Border.all(
                                            color: isEditorialDarkHdr
                                                ? Colors.white.withValues(alpha: 0.30)
                                                : (_isForeignCurrency ? p.warning.withValues(alpha: 0.5) : p.border),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              activeSym,
                                              style: numericStyle(
                                                fontFamily: p.displayFont,
                                                color: isEditorialDarkHdr
                                                    ? Colors.white
                                                    : (_isForeignCurrency ? p.warning : _modeColor),
                                                size: 16,
                                                weight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              size: 14,
                                              color: isEditorialDarkHdr
                                                  ? Colors.white70
                                                  : (_isForeignCurrency ? p.warning : p.textTertiary),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 140),
                                          padding: _replaceOnNextDigit && _expr.isNotEmpty
                                              ? const EdgeInsets.symmetric(horizontal: 6, vertical: 1)
                                              : EdgeInsets.zero,
                                          decoration: _replaceOnNextDigit && _expr.isNotEmpty
                                              ? BoxDecoration(
                                                  color: (isEditorialDarkHdr ? Colors.white : _modeColor)
                                                      .withValues(alpha: p.isDark ? 0.24 : 0.16),
                                                  borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 10),
                                                )
                                              : null,
                                          child: Text(
                                            _expr.isEmpty ? '0' : _expr,
                                            style: numericStyle(
                                              fontFamily: p.displayFont,
                                              color: _expr.isEmpty
                                                  ? hdrFgMuted
                                                  : (eval < 0
                                                      ? (isEditorialDarkHdr ? const Color(0xFFFDE68A) : p.warning)
                                                      : hdrFg),
                                              size: p.isClassic ? 36 : 42,
                                              weight: FontWeight.w800,
                                              letterSpacing: -1.4,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                          ],
                        ),
                        if (_isForeignCurrency && eval != 0)
                          Text(
                            '≈ ${widget.ctrl.fmt(convertedPrimary, allowHide: false)}  (1 $_txCurrency = ${widget.ctrl.symbolForCurrency(widget.ctrl.primaryCurrency)}${_currencyRate.toStringAsFixed(4)})',
                            style: numericStyle(color: p.warning, size: 11.5, weight: FontWeight.w700),
                          )
                        else if (_hasOperator)
                          Text('= ${widget.ctrl.fmt(eval, allowHide: false)}', style: numericStyle(color: _modeColor, size: 13.5, weight: FontWeight.w700))
                        else if (eval < 0)
                          Text('Negative entry (refund / adjustment)', style: TextStyle(color: p.warning, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                    ],
                  ),
                ),

              // Main Form Area
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(14, isNoteMode ? 8 : 2, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Mode Toggle Pill: Income | Expense | Transfer | Note
                      SlidingSegmentedPill<_EntryMode>(
                        values: (widget.existing != null || widget.voiceDraft != null)
                            ? const [_EntryMode.income, _EntryMode.expense, _EntryMode.transfer]
                            : const [_EntryMode.income, _EntryMode.expense, _EntryMode.transfer, _EntryMode.note],
                        labels: (widget.existing != null || widget.voiceDraft != null)
                            ? const ['Income', 'Expense', 'Transfer']
                            : const ['Income', 'Expense', 'Transfer', 'Note'],
                        selected: _mode,
                        activeColor: _modeColor,
                        height: 39,
                        fontSize: 11.8,
                        onChanged: _changeMode,
                      ),
                      const SizedBox(height: 10),

                      if (isNoteMode) ...[
                        _dateStrip(p, includeRepeatAndReceipt: false),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _noteTitleCtrl,
                          autofocus: true,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(color: p.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w700),
                          decoration: InputDecoration(
                            labelText: 'Note title',
                            filled: true,
                            fillColor: p.surfaceElevated,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _noteBodyCtrl,
                          maxLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(color: p.textSecondary, fontSize: 13.8, height: 1.45),
                          decoration: InputDecoration(
                            hintText: 'Write split details, reminder, or daily note...',
                            hintStyle: TextStyle(color: p.textTertiary),
                            filled: true,
                            fillColor: p.surfaceElevated,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                          ),
                        ),
                      ] else ...[
                        // Side-by-Side Account & Category Buttons
                        Row(
                          children: [
                            Expanded(
                              child: _CompactFieldButton(
                                label: _mode == _EntryMode.transfer ? 'FROM' : 'ACCOUNT',
                                value: srcAcc?.name ?? 'Select',
                                iconName: srcAcc?.iconName ?? 'wallet',
                                color: srcAcc?.color ?? p.accent,
                                leading: srcAcc != null ? AccountLogoBadge(account: srcAcc, size: 30, radius: 9) : null,
                                onTap: () async {
                                  _removeNoteOverlay();
                                  final picked = await showAccountPickerSheet(
                                    context,
                                    ctrl: widget.ctrl,
                                    selectedAccountId: _accountId,
                                    title: _mode == _EntryMode.transfer ? 'FROM ACCOUNT' : 'SELECT ACCOUNT',
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      _accountId = picked;
                                      if (widget.existing == null) {
                                        final accCurr = widget.ctrl.accountMap[picked]?.currency;
                                        if (accCurr != null && widget.ctrl.availableCurrencies.any((c) => c.code == accCurr)) {
                                          _txCurrency = accCurr;
                                        }
                                      }
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _mode == _EntryMode.transfer
                                  ? _CompactFieldButton(
                                      label: 'TO',
                                      value: dstAcc?.name ?? 'Select',
                                      iconName: dstAcc?.iconName ?? 'account_balance',
                                      color: dstAcc?.color ?? p.transfer,
                                      leading: dstAcc != null ? AccountLogoBadge(account: dstAcc, size: 30, radius: 9) : null,
                                      onTap: () async {
                                        _removeNoteOverlay();
                                        final picked = await showAccountPickerSheet(
                                          context,
                                          ctrl: widget.ctrl,
                                          selectedAccountId: _toAccountId,
                                          title: 'DESTINATION ACCOUNT',
                                        );
                                        if (picked != null) setState(() => _toAccountId = picked);
                                      },
                                    )
                                  : _CompactFieldButton(
                                      label: 'CATEGORY',
                                      value: _subcategory != null ? '${cat?.name ?? 'Select'} · $_subcategory' : (cat?.name ?? 'Select'),
                                      iconName: _subcategory != null && cat != null
                                          ? cat.iconForSub(_subcategory!)
                                          : (cat?.iconName ?? 'more_horiz'),
                                      color: cat?.color ?? _modeColor,
                                      onTap: () async {
                                        _removeNoteOverlay();
                                        final picked = await showCategoryPickerSheet(
                                          context,
                                          ctrl: widget.ctrl,
                                          type: _type,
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
                            ),
                          ],
                        ),

                        // Collapsible Transfer Fee (hidden unless user taps Fee chip or fee != 0)
                        if (_mode == _EntryMode.transfer)
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: !_showFeeField
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: TextField(
                                      controller: _feeCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                      onTap: () {
                                        _removeNoteOverlay();
                                        setState(() => _showKeypad = false);
                                      },
                                      onChanged: (_) => setState(() {}),
                                      style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                                      decoration: InputDecoration(
                                        labelText: 'Transfer fee (negatives allowed for cashback)',
                                        labelStyle: TextStyle(color: p.textSecondary, fontSize: 12),
                                        prefixIcon: Icon(Icons.percent_rounded, color: p.textTertiary, size: 18),
                                        suffixIcon: IconButton(
                                          icon: Icon(Icons.close_rounded, size: 16, color: p.textTertiary),
                                          onPressed: () {
                                            _feeCtrl.clear();
                                            setState(() => _showFeeField = false);
                                          },
                                        ),
                                        filled: true,
                                        fillColor: p.surfaceElevated,
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                                      ),
                                    ),
                                  ),
                          ),
                        const SizedBox(height: 8),

                        // Brief Note field with floating overlay autocomplete (does NOT shift layout!)
                        CompositedTransformTarget(
                          link: _noteLayerLink,
                          child: TextField(
                            controller: _noteCtrl,
                            focusNode: _noteFocus,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) {
                              _removeNoteOverlay();
                              _descFocus.requestFocus();
                            },
                            onTap: () {
                              setState(() => _showKeypad = false);
                              final matches = widget.ctrl.noteSuggestions(_noteCtrl.text);
                              _updateNoteOverlay(matches);
                            },
                            onChanged: (val) {
                              setState(() {});
                              _updateNoteOverlay(widget.ctrl.noteSuggestions(val));
                            },
                            style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                            decoration: InputDecoration(
                              hintText: 'Note (brief title · autocomplete as you type)',
                              hintStyle: TextStyle(color: p.textTertiary, fontSize: 12.6),
                              prefixIcon: Icon(Icons.notes_rounded, color: p.textTertiary, size: 18),
                              suffixIcon: _noteCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.clear_rounded, size: 16, color: p.textTertiary),
                                      onPressed: () {
                                        _noteCtrl.clear();
                                        _removeNoteOverlay();
                                        setState(() => _noteSuggestions = const []);
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: p.surfaceElevated,
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: _modeColor, width: 1.4)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Single-line Detail Description + inline Tag button on the same row!
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _descCtrl,
                                focusNode: _descFocus,
                                textCapitalization: TextCapitalization.sentences,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => FocusScope.of(context).unfocus(),
                                onTap: () {
                                  _removeNoteOverlay();
                                  setState(() => _showKeypad = false);
                                },
                                maxLines: 1,
                                style: TextStyle(color: p.textPrimary, fontSize: 12.8),
                                decoration: InputDecoration(
                                  hintText: 'Detail description (optional)',
                                  hintStyle: TextStyle(color: p.textTertiary, fontSize: 12),
                                  prefixIcon: Icon(Icons.subject_rounded, color: p.textTertiary, size: 18),
                                  suffixIcon: _descCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(Icons.clear_rounded, size: 16, color: p.textTertiary),
                                          onPressed: () {
                                            _descCtrl.clear();
                                            setState(() {});
                                          },
                                        )
                                      : null,
                                  filled: true,
                                  fillColor: p.surfaceElevated,
                                  isDense: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: _modeColor, width: 1.4)),
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 7),
                            BouncyTap(
                              scaleFactor: 0.94,
                              onTap: () async {
                                _removeNoteOverlay();
                                FocusScope.of(context).unfocus();
                                final picked = await showTagPickerSheet(
                                  context,
                                  ctrl: widget.ctrl,
                                  initialSelected: _tags,
                                  title: 'Add / Edit Tags',
                                );
                                if (picked != null && mounted) {
                                  setState(() => _tags = picked);
                                }
                              },
                              child: Container(
                                height: 42,
                                padding: const EdgeInsets.symmetric(horizontal: 11),
                                decoration: BoxDecoration(
                                  color: _tags.isNotEmpty
                                      ? p.accent.withValues(alpha: 0.16)
                                      : p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: _tags.isNotEmpty
                                        ? p.accent.withValues(alpha: 0.5)
                                        : p.border,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.tag_rounded, size: 15, color: p.accent),
                                    const SizedBox(width: 3),
                                    Text(
                                      _tags.isEmpty ? 'Tag' : '${_tags.length}',
                                      style: TextStyle(
                                        color: _tags.isNotEmpty ? p.accent : p.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Date Strip with inline right-pinned SAVE pill (zero extra vertical space!)
                        Row(
                          children: [
                            Expanded(child: _dateStrip(p)),
                            if (_showKeypad && widget.existing == null) ...[
                              const SizedBox(width: 6),
                              BouncyTap(
                                scaleFactor: 0.93,
                                onTap: () {
                                  HapticFeedback.mediumImpact();
                                  if (_hasOperator) _evaluate();
                                  _save(keepOpen: false);
                                },
                                child: Container(
                                  height: 32,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: _modeColor,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_rounded, size: 15, color: Colors.white),
                                      SizedBox(width: 3),
                                      Text(
                                        'Save',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),

                        // Show selected tags strip ONLY when tags are actually attached (saves space when empty!)
                        if (_tags.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final tg in _tags)
                                  InputChip(
                                    label: Text(
                                      '#$tg',
                                      style: TextStyle(color: p.accent, fontSize: 11.2, fontWeight: FontWeight.w700),
                                    ),
                                    backgroundColor: p.accent.withValues(alpha: 0.14),
                                    side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
                                    deleteIconColor: p.accent,
                                    visualDensity: VisualDensity.compact,
                                    onDeleted: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _tags.remove(tg));
                                    },
                                  ),
                              ],
                            ),
                          ),

                        if (_receiptPath != null && _receiptPath!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Builder(builder: (_) {
                              final exists = File(_receiptPath!).existsSync();
                              final isPdf = _receiptPath!.toLowerCase().endsWith('.pdf');
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: exists
                                    ? () {
                                        _removeNoteOverlay();
                                        FocusScope.of(context).unfocus();
                                        showAttachmentViewer(
                                          context,
                                          filePath: _receiptPath!,
                                          title: _noteCtrl.text.trim().isNotEmpty
                                              ? _noteCtrl.text.trim()
                                              : 'Receipt Attachment',
                                        );
                                      }
                                    : null,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: exists ? p.border : p.warning.withValues(alpha: 0.45)),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: !exists
                                            ? Container(
                                                width: 44,
                                                height: 44,
                                                color: p.warning.withValues(alpha: 0.14),
                                                child: Icon(Icons.broken_image_rounded, color: p.warning, size: 20),
                                              )
                                            : (isPdf
                                                ? Container(
                                                    width: 44,
                                                    height: 44,
                                                    color: p.expense.withValues(alpha: 0.14),
                                                    child: Icon(Icons.picture_as_pdf_rounded, color: p.expense, size: 20),
                                                  )
                                                : Image.file(File(_receiptPath!), width: 44, height: 44, fit: BoxFit.cover)),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              exists
                                                  ? (isPdf ? 'PDF receipt attached' : 'Receipt attached')
                                                  : 'Attachment not found locally',
                                              style: TextStyle(
                                                color: exists ? p.textPrimary : p.warning,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              exists ? 'Tap to view full screen' : 'Attach again or remove',
                                              style: TextStyle(color: p.textTertiary, fontSize: 10.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (exists)
                                        Icon(Icons.open_in_full_rounded, color: p.accent, size: 16),
                                      IconButton(
                                        tooltip: 'Remove attachment',
                                        icon: Icon(Icons.close_rounded, color: p.textTertiary, size: 17),
                                        onPressed: () => setState(() => _receiptPath = null),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ),
                      ],
                    ],
                  ),
                ),
              ),

              // Sticky Action Bar ALWAYS visible above Android keyboard with smooth transitions!
              if (isNoteMode)
                AnimatedPadding(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(14, 8, 14, keyboardInset + 12),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _saveNote,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.warning,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.sticky_note_2_rounded, color: Color(0xFF101223), size: 18),
                        label: Text(
                          'Save Note · ${DateFormat('dd MMM yyyy').format(_date)}',
                          style: const TextStyle(color: Color(0xFF101223), fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                )
              else if (!_showKeypad)
                AnimatedPadding(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(14, 6, 14, keyboardInset + 12),
                  child: SafeArea(
                    top: false,
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.surface,
                        border: Border(top: BorderSide(color: p.border.withValues(alpha: 0.5))),
                      ),
                      padding: const EdgeInsets.only(top: 8),
                      child: widget.existing != null
                          ? _buildThumbCopyDeleteRow(p)
                          : Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _save(keepOpen: true),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: p.borderStrong),
                                      padding: const EdgeInsets.symmetric(vertical: 13),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    child: Text('Save & Next', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () => _save(keepOpen: false),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _modeColor,
                                      padding: const EdgeInsets.symmetric(vertical: 13),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    child: const Text(
                                      'Save Entry',
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                )
              else ...[
                if (widget.existing != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: _buildThumbCopyDeleteRow(p),
                  ),
                CalcKeypad(
                  onKey: _onKey,
                  onToggleNegative: _onToggleNegative,
                  onBackspace: _onBackspace,
                  onClear: () => setState(() {
                    _replaceOnNextDigit = false;
                    _expr = '';
                  }),
                  onEvaluate: _evaluate,
                  // DONE moves cursor to the next input field (Note) instead of saving & exiting!
                  onDone: () {
                    if (_hasOperator) _evaluate();
                    setState(() => _showKeypad = false);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _noteFocus.requestFocus();
                    });
                  },
                  accentColor: _modeColor,
                  showEvaluate: _hasOperator,
                ),
              ],
            ],
            ),
          ),
        );
      },
    );
  }

  /// Thumb-reachable Edit row: Delete | Copy | Save (all on one compact horizontal row).
  Widget _buildThumbCopyDeleteRow(LedgrPalette p) {
    final existing = widget.existing!;
    return Row(
      children: [
        Expanded(
          child: BouncyTap(
            scaleFactor: 0.96,
            onTap: () async {
              HapticFeedback.mediumImpact();
              _removeNoteOverlay();
              final ok = await confirmDelete(
                context,
                title: 'Delete transaction?',
                message: 'Remove this entry (${widget.ctrl.fmt(existing.amount, allowHide: false)})? You can undo for 30 seconds.',
              );
              if (!ok) return;
              await widget.ctrl.deleteTransaction(existing);
              if (mounted) Navigator.pop(context);
            },
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: p.expense.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: p.expense.withValues(alpha: 0.42)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delete_outline_rounded, size: 17, color: p.expense),
                  const SizedBox(width: 4),
                  Text(
                    'Delete',
                    style: TextStyle(color: p.expense, fontSize: 12.8, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: BouncyTap(
            key: _copyBtnKey,
            scaleFactor: 0.96,
            onTap: () {
              HapticFeedback.selectionClick();
              _removeNoteOverlay();
              double? copyBottomFromScreenBottom;
              final ctx = _copyBtnKey.currentContext;
              if (ctx != null) {
                final box = ctx.findRenderObject() as RenderBox?;
                if (box != null && box.hasSize) {
                  final topLeft = box.localToGlobal(Offset.zero);
                  final screenH = MediaQuery.of(context).size.height;
                  copyBottomFromScreenBottom = screenH - (topLeft.dy + box.size.height);
                }
              }
              copyTransactionWithPrompt(
                context,
                ctrl: widget.ctrl,
                source: existing,
                closeCurrentFirst: true,
                alignFirstRowBottom: copyBottomFromScreenBottom,
              );
            },
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: p.accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.copy_rounded, size: 16, color: p.accent),
                  const SizedBox(width: 5),
                  Text(
                    'Copy',
                    style: TextStyle(color: p.accent, fontSize: 12.8, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: BouncyTap(
            scaleFactor: 0.96,
            onTap: () {
              HapticFeedback.mediumImpact();
              if (_hasOperator) _evaluate();
              _save(keepOpen: false);
            },
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: _modeColor,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_rounded, size: 18, color: Colors.white),
                  SizedBox(width: 5),
                  Text(
                    'Save',
                    style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _toolIconBtn({
    required LedgrPalette p,
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    return IconButton(tooltip: tooltip, visualDensity: VisualDensity.compact, icon: Icon(icon, color: color, size: 20), onPressed: onTap);
  }
}

class _CompactFieldButton extends StatelessWidget {
  const _CompactFieldButton({
    required this.label,
    required this.value,
    required this.iconName,
    required this.color,
    required this.onTap,
    this.leading,
  });
  final String label;
  final String value;
  final String iconName;
  final Color color;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.97,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(13), border: Border.all(color: p.border)),
        child: Row(
          children: [
            leading ?? CategoryBadge(iconName: iconName, color: color, size: 30, radius: 9),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: microLabel(p.textTertiary, size: 8.5, spacing: 1.0)),
                  Text(value, style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormChip extends StatelessWidget {
  const _FormChip({required this.icon, required this.label, required this.onTap, this.highlight = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.95,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlight ? p.accent.withValues(alpha: 0.14) : p.surfaceElevated,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: highlight ? p.accent.withValues(alpha: 0.45) : p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: highlight ? p.accent : p.textSecondary),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: highlight ? p.accent : p.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.94,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? p.accent.withValues(alpha: 0.18) : p.surfaceElevated,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? p.accent.withValues(alpha: 0.5) : p.border),
        ),
        child: Text(label, style: TextStyle(color: active ? p.accent : p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
