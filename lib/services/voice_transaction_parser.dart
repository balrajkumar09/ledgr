import 'dart:math' as math;
import '../models/models.dart';

class VoiceDetectedFields {
  const VoiceDetectedFields({
    this.amount = false,
    this.type = false,
    this.account = false,
    this.toAccount = false,
    this.category = false,
    this.note = false,
    this.date = false,
  });

  final bool amount;
  final bool type;
  final bool account;
  final bool toAccount;
  final bool category;
  final bool note;
  final bool date;

  VoiceDetectedFields copyWith({
    bool? amount,
    bool? type,
    bool? account,
    bool? toAccount,
    bool? category,
    bool? note,
    bool? date,
  }) {
    return VoiceDetectedFields(
      amount: amount ?? this.amount,
      type: type ?? this.type,
      account: account ?? this.account,
      toAccount: toAccount ?? this.toAccount,
      category: category ?? this.category,
      note: note ?? this.note,
      date: date ?? this.date,
    );
  }
}

class VoiceTxDraft {
  const VoiceTxDraft({
    required this.id,
    this.amount,
    required this.type,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.subcategory,
    this.note = '',
    required this.date,
    required this.detectedFields,
    this.rawSegment = '',
    this.isSaved = false,
    this.receiptPath,
    this.statusWarning,
    this.suggestedCategory,
    this.suggestedSubcategory,
  });

  final String id;
  final double? amount;
  final TxnType type;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? subcategory;
  final String note;
  final DateTime date;
  final VoiceDetectedFields detectedFields;
  final String rawSegment;
  final bool isSaved;
  final String? receiptPath;
  final String? statusWarning;
  final String? suggestedCategory;
  final String? suggestedSubcategory;

  bool get hasRequiredFields {
    if (amount == null || amount! == 0) return false;
    if (accountId == null || accountId!.isEmpty) return false;
    if (type == TxnType.transfer) {
      if (toAccountId == null || toAccountId!.isEmpty || toAccountId == accountId) {
        return false;
      }
    }
    return true;
  }

  List<String> get missingRequiredLabels {
    final out = <String>[];
    if (amount == null || amount! == 0) out.add('Amount');
    if (accountId == null || accountId!.isEmpty) {
      out.add(type == TxnType.transfer ? 'From Account' : 'Account');
    }
    if (type == TxnType.transfer &&
        (toAccountId == null || toAccountId!.isEmpty || toAccountId == accountId)) {
      out.add('To Account');
    }
    return out;
  }

  VoiceTxDraft copyWith({
    double? amount,
    bool clearAmount = false,
    TxnType? type,
    String? accountId,
    bool clearAccountId = false,
    String? toAccountId,
    bool clearToAccountId = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? subcategory,
    bool clearSubcategory = false,
    String? note,
    DateTime? date,
    VoiceDetectedFields? detectedFields,
    String? rawSegment,
    bool? isSaved,
    String? receiptPath,
    bool clearReceiptPath = false,
    String? statusWarning,
    bool clearStatusWarning = false,
    String? suggestedCategory,
    bool clearSuggestedCategory = false,
    String? suggestedSubcategory,
    bool clearSuggestedSubcategory = false,
  }) {
    return VoiceTxDraft(
      id: id,
      amount: clearAmount ? null : (amount ?? this.amount),
      type: type ?? this.type,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      toAccountId: clearToAccountId ? null : (toAccountId ?? this.toAccountId),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      subcategory: clearSubcategory ? null : (subcategory ?? this.subcategory),
      note: note ?? this.note,
      date: date ?? this.date,
      detectedFields: detectedFields ?? this.detectedFields,
      rawSegment: rawSegment ?? this.rawSegment,
      isSaved: isSaved ?? this.isSaved,
      receiptPath: clearReceiptPath ? null : (receiptPath ?? this.receiptPath),
      statusWarning: clearStatusWarning ? null : (statusWarning ?? this.statusWarning),
      suggestedCategory: clearSuggestedCategory ? null : (suggestedCategory ?? this.suggestedCategory),
      suggestedSubcategory:
          clearSuggestedSubcategory ? null : (suggestedSubcategory ?? this.suggestedSubcategory),
    );
  }
}

/// Deterministic, 100% offline rule-based parser that converts natural Indian-English
/// speech transcripts into a list of [VoiceTxDraft] review objects.
///
/// Pipeline order:
/// A. Split multiple transactions (only when both sides contain an amount) + propagate shared payment method
/// B. Normalize & convert spoken number words to digits
/// C. Extract amount (+ strip currency tokens)
/// D. Detect transaction type (transfer -> income -> expense)
/// E. Extract relative date words
/// F. Match account / card (directional for transfer, prepositional + fuzzy/synonyms for expense/income)
/// G. Clean note & map to user's existing categories via local keyword dictionary
List<VoiceTxDraft> parseVoiceTransactions({
  required String transcript,
  required List<Account> accounts,
  required List<Category> categories,
  List<Txn> history = const [],
  DateTime? nowOverride,
}) {
  final raw = transcript.trim();
  if (raw.isEmpty) return const [];

  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final activeAccounts = accounts.where((a) => !a.isDisabled).toList();
  final accountPool = activeAccounts.isNotEmpty ? activeAccounts : accounts;

  // Step A (pre-pass): normalize spoken numbers inside "hundred and fifty" so splitting
  // never breaks a compound number, then split into candidate transaction segments.
  final normalizedFull = _convertSpokenNumbers(_preNormalize(raw));
  final segments = _splitTransactionSegments(normalizedFull);
  if (segments.isEmpty) return const [];

  final drafts = <VoiceTxDraft>[];
  String? sharedTrailingAccountId;
  bool canPropagateTrailing = false;

  for (var i = 0; i < segments.length; i++) {
    final seg = segments[i];
    final parsed = _parseSingleSegment(
      rawSegment: seg,
      id: 'vd_${now.microsecondsSinceEpoch}_$i',
      today: today,
      accounts: accountPool,
      categories: categories,
      history: history,
    );
    drafts.add(parsed.draft);
    if (i == segments.length - 1 &&
        parsed.draft.type != TxnType.transfer &&
        parsed.draft.detectedFields.account &&
        parsed.draft.accountId != null &&
        parsed.usedSharedStylePrep) {
      sharedTrailingAccountId = parsed.draft.accountId;
      canPropagateTrailing = true;
    }
  }

  // Step A (post-pass): propagate a shared trailing payment method (e.g.
  // "coffee 120 and metro 40 using UPI") to preceding segments without an account.
  if (canPropagateTrailing && sharedTrailingAccountId != null && drafts.length > 1) {
    for (var i = 0; i < drafts.length - 1; i++) {
      final d = drafts[i];
      if (!d.detectedFields.account && d.accountId == null && d.type != TxnType.transfer) {
        drafts[i] = d.copyWith(
          accountId: sharedTrailingAccountId,
          detectedFields: d.detectedFields.copyWith(account: true),
        );
      }
    }
  }

  return drafts;
}

