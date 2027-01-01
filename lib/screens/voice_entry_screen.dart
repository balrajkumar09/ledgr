import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/draft_models.dart';
import '../models/models.dart';
import '../services/formatters.dart';
import '../services/local_ai_service.dart';
import '../services/local_ai_tx_parser.dart';
import '../services/smart_tx_parser.dart';
import '../services/speech_service.dart';
import '../services/voice_transaction_parser.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/attachment_viewer.dart';
import '../widgets/brand_logos.dart';
import '../widgets/category_icon.dart';
import '../widgets/local_ai_inspector.dart';
import '../widgets/motion.dart';
import 'add_tx_sheet.dart';

/// Opens the offline "Speak to Add Transaction" listening sheet.
/// Uses Android's built-in `SpeechRecognizer` defaulting to `en-IN` (with automatic
/// device-locale fallback), lets the user type or edit text manually, and routes
/// parsing through either **Local AI Mode (Gemini Nano)** or **Offline Regex**.
Future<void> showVoiceEntrySheet(
  BuildContext context, {
  required AppController ctrl,
}) async {
  final transcript = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.p.surface,
    builder: (_) => _VoiceListeningSheet(localAiEnabled: ctrl.localAiEnabled),
  );
  if (transcript == null || transcript.trim().isEmpty || !context.mounted) return;

  SmartParseResult result;
  if (ctrl.localAiEnabled) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: BoxDecoration(
              color: ctx.p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ctx.p.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: ctx.p.accent),
                ),
                const SizedBox(width: 14),
                Text(
                  'Parsing with Gemini Nano...',
                  style: TextStyle(color: ctx.p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      result = await parseTextWithActiveMode(
        text: transcript,
        localAiEnabled: true,
        accounts: ctrl.accounts,
        categories: ctrl.categories,
        history: ctrl.transactions,
        primaryCurrency: ctrl.primaryCurrency,
      );
    } finally {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  } else {
    result = await parseTextWithActiveMode(
      text: transcript,
      localAiEnabled: false,
      accounts: ctrl.accounts,
      categories: ctrl.categories,
      history: ctrl.transactions,
      primaryCurrency: ctrl.primaryCurrency,
    );
  }

  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => VoiceReviewScreen(
        ctrl: ctrl,
        initialTranscript: result.snippet,
        initialDrafts: result.drafts,
        source: result.source,
        initialTrace: result.trace,
      ),
    ),
  );
}

class _VoiceListeningSheet extends StatefulWidget {
  const _VoiceListeningSheet({this.localAiEnabled = false});
  final bool localAiEnabled;

  @override
  State<_VoiceListeningSheet> createState() => _VoiceListeningSheetState();
}

