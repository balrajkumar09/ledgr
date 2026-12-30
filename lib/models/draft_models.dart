import '../models/models.dart';
import '../services/voice_transaction_parser.dart';

enum DraftSource {
  voice,
  ocr,
  localAi;

  String get label => switch (this) {
        DraftSource.voice => 'Voice',
        DraftSource.ocr => 'Receipt OCR',
        DraftSource.localAi => 'Local AI',
      };
}

/// Locally cached draft entry (never saved to backups).
/// Keeps unsaved voice-parsed, screenshot OCR-parsed, and Local AI-parsed drafts
/// so the user can return to them anytime from the header bell icon.
class PendingDraft {
  const PendingDraft({
    required this.id,
    required this.source,
    required this.createdAt,
    required this.rawText,
    required this.type,
    required this.date,
    required this.detectedFields,
    this.amount,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.subcategory,
    this.suggestedCategory,
    this.suggestedSubcategory,
    this.note = '',
    this.receiptPath,
    this.statusWarning,
  });

  final String id;
  final DraftSource source;
  final DateTime createdAt;
  final String rawText;
  final double? amount;
  final TxnType type;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? subcategory;
  final String? suggestedCategory;
  final String? suggestedSubcategory;
  final String note;
  final DateTime date;
  final VoiceDetectedFields detectedFields;
  final String? receiptPath;
  final String? statusWarning;

  bool get hasRequiredFields => toVoiceDraft().hasRequiredFields;
  List<String> get missingRequiredLabels => toVoiceDraft().missingRequiredLabels;

  VoiceTxDraft toVoiceDraft() => VoiceTxDraft(
        id: id,
        amount: amount,
        type: type,
        accountId: accountId,
        toAccountId: toAccountId,
        categoryId: categoryId,
        subcategory: subcategory,
        suggestedCategory: suggestedCategory,
        suggestedSubcategory: suggestedSubcategory,
        note: note,
        date: date,
        detectedFields: detectedFields,
        rawSegment: rawText,
        receiptPath: receiptPath,
        statusWarning: statusWarning,
      );

  factory PendingDraft.fromVoiceDraft(
    VoiceTxDraft draft, {
    required DraftSource source,
    required String rawText,
    DateTime? createdAt,
  }) {
    return PendingDraft(
      id: draft.id,
      source: source,
      createdAt: createdAt ?? DateTime.now(),
      rawText: rawText.trim().isNotEmpty ? rawText.trim() : draft.rawSegment,
      amount: draft.amount,
      type: draft.type,
      accountId: draft.accountId,
      toAccountId: draft.toAccountId,
      categoryId: draft.categoryId,
      subcategory: draft.subcategory,
      suggestedCategory: draft.suggestedCategory,
      suggestedSubcategory: draft.suggestedSubcategory,
      note: draft.note,
      date: draft.date,
      detectedFields: draft.detectedFields,
      receiptPath: draft.receiptPath,
      statusWarning: draft.statusWarning,
    );
  }

  PendingDraft copyWithUpdatedDraft(VoiceTxDraft updated) => PendingDraft(
        id: id,
        source: source,
        createdAt: createdAt,
        rawText: rawText,
        amount: updated.amount,
        type: updated.type,
        accountId: updated.accountId,
        toAccountId: updated.toAccountId,
        categoryId: updated.categoryId,
        subcategory: updated.subcategory,
        suggestedCategory: updated.categoryId == null
            ? (updated.suggestedCategory ?? suggestedCategory)
            : null,
        suggestedSubcategory: updated.categoryId == null
            ? (updated.suggestedSubcategory ?? suggestedSubcategory)
            : null,
        note: updated.note,
        date: updated.date,
        detectedFields: updated.detectedFields,
        receiptPath: updated.receiptPath ?? receiptPath,
        statusWarning: updated.statusWarning ?? statusWarning,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': source.name,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
        'rawText': rawText,
        'amount': amount,
        'type': type.name,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'categoryId': categoryId,
        'subcategory': subcategory,
        if (suggestedCategory != null) 'suggestedCategory': suggestedCategory,
        if (suggestedSubcategory != null) 'suggestedSubcategory': suggestedSubcategory,
        'note': note,
        'dateMs': date.millisecondsSinceEpoch,
        'receiptPath': receiptPath,
        'statusWarning': statusWarning,
        'detectedFields': {
          'amount': detectedFields.amount,
          'type': detectedFields.type,
          'account': detectedFields.account,
          'toAccount': detectedFields.toAccount,
          'category': detectedFields.category,
          'note': detectedFields.note,
          'date': detectedFields.date,
        },
      };

  factory PendingDraft.fromJson(Map<String, dynamic> m) {
    final df = (m['detectedFields'] is Map)
        ? Map<String, dynamic>.from(m['detectedFields'] as Map)
        : const <String, dynamic>{};
    return PendingDraft(
      id: (m['id'] as String?) ?? 'dr_${DateTime.now().microsecondsSinceEpoch}',
      source: DraftSource.values.firstWhere(
        (s) => s.name == m['source'],
        orElse: () => DraftSource.voice,
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (m['createdAtMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
      rawText: (m['rawText'] as String?) ?? '',
      amount: (m['amount'] as num?)?.toDouble(),
      type: TxnType.values.firstWhere(
        (t) => t.name == m['type'],
        orElse: () => TxnType.expense,
      ),
      accountId: m['accountId'] as String?,
      toAccountId: m['toAccountId'] as String?,
      categoryId: m['categoryId'] as String?,
      subcategory: m['subcategory'] as String?,
      suggestedCategory: m['suggestedCategory'] as String?,
      suggestedSubcategory: m['suggestedSubcategory'] as String?,
      note: (m['note'] as String?) ?? '',
      date: DateTime.fromMillisecondsSinceEpoch(
        (m['dateMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
      receiptPath: m['receiptPath'] as String?,
      statusWarning: m['statusWarning'] as String?,
      detectedFields: VoiceDetectedFields(
        amount: df['amount'] == true,
        type: df['type'] == true,
        account: df['account'] == true,
        toAccount: df['toAccount'] == true,
        category: df['category'] == true,
        note: df['note'] == true,
        date: df['date'] == true,
      ),
    );
  }
}
