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

  bool get isLocalAi =>
      engine.toLowerCase().contains('gemini') || engine.toLowerCase().contains('local ai');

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

/// Ultra-compact schema hint kept tiny to minimize Gemini Nano prefill/decode latency.
/// Omit null/unused keys so decoding stops as early as possible.
const String kLocalAiSchemaHint =
    'JSON array of objects. "note" is always required; other fields depend on the input (omit unknown/null keys). '
    'expense/income: {"type":"expense"|"income","amount":number,"account":"name","category":"name","subcategory":"name","suggestedCategory":"new readable name","suggestedSubcategory":"optional","note":"short title","date":"YYYY-MM-DD","statusWarning":"if Failed/Pending"}. '
    'transfer: {"type":"transfer","amount":number,"account":"source name","toAccount":"destination name","note":"short title","date":"YYYY-MM-DD","statusWarning":"if Failed/Pending"}.';

/// Builds a compact, UUID-free, high-speed system prompt grounded in the user's live
/// accounts/cards, categories/subcategories, current date, and primary currency.
///
/// Design notes:
/// - **Zero UUIDs** in the prompt: cuts input tokens for faster inference AND
///   prevents Gemini Nano from ever emitting random UUIDs as `suggestedCategory`.
/// - **Explicit per-type schemas**: shows exact JSON shape for `expense`, `income`,
///   and `transfer` so the model doesn't mix or invent fields.
/// - **Array-first output**: naturally handles 1 or multiple transactions in one sentence.
String buildLocalAiSystemPrompt({
  required List<Account> accounts,
  required List<Category> categories,
  required String primaryCurrency,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final todayStr = DateFormat('yyyy-MM-dd').format(now);
  final activeAccounts = accounts.where((a) => !a.isDisabled).toList();
  final accList = activeAccounts.take(40).map((a) {
    final lf = (a.lastFour != null && a.lastFour!.trim().isNotEmpty) ? ' *${a.lastFour}' : '';
    return '${a.name} (${a.group.name}$lf)';
  }).join(', ');

  String fmtCats(TxnType t, int maxCount) {
    final items = categories.where((c) => c.type == t).take(maxCount).map((c) {
      final subs = c.subcategories.isNotEmpty ? ' [${c.subcategories.join(', ')}]' : '';
      return '${c.name}$subs';
    }).toList();
    return items.isEmpty ? 'none' : items.join('; ');
  }

  return 'Return ONLY a JSON array of transactions (no markdown, no prose, no extra spaces in keys).\n'
      'Today: $todayStr | Currency: $primaryCurrency.\n'
      'Required field: "note" MUST always be generated (short clear title for every transaction). '
      'All other fields depend on the input — include them only when present or clearly implied; omit null/unknown/empty keys.\n'
      'FORMATS (omit fields not supported by input, except "note"):\n'
      '1. Expense: {"type":"expense","amount":number,"account":"exact name","category":"exact name","subcategory":"exact name","suggestedCategory":"new readable name","suggestedSubcategory":"optional","note":"required short title","date":"YYYY-MM-DD","statusWarning":"if Failed/Pending"}\n'
      '2. Income: {"type":"income","amount":number,"account":"exact name","category":"exact name","subcategory":"exact name","suggestedCategory":"new readable name","suggestedSubcategory":"optional","note":"required short title","date":"YYYY-MM-DD","statusWarning":"if Failed/Pending"}\n'
      '3. Transfer: {"type":"transfer","amount":number,"account":"source name","toAccount":"destination name","note":"required short title","date":"YYYY-MM-DD","statusWarning":"if Failed/Pending"}\n'
      'Rules: Always use exact human names from lists below (never invent IDs/UUIDs). '
      'For transfers, omit category fields. '
      'For expense/income, if no listed category fits, omit "category" and set human-readable "suggestedCategory" (and optional "suggestedSubcategory"). '
      'Split multiple transactions into separate array objects. '
      'Omit "date" if today. Ignore UTR/ref/phone/time numbers. On screenshots, set "statusWarning" if Failed/Pending and do not confuse ₹ with digit 7.\n'
      'ACCOUNTS: ${accList.isEmpty ? 'none' : accList}\n'
      'EXPENSE CATS: ${fmtCats(TxnType.expense, 35)}\n'
      'INCOME CATS: ${fmtCats(TxnType.income, 20)}\n'
      'Ex: [{"type":"expense","amount":20,"account":"HDFC","category":"Food","subcategory":"Chai","note":"Chai"},{"type":"income","amount":1000,"account":"HDFC","suggestedCategory":"Cashback","note":"Card cashback"},{"type":"transfer","amount":500,"account":"HDFC","toAccount":"SBI","note":"Self transfer"}]';
}

String buildLocalAiUserPrompt({String? text, bool isImage = false}) {
  final trimmed = (text ?? '').trim();
  if (isImage) {
    if (trimmed.isNotEmpty) {
      return 'Extract transaction(s) from this payment screenshot and return ONLY the JSON array following the system rules. Always generate "note"; include other fields only if present or implied. Hint: $trimmed';
    }
    return 'Extract transaction(s) from this payment screenshot and return ONLY the JSON array following the system rules. Always generate "note"; include other fields only if present or implied.';
  }
  if (trimmed.isEmpty) {
    return 'Parse any transaction(s) from this message and return ONLY the JSON array following the system rules. Always generate "note"; include other fields only if present or implied.';
  }
  return 'Parse the following message into transaction JSON array item(s) following the system rules. Always generate "note"; include other fields only if present or implied in the message.\nMessage: $trimmed';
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

final _uuidRe = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _internalIdRe = RegExp(
  r'^(?:cat|acc|exp|inc|trf|sub|tx|vd|ai|ocr|bm|bud|rec|sip)_[a-z0-9_-]{3,}$',
  caseSensitive: false,
);
final _hexHashRe = RegExp(r'^[0-9a-f]{10,}$', caseSensitive: false);
final _digitsOnlyRe = RegExp(r'^[0-9_\-\s]+$');

/// Filters out accidental UUIDs, hex hashes, or internal IDs so `suggestedCategory`
/// and `suggestedSubcategory` are always clean human-readable labels.
String? sanitizeSuggestedLabel(String? raw) {
  if (raw == null) return null;
  var s = raw.trim();
  if (s.isEmpty || s.toLowerCase() == 'null' || s.toLowerCase() == 'none') return null;
  if (_uuidRe.hasMatch(s) || _internalIdRe.hasMatch(s) || _hexHashRe.hasMatch(s) || _digitsOnlyRe.hasMatch(s)) {
    return null;
  }
  // Reject strings containing mostly random underscore/digit chunks like "cat_12ab_99"
  if (s.contains('_') && RegExp(r'\d{3,}').hasMatch(s)) return null;
  s = s.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length < 2) return null;
  if (s.length > 36) s = s.substring(0, 36).trim();
  return s[0].toUpperCase() + s.substring(1);
}

/// Parses Gemini Nano's JSON string into Ledgr [VoiceTxDraft] review cards.
/// Accepts:
/// - Raw JSON array `[...]` (preferred, handles 1 or many mixed expense/income/transfer items)
/// - Wrapped `{"transactions": [...]}` / `{"items": [...]}` / `{"entries": [...]}`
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

  Map<String, dynamic> normalizeMap(Map<dynamic, dynamic> raw) {
    final out = <String, dynamic>{};
    raw.forEach((k, v) {
      final nk = k.toString().trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      if (nk.isNotEmpty) out[nk] = v;
    });
    return out;
  }

  dynamic pick(Map<String, dynamic> nm, List<String> keys) {
    for (final k in keys) {
      if (nm.containsKey(k)) {
        final v = nm[k];
        if (v != null) return v;
      }
    }
    return null;
  }

  List<dynamic> rawItems;
  if (decoded is List) {
    rawItems = decoded;
  } else if (decoded is Map) {
    final root = normalizeMap(decoded);
    final listVal = pick(root, const ['transactions', 'items', 'entries', 'txns', 'data']);
    if (listVal is List) {
      rawItems = listVal;
    } else {
      rawItems = [decoded];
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
    final nm = normalizeMap(item);

    // Amount (support short & long keys, numeric or currency strings)
    double? amount;
    final rawAmt = pick(nm, const ['amount', 'amt', 'value', 'total', 'price']);
    if (rawAmt is num) {
      amount = rawAmt.toDouble();
    } else if (rawAmt is String) {
      amount = double.tryParse(
        rawAmt.replaceAll(RegExp(r'[₹,\s]|rs\.?|inr', caseSensitive: false), ''),
      );
    }
    if (amount != null && (!amount.isFinite || amount == 0)) amount = null;

    // Type (expense | income | transfer)
    final rawTypeVal = pick(nm, const ['type', 't', 'txntype', 'transactiontype']);
    final typeStr = (rawTypeVal ?? 'expense').toString().trim().toLowerCase();
    final type = switch (typeStr) {
      'income' || 'credit' || 'inc' => TxnType.income,
      'transfer' || 'selftransfer' || 'trf' => TxnType.transfer,
      _ => TxnType.expense,
    };

    // Account matching: exact ID, exact name, lastFour, then fuzzy helper
    final acc = _resolveAccount(
      idOrName: pick(nm, const ['account', 'accountid', 'from', 'fromaccount', 'fromaccountid', 'acc', 'sourceaccount', 'source'])
          ?.toString()
          .trim(),
      pool: accountPool,
    );
    final toAcc = type == TxnType.transfer
        ? _resolveAccount(
            idOrName: pick(nm, const ['toaccount', 'toaccountid', 'to', 'destinationaccount', 'destinationaccountid', 'targetaccount'])
                ?.toString()
                .trim(),
            pool: accountPool,
          )
        : null;

    // Category + subcategory matching (for expense AND income; skipped for transfers)
    Category? cat;
    String? subcategory;
    String? suggestedCategory;
    String? suggestedSubcategory;

    if (type != TxnType.transfer) {
      final rawCat = pick(nm, const ['category', 'categoryid', 'cat'])?.toString().trim();
      final rawSub = pick(nm, const ['subcategory', 'sub'])?.toString().trim();
      final resolved = _resolveCategoryAndSub(
        catQuery: rawCat,
        subQuery: rawSub,
        type: type,
        categories: categories,
      );
      cat = resolved.category;
      subcategory = resolved.subcategory;

      final rawSug = pick(nm, const ['suggestedcategory', 'sugcat', 'newcategory'])?.toString().trim();
      final rawSugSub = pick(nm, const ['suggestedsubcategory', 'sugsub', 'newsubcategory'])?.toString().trim();

      // Defensive recovery: if model accidentally put an existing category ID into suggestedCategory,
      // resolve it straight to the real category instead of displaying a UUID!
      if (cat == null && rawSug != null && rawSug.isNotEmpty) {
        final recovered = _resolveCategoryAndSub(
          catQuery: rawSug,
          subQuery: rawSugSub,
          type: type,
          categories: categories,
        );
        if (recovered.category != null) {
          cat = recovered.category;
          subcategory = recovered.subcategory;
        }
      }

      if (cat == null) {
        suggestedCategory = sanitizeSuggestedLabel(rawSug);
        // Also salvage rawCat if model wrote a clean human name for a new category into `category`
        if (suggestedCategory == null && rawCat != null) {
          suggestedCategory = sanitizeSuggestedLabel(rawCat);
        }
        suggestedSubcategory = sanitizeSuggestedLabel(rawSugSub);
      }
    }

    // Note
    final rawNote = (pick(nm, const ['note', 'merchant', 'description', 'title', 'memo', 'item']) ?? '')
        .toString()
        .trim();
    final note = rawNote.toLowerCase() == 'null' ? '' : rawNote;

    // Date
    DateTime date = today;
    bool dateDetected = false;
    final rawDate = (pick(nm, const ['date', 'txndate', 'day']) ?? '').toString().trim();
    if (rawDate.isNotEmpty && rawDate.toLowerCase() != 'null') {
      final parsed = _tryParseAiDate(rawDate);
      if (parsed != null) {
        date = parsed;
        dateDetected = true;
      }
    }

    // Optional statusWarning (e.g. Failed / Pending receipt)
    final rawWarn = (pick(nm, const ['statuswarning', 'warning', 'status']) ?? '').toString().trim();
    final statusWarning = (rawWarn.isNotEmpty &&
            rawWarn.toLowerCase() != 'null' &&
            !const {'success', 'successful', 'completed', 'paid', 'ok'}.contains(rawWarn.toLowerCase()))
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
        type: rawTypeVal != null,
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

  final byId = pool.where((a) => a.id == q).firstOrNull;
  if (byId != null) return byId;

  final qLow = q.toLowerCase();
  final byName = pool.where((a) => a.name.trim().toLowerCase() == qLow).firstOrNull;
  if (byName != null) return byName;

  final four = RegExp(r'([0-9]{4})$').firstMatch(q)?.group(1);
  if (four != null) {
    final byFour = pool.where((a) => (a.lastFour ?? '').endsWith(four)).firstOrNull;
    if (byFour != null) return byFour;
  }

  return findBestAccountForQuery(q, pool);
}

({Category? category, String? subcategory}) _resolveCategoryAndSub({
  required String? catQuery,
  required String? subQuery,
  required TxnType type,
  required List<Category> categories,
}) {
  final typed = categories.where((c) => c.type == type).toList();
  final q = (catQuery ?? '').trim();
  final sRaw = (subQuery ?? '').trim();
  final subClean = (sRaw.isNotEmpty && sRaw.toLowerCase() != 'null') ? sRaw : null;

  Category? matchedCat;
  String? matchedSub;

  if (q.isNotEmpty && q.toLowerCase() != 'null') {
    matchedCat = typed.where((c) => c.id == q).firstOrNull;
    final qLow = q.toLowerCase();
    matchedCat ??= typed.where((c) => c.name.trim().toLowerCase() == qLow).firstOrNull;
    // Check if the model put a subcategory name directly into `category`!
    if (matchedCat == null) {
      for (final c in typed) {
        final subHit = c.subcategories.where((s) => s.toLowerCase() == qLow).firstOrNull;
        if (subHit != null) {
          matchedCat = c;
          matchedSub = subHit;
          break;
        }
      }
    }
    matchedCat ??= typed
        .where((c) => c.name.toLowerCase().contains(qLow) || qLow.contains(c.name.toLowerCase()))
        .firstOrNull;
  }

  if (matchedCat != null && subClean != null) {
    final sLow = subClean.toLowerCase();
    final canonical = matchedCat.subcategories.where((s) => s.toLowerCase() == sLow).firstOrNull;
    matchedSub = canonical ?? sanitizeSuggestedLabel(subClean);
  }

  return (category: matchedCat, subcategory: matchedSub);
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
