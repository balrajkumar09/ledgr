import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/models.dart';
import 'voice_transaction_parser.dart';

/// Captures full prompt/response transparency metadata for the collapsible
/// AI Details inspector on the Parse & Review and Drafts screens.
class LocalAiParseTrace {
  const LocalAiParseTrace({
    required this.engine,
    this.systemPrompt = '',
    this.userPrompt = '',
    this.rawResponse = '',
    this.cleanedJson = '',
    this.isFormatValid = true,
    this.formatWarning,
    this.latencyMs = 0,
    this.inputTokens,
    this.outputTokens,
    this.totalTokens,
    this.modelName,
    this.fallbackReason,
  });

  final String engine; // e.g. 'Local AI (Gemini Nano)', 'Offline Regex (Fallback)', 'Offline OCR'
  final String systemPrompt;
  final String userPrompt;
  final String rawResponse;
  final String cleanedJson;
  final bool isFormatValid;
  final String? formatWarning;
  final int latencyMs;
  final int? inputTokens;
  final int? outputTokens;
  final int? totalTokens;
  final String? modelName;
  final String? fallbackReason;

  bool get isLocalAi => engine.toLowerCase().contains('gemini') || engine.toLowerCase().contains('local ai');

  Map<String, dynamic> toJson() => {
        'engine': engine,
        'systemPrompt': systemPrompt,
        'userPrompt': userPrompt,
        'rawResponse': rawResponse,
        'cleanedJson': cleanedJson,
        'isFormatValid': isFormatValid,
        if (formatWarning != null) 'formatWarning': formatWarning,
        'latencyMs': latencyMs,
        if (inputTokens != null) 'inputTokens': inputTokens,
        if (outputTokens != null) 'outputTokens': outputTokens,
        if (totalTokens != null) 'totalTokens': totalTokens,
        if (modelName != null) 'modelName': modelName,
        if (fallbackReason != null) 'fallbackReason': fallbackReason,
      };

  factory LocalAiParseTrace.fromJson(Map<String, dynamic> m) => LocalAiParseTrace(
        engine: (m['engine'] as String?) ?? 'Offline',
        systemPrompt: (m['systemPrompt'] as String?) ?? '',
        userPrompt: (m['userPrompt'] as String?) ?? '',
        rawResponse: (m['rawResponse'] as String?) ?? '',
        cleanedJson: (m['cleanedJson'] as String?) ?? '',
        isFormatValid: (m['isFormatValid'] as bool?) ?? true,
        formatWarning: m['formatWarning'] as String?,
        latencyMs: (m['latencyMs'] as num?)?.toInt() ?? 0,
        inputTokens: (m['inputTokens'] as num?)?.toInt(),
        outputTokens: (m['outputTokens'] as num?)?.toInt(),
        totalTokens: (m['totalTokens'] as num?)?.toInt(),
        modelName: m['modelName'] as String?,
        fallbackReason: m['fallbackReason'] as String?,
      );
}

const String kLocalAiSchemaHint = '''
{
  "transactions": [
    {
      "amount": 120.5,
      "type": "expense",
      "accountId": "exact_account_id_or_null",
      "toAccountId": "exact_destination_account_id_for_transfer_or_null",
      "categoryId": "exact_category_id_or_null",
      "subcategory": "exact_subcategory_name_or_null",
      "suggestedCategory": "suggested_new_category_name_if_no_existing_matches_or_null",
      "suggestedSubcategory": "optional_suggested_subcategory_or_null",
      "note": "concise merchant or description",
      "date": "YYYY-MM-DD",
      "statusWarning": "warning_if_failed_or_pending_else_null"
    }
  ]
}''';

