import 'dart:math' as math;
import '../models/models.dart';
import 'voice_transaction_parser.dart';

/// One OCR text block/line returned by native on-device ML Kit Text Recognition.
class OcrTextBlock {
  const OcrTextBlock({
    required this.text,
    this.height = 0,
    this.top = 0,
    this.left = 0,
  });

  final String text;
  final double height;
  final double top;
  final double left;

  factory OcrTextBlock.fromMap(Map<dynamic, dynamic> m) => OcrTextBlock(
        text: (m['text'] as String?) ?? '',
        height: (m['height'] as num?)?.toDouble() ?? 0,
        top: (m['top'] as num?)?.toDouble() ?? 0,
        left: (m['left'] as num?)?.toDouble() ?? 0,
      );
}

/// Deterministic, 100% offline parser for Indian UPI / Bank / Card payment screenshots & receipts.
/// Converts ML Kit text blocks (with bounding-box heights) into a [VoiceTxDraft] for Review UI.
VoiceTxDraft parseReceiptOcr({
  required List<OcrTextBlock> blocks,
  required List<Account> accounts,
  required List<Category> categories,
  List<Txn> history = const [],
  String? receiptPath,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final activeAccounts = accounts.where((a) => !a.isDisabled).toList();
  final accountPool = activeAccounts.isNotEmpty ? activeAccounts : accounts;

  final lines = <OcrTextBlock>[];
  for (final b in blocks) {
    final trimmed = b.text.trim();
    if (trimmed.isEmpty) continue;
    final subLines = trimmed.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (subLines.length <= 1) {
      lines.add(OcrTextBlock(text: trimmed, height: b.height, top: b.top, left: b.left));
    } else {
      final lineH = b.height / subLines.length;
      for (var i = 0; i < subLines.length; i++) {
        lines.add(OcrTextBlock(
          text: subLines[i],
          height: lineH,
          top: b.top + lineH * i,
          left: b.left,
        ));
      }
    }
  }

  final fullText = lines.map((l) => l.text).join('\n');
  final fullLower = fullText.toLowerCase();

  // 1. Detect failed / pending / declined warning
  String? statusWarning;
  if (RegExp(r'\b(payment\s+failed|transaction\s+failed|failed|declined|unsuccessful|rejected|cancelled|canceled)\b',
          caseSensitive: false)
      .hasMatch(fullLower)) {
    statusWarning = 'Screenshot indicates a FAILED or declined payment — verify before saving.';
  } else if (RegExp(r'\b(pending|processing|awaiting|in\s+progress|submitted)\b', caseSensitive: false)
      .hasMatch(fullLower)) {
    statusWarning = 'Screenshot indicates a PENDING payment — confirm status before saving.';
  }

  // 2. Detect transaction type
  TxnType type = TxnType.expense;
  bool typeDetected = false;
  if (RegExp(r'\b(self[\s-]*transfer|transferred\s+to\s+self|own\s+account|cc\s*bill|credit\s*card\s*bill)\b',
          caseSensitive: false)
      .hasMatch(fullLower)) {
    type = TxnType.transfer;
    typeDetected = true;
  } else if (RegExp(
    r'\b(received\s+from|money\s+received|credited(\s+to|\s+with|\s+by|\s+in)?|cashback|refund(\s+received|\s+processed)?|payment\s+received|received\s+₹|received\s+rs)\b',
    caseSensitive: false,
  ).hasMatch(fullLower)) {
    type = TxnType.income;
    typeDetected = true;
  } else if (RegExp(
    r'\b(paid\s+to|sent\s+to|payment\s+successful|debited(\s+from)?|transfer\s+successful|you\s+paid|paid\s+successfully|order\s+total|grand\s+total|amount\s+paid)\b',
    caseSensitive: false,
  ).hasMatch(fullLower)) {
    type = TxnType.expense;
    typeDetected = true;
  }

  // 3. Extract amount (currency-prefixed + largest bounding-box height scoring)
  final amount = _extractBestAmount(lines, fullText);

  // 4. Extract date
  final dateResult = _extractDate(fullText, today);

  // 5. Match accounts (last-4 masked digits first, then bank/wallet names)
  final accMatch = _extractAccounts(
    lines: lines,
    fullText: fullText,
    type: type,
    accounts: accountPool,
  );

  // 6. Extract note / merchant name (strip VPAs & noise)
  final note = _extractMerchantNote(lines, type: type, matchedAccounts: [
    if (accMatch.account != null) accMatch.account!,
    if (accMatch.toAccount != null) accMatch.toAccount!,
  ]);

  // 7. Infer category + subcategory from historical records + keyword dict (skip for transfer)
  ({String categoryId, String? subcategory})? catMatch;
  if (type != TxnType.transfer) {
    catMatch = matchCategoryForText(
      note: note,
      fallbackText: fullText,
      type: type,
      categories: categories,
      history: history,
    );
  }

  return VoiceTxDraft(
    id: 'ocr_${now.microsecondsSinceEpoch}',
    amount: amount,
    type: type,
    accountId: accMatch.account?.id,
    toAccountId: type == TxnType.transfer ? accMatch.toAccount?.id : null,
    categoryId: catMatch?.categoryId,
    subcategory: catMatch?.subcategory,
    note: note,
    date: dateResult.date,
    rawSegment: fullText.length > 260 ? '${fullText.substring(0, 260)}...' : fullText,
    receiptPath: receiptPath,
    statusWarning: statusWarning,
    detectedFields: VoiceDetectedFields(
      amount: amount != null && amount > 0,
      type: typeDetected || true,
      account: accMatch.account != null,
      toAccount: type == TxnType.transfer && accMatch.toAccount != null,
      category: catMatch != null,
      note: note.isNotEmpty,
      date: dateResult.detected,
    ),
  );
}

// ---------- AMOUNT EXTRACTION ----------

final _skipLineRe = RegExp(
  r'\b(utr|upi\s*ref|ref\.?\s*no|reference|txn\s*id|transaction\s*id|order\s*id|rrn|invoice\s*no|ticket\s*id|gstin|ifsc|a/c\s*no|account\s*no|mobile|phone|call|help|balance|avl\s*bal|available\s*bal|cashback\s*earned|won|reward\s*points)\b',
  caseSensitive: false,
);

final _currencyAmountRe = RegExp(
  r'(?:₹|rs\.?|inr)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
  caseSensitive: false,
);

final _plainAmountRe = RegExp(
  r'(?<![a-zA-Z0-9])([0-9]{1,3}(?:,[0-9]{2,3})+|[0-9]{1,7})(?:\.([0-9]{1,2}))?(?![a-zA-Z0-9])',
);

/// Handles common ML Kit misreads of the Indian Rupee symbol `₹` right before an amount
/// (e.g., `₹1,250` read as `21,250` or `71,250` on a very tall hero line, or `R 500`, `F 500`, `t 500`).
double? _parseAmountToken(String raw, {bool stripLeadingGlyphMisread = false}) {
  var cleaned = raw.trim().replaceAll(',', '');
  if (stripLeadingGlyphMisread && cleaned.length >= 2) {
    cleaned = cleaned.replaceFirst(RegExp(r'^[rft]\s*', caseSensitive: false), '');
  }
  final v = double.tryParse(cleaned);
  if (v == null || !v.isFinite || v <= 0) return null;
  // Filter obvious phone numbers / 10+ digit UTRs / huge garbage numbers
  if (v >= 10000000) return null;
  return v;
}

bool _looksLikeYearOrClock(String line, int start, int end, double val) {
  // Exact 4-digit year 1990..2035 unless preceded by currency symbol
  if (val >= 1990 && val <= 2035 && val == val.roundToDouble()) {
    final prefix = line.substring(math.max(0, start - 5), start).toLowerCase();
    if (!prefix.contains('₹') && !prefix.contains('rs') && !prefix.contains('inr')) {
      final surrounding = line.substring(math.max(0, start - 6), math.min(line.length, end + 6));
      if (RegExp(r'[a-zA-Z]{3}\s*' + RegExp.escape(line.substring(start, end)) + r'|[-/]' + RegExp.escape(line.substring(start, end)))
          .hasMatch(surrounding)) {
        return true;
      }
    }
  }
  // Immediately followed by : or AM/PM -> clock time
  final after = line.substring(end, math.min(line.length, end + 6)).toLowerCase();
  if (after.startsWith(':') || RegExp(r'^\s*(am|pm)\b').hasMatch(after)) return true;
  // Immediately preceded by : -> minute part of time
  final before = line.substring(math.max(0, start - 2), start);
  if (before.endsWith(':')) return true;
  // Immediately preceded by x/X/•/* -> masked account digits
  if (RegExp(r'[xX*•#]\s*$').hasMatch(line.substring(math.max(0, start - 3), start))) return true;
  return false;
}

double? _extractBestAmount(List<OcrTextBlock> lines, String fullText) {
  double maxHeight = 0;
  for (final l in lines) {
    if (l.height > maxHeight) maxHeight = l.height;
  }

  double? bestVal;
  double bestScore = -1;

  // Collect amounts confirmed via explicit currency symbol (₹/Rs/INR) or lines that
  // do NOT begin with a bare '7', so we can cross-check hero '7...' misreads cleanly.
  final consensusValues = <double>{};
  for (final l in lines) {
    final text = l.text.trim();
    if (text.isEmpty || _skipLineRe.hasMatch(text)) continue;
    for (final m in _currencyAmountRe.allMatches(text)) {
      final v = _parseAmountToken(m.group(1)!);
      if (v != null && !_looksLikeYearOrClock(text, m.start, m.end, v)) {
        consensusValues.add(v);
      }
    }
    final standaloneNoSym =
        RegExp(r'^[-+\s]*([0-9][0-9,]*(?:\.[0-9]{1,2})?)$').firstMatch(text);
    if (standaloneNoSym != null) {
      final tok = standaloneNoSym.group(1)!;
      if (!tok.startsWith('7')) {
        final v = _parseAmountToken(tok);
        if (v != null && !_looksLikeYearOrClock(text, standaloneNoSym.start, standaloneNoSym.end, v)) {
          consensusValues.add(v);
        }
      }
    }
  }

  final attachedSevenMisreadRe = RegExp(
    r'^7([1-9][0-9]*(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?)$',
  );

  void consider(double val, double score) {
    if (val <= 0 || val >= 10000000) return;
    if (score > bestScore) {
      bestScore = score;
      bestVal = val;
    }
  }

  for (final l in lines) {
    final text = l.text.trim();
    if (text.isEmpty) continue;
    final skipLine = _skipLineRe.hasMatch(text);
    final heightNorm = maxHeight > 0 ? (l.height / maxHeight).clamp(0.0, 1.0) : 0.0;
    final hasTotalLabel = RegExp(
      r'\b(total|grand\s+total|amount\s+paid|paid|amount|you\s+paid|bill\s+amount|net\s+payable)\b',
      caseSensitive: false,
    ).hasMatch(text);

    // A. Explicit currency symbol matches (₹ / Rs / Rs. / INR)
    var lineHadCurrency = false;
    for (final m in _currencyAmountRe.allMatches(text)) {
      final v = _parseAmountToken(m.group(1)!);
      if (v == null) continue;
      if (_looksLikeYearOrClock(text, m.start, m.end, v)) continue;
      lineHadCurrency = true;
      var score = 100.0 + heightNorm * 90.0;
      if (hasTotalLabel) score += 35.0;
      if (skipLine) score -= 95.0;
      // Slight preference for amounts with commas/decimals over bare tiny numbers like "₹1 off"
      if (m.group(1)!.contains(',') || m.group(1)!.contains('.')) score += 12.0;
      if (v < 10 && text.toLowerCase().contains('cashback')) score -= 40.0;
      consider(v, score);
    }

    // B. Bare large-font or glyph-misread rupee amount
    //    Handles ML Kit Latin OCR misreading '₹' as:
    //    - space-separated 'R ', 'F ', 'T ', or '7 ' (e.g. "7 500", "R 1,250")
    //    - attached '7' on hero/standalone/amount lines (e.g. "7500" -> 500, "71,250" -> 1250, "7750" -> 750)
    //    Preserves genuine '7,500', '700', '70.00', and any explicit '₹750' / 'Rs. 750'.
    if (skipLine || lineHadCurrency) continue;
    final cleanedMisread = text.replaceFirst(RegExp(r'^(?:[RFT]|7)\s+(?=[0-9])'), '');
    final strippedSpacedGlyph = cleanedMisread != text;
    final isStandaloneNumericLine = RegExp(r'^[-+₹\s]*[0-9][0-9,]*(?:\.[0-9]{1,2})?$').hasMatch(cleanedMisread);

    for (final m in _plainAmountRe.allMatches(cleanedMisread)) {
      final rawTok = m.group(0)!;
      final digitsOnly = rawTok.replaceAll(RegExp(r'[^0-9]'), '');
      if (digitsOnly.length >= 10) continue; // phone / UTR
      var effectiveTok = rawTok;
      var strippedAttachedSeven = false;

      if (!strippedSpacedGlyph && (isStandaloneNumericLine || hasTotalLabel)) {
        final sevenMatch = attachedSevenMisreadRe.firstMatch(rawTok);
        if (sevenMatch != null) {
          final rawVal = _parseAmountToken(rawTok);
          final strippedStr = sevenMatch.group(1)!;
          final strippedVal = _parseAmountToken(strippedStr);
          final intDigits = rawTok.replaceAll(',', '').split('.').first.length;
          final rawConfirmed = rawVal != null && consensusValues.contains(rawVal);
          final strippedConfirmed = strippedVal != null && consensusValues.contains(strippedVal);
          // Strip attached leading '7' when:
          // - confirmed by another line in the screenshot, OR
          // - it's on a standalone hero / labeled amount line with 3+ integer digits (720, 7500, 71,250, 7750)
          //   and the full '7...' value isn't independently confirmed with a real currency symbol.
          if (strippedVal != null &&
              (strippedConfirmed ||
                  (!rawConfirmed && intDigits >= 3 && (heightNorm >= 0.72 || isStandaloneNumericLine || hasTotalLabel)))) {
            effectiveTok = strippedStr;
            strippedAttachedSeven = true;
          }
        }
      }

      final v = _parseAmountToken(effectiveTok);
      if (v == null) continue;
      if (_looksLikeYearOrClock(cleanedMisread, m.start, m.end, v)) continue;

      // Require either big font height, standalone amount line, total label, or decimals/commas
      if (!isStandaloneNumericLine && heightNorm < 0.62 && !hasTotalLabel && !effectiveTok.contains('.')) {
        continue;
      }
      var score = 40.0 + heightNorm * 110.0;
      if (isStandaloneNumericLine) score += 32.0;
      if (hasTotalLabel) score += 28.0;
      if (effectiveTok.contains(',') || effectiveTok.contains('.')) score += 12.0;
      if (strippedSpacedGlyph || strippedAttachedSeven) score += 10.0; // likely ₹ misread
      if (consensusValues.contains(v)) score += 14.0;
      // Penalize bare integer 4-digit years even without separator if no strong signal
      if (!effectiveTok.contains(',') && !effectiveTok.contains('.') && v >= 2020 && v <= 2035 && heightNorm < 0.7) {
        score -= 45.0;
      }
      consider(v, score);
    }
  }

  // Fallback: check fullText for currency match across line break (e.g. "₹\n1,250")
  if (bestVal == null) {
    final crossLine = RegExp(r'(?:₹|rs\.?|inr)\s*\n?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: false)
        .firstMatch(fullText);
    if (crossLine != null) {
      bestVal = _parseAmountToken(crossLine.group(1)!);
    }
  }

  return bestVal;
}

// ---------- DATE EXTRACTION ----------

const _kMonths = <String, int>{
  'jan': 1, 'january': 1,
  'feb': 2, 'february': 2,
  'mar': 3, 'march': 3,
  'apr': 4, 'april': 4,
  'may': 5,
  'jun': 6, 'june': 6,
  'jul': 7, 'july': 7,
  'aug': 8, 'august': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'oct': 10, 'october': 10,
  'nov': 11, 'november': 11,
  'dec': 12, 'december': 12,
};

({DateTime date, bool detected}) _extractDate(String text, DateTime today) {
  final lower = text.toLowerCase();

  // 1. "29 Dec 2026" or "29 December, 2026" or "29 Dec"
  final dmyText = RegExp(
    r'\b([0-3]?[0-9])(?:st|nd|rd|th)?[\s,-]+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)(?:[\s,-]+(\d{2,4}))?\b',
    caseSensitive: false,
  ).firstMatch(lower);
  if (dmyText != null) {
    final day = int.tryParse(dmyText.group(1)!);
    final month = _kMonths[dmyText.group(2)!];
    var year = dmyText.group(3) != null ? int.tryParse(dmyText.group(3)!) : today.year;
    if (year != null && year < 100) year += 2000;
    if (day != null && month != null && year != null && day >= 1 && day <= 31) {
      return (date: _safeDate(year, month, day), detected: true);
    }
  }

  // 2. "Dec 29, 2026" or "Dec 29"
  final mdyText = RegExp(
    r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[\s,-]+([0-3]?[0-9])(?:st|nd|rd|th)?(?:[\s,-]+(\d{2,4}))?\b',
    caseSensitive: false,
  ).firstMatch(lower);
  if (mdyText != null) {
    final month = _kMonths[mdyText.group(1)!];
    final day = int.tryParse(mdyText.group(2)!);
    var year = mdyText.group(3) != null ? int.tryParse(mdyText.group(3)!) : today.year;
    if (year != null && year < 100) year += 2000;
    if (day != null && month != null && year != null && day >= 1 && day <= 31) {
      return (date: _safeDate(year, month, day), detected: true);
    }
  }

  // 3. "29/12/2026" or "29-12-26"
  final numericDmy = RegExp(r'\b([0-3]?[0-9])[/.-]([0-1]?[0-9])[/.-](\d{2,4})\b').firstMatch(text);
  if (numericDmy != null) {
    final a = int.tryParse(numericDmy.group(1)!);
    final b = int.tryParse(numericDmy.group(2)!);
    var year = int.tryParse(numericDmy.group(3)!);
    if (year != null && year < 100) year += 2000;
    if (a != null && b != null && year != null && year >= 2000 && year <= 2099) {
      // Indian standard DD/MM/YYYY (swap only if second number > 12)
      final day = b > 12 ? b : a;
      final month = b > 12 ? a : b;
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return (date: _safeDate(year, month, day), detected: true);
      }
    }
  }

  // 4. Relative words
  if (lower.contains('day before yesterday')) {
    return (date: today.subtract(const Duration(days: 2)), detected: true);
  }
  if (lower.contains('yesterday') || lower.contains('last night')) {
    return (date: today.subtract(const Duration(days: 1)), detected: true);
  }
  if (lower.contains('today')) {
    return (date: today, detected: true);
  }

  return (date: today, detected: false);
}

DateTime _safeDate(int year, int month, int day) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.clamp(1, lastDay));
}