String _preNormalize(String input) {
  var s = input.toLowerCase().trim();
  // Replace en/em dashes and slashes that act as spaces
  s = s.replaceAll(RegExp(r'[–—]+'), ' ');
  // Normalize currency shorthand like "rs.500" -> "rs 500", "₹1,200" -> "₹ 1,200"
  s = s.replaceAllMapped(RegExp(r'(₹|\brs\.?|\binr)\s*(?=\d)'), (m) => '${m.group(1)} ');
  // Collapse whitespace
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

// ---------- STEP A: SEGMENT SPLITTING ----------

final _amountQuickRe = RegExp(
  r'(?:₹|\brs\.?|\binr\b)?\s*\d+(?:,\d{2,3})*(?:\.\d+)?',
  caseSensitive: false,
);

bool _containsAmount(String segment) => _amountQuickRe.hasMatch(segment);

List<String> _splitTransactionSegments(String text) {
  // Replace ", and " with a uniform delimiter before tokenizing.
  final delimiterRe = RegExp(r'(?:,\s*(?:and|also|then)\s+|\s*;\s*|\s*,\s*|\s+\band\b\s+|\s+\bthen\b\s+|\s+\balso\b\s+)', caseSensitive: false);

  final pieces = <String>[];
  var lastEnd = 0;
  for (final m in delimiterRe.allMatches(text)) {
    final part = text.substring(lastEnd, m.start).trim();
    final delim = m.group(0)!;
    if (part.isNotEmpty) pieces.add(part);
    pieces.add('__DELIM__$delim');
    lastEnd = m.end;
  }
  final tail = text.substring(lastEnd).trim();
  if (tail.isNotEmpty) pieces.add(tail);

  if (pieces.isEmpty) return const [];

  // Recombine parts where either side of a delimiter lacks an amount
  // (e.g. "bread and butter 50" stays ONE segment; "1,200" was never split because
  // `,` inside numbers has no space? WAIT: protect digits around comma!).
  final merged = <String>[];
  var buf = pieces.first.startsWith('__DELIM__') ? '' : pieces.first;

  for (var i = 1; i < pieces.length; i++) {
    final token = pieces[i];
    if (token.startsWith('__DELIM__')) {
      final rawDelim = token.substring(9);
      final next = (i + 1 < pieces.length && !pieces[i + 1].startsWith('__DELIM__'))
          ? pieces[++i]
          : '';
      // Never split inside comma-formatted numbers like "1,200" or "1,25,000".
      final isNumericComma = rawDelim == ',' &&
          RegExp(r'\d$').hasMatch(buf) &&
          RegExp(r'^\d{2,3}(?:\b|,|\.)').hasMatch(next);
      if (isNumericComma) {
        buf = '$buf,$next';
        continue;
      }
      // Look ahead to see if the remaining combined tail after this delimiter has an amount.
      final leftHasAmt = _containsAmount(buf);
      final rightHasAmt = _containsAmount(next);
      if (leftHasAmt && rightHasAmt) {
        if (buf.trim().isNotEmpty) merged.add(buf.trim());
        buf = next;
      } else {
        final glue = rawDelim.trim() == ',' ? ', ' : ' ${rawDelim.trim()} ';
        buf = next.isEmpty ? buf : '$buf$glue$next';
      }
    } else {
      buf = buf.isEmpty ? token : '$buf $token';
    }
  }
  if (buf.trim().isNotEmpty) merged.add(buf.trim());
  return merged;
}

// ---------- STEP B: SPOKEN NUMBERS ----------

const Map<String, int> _kOnes = {
  'zero': 0,
  'oh': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
};

const Map<String, int> _kTens = {
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};

const Map<String, int> _kScales = {
  'hundred': 100,
  'thousand': 1000,
  'k': 1000,
  'lakh': 100000,
  'lakhs': 100000,
  'lac': 100000,
  'lacs': 100000,
};

String _convertSpokenNumbers(String input) {
  var s = input;
  // Special shorthand phrases first
  s = s.replaceAllMapped(RegExp(r'\bhalf\s+(?:a\s+)?(?:k|thousand)\b'), (_) => '500');
  s = s.replaceAllMapped(RegExp(r'\bhalf\s+(?:a\s+)?lakh\b'), (_) => '50000');
  s = s.replaceAllMapped(RegExp(r'\b(\d+(?:\.\d+)?)\s*k\b'), (m) {
    final v = double.tryParse(m.group(1)!);
    if (v == null) return m.group(0)!;
    final n = (v * 1000).round();
    return '$n';
  });
  s = s.replaceAllMapped(RegExp(r'\b(\d+(?:\.\d+)?)\s*(?:lakh|lakhs|lac|lacs)\b'), (m) {
    final v = double.tryParse(m.group(1)!);
    if (v == null) return m.group(0)!;
    final n = (v * 100000).round();
    return '$n';
  });
  s = s.replaceAllMapped(RegExp(r'\b(\d+(?:\.\d+)?)\s*hundred\b'), (m) {
    final v = double.tryParse(m.group(1)!);
    if (v == null) return m.group(0)!;
    final n = (v * 100).round();
    return '$n';
  });
  s = s.replaceAllMapped(RegExp(r'\b(\d+(?:\.\d+)?)\s*thousand\b'), (m) {
    final v = double.tryParse(m.group(1)!);
    if (v == null) return m.group(0)!;
    final n = (v * 1000).round();
    return '$n';
  });

  // Token-based spoken word sequence conversion
  final tokens = s.split(' ');
  final out = <String>[];
  var i = 0;

  bool isNumWord(String t) =>
      _kOnes.containsKey(t) || _kTens.containsKey(t) || _kScales.containsKey(t);

  while (i < tokens.length) {
    final t = tokens[i];
    if (!isNumWord(t) || t == 'k') {
      out.add(t);
      i++;
      continue;
    }

    // Consume a contiguous number-word span (allowing "and" only between scale and smaller number)
    var total = 0;
    var current = 0;
    var startIdx = i;
    var consumed = 0;

    while (i < tokens.length) {
      final w = tokens[i];
      if (w == 'and' &&
          consumed > 0 &&
          (i + 1 < tokens.length) &&
          (_kOnes.containsKey(tokens[i + 1]) || _kTens.containsKey(tokens[i + 1])) &&
          (total > 0 || current >= 100)) {
        i++;
        continue;
      }
      if (_kOnes.containsKey(w)) {
        final val = _kOnes[w]!;
        // Indian spoken style: "one fifty" -> 150, "twelve fifty" -> 1250
        if (current > 0 && current <= 99 && val >= 10 && i > startIdx) {
          current = current * 100 + val;
        } else {
          current += val;
        }
        consumed++;
        i++;
      } else if (_kTens.containsKey(w)) {
        final val = _kTens[w]!;
        // Indian spoken style: "one fifty" (1 then 50) -> 150, "two fifty" -> 250
        if (current > 0 && current < 20 && i > startIdx && _kOnes.containsKey(tokens[i - 1])) {
          current = current * 100 + val;
        } else {
          current += val;
        }
        consumed++;
        i++;
      } else if (_kScales.containsKey(w)) {
        final scale = _kScales[w]!;
        if (current == 0) current = 1;
        if (scale == 100) {
          current *= 100;
        } else {
          total += current * scale;
          current = 0;
        }
        consumed++;
        i++;
      } else {
        break;
      }
    }

    final sum = total + current;
    // Avoid swallowing standalone "one" if followed by nothing numeric and no currency word?
    // Still convert when >= 1 because standalone spoken amounts like "five" or "twenty" are valid.
    if (consumed > 0 && sum > 0) {
      out.add('$sum');
    } else {
      for (var k = startIdx; k < i; k++) {
        out.add(tokens[k]);
      }
    }
  }
  return out.join(' ');
}

// ---------- SINGLE SEGMENT PARSER (STEPS C -> G) ----------

class _SegmentParseResult {
  const _SegmentParseResult({
    required this.draft,
    required this.usedSharedStylePrep,
  });

  final VoiceTxDraft draft;
  final bool usedSharedStylePrep;
}

_SegmentParseResult _parseSingleSegment({
  required String rawSegment,
  required String id,
  required DateTime today,
  required List<Account> accounts,
  required List<Category> categories,
  required List<Txn> history,
}) {
  var work = _convertSpokenNumbers(_preNormalize(rawSegment));

  // Step C: Amount extraction
  double? amount;
  var amountDetected = false;
  final amtRe = RegExp(
    r'(?:(₹|rs\.?|rupees?|inr|bucks)\s*)?(\d+(?:,\d{2,3})*(?:\.\d+)?)(?:\s*(₹|rs\.?|rupees?|inr|bucks|only))?',
    caseSensitive: false,
  );
  final amtMatch = amtRe.firstMatch(work);
  if (amtMatch != null) {
    final numStr = amtMatch.group(2)!.replaceAll(',', '');
    final val = double.tryParse(numStr);
    if (val != null && val > 0 && val.isFinite) {
      amount = val;
      amountDetected = true;
      work = '${work.substring(0, amtMatch.start)} ${work.substring(amtMatch.end)}'
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
  }

  // Step D: Transaction type (transfer -> income -> expense)
  final origLower = work;
  final isTransfer = RegExp(
        r'\b(transfer|transferred|transferring|sent to|send to|moved|move|self transfer|deposit|deposited|withdrew|withdraw|paid card|cc bill|bill payment)\b',
      ).hasMatch(origLower) ||
      RegExp(r'\bfrom\s+\S+(?:\s+\S+)?\s+to\s+\S+').hasMatch(origLower);

  final isIncome = !isTransfer &&
      RegExp(
        r'\b(received|receive|credited|credit|got|earned|earn|salary|refund|refunded|cashback|bonus|dividend|interest|reimbursement|reimbursed)\b',
      ).hasMatch(origLower);

  final TxnType type = isTransfer
      ? TxnType.transfer
      : (isIncome ? TxnType.income : TxnType.expense);

  // Step E: Relative date extraction
  var date = today;
  var dateDetected = false;
  final datePatterns = <(RegExp, int)>[
    (RegExp(r'\bday before yesterday\b'), -2),
    (RegExp(r'\byesterday\b'), -1),
    (RegExp(r'\blast night\b'), -1),
    (RegExp(r'\btoday\b'), 0),
    (RegExp(r'\btonight\b'), 0),
  ];
  for (final (re, delta) in datePatterns) {
    if (re.hasMatch(work)) {
      date = DateTime(today.year, today.month, today.day + delta);
      dateDetected = true;
      work = work.replaceAll(re, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      break;
    }
  }

  // Step F: Account / Card matching
  String? accountId;
  String? toAccountId;
  var accountDetected = false;
  var toAccountDetected = false;
  var usedSharedStylePrep = false;

  if (type == TxnType.transfer) {
    // Pattern 1: "from <A> to <B>"
    final fromToRe = RegExp(r'\bfrom\s+(.+?)\s+(?:to|into)\s+(.+?)(?=$|\s+(?:for|via|on|note|at)\b)');
    // Pattern 2: "into <B> from <A>"
    final intoFromRe = RegExp(r'\b(?:into|to)\s+(.+?)\s+from\s+(.+?)(?=$|\s+(?:for|via|on|note|at)\b)');
    // Pattern 3: "<A> to <B>"
    final simpleToRe = RegExp(r'\b([a-z0-9][a-z0-9\s]{0,24}?)\s+to\s+([a-z0-9][a-z0-9\s]{0,24}?)$');

    String? srcPhrase;
    String? dstPhrase;
    RegExpMatch? dirMatch;

    if ((dirMatch = fromToRe.firstMatch(work)) != null) {
      srcPhrase = dirMatch!.group(1);
      dstPhrase = dirMatch.group(2);
    } else if ((dirMatch = intoFromRe.firstMatch(work)) != null) {
      dstPhrase = dirMatch!.group(1);
      srcPhrase = dirMatch.group(2);
    } else if ((dirMatch = simpleToRe.firstMatch(work)) != null) {
      srcPhrase = dirMatch!.group(1);
      dstPhrase = dirMatch.group(2);
    }

    if (dirMatch != null) {
      final srcAcc = srcPhrase != null ? _matchAccount(srcPhrase, accounts) : null;
      final dstAcc = dstPhrase != null ? _matchAccount(dstPhrase, accounts) : null;
      if (srcAcc != null) {
        accountId = srcAcc.id;
        accountDetected = true;
      }
      if (dstAcc != null && dstAcc.id != accountId) {
        toAccountId = dstAcc.id;
        toAccountDetected = true;
      } else if (dstAcc != null && accountId == null) {
        toAccountId = dstAcc.id;
        toAccountDetected = true;
      }
      if (srcAcc != null || dstAcc != null) {
        work = '${work.substring(0, dirMatch.start)} ${work.substring(dirMatch.end)}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
    } else {
      // Single-sided transfer mention: e.g. "withdrew 500 from HDFC" or "paid card Axis"
      final fromOnly = RegExp(r'\bfrom\s+(.+)$').firstMatch(work);
      if (fromOnly != null) {
        final src = _matchAccount(fromOnly.group(1)!, accounts);
        if (src != null) {
          accountId = src.id;
          accountDetected = true;
          work = work.substring(0, fromOnly.start).trim();
        }
      }
    }
  } else {
    // Expense or Income: look for payment prepositions first, keeping each prepositional
    // clause separate (so "on uber via cash" evaluates "via cash" independently of "on uber").
    final prepRe = RegExp(
      r'\b(paid via|using|via|through|from|into|in|on|by|with)\s+(.+?)(?=\s+(?:paid via|using|via|through|from|into|in|on|by|with)\b|$)',
      caseSensitive: false,
    );
    final candidates = prepRe.allMatches(work).toList().reversed;
    for (final m in candidates) {
      final prep = m.group(1)!.toLowerCase();
      final tail = m.group(2)!.trim();
      final hit = _matchAccountWithSpan(tail, accounts);
      if (hit != null) {
        accountId = hit.account.id;
        accountDetected = true;
        usedSharedStylePrep = const {'using', 'via', 'through', 'paid via', 'by', 'with'}.contains(prep);
        final removeEnd = m.start + m.group(0)!.indexOf(tail) + hit.consumedLength;
        work = '${work.substring(0, m.start)} ${work.substring(removeEnd)}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        break;
      }
    }
    if (!accountDetected) {
      // Preposition-free fallback: e.g. "coffee 120 HDFC Bank", "chai 20 axis", "uber 300 gpay".
      // Scans right-to-left (longest span first) using strict exact/core/synonym matching
      // (no aggressive Levenshtein guessing) so normal item words never false-match accounts.
      final direct = _matchDirectAccountInText(work, accounts);
      if (direct != null) {
        accountId = direct.account.id;
        accountDetected = true;
        usedSharedStylePrep = direct.atEnd;
        work = '${work.substring(0, direct.start)} ${work.substring(direct.end)}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
    }
  }

  // Step G: Note cleanup & historical + keyword-based Category/Subcategory mapping
  final note = _cleanNote(work, type: type);
  final noteDetected = note.isNotEmpty;

  String? categoryId;
  String? subcategory;
  var categoryDetected = false;
  if (type != TxnType.transfer) {
    final catMatch = _matchCategory(
      note: note,
      fallbackText: rawSegment,
      type: type,
      categories: categories,
      history: history,
    );
    if (catMatch != null) {
      categoryId = catMatch.categoryId;
      subcategory = catMatch.subcategory;
      categoryDetected = true;
    }
  }

  return _SegmentParseResult(
    draft: VoiceTxDraft(
      id: id,
      amount: amount,
      type: type,
      accountId: accountId,
      toAccountId: toAccountId,
      categoryId: categoryId,
      subcategory: subcategory,
      note: note,
      date: date,
      rawSegment: rawSegment,
      detectedFields: VoiceDetectedFields(
        amount: amountDetected,
        type: true,
        account: accountDetected,
        toAccount: toAccountDetected,
        category: categoryDetected,
        note: noteDetected,
        date: dateDetected,
      ),
    ),
    usedSharedStylePrep: usedSharedStylePrep,
  );
}

// ---------- FUZZY ACCOUNT MATCHING ----------

const Set<String> _kAccountFillers = {
  'card',
  'cards',
  'credit',
  'debit',
  'account',
  'acc',
  'a/c',
  'bank',
  'wallet',
  'app',
  'my',
  'the',
};

String _stripAccountFillers(String s) {
  final tokens = s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty && !_kAccountFillers.contains(t));
  return tokens.join(' ');
}

Account? _matchAccount(String phrase, List<Account> accounts) {
  return _matchAccountWithSpan(phrase, accounts)?.account;
}

/// Scans [text] without requiring prepositions like `using` / `via` to detect explicit
/// account/bank names (e.g. `"coffee hdfc bank"` -> matches `"hdfc bank"`).
/// Uses strict exact/core/synonym matching only (no Levenshtein typo guessing) to avoid
/// false positives on regular expense notes.
({Account account, int start, int end, bool atEnd})? _matchDirectAccountInText(
  String text,
  List<Account> accounts,
) {
  if (accounts.isEmpty || text.trim().isEmpty) return null;
  final tokenMatches = RegExp(r'[a-z0-9]+', caseSensitive: false).allMatches(text).toList();
  if (tokenMatches.isEmpty) return null;

  const synonyms = {'cash', 'upi', 'gpay', 'google pay', 'phonepe', 'phone pe', 'paytm', 'bhim'};
  final maxSpan = math.min(4, tokenMatches.length);

  // Prefer longest span first, scanning from right to left (trailing bank mention wins).
  for (var len = maxSpan; len >= 1; len--) {
    for (var startIdx = tokenMatches.length - len; startIdx >= 0; startIdx--) {
      final first = tokenMatches[startIdx];
      final last = tokenMatches[startIdx + len - 1];
      final slice = text.substring(first.start, last.end).toLowerCase();
      final coreSlice = _stripAccountFillers(slice);
      if (coreSlice.isEmpty || coreSlice.length < 2) continue;

      Account? best;
      var bestScore = -1;

      for (final a in accounts) {
        final nameLow = a.name.trim().toLowerCase();
        final coreName = _stripAccountFillers(a.name);
        if (nameLow.isEmpty) continue;

        // 1. Exact full name or exact stripped core name match
        if (slice == nameLow) {
          const score = 1000;
          if (score > bestScore) {
            bestScore = score;
            best = a;
          }
          continue;
        }
        if (coreName.isNotEmpty && coreSlice == coreName) {
          // Prefer exact word match + slight bonus for exact token count match
          final rawBonus = nameLow.split(RegExp(r'\s+')).length == len ? 50 : 0;
          final score = 800 + rawBonus;
          if (score > bestScore) {
            bestScore = score;
            best = a;
          }
          continue;
        }
        // 2. Multi-word account name matching its leading distinctive word(s)
        //    e.g. spoken "hdfc" when account is "HDFC Savings" or "hdfc bank" when account is "HDFC"
        if (len == 1 &&
            coreName.isNotEmpty &&
            coreSlice.length >= 3 &&
            coreName.split(' ').first == coreSlice) {
          // Only trigger if the user didn't also have another word of the same name right beside it
          final score = 500 - (coreName.length - coreSlice.length).clamp(0, 40);
          if (score > bestScore) {
            bestScore = score;
            best = a;
          }
        }
      }

      // 3. Explicit payment synonyms (cash, gpay, phonepe, paytm, bhim, upi)
      if (best == null && (synonyms.contains(slice) || synonyms.contains(coreSlice))) {
        final syn = synonyms.contains(coreSlice) ? coreSlice : slice;
        if (syn == 'cash') {
          best = accounts.where((a) => a.name.toLowerCase().contains('cash')).firstOrNull ??
              accounts.where((a) => a.group == AccountGroup.cash).firstOrNull;
        } else {
          final alt = syn == 'google pay' ? 'gpay' : syn;
          best = accounts
                  .where((a) => a.name.toLowerCase().contains(syn) || a.name.toLowerCase().contains(alt))
                  .firstOrNull ??
              accounts.where((a) => a.name.toLowerCase().contains('upi')).firstOrNull ??
              (syn == 'upi'
                  ? accounts.where((a) => a.group == AccountGroup.wallet).firstOrNull
                  : null);
        }
      }

      if (best != null) {
        // Also swallow any immediately trailing account filler words (e.g. "bank", "card", "account")
        var endIdx = startIdx + len - 1;
        while (endIdx + 1 < tokenMatches.length &&
            _kAccountFillers.contains(tokenMatches[endIdx + 1].group(0)!.toLowerCase())) {
          endIdx++;
        }
        final endChar = tokenMatches[endIdx].end;
        return (
          account: best,
          start: first.start,
          end: endChar,
          atEnd: endIdx == tokenMatches.length - 1,
        );
      }
    }
  }
  return null;
}

({Account account, int consumedLength})? _matchAccountWithSpan(
  String phrase,
  List<Account> accounts,
) {
  if (accounts.isEmpty) return null;
  final rawWords = phrase.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (rawWords.isEmpty) return null;

  // Test longest prefix first (up to 4 words) to grab full bank/card names without
  // swallowing trailing filler words like "yesterday" or unrelated notes.
  final maxWords = math.min(4, rawWords.length);
  for (var len = maxWords; len >= 1; len--) {
    final slice = rawWords.take(len).join(' ');
    final sliceLower = slice.toLowerCase();
    final sliceCore = _stripAccountFillers(slice);
    // Reject pure filler slices like "card" or "account"
    if (sliceCore.isEmpty) continue;

    final acc = _findBestAccountForQuery(sliceLower, sliceCore, accounts);
    if (acc != null) {
      // Also consume immediately following account filler word(s) like "card" / "bank" / "account"
      var endLen = len;
      while (endLen < rawWords.length &&
          _kAccountFillers.contains(rawWords[endLen].toLowerCase().replaceAll(RegExp(r'[^a-z]'), ''))) {
        endLen++;
      }
      final consumedText = rawWords.take(endLen).join(' ');
      final idx = phrase.indexOf(rawWords.first);
      final consumedLength = idx >= 0 ? idx + consumedText.length : consumedText.length;
      return (account: acc, consumedLength: consumedLength.clamp(0, phrase.length));
    }
  }
  return null;
}

Account? _findBestAccountForQuery(String rawQ, String coreQ, List<Account> accounts) {
  // 1. Exact case-insensitive match
  for (final a in accounts) {
    final name = a.name.trim().toLowerCase();
    final coreName = _stripAccountFillers(a.name);
    if (name == rawQ || (coreName.isNotEmpty && coreName == coreQ)) return a;
  }

  // 2. Generic payment synonyms (cash, gpay, phonepe, paytm, bhim, upi)
  if (coreQ == 'cash') {
    final byName = accounts.where((a) => a.name.toLowerCase().contains('cash')).firstOrNull;
    if (byName != null) return byName;
    return accounts.where((a) => a.group == AccountGroup.cash).firstOrNull;
  }
  const upiSynonyms = {'upi', 'gpay', 'google pay', 'phonepe', 'phone pe', 'paytm', 'bhim'};
  if (upiSynonyms.contains(coreQ) || upiSynonyms.contains(rawQ)) {
    final target = coreQ == 'google pay' ? 'gpay' : coreQ;
    final exactSyn = accounts
        .where((a) =>
            a.name.toLowerCase().contains(coreQ) || a.name.toLowerCase().contains(target))
        .firstOrNull;
    if (exactSyn != null) return exactSyn;
    final anyUpi = accounts.where((a) => a.name.toLowerCase().contains('upi')).firstOrNull;
    if (anyUpi != null) return anyUpi;
    if (coreQ == 'upi') {
      return accounts.where((a) => a.group == AccountGroup.wallet).firstOrNull;
    }
  }

  // 3. Word-boundary substring match (preferring shorter/closer account name, credit card
  //    preference when user literally spoke "card"!).
  final spokeCard = RegExp(r'\b(card|credit|cc)\b').hasMatch(rawQ);
  Account? bestSub;
  var bestScore = -1;
  for (final a in accounts) {
    final nameLower = a.name.toLowerCase();
    final coreName = _stripAccountFillers(a.name);
    if (coreQ.length < 2) continue;
    final matchInName = RegExp(r'\b' + RegExp.escape(coreQ) + r'\b').hasMatch(nameLower) ||
        (coreName.isNotEmpty && coreName.contains(coreQ));
    if (!matchInName) continue;
    var score = 100 - (nameLower.length - coreQ.length).abs().clamp(0, 60);
    if (spokeCard && a.group == AccountGroup.creditCard) score += 25;
    if (!spokeCard && a.group == AccountGroup.bank) score += 10;
    if (score > bestScore) {
      bestScore = score;
      bestSub = a;
    }
  }
  if (bestSub != null) return bestSub;

  // 4. Levenshtein fuzzy match for slight STT typos (e.g. "acis" -> "Axis", "hdtc" -> "HDFC")
  if (coreQ.length >= 3) {
    Account? bestFuzzy;
    var bestDist = 999;
    for (final a in accounts) {
      final tokens = _stripAccountFillers(a.name).split(RegExp(r'\s+')).where((t) => t.length >= 3);
      for (final tok in tokens) {
        final d = _levenshtein(coreQ, tok);
        final maxAllowed = math.min(2, (tok.length / 3).floor());
        if (d <= maxAllowed && d < bestDist) {
          bestDist = d;
          bestFuzzy = a;
        }
      }
    }
    if (bestFuzzy != null) return bestFuzzy;
  }

  return null;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  final prev = List<int>.generate(b.length + 1, (j) => j);
  final curr = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      curr[j] = math.min(
        math.min(curr[j - 1] + 1, prev[j] + 1),
        prev[j - 1] + cost,
      );
    }
    for (var j = 0; j <= b.length; j++) {
      prev[j] = curr[j];
    }
  }
  return prev[b.length];
}

// ---------- NOTE CLEANUP & CATEGORY KEYWORD DICTIONARY ----------

const Set<String> _kNoteFillers = {
  'for',
  'at',
  'spent',
  'spend',
  'paid',
  'pay',
  'bought',
  'buy',
  'purchased',
  'purchase',
  'got',
  'received',
  'receive',
  'credited',
  'earned',
  'earn',
  'transferred',
  'transfer',
  'transferring',
  'moved',
  'move',
  'sent',
  'send',
  'deposited',
  'deposit',
  'withdrew',
  'withdraw',
  'from',
  'to',
  'into',
  'using',
  'via',
  'through',
  'in',
  'on',
  'by',
  'with',
  'a',
  'an',
  'the',
  'my',
  'me',
  'rupees',
  'rupee',
  'rs',
  'inr',
  'bucks',
  'only',
  'self',
};

String _cleanNote(String raw, {required TxnType type}) {
  final tokens = raw
      .replaceAll(RegExp(r'[^a-zA-Z0-9\s&/-]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();

  // Strip leading and trailing filler words, plus verb fillers anywhere.
  final kept = <String>[];
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i].toLowerCase();
    // Keep "and" only when it sits between two meaningful content words (e.g. "bread and butter")
    if (t == 'and') {
      if (kept.isNotEmpty && i + 1 < tokens.length && !_kNoteFillers.contains(tokens[i + 1].toLowerCase())) {
        kept.add('and');
      }
      continue;
    }
    if (_kNoteFillers.contains(t)) continue;
    kept.add(t);
  }

  while (kept.isNotEmpty && kept.last == 'and') {
    kept.removeLast();
  }
  if (kept.isEmpty) {
    return type == TxnType.transfer ? '' : '';
  }
  final joined = kept.join(' ').trim();
  return joined[0].toUpperCase() + joined.substring(1);
}

const List<({List<String> keywords, List<String> catNames})> _kCategoryRules = [
  // Food & Drinks
  (
    keywords: [
      'chai', 'tea', 'coffee', 'cafe', 'starbucks', 'breakfast', 'lunch', 'dinner',
      'meal', 'food', 'snack', 'snacks', 'swiggy', 'zomato', 'pizza', 'dominos',
      'burger', 'kfc', 'mcdonalds', 'subway', 'biryani', 'dosa', 'idli', 'momos',
      'restaurant', 'dining', 'canteen', 'bakery', 'cake', 'icecream', 'dessert',
      'juice', 'lassi', 'water', 'cold drink', 'beer', 'drinks', 'bar', 'pub',
    ],
    catNames: ['food', 'dining', 'drinks', 'restaurant', 'eat', 'cafe'],
  ),
  // Groceries
  (
    keywords: [
      'grocery', 'groceries', 'blinkit', 'zepto', 'instamart', 'bigbasket', 'dmart',
      'jiomart', 'milk', 'vegetable', 'vegetables', 'veggies', 'fruits', 'fruit',
      'bread', 'butter', 'eggs', 'rice', 'atta', 'dal', 'oil', 'supermarket', 'ration',
    ],
    catNames: ['groceries', 'grocery', 'supermarket', 'household', 'food'],
  ),
  // Transport / Travel
  (
    keywords: [
      'auto', 'rickshaw', 'uber', 'ola', 'rapido', 'cab', 'taxi', 'metro', 'train',
      'irctc', 'bus', 'redbus', 'petrol', 'diesel', 'fuel', 'gas', 'ev', 'charging',
      'parking', 'toll', 'fastag', 'flight', 'indigo', 'airindia', 'travel', 'trip',
      'hotel', 'airbnb', 'makemytrip', 'goibibo', 'commute', 'bike', 'car',
    ],
    catNames: ['transport', 'commute', 'travel', 'cab', 'fuel', 'vehicle'],
  ),
  // Entertainment & Subscriptions
  (
    keywords: [
      'movie', 'cinema', 'pvr', 'inox', 'bookmyshow', 'netflix', 'prime', 'hotstar',
      'jiohotstar', 'sonyliv', 'zee5', 'spotify', 'youtube', 'yt music', 'apple music',
      'subscription', 'ott', 'game', 'gaming', 'steam', 'ps5', 'concert', 'event',
      'claude', 'chatgpt', 'openai', 'gemini', 'perplexity',
    ],
    catNames: ['entertainment', 'subscription', 'streaming', 'ott', 'movies', 'media', 'leisure'],
  ),
  // Shopping
  (
    keywords: [
      'amazon', 'flipkart', 'myntra', 'ajio', 'meesho', 'nykaa', 'shopping', 'clothes',
      'shirt', 'jeans', 'shoes', 'dress', 'jacket', 'watch', 'electronics', 'phone',
      'laptop', 'charger', 'earbuds', 'headphones', 'croma', 'lenskart', 'decathlon', 'ikea',
    ],
    catNames: ['shopping', 'apparel', 'fashion', 'lifestyle', 'electronics'],
  ),
  // Bills & Utilities
  (
    keywords: [
      'electricity', 'power', 'bill', 'wifi', 'broadband', 'internet', 'fiber',
      'airtel', 'jio', 'vi', 'vodafone', 'recharge', 'mobile', 'dth', 'tata play',
      'cylinder', 'lpg', 'water bill', 'maintenance', 'society',
    ],
    catNames: ['bills', 'utilities', 'utility', 'recharge', 'internet', 'telecom'],
  ),
  // Rent & Home
  (
    keywords: ['rent', 'house rent', 'flat', 'maid', 'cook', 'cleaning', 'laundry', 'repair', 'plumber', 'electrician', 'furniture'],
    catNames: ['rent', 'home', 'housing', 'household'],
  ),
  // Health & Fitness
  (
    keywords: ['doctor', 'hospital', 'clinic', 'medicine', 'pharmacy', 'apollo', 'pharmeasy', '1mg', 'tablet', 'checkup', 'lab', 'gym', 'cult', 'protein', 'fitness', 'yoga', 'salon', 'haircut'],
    catNames: ['health', 'medical', 'fitness', 'gym', 'wellness', 'personal care'],
  ),
  // Education
  (
    keywords: ['book', 'books', 'course', 'udemy', 'coursera', 'tuition', 'school', 'college', 'fees', 'exam', 'stationery'],
    catNames: ['education', 'learning', 'study', 'books'],
  ),
  // Investments / EMI / Insurance
  (
    keywords: ['sip', 'mutual fund', 'stocks', 'zerodha', 'groww', 'invest', 'investment', 'emi', 'loan', 'insurance', 'lic', 'tax', 'gst'],
    catNames: ['invest', 'investment', 'emi', 'loan', 'insurance', 'tax', 'finance'],
  ),
  // Gifts / Charity
  (
    keywords: ['gift', 'birthday', 'wedding', 'donation', 'charity', 'temple', 'pooja', 'flowers'],
    catNames: ['gift', 'gifts', 'charity', 'donation', 'family', 'festival'],
  ),
  // Income categories
  (
    keywords: ['salary', 'paycheck', 'stipend', 'wage'],
    catNames: ['salary', 'income', 'pay'],
  ),
  (
    keywords: ['refund', 'refunded', 'reversal', 'reimbursement', 'reimbursed'],
    catNames: ['refund', 'reimbursement', 'other', 'income'],
  ),
  (
    keywords: ['cashback', 'reward', 'rewards', 'bonus', 'incentive', 'dividend', 'interest', 'profit'],
    catNames: ['cashback', 'bonus', 'dividend', 'interest', 'reward', 'income'],
  ),
  (
    keywords: ['freelance', 'client', 'invoice', 'project', 'consulting'],
    catNames: ['freelance', 'business', 'side', 'income'],
  ),
];

({String categoryId, String? subcategory})? _matchCategory({
  required String note,
  required String fallbackText,
  required TxnType type,
  required List<Category> categories,
  List<Txn> history = const [],
}) {
  final pool = categories.where((c) => c.type == type).toList();
  if (pool.isEmpty) return null;
  final validCatIds = {for (final c in pool) c.id};

  final noteLower = note.trim().toLowerCase();
  final fbLower = fallbackText.trim().toLowerCase();

  // 0. Historical record lookup (highest priority): match the cleaned note against
  //    past transactions of the same type to learn the user's real category + subcategory!
  if (history.isNotEmpty && noteLower.length >= 2) {
    final histMatch = _matchCategoryFromHistory(
      noteLower: noteLower,
      type: type,
      validCatIds: validCatIds,
      history: history,
    );
    if (histMatch != null) return histMatch;
  }

  // 1. Direct match against user's own subcategory or category names (e.g. custom "Netflix" category!)
  for (final c in pool) {
    for (final sub in c.subcategories) {
      final sLow = sub.toLowerCase().trim();
      if (sLow.length >= 3 &&
          (RegExp(r'\b' + RegExp.escape(sLow) + r'\b').hasMatch(noteLower) ||
              RegExp(r'\b' + RegExp.escape(sLow) + r'\b').hasMatch(fbLower))) {
        return (categoryId: c.id, subcategory: sub);
      }
    }
  }
  for (final c in pool) {
    final cLow = c.name.toLowerCase().trim();
    if (cLow.length >= 3 &&
        (RegExp(r'\b' + RegExp.escape(cLow) + r'\b').hasMatch(noteLower) ||
            RegExp(r'\b' + RegExp.escape(cLow) + r'\b').hasMatch(fbLower))) {
      return (categoryId: c.id, subcategory: null);
    }
  }

  // 2. Local keyword dictionary -> match against user's existing categories (and subcategories).
  for (final rule in _kCategoryRules) {
    final kwMatched = rule.keywords.any(
      (kw) =>
          RegExp(r'\b' + RegExp.escape(kw) + r'\b').hasMatch(noteLower) ||
          RegExp(r'\b' + RegExp.escape(kw) + r'\b').hasMatch(fbLower),
    );
    if (!kwMatched) continue;
    for (final targetName in rule.catNames) {
      // Check exact or substring category name match
      for (final c in pool) {
        if (c.name.toLowerCase().contains(targetName)) {
          return (categoryId: c.id, subcategory: null);
        }
      }
      // Also check subcategories
      for (final c in pool) {
        for (final sub in c.subcategories) {
          if (sub.toLowerCase().contains(targetName)) {
            return (categoryId: c.id, subcategory: sub);
          }
        }
      }
    }
  }
  return null;
}

const Set<String> _kHistStopWords = {'the', 'and', 'for', 'with', 'from', 'paid', 'bill', 'payment'};

Set<String> _meaningfulTokens(String s) {
  return s
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.length >= 3 && !_kHistStopWords.contains(t))
      .toSet();
}

/// Scores historical transactions of the same [type] against [noteLower] to infer the
/// user's most likely `(categoryId, subcategory)` pair.
///
/// Weights:
/// - Exact normalized note match: `100`
/// - Whole-word / phrase containment (min 3 chars): `60`
/// - Meaningful token overlap (`>= 50%` of shorter token set): `35 * jaccard`
/// Ties break toward the most recent transaction date.
({String categoryId, String? subcategory})? _matchCategoryFromHistory({
  required String noteLower,
  required TxnType type,
  required Set<String> validCatIds,
  required List<Txn> history,
}) {
  final noteTokens = _meaningfulTokens(noteLower);
  final noteWordRe = noteLower.length >= 3
      ? RegExp(r'\b' + RegExp.escape(noteLower) + r'\b')
      : null;

  final scores = <String, double>{};
  final latestMs = <String, int>{};
  final meta = <String, ({String categoryId, String? subcategory})>{};

  for (final tx in history) {
    if (tx.type != type) continue;
    final cid = tx.categoryId;
    if (cid == null || !validCatIds.contains(cid)) continue;
    final hNote = tx.note.trim().toLowerCase();
    if (hNote.isEmpty) continue;

    double w = 0;
    if (hNote == noteLower) {
      w = 100;
    } else if (noteLower.length >= 3 &&
        ((noteWordRe != null && noteWordRe.hasMatch(hNote)) ||
            (hNote.length >= 3 && RegExp(r'\b' + RegExp.escape(hNote) + r'\b').hasMatch(noteLower)))) {
      w = 60;
    } else if (noteTokens.isNotEmpty) {
      final hTokens = _meaningfulTokens(hNote);
      if (hTokens.isNotEmpty) {
        final shared = noteTokens.intersection(hTokens).length;
        final minLen = math.min(noteTokens.length, hTokens.length);
        if (shared > 0 && shared / minLen >= 0.5) {
          final union = noteTokens.union(hTokens).length;
          w = 35 * (shared / union);
        }
      }
    }
    if (w <= 0) continue;

    final sub = (tx.subcategory != null && tx.subcategory!.trim().isNotEmpty)
        ? tx.subcategory!.trim()
        : null;
    final key = '$cid||${sub ?? ''}';
    scores[key] = (scores[key] ?? 0) + w;
    final ms = tx.date.millisecondsSinceEpoch;
    if ((latestMs[key] ?? -1) < ms) {
      latestMs[key] = ms;
    }
    meta[key] = (categoryId: cid, subcategory: sub);
  }

  if (scores.isEmpty) return null;

  String? bestKey;
  double bestScore = 0;
  int bestMs = -1;
  for (final entry in scores.entries) {
    final ms = latestMs[entry.key] ?? 0;
    if (entry.value > bestScore || (entry.value == bestScore && ms > bestMs)) {
      bestKey = entry.key;
      bestScore = entry.value;
      bestMs = ms;
    }
  }
  return bestKey == null ? null : meta[bestKey];
}

// ---------- SHARED PUBLIC HELPERS (REUSED BY RECEIPT OCR PARSER) ----------

String stripAccountFillers(String s) => _stripAccountFillers(s);

Account? findBestAccountForQuery(String query, List<Account> accounts) {
  final rawQ = query.trim().toLowerCase();
  final coreQ = _stripAccountFillers(rawQ);
  return _findBestAccountForQuery(rawQ, coreQ.isEmpty ? rawQ : coreQ, accounts);
}

({String categoryId, String? subcategory})? matchCategoryForText({
  required String note,
  required String fallbackText,
  required TxnType type,
  required List<Category> categories,
  List<Txn> history = const [],
}) =>
    _matchCategory(
      note: note,
      fallbackText: fallbackText,
      type: type,
      categories: categories,
      history: history,
    );