class _VoiceListeningSheetState extends State<_VoiceListeningSheet>
    with SingleTickerProviderStateMixin {
  final _textCtrl = TextEditingController();
  final _speech = SpeechService.instance;
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  bool _listening = false;
  bool _starting = false;
  double _rmsLevel = 0;
  String _activeLocale = 'en-IN';
  String _statusText = 'Initializing microphone...';
  String? _errorText;
  String _committedBeforeSession = '';

  static const _examples = [
    'Chai 20 using Axis card',
    'Spent 450 rupees on uber yesterday via cash',
    'Coffee 120 and metro 40 using UPI',
    'Transferred 5000 from HDFC to SBI',
  ];

  @override
  void initState() {
    super.initState();
    _speech.bindCallbacks(
      onReady: (locale) {
        if (!mounted) return;
        setState(() {
          _activeLocale = locale;
          _listening = true;
          _starting = false;
          _errorText = null;
          _statusText = 'Listening ($locale)... tap mic to stop';
        });
      },
      onRms: (rms) {
        if (!mounted || !_listening) return;
        final normalized = ((rms + 2) / 12).clamp(0.0, 1.0);
        setState(() => _rmsLevel = normalized);
      },
      onPartial: (partial) {
        if (!mounted || partial.isEmpty) return;
        final combined = _committedBeforeSession.isEmpty
            ? partial
            : '$_committedBeforeSession $partial';
        _textCtrl.text = combined;
        _textCtrl.selection = TextSelection.collapsed(offset: combined.length);
        setState(() {});
      },
      onResult: (finalText) {
        if (!mounted) return;
        final combined = finalText.trim().isEmpty
            ? _textCtrl.text.trim()
            : (_committedBeforeSession.isEmpty
                ? finalText.trim()
                : '$_committedBeforeSession ${finalText.trim()}');
        _textCtrl.text = combined;
        _textCtrl.selection = TextSelection.collapsed(offset: combined.length);
        setState(() {
          _listening = false;
          _starting = false;
          _rmsLevel = 0;
          _statusText = combined.isEmpty
              ? 'Tap the mic to speak'
              : 'Review or edit text, then parse';
        });
      },
      onEndOfSpeech: () {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _rmsLevel = 0;
          _statusText = 'Processing speech...';
        });
      },
      onError: (code, msg) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _starting = false;
          _rmsLevel = 0;
          _errorText = msg;
          _statusText = 'Tap mic to retry or edit text below';
        });
      },
    );
    _statusText = 'Type below or tap the mic to speak';
    if (widget.localAiEnabled) {
      LocalAiService.warmup();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _speech.clearCallbacks();
    _speech.cancelListening();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _startOrAskPermission({bool append = false}) async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _errorText = null;
      _statusText = 'Checking microphone...';
    });

    final available = await _speech.isAvailable();
    if (!mounted) return;
    if (!available) {
      setState(() {
        _starting = false;
        _listening = false;
        _errorText =
            'Offline speech service is unavailable on this device. You can type your expense below and parse it offline.';
        _statusText = 'Type to parse offline';
      });
      return;
    }

    var granted = await _speech.hasPermission();
    if (!granted) {
      final perm = await _speech.requestPermission();
      if (!mounted) return;
      if (perm != SpeechPermissionState.granted) {
        setState(() {
          _starting = false;
          _listening = false;
          _errorText = perm == SpeechPermissionState.permanentlyDenied
              ? 'Microphone permission is permanently denied. Enable it in Android App Settings for Ledgr, or type below.'
              : 'Microphone permission was denied. Allow mic access to speak transactions, or type below.';
          _statusText = 'Mic permission needed';
        });
        return;
      }
      granted = true;
    }

    _committedBeforeSession = append ? _textCtrl.text.trim() : '';
    try {
      final localeUsed = await _speech.startListening(locale: 'en-IN');
      if (!mounted) return;
      setState(() {
        _activeLocale = localeUsed ?? 'en-IN';
        _listening = true;
        _starting = false;
        _statusText = 'Listening ($_activeLocale)...';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _listening = false;
        _errorText = e.toString().replaceFirst('Bad state: ', '');
        _statusText = 'Tap mic to retry or type below';
      });
    }
  }

  Future<void> _toggleMic() async {
    HapticFeedback.mediumImpact();
    if (_listening) {
      await _speech.stopListening();
      if (mounted) {
        setState(() {
          _listening = false;
          _rmsLevel = 0;
          _statusText = 'Stopped · review or tap Parse';
        });
      }
    } else {
      await _startOrAskPermission(append: _textCtrl.text.trim().isNotEmpty);
    }
  }

  void _parseNow() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speak or type at least one transaction first')),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    _speech.cancelListening();
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final hasText = _textCtrl.text.trim().isNotEmpty;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Fixed drag handle & header
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: p.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('SPEAK TO ADD · OFFLINE', style: microLabel(p.textSecondary)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: (widget.localAiEnabled ? p.warning : p.income).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (widget.localAiEnabled ? p.warning : p.income).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      widget.localAiEnabled ? 'AI · Nano' : 'Regex',
                      style: TextStyle(
                        color: widget.localAiEnabled ? p.warning : p.income,
                        fontSize: 9.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      _activeLocale,
                      style: TextStyle(color: p.accent, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Scrollable middle section shrinks smoothly when keyboard opens
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 4),
                      // Pulsing Mic Orb (starts ONLY when tapped)
                      GestureDetector(
                        onTap: _toggleMic,
                        child: AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (_, _) {
                            final pulse = _listening
                                ? (0.14 + _pulseCtrl.value * 0.22 + _rmsLevel * 0.45)
                                : 0.0;
                            final compact = keyboardInset > 0;
                            final orbSize = compact ? 58.0 : 72.0;
                            final boxSize = compact ? 84.0 : 112.0;
                            return SizedBox(
                              width: boxSize,
                              height: boxSize,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (_listening) ...[
                                    Container(
                                      width: orbSize + 10 + pulse * 30,
                                      height: orbSize + 10 + pulse * 30,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: p.accent.withValues(alpha: 0.12),
                                      ),
                                    ),
                                    Container(
                                      width: orbSize + 6 + pulse * 16,
                                      height: orbSize + 6 + pulse * 16,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: p.accent.withValues(alpha: 0.22),
                                      ),
                                    ),
                                  ],
                                  Container(
                                    width: orbSize,
                                    height: orbSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: _listening
                                            ? [p.expense, p.accent]
                                            : [p.accent, Color.lerp(p.accent, p.income, 0.35)!],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: (_listening ? p.expense : p.accent).withValues(alpha: 0.45),
                                          blurRadius: 18,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      _listening ? Icons.stop_rounded : Icons.mic_rounded,
                                      color: Colors.white,
                                      size: compact ? 26 : 32,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _statusText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _listening ? p.accent : p.textSecondary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      if (_errorText != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: p.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.warning.withValues(alpha: 0.45)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline_rounded, size: 17, color: p.warning),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorText!,
                                  style: TextStyle(color: p.textPrimary, fontSize: 11.4, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),
                      // Editable transcript box (type directly or edit speech output)
                      TextField(
                        controller: _textCtrl,
                        minLines: 2,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: p.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          hintText: 'Say or type: "chai 20 using Axis card and metro 40 via UPI"',
                          hintStyle: TextStyle(color: p.textTertiary, fontSize: 12.5, fontWeight: FontWeight.w400),
                          filled: true,
                          fillColor: p.surfaceElevated,
                          contentPadding: const EdgeInsets.all(13),
                          suffixIcon: hasText
                              ? IconButton(
                                  tooltip: 'Clear text',
                                  icon: Icon(Icons.clear_rounded, size: 18, color: p.textTertiary),
                                  onPressed: () {
                                    _committedBeforeSession = '';
                                    _textCtrl.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.borderStrong),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.borderStrong),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.accent, width: 1.5),
                          ),
                        ),
                      ),

                      if (keyboardInset == 0) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('TRY SAYING', style: microLabel(p.textTertiary, size: 8.6)),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _examples.map((ex) {
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _speech.cancelListening();
                                _committedBeforeSession = '';
                                _textCtrl.text = ex;
                                setState(() {
                                  _listening = false;
                                  _rmsLevel = 0;
                                  _errorText = null;
                                  _statusText = 'Ready — edit or tap Parse & Review';
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: p.border),
                                ),
                                child: Text(
                                  ex,
                                  style: TextStyle(color: p.textSecondary, fontSize: 10.6, fontWeight: FontWeight.w600),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Always pinned right above keyboard!
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.borderStrong),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: _toggleMic,
                    icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, size: 18),
                    label: Text(_listening ? 'Stop' : (hasText ? 'Add More' : 'Speak')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: hasText ? p.accent : p.surfaceElevated,
                        foregroundColor: hasText ? Colors.white : p.textTertiary,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      onPressed: hasText ? _parseNow : null,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: const Text('Parse & Review', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Review screen shown after offline voice parsing OR shared receipt OCR.
/// Never auto-saves blindly: every parsed draft renders solid pills for detected fields
/// and dashed/dotted amber pills for undetected/missing fields. Tapping Edit (or any pill)
/// opens the exact same [showAddTxSheet] prefilled in `voiceReviewDraft` mode and returns
/// the updated card right back here. Any unsaved draft is automatically cached into
/// `ctrl.pendingDrafts` (visible from the header bell icon) when exiting.
class VoiceReviewScreen extends StatefulWidget {
  const VoiceReviewScreen({
    super.key,
    required this.ctrl,
    required this.initialTranscript,
    required this.initialDrafts,
    this.source = DraftSource.voice,
    this.autoCacheOnDismiss = true,
    this.initialTrace,
  });

  final AppController ctrl;
  final String initialTranscript;
  final List<VoiceTxDraft> initialDrafts;
  final DraftSource source;
  final bool autoCacheOnDismiss;
  final LocalAiParseTrace? initialTrace;

  @override
  State<VoiceReviewScreen> createState() => _VoiceReviewScreenState();
}

class _VoiceReviewScreenState extends State<VoiceReviewScreen> {
  late String _transcript = widget.initialTranscript;
  late List<VoiceTxDraft> _drafts = List<VoiceTxDraft>.from(widget.initialDrafts);
  late DraftSource _activeSource = widget.source;
  late LocalAiParseTrace? _trace = widget.initialTrace;
  bool _savingAll = false;

  @override
  void initState() {
    super.initState();
    // Immediately cache initial drafts so even an OS kill preserves them locally.
    if (widget.autoCacheOnDismiss && _drafts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncDraftCache());
    }
  }

  Future<void> _syncDraftCache() async {
    if (!widget.autoCacheOnDismiss) return;
    final unsaved = _drafts
        .where((d) => !d.isSaved)
        .map((d) => PendingDraft.fromVoiceDraft(
              d,
              source: _activeSource,
              rawText: _transcript,
            ))
        .toList();
    if (unsaved.isNotEmpty) {
      await widget.ctrl.upsertPendingDrafts(unsaved);
    }
  }

  Future<void> _speakAgain() async {
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.p.surface,
      builder: (_) => _VoiceListeningSheet(localAiEnabled: widget.ctrl.localAiEnabled),
    );
    if (text == null || text.trim().isEmpty || !mounted) return;
    final res = await parseTextWithActiveMode(
      text: text,
      localAiEnabled: widget.ctrl.localAiEnabled,
      accounts: widget.ctrl.accounts,
      categories: widget.ctrl.categories,
      history: widget.ctrl.transactions,
      primaryCurrency: widget.ctrl.primaryCurrency,
    );
    if (!mounted) return;
    setState(() {
      _transcript = res.snippet;
      _activeSource = res.source;
      _trace = res.trace;
      _drafts = [..._drafts.where((d) => !d.isSaved), ...res.drafts];
    });
    await _syncDraftCache();
  }

  Future<void> _editDraft(int index) async {
    final draft = _drafts[index];
    if (draft.isSaved) return;
    HapticFeedback.selectionClick();
    final updated = await showAddTxSheet(
      context,
      ctrl: widget.ctrl,
      voiceDraft: draft,
    );
    if (updated != null && mounted) {
      setState(() {
        _drafts[index] = updated;
      });
      await _syncDraftCache();
    }
  }

  Future<void> _saveSingle(int index) async {
    final draft = _drafts[index];
    if (draft.isSaved) return;
    if (!draft.hasRequiredFields) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Missing: ${draft.missingRequiredLabels.join(', ')} — tap Edit to complete'),
        ),
      );
      await _editDraft(index);
      return;
    }

    final tx = _buildTxnFromDraft(draft);
    await widget.ctrl.addTransaction(tx);
    await widget.ctrl.recordLastTxDefaults(
      type: draft.type,
      accountId: draft.accountId!,
      categoryId: draft.type == TxnType.transfer ? null : draft.categoryId,
      subcategory: draft.type == TxnType.transfer ? null : draft.subcategory,
    );
    await widget.ctrl.removePendingDraft(draft.id);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _drafts[index] = draft.copyWith(isSaved: true);
    });
    if (_drafts.every((d) => d.isSaved)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${_drafts.length} ${_drafts.length == 1 ? 'transaction' : 'transactions'}')),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _saveAllReady() async {
    final readyIndices = <int>[];
    for (var i = 0; i < _drafts.length; i++) {
      if (!_drafts[i].isSaved && _drafts[i].hasRequiredFields) {
        readyIndices.add(i);
      }
    }
    if (readyIndices.isEmpty) return;

    setState(() => _savingAll = true);
    try {
      for (final i in readyIndices) {
        final d = _drafts[i];
        await widget.ctrl.addTransaction(_buildTxnFromDraft(d));
        await widget.ctrl.removePendingDraft(d.id);
        _drafts[i] = d.copyWith(isSaved: true);
      }
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      final pendingLeft = _drafts.where((d) => !d.isSaved).length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pendingLeft == 0
                ? 'Saved ${readyIndices.length} ${readyIndices.length == 1 ? 'transaction' : 'transactions'}'
                : 'Saved ${readyIndices.length} · $pendingLeft still need details',
          ),
        ),
      );
      setState(() {});
      if (pendingLeft == 0) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _savingAll = false);
    }
  }

  Txn _buildTxnFromDraft(VoiceTxDraft d) => Txn(
        id: generateId('tx'),
        type: d.type,
        amount: d.amount!,
        accountId: d.accountId!,
        toAccountId: d.type == TxnType.transfer ? d.toAccountId : null,
        categoryId: d.type == TxnType.transfer ? null : d.categoryId,
        subcategory: d.type == TxnType.transfer ? null : d.subcategory,
        date: d.date,
        note: d.note.trim(),
        receiptPath: d.receiptPath,
        createdAt: DateTime.now(),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final pendingCount = _drafts.where((d) => !d.isSaved).length;
    final readyCount = _drafts.where((d) => !d.isSaved && d.hasRequiredFields).length;
    final isOcr = _activeSource == DraftSource.ocr;
    final isAi = _activeSource == DraftSource.localAi;

    return Scaffold(
      backgroundColor: p.scaffoldBg,
      appBar: AppBar(
        title: Text(
          '${isAi ? 'Review AI Entries' : (isOcr ? 'Review Receipt' : 'Review Voice Entries')}${pendingCount > 0 ? ' ($pendingCount)' : ''}',
        ),
        actions: [
          if (!isOcr)
            IconButton(
              tooltip: 'Speak or type again',
              icon: Icon(Icons.mic_rounded, color: p.accent),
              onPressed: _speakAgain,
            ),
        ],
      ),
      body: Column(
        children: [
          // Subtle original transcript / OCR snippet header
          if (_transcript.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isAi
                          ? Icons.auto_awesome_rounded
                          : (isOcr ? Icons.document_scanner_rounded : Icons.graphic_eq_rounded),
                      size: 16,
                      color: isAi ? p.warning : p.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        (isOcr || isAi) ? _transcript : '“$_transcript”',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontStyle: (isOcr || isAi) ? FontStyle.normal : FontStyle.italic,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Collapsible AI / Parser Transparency Inspector (collapsed by default)
          if (_trace != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: LocalAiInspectorCard(trace: _trace!),
            ),

          Expanded(
            child: _drafts.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.mic_off_rounded, size: 42, color: p.textTertiary),
                        const SizedBox(height: 10),
                        Text('No entries parsed', style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        TextButton.icon(
                          onPressed: _speakAgain,
                          icon: const Icon(Icons.mic_rounded),
                          label: const Text('Speak again'),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: _drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _buildDraftCard(p, ctrl, i, _drafts[i]),
                  ),
          ),

          if (pendingCount > 0)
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
                    if (readyCount < pendingCount)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          '${pendingCount - readyCount} need details',
                          style: TextStyle(color: p.warning, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: readyCount > 0 ? p.accent : p.surfaceElevated,
                          foregroundColor: readyCount > 0 ? Colors.white : p.textTertiary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        onPressed: (readyCount > 0 && !_savingAll) ? _saveAllReady : null,
                        icon: _savingAll
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.done_all_rounded, size: 19),
                        label: Text(
                          readyCount > 0
                              ? 'Save All ($readyCount ready)'
                              : 'Complete missing fields first',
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
  }

  Widget _buildDraftCard(
    LedgrPalette p,
    AppController ctrl,
    int index,
    VoiceTxDraft d,
  ) {
    final f = d.detectedFields;
    final isTransfer = d.type == TxnType.transfer;
    final typeColor = isTransfer
        ? p.transfer
        : (d.type == TxnType.income ? p.income : p.expense);
    final acc = d.accountId != null ? ctrl.accountMap[d.accountId!] : null;
    final toAcc = d.toAccountId != null ? ctrl.accountMap[d.toAccountId!] : null;
    final cat = d.categoryId != null ? ctrl.categoryMap[d.categoryId!] : null;

    final now = DateTime.now();
    final isToday = isSameDay(d.date, now);
    final isYest = isSameDay(d.date, now.subtract(const Duration(days: 1)));
    final dateText = isToday
        ? 'Today'
        : (isYest ? 'Yesterday' : DateFormat('d MMM').format(d.date));

    return Opacity(
      opacity: d.isSaved ? 0.62 : 1.0,
      child: LedgrCard(
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
        borderColor: d.isSaved
            ? p.income.withValues(alpha: 0.45)
            : (d.hasRequiredFields ? p.border : p.warning.withValues(alpha: 0.45)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'ENTRY ${index + 1}',
                  style: microLabel(p.textTertiary, size: 8.6),
                ),
                const SizedBox(width: 8),
                if (d.isSaved)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: p.income.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded, size: 11, color: p.income),
                        const SizedBox(width: 3),
                        Text('Saved', style: TextStyle(color: p.income, fontSize: 9.8, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  )
                else if (!d.hasRequiredFields)
                  Text(
                    'Missing: ${d.missingRequiredLabels.join(', ')}',
                    style: TextStyle(color: p.warning, fontSize: 10.2, fontWeight: FontWeight.w700),
                  ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final removed = _drafts.removeAt(index);
                    widget.ctrl.removePendingDraft(removed.id);
                    setState(() {});
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 17, color: p.textTertiary),
                  ),
                ),
              ],
            ),
            if (d.statusWarning != null && d.statusWarning!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: p.expense.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.expense.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 14, color: p.expense),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        d.statusWarning!,
                        style: TextStyle(color: p.expense, fontSize: 10.8, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (d.receiptPath != null &&
                d.receiptPath!.isNotEmpty &&
                File(d.receiptPath!).existsSync()) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => showAttachmentViewer(
                  context,
                  filePath: d.receiptPath!,
                  title: 'Receipt Screenshot',
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(d.receiptPath!),
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Screenshot auto-attached · Tap to view',
                      style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 9),

            // Solid vs Dashed/Dotted pills
            Wrap(
              spacing: 6,
              runSpacing: 7,
              children: [
                // Amount
                DraftFieldPill(
                  label: (d.amount != null && d.amount! > 0) ? ctrl.fmt(d.amount!) : 'Amount?',
                  detected: f.amount && d.amount != null && d.amount! > 0,
                  accent: typeColor,
                  icon: (d.amount != null && d.amount! > 0) ? null : Icons.currency_rupee_rounded,
                  onTap: () => _editDraft(index),
                  isBold: true,
                ),
                // Type
                DraftFieldPill(
                  label: switch (d.type) {
                    TxnType.expense => 'Expense',
                    TxnType.income => 'Income',
                    TxnType.transfer => 'Transfer',
                  },
                  detected: f.type,
                  accent: typeColor,
                  icon: isTransfer
                      ? Icons.swap_horiz_rounded
                      : (d.type == TxnType.income ? Icons.south_west_rounded : Icons.north_east_rounded),
                  onTap: () => _editDraft(index),
                ),
                // Account / From -> To
                if (isTransfer) ...[
                  DraftFieldPill(
                    label: acc != null ? 'From ${acc.name}' : 'From Account?',
                    detected: f.account && acc != null,
                    accent: p.transfer,
                    leading: acc != null ? AccountLogoBadge(account: acc, size: 14, radius: 4) : null,
                    icon: acc == null ? Icons.account_balance_outlined : null,
                    onTap: () => _editDraft(index),
                  ),
                  DraftFieldPill(
                    label: toAcc != null ? 'To ${toAcc.name}' : 'To Account?',
                    detected: f.toAccount && toAcc != null,
                    accent: p.transfer,
                    leading: toAcc != null ? AccountLogoBadge(account: toAcc, size: 14, radius: 4) : null,
                    icon: toAcc == null ? Icons.arrow_forward_rounded : null,
                    onTap: () => _editDraft(index),
                  ),
                ] else ...[
                  DraftFieldPill(
                    label: acc?.name ?? 'Account?',
                    detected: f.account && acc != null,
                    accent: p.accent,
                    leading: acc != null ? AccountLogoBadge(account: acc, size: 14, radius: 4) : null,
                    icon: acc == null ? Icons.account_balance_wallet_outlined : null,
                    onTap: () => _editDraft(index),
                  ),
                  // Category (hidden for transfers)
                  DraftFieldPill(
                    label: cat != null
                        ? (d.subcategory != null ? '${cat.name} · ${d.subcategory}' : cat.name)
                        : 'Category?',
                    detected: f.category && cat != null,
                    accent: cat?.color ?? p.accent,
                    leading: cat != null
                        ? CategoryGlyph(iconName: d.subcategory != null ? cat.iconForSub(d.subcategory!) : cat.iconName, color: cat.color, size: 13)
                        : null,
                    icon: cat == null ? Icons.category_outlined : null,
                    onTap: () => _editDraft(index),
                  ),
                ],
                // Date pill (solid; muted when implicit Today)
                DraftFieldPill(
                  label: dateText,
                  detected: true,
                  subtle: !f.date && isToday,
                  accent: f.date ? p.accent : p.textSecondary,
                  icon: Icons.calendar_today_rounded,
                  onTap: () => _editDraft(index),
                ),
                // Note pill
                DraftFieldPill(
                  label: d.note.isNotEmpty ? d.note : 'Note?',
                  detected: f.note && d.note.isNotEmpty,
                  accent: p.textPrimary,
                  icon: Icons.notes_rounded,
                  onTap: () => _editDraft(index),
                ),
              ],
            ),

            if (!isTransfer &&
                cat == null &&
                d.suggestedCategory != null &&
                d.suggestedCategory!.trim().isNotEmpty) ...[
              const SizedBox(height: 9),
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 13.5, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Suggested category: ${d.suggestedCategory}'
                      '${d.suggestedSubcategory != null && d.suggestedSubcategory!.trim().isNotEmpty ? ' · ${d.suggestedSubcategory}' : ''}',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            if (!d.isSaved) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.textPrimary,
                        side: BorderSide(color: p.borderStrong),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _editDraft(index),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Edit', style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: d.hasRequiredFields ? p.income : p.warning,
                        foregroundColor: const Color(0xFF0A0F14),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _saveSingle(index),
                      icon: Icon(d.hasRequiredFields ? Icons.check_rounded : Icons.edit_rounded, size: 16),
                      label: Text(
                        d.hasRequiredFields ? 'Save' : 'Fix & Save',
                        style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class DraftFieldPill extends StatelessWidget {
  const DraftFieldPill({
    super.key,
    required this.label,
    required this.detected,
    required this.accent,
    required this.onTap,
    this.icon,
    this.leading,
    this.isBold = false,
    this.subtle = false,
  });

  final String label;
  final bool detected;
  final Color accent;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final bool isBold;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (detected) {
      final bg = subtle
          ? p.surfaceElevated
          : accent.withValues(alpha: p.isDark ? 0.16 : 0.12);
      final fg = subtle ? p.textSecondary : accent;
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: subtle ? p.border : accent.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 5),
              ] else if (icon != null) ...[
                Icon(icon, size: 12.5, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.4,
                  fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Undetected / missing field: crisp dashed/dotted border in muted amber!
    final warn = p.warning;
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedPillPainter(
          color: warn.withValues(alpha: 0.78),
          radius: 9,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: warn.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12.5, color: warn),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: warn,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedPillPainter extends CustomPainter {
  const _DashedPillPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final source = Path()..addRRect(rrect);
    final dashed = Path();
    const dash = 4.0;
    const gap = 3.0;
    for (final PathMetric pm in source.computeMetrics()) {
      double dist = 0;
      while (dist < pm.length) {
        final end = math.min(dist + dash, pm.length);
        dashed.addPath(pm.extractPath(dist, end), Offset.zero);
        dist += dash + gap;
      }
    }
    canvas.drawPath(
      dashed,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter old) =>
      old.color != color || old.radius != radius;
}