/// Builds a compact, token-efficient system prompt grounded in the user's live
/// accounts/cards, categories/subcategories, current date, and primary currency.
String buildLocalAiSystemPrompt({
  required List<Account> accounts,
  required List<Category> categories,
  required String primaryCurrency,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final todayStr = DateFormat('yyyy-MM-dd').format(now);
  final activeAccounts = accounts.where((a) => !a.isDisabled).toList();
  final accLines = activeAccounts.take(40).map((a) {
    final lf = (a.lastFour != null && a.lastFour!.trim().isNotEmpty) ? ' | ****${a.lastFour}' : '';
    return '- id="${a.id}" | name="${a.name}" | type=${a.group.name}$lf';
  }).join('\n');

  final expCats = categories.where((c) => c.type == TxnType.expense).take(35).map((c) {
    final subs = c.subcategories.isNotEmpty ? ' | subs=[${c.subcategories.join(', ')}]' : '';
    return '- id="${c.id}" | name="${c.name}"$subs';
  }).join('\n');

  final incCats = categories.where((c) => c.type == TxnType.income).take(20).map((c) {
    final subs = c.subcategories.isNotEmpty ? ' | subs=[${c.subcategories.join(', ')}]' : '';
    return '- id="${c.id}" | name="${c.name}"$subs';
  }).join('\n');

  return '''
You are an on-device expense transaction parser for the Ledgr app.
Return ONLY valid JSON matching the schema. No markdown fences, no commentary.

Context:
- Today's date: $todayStr
- Primary currency: $primaryCurrency (treat ₹, Rs, Rs., INR as $primaryCurrency)
- Ignore UTR, UPI ref numbers, transaction IDs, phone numbers, timestamps, and masked digits as amounts.
- If a screenshot shows Failed, Declined, or Pending status, set "statusWarning" with a short note.
- Always return a JSON object with a "transactions" array (1 or more items).
- Match "accountId" (and "toAccountId" for "transfer") ONLY to an exact id from ACCOUNTS below. If uncertain, return null.
- Match "categoryId" (and optional "subcategory") ONLY to an exact id/name from the matching type's CATEGORIES below. Transfers must set categoryId=null and subcategory=null.
- If NO existing category clearly fits a transaction, set "categoryId": null and provide a concise "suggestedCategory" (and optional "suggestedSubcategory"). If an existing category fits, set suggestedCategory=null.
- If the user mentions a relative date (yesterday, last night, day before yesterday), compute exact YYYY-MM-DD relative to $todayStr. Otherwise default to $todayStr.

ACCOUNTS:
${accLines.isEmpty ? '- (none)' : accLines}

EXPENSE CATEGORIES:
${expCats.isEmpty ? '- (none)' : expCats}

INCOME CATEGORIES:
${incCats.isEmpty ? '- (none)' : incCats}
'''.trim();
}

String buildLocalAiUserPrompt({String? text, bool isImage = false}) {
  final trimmed = (text ?? '').trim();
  if (isImage) {
    if (trimmed.isNotEmpty) {
      return 'Extract all payment transaction details from this receipt/payment screenshot. Extra hint: $trimmed';
    }
    return 'Extract all payment transaction details from this payment screenshot or receipt. Note: read the ₹ currency symbol accurately (do not confuse ₹ with digit 7).';
  }
  return 'Parse all transactions from this input into JSON:\n"$trimmed"';
}

/// Extracts balanced JSON object/array from raw model text (handles markdown fences or chatter).
String extractBalancedJson(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';

  final fenceMatch = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false).firstMatch(s);
  if (fenceMatch != null) {
    s = fenceMatch.group(1)!.trim();
  }

  final objStart = s.indexOf('{');
  final arrStart = s.indexOf('[');
  int start = -1;
  String openChar = '{';
  String closeChar = '}';
  if (objStart >= 0 && (arrStart < 0 || objStart < arrStart)) {
    start = objStart;
    openChar = '{';
    closeChar = '}';
  } else if (arrStart >= 0) {
    start = arrStart;
    openChar = '[';
    closeChar = ']';
  }
  if (start < 0) return s;

  var depth = 0;
  var inStr = false;
  var escaped = false;
  for (var i = start; i < s.length; i++) {
    final ch = s[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (ch == '\\' && inStr) {
      escaped = true;
      continue;
    }
    if (ch == '"') {
      inStr = !inStr;
      continue;
    }
    if (inStr) continue;
    if (ch == openChar) {
      depth++;
    } else if (ch == closeChar) {
      depth--;
      if (depth == 0) {
        return s.substring(start, i + 1);
      }
    }
  }
  return s.substring(start);
}

/// Parses Gemini Nano's JSON string into Ledgr [VoiceTxDraft] review cards.
/// Accepts:
/// - `{"transactions": [...]}`
/// - `[...]`
/// - Single `{...}` object
({List<VoiceTxDraft> drafts, String cleanedJson, String? parseError}) parseLocalAiJsonResponse({
  required String rawJson,
  required List<Account> accounts,
  required List<Category> categories,
  String? receiptPath,
  String rawSegmentFallback = '',
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final cleaned = extractBalancedJson(rawJson);
  if (cleaned.isEmpty) {
    return (drafts: const [], cleanedJson: '', parseError: 'Empty AI response');
  }

  dynamic decoded;
  try {
    decoded = jsonDecode(cleaned);
  } catch (e) {
    return (drafts: const [], cleanedJson: cleaned, parseError: 'Invalid JSON: $e');
  }

  List<dynamic> rawItems;
  if (decoded is List) {
    rawItems = decoded;
  } else if (decoded is Map) {
    final m = Map<String, dynamic>.from(decoded);
    if (m['transactions'] is List) {
      rawItems = m['transactions'] as List;
    } else if (m['items'] is List) {
      rawItems = m['items'] as List;
    } else if (m['entries'] is List) {
      rawItems = m['entries'] as List;
    } else {
      rawItems = [m];
    }
  } else {
    return (drafts: const [], cleanedJson: cleaned, parseError: 'Unexpected JSON root type');
  }

  final activeAccounts = accounts.where((a) => !a.isDisabled).toList();
  final accountPool = activeAccounts.isNotEmpty ? activeAccounts : accounts;
  final drafts = <VoiceTxDraft>[];

  for (var i = 0; i < rawItems.length; i++) {
    final item = rawItems[i];
    if (item is! Map) continue;
    final m = Map<String, dynamic>.from(item);

    // Amount
    double? amount;
    final rawAmt = m['amount'];
    if (rawAmt is num) {
      amount = rawAmt.toDouble();
    } else if (rawAmt is String) {
      amount = double.tryParse(rawAmt.replaceAll(RegExp(r'[₹,\s]|rs\.?|inr', caseSensitive: false), ''));
    }
    if (amount != null && (!amount.isFinite || amount == 0)) amount = null;

    // Type
    final typeStr = (m['type'] as String? ?? 'expense').trim().toLowerCase();
    final type = switch (typeStr) {
      'income' || 'credit' => TxnType.income,
      'transfer' || 'self_transfer' || 'self-transfer' => TxnType.transfer,
      _ => TxnType.expense,
    };

    // Account matching: exact ID first, then fuzzy name/lastFour match
    final acc = _resolveAccount(
      idOrName: (m['accountId'] ?? m['account'] ?? m['fromAccountId'] ?? m['fromAccount'])?.toString(),
      pool: accountPool,
    );
    final toAcc = type == TxnType.transfer
        ? _resolveAccount(
            idOrName: (m['toAccountId'] ?? m['toAccount'] ?? m['destinationAccountId'])?.toString(),
            pool: accountPool,
          )
        : null;

    // Category + subcategory matching (skipped for transfers)
    Category? cat;
    String? subcategory;
    String? suggestedCategory;
    String? suggestedSubcategory;

    if (type != TxnType.transfer) {
      final rawCatId = (m['categoryId'] ?? m['category'])?.toString();
      final rawSub = (m['subcategory'] ?? m['subCategory'])?.toString();
      cat = _resolveCategory(idOrName: rawCatId, type: type, categories: categories);
      if (cat != null && rawSub != null && rawSub.trim().isNotEmpty && rawSub.toLowerCase() != 'null') {
        final subLow = rawSub.trim().toLowerCase();
        final matchedSub = cat.subcategories.where((s) => s.toLowerCase() == subLow).firstOrNull;
        subcategory = matchedSub ?? rawSub.trim();
      }
      final rawSug = (m['suggestedCategory'] ?? m['suggested_category'])?.toString().trim();
      final rawSugSub = (m['suggestedSubcategory'] ?? m['suggested_subcategory'])?.toString().trim();
      if (cat == null && rawSug != null && rawSug.isNotEmpty && rawSug.toLowerCase() != 'null') {
        suggestedCategory = rawSug;
        if (rawSugSub != null && rawSugSub.isNotEmpty && rawSugSub.toLowerCase() != 'null') {
          suggestedSubcategory = rawSugSub;
        }
      }
    }

    // Note
    final rawNote = (m['note'] ?? m['merchant'] ?? m['description'] ?? '').toString().trim();
    final note = rawNote.toLowerCase() == 'null' ? '' : rawNote;

    // Date
    DateTime date = today;
    bool dateDetected = false;
    final rawDate = (m['date'] ?? '').toString().trim();
    if (rawDate.isNotEmpty && rawDate.toLowerCase() != 'null') {
      final parsed = _tryParseAiDate(rawDate);
      if (parsed != null) {
        date = parsed;
        dateDetected = true;
      }
    }

    // Optional statusWarning (e.g. Failed / Pending receipt)
    final rawWarn = (m['statusWarning'] ?? m['status_warning'])?.toString().trim();
    final statusWarning = (rawWarn != null && rawWarn.isNotEmpty && rawWarn.toLowerCase() != 'null')
        ? rawWarn
        : null;

    drafts.add(VoiceTxDraft(
      id: 'ai_${now.microsecondsSinceEpoch}_$i',
      amount: amount,
      type: type,
      accountId: acc?.id,
      toAccountId: toAcc?.id,
      categoryId: cat?.id,
      subcategory: subcategory,
      suggestedCategory: suggestedCategory,
      suggestedSubcategory: suggestedSubcategory,
      note: note,
      date: date,
      receiptPath: receiptPath,
      statusWarning: statusWarning,
      rawSegment: rawSegmentFallback.isNotEmpty ? rawSegmentFallback : cleaned,
      detectedFields: VoiceDetectedFields(
        amount: amount != null && amount > 0,
        type: m.containsKey('type'),
        account: acc != null,
        toAccount: type == TxnType.transfer && toAcc != null,
        category: cat != null,
        note: note.isNotEmpty,
        date: dateDetected,
      ),
    ));
  }

  return (
    drafts: drafts,
    cleanedJson: cleaned,
    parseError: drafts.isEmpty ? 'No transactions found in AI JSON output' : null,
  );
}

Account? _resolveAccount({required String? idOrName, required List<Account> pool}) {
  if (idOrName == null) return null;
  final q = idOrName.trim();
  if (q.isEmpty || q.toLowerCase() == 'null') return null;

  // 1. Exact id match
  final byId = pool.where((a) => a.id == q).firstOrNull;
  if (byId != null) return byId;

  // 2. Case-insensitive name match
  final qLow = q.toLowerCase();
  final byName = pool.where((a) => a.name.trim().toLowerCase() == qLow).firstOrNull;
  if (byName != null) return byName;

  // 3. Last 4 digits match
  final four = RegExp(r'([0-9]{4})$').firstMatch(q)?.group(1);
  if (four != null) {
    final byFour = pool.where((a) => (a.lastFour ?? '').endsWith(four)).firstOrNull;
    if (byFour != null) return byFour;
  }

  // 4. Shared fuzzy helper
  return findBestAccountForQuery(q, pool);
}

Category? _resolveCategory({
  required String? idOrName,
  required TxnType type,
  required List<Category> categories,
}) {
  if (idOrName == null) return null;
  final q = idOrName.trim();
  if (q.isEmpty || q.toLowerCase() == 'null') return null;

  final typed = categories.where((c) => c.type == type).toList();
  final byId = typed.where((c) => c.id == q).firstOrNull;
  if (byId != null) return byId;

  final qLow = q.toLowerCase();
  final byName = typed.where((c) => c.name.trim().toLowerCase() == qLow).firstOrNull;
  if (byName != null) return byName;

  return typed.where((c) => c.name.toLowerCase().contains(qLow) || qLow.contains(c.name.toLowerCase())).firstOrNull;
}

DateTime? _tryParseAiDate(String raw) {
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
  if (iso != null) {
    final y = int.tryParse(iso.group(1)!);
    final m = int.tryParse(iso.group(2)!);
    final d = int.tryParse(iso.group(3)!);
    if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      final lastDay = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, d.clamp(1, lastDay));
    }
  }
  final dmy = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})').firstMatch(raw);
  if (dmy != null) {
    final d = int.tryParse(dmy.group(1)!);
    final m = int.tryParse(dmy.group(2)!);
    final y = int.tryParse(dmy.group(3)!);
    if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      final lastDay = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, d.clamp(1, lastDay));
    }
  }
  return DateTime.tryParse(raw);
}