// ---------- ACCOUNT MATCHING ----------

final _maskedFourRe = RegExp(
  r'(?:[•*xX]{2,}|ending\s+(?:with|in)\s+|a/c\s*[\.•*xX]*|card\s*[\.•*xX]*|xx+|•+)\s*([0-9]{4})\b',
  caseSensitive: false,
);

({Account? account, Account? toAccount}) _extractAccounts({
  required List<OcrTextBlock> lines,
  required String fullText,
  required TxnType type,
  required List<Account> accounts,
}) {
  if (accounts.isEmpty) return (account: null, toAccount: null);

  final matched = <Account>[];
  void addUnique(Account? a) {
    if (a == null) return;
    if (matched.any((x) => x.id == a.id)) return;
    matched.add(a);
  }

  // 1. Exact masked last-4 digit match (highest accuracy across PhonePe/GPay/Paytm/Bank apps!)
  final lastFourCandidates = <String>[];
  for (final m in _maskedFourRe.allMatches(fullText)) {
    final digits = m.group(1)!;
    if (!lastFourCandidates.contains(digits)) lastFourCandidates.add(digits);
  }
  for (final digits in lastFourCandidates) {
    final hit = accounts.where((a) {
      final lf = a.lastFour?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
      return lf.length >= 4 && lf.endsWith(digits);
    }).firstOrNull;
    addUnique(hit);
  }

  // 2. Lines explicitly after "From:", "Debited from", "Paid using", "To:", "Credited to"
  final fromLineRe = RegExp(
    r'\b(?:from|debited\s+from|paid\s+(?:from|via|using|with)|using|sent\s+from)\s*[:\-]?\s*(.+)',
    caseSensitive: false,
  );
  final toLineRe = RegExp(
    r'\b(?:credited\s+to|deposited\s+(?:to|in|into)|received\s+in|transferred\s+to)\s*[:\-]?\s*(.+)',
    caseSensitive: false,
  );

  Account? explicitFrom;
  Account? explicitTo;

  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].text.trim();
    final fm = fromLineRe.firstMatch(t);
    if (fm != null) {
      final candidateText = fm.group(1)!.trim();
      final nextLine = (candidateText.length < 3 && i + 1 < lines.length) ? lines[i + 1].text : '';
      explicitFrom ??= _findAccountInLine('$candidateText $nextLine', accounts);
    }
    final tm = toLineRe.firstMatch(t);
    if (tm != null) {
      final candidateText = tm.group(1)!.trim();
      final nextLine = (candidateText.length < 3 && i + 1 < lines.length) ? lines[i + 1].text : '';
      explicitTo ??= _findAccountInLine('$candidateText $nextLine', accounts);
    }
  }

  if (type == TxnType.transfer) {
    final src = explicitFrom ?? (matched.isNotEmpty ? matched[0] : null);
    Account? dst = explicitTo;
    if (dst == null || dst.id == src?.id) {
      dst = matched.where((a) => a.id != src?.id).firstOrNull;
    }
    if (dst == null || dst.id == src?.id) {
      for (final l in lines) {
        final found = _findAccountInLine(l.text, accounts);
        if (found != null && found.id != src?.id) {
          if (src == null) {
            return (account: found, toAccount: null);
          }
          dst = found;
          break;
        }
      }
    }
    return (account: src, toAccount: dst);
  }

  if (type == TxnType.income && explicitTo != null) {
    return (account: explicitTo, toAccount: null);
  }
  if (explicitFrom != null) {
    return (account: explicitFrom, toAccount: null);
  }
  if (matched.isNotEmpty) {
    return (account: matched.first, toAccount: null);
  }

  // 3. Scan full text for any saved bank/card/wallet name mention
  for (final l in lines) {
    final found = _findAccountInLine(l.text, accounts);
    if (found != null) return (account: found, toAccount: null);
  }

  // 4. Last fallback: UPI / GPay / PhonePe / Paytm / BHIM keyword in screenshot
  for (final kw in const ['gpay', 'google pay', 'phonepe', 'paytm', 'bhim', 'upi']) {
    if (fullText.toLowerCase().contains(kw)) {
      final hit = findBestAccountForQuery(kw, accounts);
      if (hit != null) return (account: hit, toAccount: null);
    }
  }

  return (account: null, toAccount: null);
}

