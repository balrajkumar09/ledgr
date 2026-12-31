import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../models/models.dart';

/// Formats currency with optional Indian (1,25,000) or International (125,000) grouping.
String formatMoney(
  double value, {
  String currencyCode = 'INR',
  bool indianGrouping = true,
  bool showDecimals = false,
  bool showSign = false,
  bool obscure = false,
}) {
  final info = kDefaultCurrencies.firstWhere(
    (c) => c.code == currencyCode,
    orElse: () => kDefaultCurrencies.first,
  );
  if (obscure) return '${info.symbol}•••••';

  final negative = value < -0.0001;
  final absVal = value.abs();
  final hasDecimals = showDecimals || (absVal - absVal.roundToDouble()).abs() > 0.004;

  String formatted;
  if (currencyCode == 'INR' && indianGrouping) {
    final pattern = hasDecimals ? '#,##,##0.00' : '#,##,##0';
    formatted = NumberFormat(pattern, 'en_IN').format(absVal);
  } else {
    final pattern = hasDecimals ? '#,##0.00' : '#,##0';
    formatted = NumberFormat(pattern, 'en_US').format(absVal);
  }

  if (negative) return '-${info.symbol}$formatted';
  if (showSign && absVal > 0.004) return '+${info.symbol}$formatted';
  return '${info.symbol}$formatted';
}