Account? _findAccountInLine(String line, List<Account> accounts) {
  final lower = line.toLowerCase();
  // Prefer direct longest account name / core name match inside the line
  Account? best;
  var bestLen = 0;
  for (final a in accounts) {
    final nameLower = a.name.trim().toLowerCase();
    final core = stripAccountFillers(a.name);
    if (nameLower.length >= 3 && lower.contains(nameLower)) {
      if (nameLower.length > bestLen) {
        best = a;
        bestLen = nameLower.length;
      }
    } else if (core.length >= 3 && RegExp(r'\b' + RegExp.escape(core) + r'\b').hasMatch(lower)) {
      if (core.length > bestLen) {
        best = a;
        bestLen = core.length;
      }
    } else if (core.length >= 3) {
      // Also match first significant token of bank name (e.g. "HDFC" from "HDFC Savings")
      final firstTok = core.split(' ').first;
      if (firstTok.length >= 3 &&
          !const {'bank', 'card', 'account', 'savings', 'credit', 'debit', 'wallet', 'cash', 'pay'}
              .contains(firstTok) &&
          RegExp(r'\b' + RegExp.escape(firstTok) + r'\b').hasMatch(lower)) {
        if (firstTok.length > bestLen) {
          best = a;
          bestLen = firstTok.length;
        }
      }
    }
  }
  return best;
}