/// Compact amount for tight calendar cells & chart labels (e.g. 1.2k, 4.5L).
String formatCompact(
  double value, {
  String currencyCode = 'INR',
  bool indianGrouping = true,
  bool obscure = false,
}) {
  final info = kDefaultCurrencies.firstWhere(
    (c) => c.code == currencyCode,
    orElse: () => kDefaultCurrencies.first,
  );
  if (obscure) return '${info.symbol}•••';
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  if (indianGrouping && currencyCode == 'INR') {
    if (abs >= 10000000) return '$sign${info.symbol}${(abs / 10000000).toStringAsFixed(1)}Cr';
    if (abs >= 100000) return '$sign${info.symbol}${(abs / 100000).toStringAsFixed(1)}L';
    if (abs >= 1000) return '$sign${info.symbol}${(abs / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
  } else {
    if (abs >= 1000000) return '$sign${info.symbol}${(abs / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000) return '$sign${info.symbol}${(abs / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
  }
  return '$sign${info.symbol}${abs.toStringAsFixed(0)}';
}

String currencySymbol(String code) {
  return kDefaultCurrencies
      .firstWhere((c) => c.code == code, orElse: () => kDefaultCurrencies.first)
      .symbol;
}

/// Returns the day-of-month (1..31) for the [nthFromEnd]-th working day (Mon–Fri)
/// of [year]/[month]. Saturdays and Sundays are treated as non-working days.
/// For example, `nthFromEnd: 1` is the last working day and `2` is the second-last.
int resolveWorkingDayOfMonth(int year, int month, {int nthFromEnd = 1}) {
  final lastDay = DateTime(year, month + 1, 0).day;
  var found = 0;
  for (var d = lastDay; d >= 1; d--) {
    final wd = DateTime(year, month, d).weekday;
    if (wd != DateTime.saturday && wd != DateTime.sunday) {
      found++;
      if (found == nthFromEnd) return d;
    }
  }
  return lastDay;
}

/// Resolves the actual start day-of-month for a given calendar `(year, month)`.
int resolveMonthStartDay(
  int year,
  int month,
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  switch (mode) {
    case MonthStartMode.lastWorkingDay:
      return resolveWorkingDayOfMonth(year, month, nthFromEnd: 1);
    case MonthStartMode.secondLastWorkingDay:
      return resolveWorkingDayOfMonth(year, month, nthFromEnd: 2);
    case MonthStartMode.fixedDay:
      final lastDay = DateTime(year, month + 1, 0).day;
      return startDay.clamp(1, lastDay);
  }
}

/// True when the cycle start rule falls after the 15th (so entries from prev-month
/// start day through current-month end appear under the *next* month's label, e.g.
/// 17 Nov – 16 Dec appears under December).
bool monthStartUsesNextMonthLabel(
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  return mode != MonthStartMode.fixedDay || startDay > 15;
}

/// Returns the inclusive start and exclusive end of the financial month labeled `(year, month)`.
///
/// - When `mode == fixedDay` and `startDay <= 15`: starts on `(year, month, startDay)` and runs
///   until `(year, month + 1, startDay)` (exclusive).
/// - When `mode == fixedDay` and `startDay > 15` (e.g. 17th): starts in the **previous** month
///   (`17 Nov`) and runs until `(year, month, 17)` (exclusive → includes up to `16 Dec`),
///   so `17 Nov` appears under **December**.
/// - When `mode` is `lastWorkingDay` or `secondLastWorkingDay`: always uses Mon–Fri working days
///   (skipping Sat/Sun), always starts in the **previous** month (e.g. 2nd last working day of Nov
///   to day before 2nd last working day of Dec under **December**).
(DateTime start, DateTime end) monthCycleWindow(
  int year,
  int month,
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  if (mode == MonthStartMode.fixedDay && startDay <= 1) {
    final s = DateTime(year, month, 1);
    final e = DateTime(year, month + 1, 1);
    return (s, e);
  }

  if (monthStartUsesNextMonthLabel(startDay, mode: mode)) {
    final prevMonth = DateTime(year, month - 1);
    final sDay = resolveMonthStartDay(prevMonth.year, prevMonth.month, startDay, mode: mode);
    final eDay = resolveMonthStartDay(year, month, startDay, mode: mode);
    return (DateTime(prevMonth.year, prevMonth.month, sDay), DateTime(year, month, eDay));
  }

  final nextMonth = DateTime(year, month + 1);
  final sDay = resolveMonthStartDay(year, month, startDay, mode: mode);
  final eDay = resolveMonthStartDay(nextMonth.year, nextMonth.month, startDay, mode: mode);
  return (DateTime(year, month, sDay), DateTime(nextMonth.year, nextMonth.month, eDay));
}

/// Returns the labeled financial month (`DateTime(y, m, 1)`) containing [date].
DateTime financialMonthForDate(
  DateTime date,
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  final dayOnly = DateTime(date.year, date.month, date.day);
  for (final offset in const [-1, 0, 1]) {
    final candidate = DateTime(dayOnly.year, dayOnly.month + offset, 1);
    final (s, e) = monthCycleWindow(candidate.year, candidate.month, startDay, mode: mode);
    if (!dayOnly.isBefore(s) && dayOnly.isBefore(e)) {
      return candidate;
    }
  }
  return DateTime(dayOnly.year, dayOnly.month, 1);
}

/// Human-friendly summary label for the active month-start setting.
String monthStartSummaryLabel(
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  switch (mode) {
    case MonthStartMode.lastWorkingDay:
      return 'Last working day (Mon–Fri)';
    case MonthStartMode.secondLastWorkingDay:
      return '2nd last working day (Mon–Fri)';
    case MonthStartMode.fixedDay:
      return startDay > 15
          ? 'Day $startDay (next month cycle)'
          : 'Day $startDay';
  }
}

/// Ultra-short summary for collapsed section subtitles.
String monthStartShortLabel(
  int startDay, {
  MonthStartMode mode = MonthStartMode.fixedDay,
}) {
  switch (mode) {
    case MonthStartMode.lastWorkingDay:
      return 'Last workday';
    case MonthStartMode.secondLastWorkingDay:
      return '2nd last workday';
    case MonthStartMode.fixedDay:
      return 'Day $startDay';
  }
}

DateTime nextRecurringDate(
  DateTime current,
  RecurringFrequency frequency, {
  List<int> monthDays = const [],
}) {
  switch (frequency) {
    case RecurringFrequency.daily:
      return DateTime(current.year, current.month, current.day + 1, current.hour, current.minute);
    case RecurringFrequency.weekly:
      return DateTime(current.year, current.month, current.day + 7, current.hour, current.minute);
    case RecurringFrequency.biweekly:
      return DateTime(current.year, current.month, current.day + 14, current.hour, current.minute);
    case RecurringFrequency.monthly:
      final nextMonth = current.month + 1;
      final year = current.year + (nextMonth > 12 ? 1 : 0);
      final month = nextMonth > 12 ? 1 : nextMonth;
      final lastDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, current.day.clamp(1, lastDay), current.hour, current.minute);
    case RecurringFrequency.customDays:
      final days = monthDays.map((d) => d.clamp(1, 31)).toSet().toList()..sort();
      if (days.isEmpty) {
        return nextRecurringDate(current, RecurringFrequency.monthly);
      }
      final thisMonthLastDay = DateTime(current.year, current.month + 1, 0).day;
      // Resolve every selected day in the current month, clamped to its actual last day
      // (e.g. 29/30/31 -> Feb 28 in non-leap year, 31 -> Apr 30).
      final resolvedThisMonth = days
          .map((d) => d.clamp(1, thisMonthLastDay))
          .toSet()
          .toList()
        ..sort();
      for (final eff in resolvedThisMonth) {
        if (eff > current.day) {
          return DateTime(current.year, current.month, eff, current.hour, current.minute);
        }
      }
      final nextMonth = current.month + 1;
      final year = current.year + (nextMonth > 12 ? 1 : 0);
      final month = nextMonth > 12 ? 1 : nextMonth;
      final nextMonthLastDay = DateTime(year, month + 1, 0).day;
      return DateTime(
        year,
        month,
        days.first.clamp(1, nextMonthLastDay),
        current.hour,
        current.minute,
      );
    case RecurringFrequency.yearly:
      final year = current.year + 1;
      final lastDay = DateTime(year, current.month + 1, 0).day;
      return DateTime(year, current.month, current.day.clamp(1, lastDay), current.hour, current.minute);
  }
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String friendlyDayLabel(DateTime date) {
  final now = DateTime.now();
  if (isSameDay(date, now)) return 'Today';
  if (isSameDay(date, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (isSameDay(date, now.add(const Duration(days: 1)))) return 'Tomorrow';
  return DateFormat('EEEE').format(date);
}

/// Safe, offline recursive-descent arithmetic expression evaluator
/// supporting +, -, ×, *, ÷, / and decimals.
double? evaluateExpression(String raw) {
  final cleaned = raw
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll(',', '')
      .replaceAll(' ', '')
      .trim();
  if (cleaned.isEmpty) return 0;

  var expr = cleaned;
  while (expr.isNotEmpty && '+-*/.'.contains(expr[expr.length - 1])) {
    expr = expr.substring(0, expr.length - 1);
  }
  if (expr.isEmpty) return 0;

  try {
    final parser = _ExprParser(expr);
    final result = parser.parseExpression();
    if (!result.isFinite || result.isNaN) return null;
    return result;
  } catch (_) {
    return null;
  }
}

class _ExprParser {
  _ExprParser(this.input);
  final String input;
  int pos = 0;

  double parseExpression() {
    var left = parseTerm();
    while (pos < input.length) {
      final op = input[pos];
      if (op == '+' || op == '-') {
        pos++;
        final right = parseTerm();
        left = op == '+' ? left + right : left - right;
      } else {
        break;
      }
    }
    return left;
  }

  double parseTerm() {
    var left = parseUnary();
    while (pos < input.length) {
      final op = input[pos];
      if (op == '*' || op == '/') {
        pos++;
        final right = parseUnary();
        if (op == '/') {
          if (right == 0) return double.nan;
          left /= right;
        } else {
          left *= right;
        }
      } else {
        break;
      }
    }
    return left;
  }

  double parseUnary() {
    if (pos < input.length && input[pos] == '-') {
      pos++;
      return -parseUnary();
    }
    if (pos < input.length && input[pos] == '+') {
      pos++;
      return parseUnary();
    }
    return parseNumber();
  }

  double parseNumber() {
    final start = pos;
    while (pos < input.length && (RegExp(r'[0-9.]').hasMatch(input[pos]))) {
      pos++;
    }
    if (start == pos) throw const FormatException('Expected number');
    return double.parse(input.substring(start, pos));
  }
}

String generateId(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${(DateTime.now().hashCode & 0xfff).toRadixString(16)}';

/// Resolves day-of-month (1..31) clamped safely to the actual length of [month]/[year].
DateTime clampedMonthDate(int year, int month, int day) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.clamp(1, lastDay));
}

/// Calculates the active accumulating credit card statement window given billing day (1..31).
///
/// Spends **on** `billingDay` belong to the bill closing on `billingDay`;
/// the bill generates the **next day** (`billingDay + 1`).
(DateTime cycleStart, DateTime cycleEnd, DateTime nextDue) creditCardCycle(
  DateTime now,
  int billingDay,
  int dueDay,
) {
  final today = DateTime(now.year, now.month, now.day);
  final b = billingDay.clamp(1, 31);
  final d = dueDay.clamp(1, 31);
  final thisMonthClose = clampedMonthDate(today.year, today.month, b);
  final lastBillClose = today.isAfter(thisMonthClose)
      ? thisMonthClose
      : clampedMonthDate(today.year, today.month - 1, b);
  final cycleStart = DateTime(lastBillClose.year, lastBillClose.month, lastBillClose.day + 1);
  final cycleEnd = today.isAfter(thisMonthClose)
      ? clampedMonthDate(today.year, today.month + 1, b)
      : thisMonthClose;
  final due = d > b
      ? clampedMonthDate(cycleEnd.year, cycleEnd.month, d)
      : clampedMonthDate(cycleEnd.year, cycleEnd.month + 1, d);
  return (cycleStart, cycleEnd, due);
}

/// Computes exact **Billed** vs **Unbilled** amounts for a credit card.
///
/// - Spend **on or before** `billingDay` is allowed in the same bill; the bill **generates the next day**.
/// - Therefore `lastBillDate` is strictly before today (`today > thisMonthClose`).
/// - Only expenses/fees posted **on or after** `lastBillDate + 1 day` count as **Unbilled**.
/// - Everything remaining on the card's outstanding payable balance counts as **Billed**.
/// - When `paymentDueDay <= billingDay` (e.g. bill closes 26th Dec, due 7th), the due date
///   is always in the **next month** (7th Jan).
({double billed, double unbilled, DateTime lastBillDate, DateTime nextBillDate, DateTime nextDue})
    creditCardBilledUnbilled({
  required Account card,
  required Iterable<Txn> allTransactions,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final bDay = (card.billingDay ?? 15).clamp(1, 31);
  final dDay = (card.paymentDueDay ?? 5).clamp(1, 31);

  final thisMonthClose = clampedMonthDate(today.year, today.month, bDay);
  // Spends till bDay are allowed in the same bill; the bill generates the next day.
  final lastBill = today.isAfter(thisMonthClose)
      ? thisMonthClose
      : clampedMonthDate(today.year, today.month - 1, bDay);
  final nextBill = today.isAfter(thisMonthClose)
      ? clampedMonthDate(today.year, today.month + 1, bDay)
      : thisMonthClose;

  // New unbilled cycle begins at 00:00 the day AFTER lastBill.
  final unbilledStart = DateTime(lastBill.year, lastBill.month, lastBill.day + 1);

  // Payment due date for the generated `lastBill` statement:
  // If due day > bill day, due in the same month; otherwise next month.
  final statementDue = dDay > bDay
      ? clampedMonthDate(lastBill.year, lastBill.month, dDay)
      : clampedMonthDate(lastBill.year, lastBill.month + 1, dDay);

  // Track every charge posted to the card inside the current open unbilled window:
  // - expenses (positive or negative refunds)
  // - outgoing transfers from the card (amount + fee), which increase card debt in _applyBalanceDelta
  // Backdated entries dated on or before `lastBill` (< unbilledStart) stay out of `unbilledRaw`
  // and therefore automatically land in `billed`.
  double unbilledRaw = 0;
  for (final t in allTransactions) {
    if (t.accountId != card.id) continue;
    if (t.date.isBefore(unbilledStart)) continue;
    if (t.type == TxnType.expense) {
      unbilledRaw += t.amount;
    } else if (t.type == TxnType.transfer) {
      unbilledRaw += t.amount + t.fee;
    }
  }

  final outstanding = math.max(0.0, card.balance);
  final unbilled = math.min(math.max(0.0, unbilledRaw), outstanding);
  final billed = math.max(0.0, outstanding - unbilled);

  return (
    billed: billed,
    unbilled: unbilled,
    lastBillDate: lastBill,
    nextBillDate: nextBill,
    nextDue: statementDue,
  );
}

/// Computes compact status text & flags for a credit card row or header pill.
({
  bool isPaid,
  String pillText,
  bool isOverdue,
  bool isDueSoon,
  bool showBillCountdown,
  DateTime statementDue,
  int daysDelta,
}) creditCardStatusInfo({
  required Account card,
  required ({
    double billed,
    double unbilled,
    DateTime lastBillDate,
    DateTime nextBillDate,
    DateTime nextDue,
  }) split,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final bDay = (card.billingDay ?? 15).clamp(1, 31);
  final dDay = (card.paymentDueDay ?? 5).clamp(1, 31);
  final statementDue = dDay > bDay
      ? clampedMonthDate(split.lastBillDate.year, split.lastBillDate.month, dDay)
      : clampedMonthDate(split.lastBillDate.year, split.lastBillDate.month + 1, dDay);

  if (split.billed > 0.005) {
    final daysLeft = statementDue.difference(today).inDays;
    if (daysLeft < 0) {
      return (
        isPaid: false,
        pillText: '${-daysLeft}d overdue',
        isOverdue: true,
        isDueSoon: true,
        showBillCountdown: false,
        statementDue: statementDue,
        daysDelta: daysLeft,
      );
    }
    if (daysLeft == 0) {
      return (
        isPaid: false,
        pillText: 'Due today',
        isOverdue: false,
        isDueSoon: true,
        showBillCountdown: false,
        statementDue: statementDue,
        daysDelta: 0,
      );
    }
    return (
      isPaid: false,
      pillText: '${daysLeft}d left',
      isOverdue: false,
      isDueSoon: daysLeft <= 5,
      showBillCountdown: false,
      statementDue: statementDue,
      daysDelta: daysLeft,
    );
  }

  if (split.unbilled > 0.005) {
    // Bill generates the day AFTER nextBillDate (closing date).
    final billGenDate = DateTime(
      split.nextBillDate.year,
      split.nextBillDate.month,
      split.nextBillDate.day + 1,
    );
    final daysToBill = billGenDate.difference(today).inDays;
    return (
      isPaid: true,
      pillText: daysToBill <= 0
          ? 'Bill today'
          : (daysToBill == 1 ? 'Bill tomorrow' : 'Bill in ${daysToBill}d'),
      isOverdue: false,
      isDueSoon: false,
      showBillCountdown: true,
      statementDue: statementDue,
      daysDelta: daysToBill,
    );
  }

  return (
    isPaid: true,
    pillText: 'All paid',
    isOverdue: false,
    isDueSoon: false,
    showBillCountdown: false,
    statementDue: statementDue,
    daysDelta: 0,
  );
}

/// Computes the date on which the most recent credit card statement (`lastBillDate`)
/// was fully paid off, or `null` when still unpaid or when no payment/credit exists.
///
/// Mirrors [creditCardBilledUnbilled]:
/// 1. Starts from `unbilledStart = lastBillDate + 1 day`.
/// 2. Reconstructs the statement balance owed when the bill generated:
///    `openingBilled = card.balance - unbilledRaw + totalInflowsSinceUnbilledStart`.
/// 3. Walks inflows (`transfer` to card or `income` on card) dated `>= unbilledStart`
///    chronologically and returns the first date cumulative inflows cover `openingBilled`.
/// 4. If `openingBilled <= 0.005` (paid in advance before bill close), falls back to
///    the latest payment/credit date inside the closed cycle (`prevBillClose + 1 .. lastBillDate`).
DateTime? creditCardLastPaidDate({
  required Account card,
  required Iterable<Txn> allTransactions,
  DateTime? nowOverride,
}) {
  final split = creditCardBilledUnbilled(
    card: card,
    allTransactions: allTransactions,
    nowOverride: nowOverride,
  );
  // Only report a paid date when the billed portion is actually settled.
  if (split.billed > 0.005) return null;

  final bDay = (card.billingDay ?? 15).clamp(1, 31);
  final lastBill = split.lastBillDate;
  final unbilledStart = DateTime(lastBill.year, lastBill.month, lastBill.day + 1);
  final prevBillClose = clampedMonthDate(lastBill.year, lastBill.month - 1, bDay);
  final prevCycleStart = DateTime(prevBillClose.year, prevBillClose.month, prevBillClose.day + 1);

  double unbilledRaw = 0;
  final inflowsSince = <Txn>[];
  final inflowsPrevCycle = <Txn>[];
  final refundsSince = <Txn>[];

  for (final t in allTransactions) {
    final isIncomingPay = t.type == TxnType.transfer && t.toAccountId == card.id;
    final isCardIncome = t.type == TxnType.income && t.accountId == card.id;
    final isCardOut = t.accountId == card.id &&
        (t.type == TxnType.expense || t.type == TxnType.transfer);

    if (isCardOut && !t.date.isBefore(unbilledStart)) {
      if (t.type == TxnType.expense) {
        unbilledRaw += t.amount;
        if (t.amount < 0) refundsSince.add(t);
      } else {
        unbilledRaw += t.amount + t.fee;
      }
    }

    if ((isIncomingPay || isCardIncome) && t.amount > 0) {
      if (!t.date.isBefore(unbilledStart)) {
        inflowsSince.add(t);
      } else if (!t.date.isBefore(prevCycleStart)) {
        inflowsPrevCycle.add(t);
      }
    }
  }

  inflowsSince.sort((a, b) => a.date.compareTo(b.date));
  inflowsPrevCycle.sort((a, b) => a.date.compareTo(b.date));

  final totalInflowsSince = inflowsSince.fold<double>(0, (s, t) => s + t.amount);
  // Balance equation: card.balance = openingBilled + unbilledRaw - totalInflowsSince
  final openingBilled = card.balance - unbilledRaw + totalInflowsSince;

  if (openingBilled > 0.005) {
    double remaining = openingBilled;
    for (final p in inflowsSince) {
      remaining -= p.amount;
      if (remaining <= 0.005) {
        return DateTime(p.date.year, p.date.month, p.date.day);
      }
    }
    if (inflowsSince.isNotEmpty) {
      final last = inflowsSince.last.date;
      return DateTime(last.year, last.month, last.day);
    }
    if (refundsSince.isNotEmpty) {
      refundsSince.sort((a, b) => a.date.compareTo(b.date));
      final last = refundsSince.last.date;
      return DateTime(last.year, last.month, last.day);
    }
    return null;
  }

  // Nothing was owed at bill generation — look for an advance payment in the closed cycle.
  if (inflowsPrevCycle.isNotEmpty) {
    final last = inflowsPrevCycle.last.date;
    return DateTime(last.year, last.month, last.day);
  }
  if (inflowsSince.isNotEmpty) {
    final last = inflowsSince.last.date;
    return DateTime(last.year, last.month, last.day);
  }
  return null;
}

/// Formats a bill payment date compactly (e.g. `28 Dec`, or `28 Dec '25` if another year).
String formatShortBillDate(DateTime date, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  return date.year == ref.year
      ? DateFormat('d MMM').format(date)
      : DateFormat("d MMM ''yy").format(date);
}

/// Resolves a [FilterPeriodPreset] to an inclusive start and exclusive end window.
/// Returns `null` for [FilterPeriodPreset.allTime].
/// Indian Financial Year runs 1 April – 31 March.
(DateTime start, DateTime end)? periodRangeForPreset(
  FilterPeriodPreset preset, {
  DateTime? referenceDate,
  int? fyStartYear,
  DateTime? customStart,
  DateTime? customEnd,
  int monthStartDay = 1,
  MonthStartMode monthStartMode = MonthStartMode.fixedDay,
}) {
  final ref = referenceDate ?? DateTime.now();
  switch (preset) {
    case FilterPeriodPreset.allTime:
      return null;
    case FilterPeriodPreset.weekly:
      final today = DateTime(ref.year, ref.month, ref.day);
      final monday = today.subtract(Duration(days: (today.weekday - 1)));
      return (monday, monday.add(const Duration(days: 7)));
    case FilterPeriodPreset.monthly:
      return monthCycleWindow(ref.year, ref.month, monthStartDay, mode: monthStartMode);
    case FilterPeriodPreset.yearly:
      return (DateTime(ref.year, 1, 1), DateTime(ref.year + 1, 1, 1));
    case FilterPeriodPreset.financialYear:
      final startY = fyStartYear ?? (ref.month >= 4 ? ref.year : ref.year - 1);
      return (DateTime(startY, 4, 1), DateTime(startY + 1, 4, 1));
    case FilterPeriodPreset.custom:
      if (customStart == null || customEnd == null) return null;
      final s = DateTime(customStart.year, customStart.month, customStart.day);
      final e = DateTime(customEnd.year, customEnd.month, customEnd.day + 1);
      return (s, e);
  }
}

/// Returns start years for the current and previous 2 Indian Financial Years.
List<int> lastThreeFyStartYears([DateTime? ref]) {
  final now = ref ?? DateTime.now();
  final current = now.month >= 4 ? now.year : now.year - 1;
  return [current, current - 1, current - 2];
}

/// Formats an Indian Financial Year label from its start year (e.g. 2026 → "FY 2026–27").
String financialYearLabelForYear(int startY) {
  final endShort = ((startY + 1) % 100).toString().padLeft(2, '0');
  return 'FY $startY–$endShort';
}

/// Labels the active Indian Financial Year (e.g. "FY 2026–27").
String financialYearLabel(DateTime ref) {
  final startY = ref.month >= 4 ? ref.year : ref.year - 1;
  return financialYearLabelForYear(startY);
}

/// Splits a comma-separated tag string (e.g. `"goa, #friends, Goa"`) into clean unique tag names.
List<String> parseTags(String raw) {
  if (raw.trim().isEmpty) return const [];
  final out = <String>[];
  final seen = <String>{};
  for (final part in raw.split(',')) {
    final clean = part.trim().replaceFirst(RegExp(r'^#+'), '').trim();
    if (clean.isEmpty) continue;
    if (seen.add(clean.toLowerCase())) {
      out.add(clean);
    }
  }
  return out;
}

/// Normalizes and joins tag names into a Money-Manager-compatible comma-separated string.
String joinTags(Iterable<String> tags) => parseTags(tags.join(',')).join(', ');