// ---------- MERCHANT / NOTE EXTRACTION ----------

final _vpaRe = RegExp(r'\b[a-zA-Z0-9._-]+@[a-zA-Z0-9]+\b');

String _cleanMerchant(String raw) {
  var s = raw.replaceAll(_vpaRe, ' ');
  s = s.replaceAll(RegExp(r'[\u2022•*xX]{2,}\s*\d{2,6}'), ' ');
  s = s.replaceAll(RegExp(r'\b(?:verified|merchant|upi|pvt\.?|ltd\.?|limited|private|india)\b', caseSensitive: false), ' ');
  s = s.replaceAll(RegExp(r'^[:\-.,\s]+|[:\-.,\s]+$'), '');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length < 2 || RegExp(r'^[0-9\s/:-]+$').hasMatch(s)) return '';
  return s.length > 42 ? s.substring(0, 42).trim() : s;
}

String _extractMerchantNote(
  List<OcrTextBlock> lines, {
  required TxnType type,
  required List<Account> matchedAccounts,
}) {
  final labelRe = type == TxnType.income
      ? RegExp(r'^(?:received\s+from|from|sender|paid\s+by)\s*[:\-]?\s*(.*)$', caseSensitive: false)
      : RegExp(r'^(?:paid\s+to|sent\s+to|to|merchant|payee|transferred\s+to|transfer\s+to)\s*[:\-]?\s*(.*)$',
          caseSensitive: false);

  final accountNamesLower = {for (final a in matchedAccounts) a.name.trim().toLowerCase()};

  for (var i = 0; i < lines.length; i++) {
    final text = lines[i].text.trim();
    final m = labelRe.firstMatch(text);
    if (m == null) continue;
    var candidate = _cleanMerchant(m.group(1) ?? '');
    if (candidate.isEmpty && i + 1 < lines.length) {
      candidate = _cleanMerchant(lines[i + 1].text);
    }
    if (candidate.isEmpty) continue;
    if (accountNamesLower.contains(candidate.toLowerCase())) continue;
    if (RegExp(r'^(bank|account|upi|rs|inr|self)', caseSensitive: false).hasMatch(candidate)) continue;
    return candidate[0].toUpperCase() + candidate.substring(1);
  }

  return '';
}
