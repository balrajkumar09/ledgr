import 'dart:math' as math;
import '../models/loan_models.dart';
import '../models/models.dart';
import 'formatters.dart';

/// Pure, zero-I/O loan math engine supporting floating-rate history,
/// reducing/flat/manual interest modes, EMI splits, payoff projections,
/// prepayment comparisons, and cycle due-status alerts.
class LoanEngine {
  LoanEngine._();

  /// Returns the annual interest rate (%) effective on [date].
  /// Walks [LoanMeta.rateHistory] chronologically; if [date] precedes all entries,
  /// falls back to the earliest recorded rate (or `0` when empty).
  static double activeRateOn(LoanMeta meta, DateTime date) {
    final sorted = meta.sortedRates;
    if (sorted.isEmpty) return 0.0;
    final dayOnly = DateTime(date.year, date.month, date.day);
    double? active;
    for (final r in sorted) {
      final eff = DateTime(r.effectiveDate.year, r.effectiveDate.month, r.effectiveDate.day);
      if (!eff.isAfter(dayOnly)) {
        active = r.annualRatePct;
      } else {
        break;
      }
    }
    return (active ?? sorted.first.annualRatePct).clamp(0.0, 200.0);
  }

  /// Estimates one monthly interest accrual using [meta.interestMode].
  static double estimateMonthlyInterest({
    required LoanMeta meta,
    required double outstandingBalance,
    required DateTime asOf,
  }) {
    final bal = outstandingBalance.abs();
    if (bal <= 0.005 || meta.interestMode == LoanInterestMode.manualOnly) {
      return 0.0;
    }
    final rate = activeRateOn(meta, asOf);
    if (rate <= 0) return 0.0;
    final base = meta.interestMode == LoanInterestMode.flatAnnual
        ? (meta.originalPrincipal > 0 ? meta.originalPrincipal : bal)
        : bal;
    return ((base * rate / 1200.0) * 100).round() / 100.0;
  }

  /// Estimates `(emi, principal, interest)` for a single payment date.
  static ({double emi, double principal, double interest, double ratePct}) estimateEmiSplit({
    required LoanMeta meta,
    required double outstandingBalance,
    required DateTime paymentDate,
    double? overrideEmi,
  }) {
    final bal = math.max(0.0, outstandingBalance);
    final rate = activeRateOn(meta, paymentDate);
    final emi = math.max(0.0, overrideEmi ?? meta.emiAmount);
    final estInt = estimateMonthlyInterest(
      meta: meta,
      outstandingBalance: bal,
      asOf: paymentDate,
    );
    if (emi <= 0) {
      return (emi: 0, principal: 0, interest: estInt, ratePct: rate);
    }
    final interest = math.min(estInt, emi);
    final principal = math.min(bal, math.max(0.0, emi - interest));
    return (
      emi: emi,
      principal: (principal * 100).round() / 100.0,
      interest: (interest * 100).round() / 100.0,
      ratePct: rate,
    );
  }

  /// Projects month-by-month loan payoff (capped at 600 months = 50 years).
  static ({
    int monthsRemaining,
    DateTime? payoffDate,
    double totalRemainingInterest,
    double totalRemainingPayment,
    bool isNeverPayingOff,
  }) projectPayoff({
    required LoanMeta meta,
    required double outstandingBalance,
    double extraMonthly = 0,
    double lumpSumPrepay = 0,
    DateTime? startFrom,
  }) {
    final now = startFrom ?? DateTime.now();
    var bal = math.max(0.0, outstandingBalance - math.max(0.0, lumpSumPrepay));
    if (bal <= 0.01) {
      return (
        monthsRemaining: 0,
        payoffDate: DateTime(now.year, now.month, now.day),
        totalRemainingInterest: 0,
        totalRemainingPayment: math.min(math.max(0.0, outstandingBalance), math.max(0.0, lumpSumPrepay)),
        isNeverPayingOff: false,
      );
    }

    final monthlyPay = math.max(0.0, meta.emiAmount) + math.max(0.0, extraMonthly);
    if (monthlyPay <= 0.01) {
      return (
        monthsRemaining: 0,
        payoffDate: null,
        totalRemainingInterest: 0,
        totalRemainingPayment: 0,
        isNeverPayingOff: true,
      );
    }

    double totalInterest = 0;
    double totalPaid = math.min(math.max(0.0, outstandingBalance), math.max(0.0, lumpSumPrepay));
    int months = 0;
    const maxMonths = 600;

    while (bal > 0.01 && months < maxMonths) {
      months++;
      final simDate = DateTime(now.year, now.month + months, 1);
      final interest = estimateMonthlyInterest(
        meta: meta,
        outstandingBalance: bal,
        asOf: simDate,
      );
      if (months == 1 && interest >= monthlyPay && meta.interestMode != LoanInterestMode.manualOnly) {
        return (
          monthsRemaining: 0,
          payoffDate: null,
          totalRemainingInterest: 0,
          totalRemainingPayment: 0,
          isNeverPayingOff: true,
        );
      }
      final needed = bal + interest;
      final pay = math.min(needed, monthlyPay);
      bal = math.max(0.0, needed - pay);
      totalInterest += interest;
      totalPaid += pay;
    }

    return (
      monthsRemaining: months,
      payoffDate: bal <= 0.01 ? clampedMonthDate(now.year, now.month + months, meta.dueDay) : null,
      totalRemainingInterest: (totalInterest * 100).round() / 100.0,
      totalRemainingPayment: (totalPaid * 100).round() / 100.0,
      isNeverPayingOff: bal > 0.01,
    );
  }

  /// Compares baseline payoff against an optional lump-sum and/or extra monthly prepayment.
  static ({
    int monthsSaved,
    double interestSaved,
    DateTime? newPayoffDate,
    int newMonthsRemaining,
    bool valid,
  }) comparePrepayment({
    required LoanMeta meta,
    required double outstandingBalance,
    double extraMonthly = 0,
    double lumpSumPrepay = 0,
    DateTime? startFrom,
  }) {
    final base = projectPayoff(
      meta: meta,
      outstandingBalance: outstandingBalance,
      startFrom: startFrom,
    );
    final next = projectPayoff(
      meta: meta,
      outstandingBalance: outstandingBalance,
      extraMonthly: extraMonthly,
      lumpSumPrepay: lumpSumPrepay,
      startFrom: startFrom,
    );
    if (base.isNeverPayingOff || next.isNeverPayingOff) {
      return (
        monthsSaved: 0,
        interestSaved: 0,
        newPayoffDate: next.payoffDate,
        newMonthsRemaining: next.monthsRemaining,
        valid: !next.isNeverPayingOff,
      );
    }
    return (
      monthsSaved: math.max(0, base.monthsRemaining - next.monthsRemaining),
      interestSaved: math.max(0.0, ((base.totalRemainingInterest - next.totalRemainingInterest) * 100).round() / 100.0),
      newPayoffDate: next.payoffDate,
      newMonthsRemaining: next.monthsRemaining,
      valid: true,
    );
  }

  /// Generates a complete month-by-month amortization schedule until payoff (capped at 600 months).
  /// Respects floating interest rate changes across future dates and optional prepayment inputs.
  static ({
    List<({
      int monthNumber,
      DateTime date,
      double openingBalance,
      double payment,
      double principal,
      double interest,
      double closingBalance,
      double ratePct,
    })> rows,
    double totalInterest,
    double totalPayment,
    bool isNeverPayingOff,
  }) buildSchedule({
    required LoanMeta meta,
    required double outstandingBalance,
    double extraMonthly = 0,
    double lumpSumPrepay = 0,
    DateTime? startFrom,
  }) {
    final now = startFrom ?? DateTime.now();
    double r2(double x) => (x * 100).round() / 100.0;

    final clampedLump = math.min(math.max(0.0, outstandingBalance), math.max(0.0, lumpSumPrepay));
    var bal = r2(math.max(0.0, outstandingBalance - clampedLump));
    final rows = <({
      int monthNumber,
      DateTime date,
      double openingBalance,
      double payment,
      double principal,
      double interest,
      double closingBalance,
      double ratePct,
    })>[];

    if (bal <= 0.01) {
      return (rows: rows, totalInterest: 0, totalPayment: clampedLump, isNeverPayingOff: false);
    }

    final monthlyPay = math.max(0.0, meta.emiAmount) + math.max(0.0, extraMonthly);
    if (monthlyPay <= 0.01) {
      return (rows: rows, totalInterest: 0, totalPayment: clampedLump, isNeverPayingOff: true);
    }

    double totalInterest = 0;
    double totalPaid = clampedLump;
    const maxMonths = 600;
    int months = 0;

    while (bal > 0.01 && months < maxMonths) {
      months++;
      final date = clampedMonthDate(now.year, now.month + months, meta.dueDay);
      final rate = activeRateOn(meta, date);
      final interest = estimateMonthlyInterest(
        meta: meta,
        outstandingBalance: bal,
        asOf: date,
      );
      if (months == 1 && interest >= monthlyPay && meta.interestMode != LoanInterestMode.manualOnly) {
        return (rows: rows, totalInterest: 0, totalPayment: clampedLump, isNeverPayingOff: true);
      }
      final needed = r2(bal + interest);
      final pay = math.min(needed, r2(monthlyPay));
      final prin = r2(math.min(bal, math.max(0.0, pay - interest)));
      final closing = r2(math.max(0.0, bal - prin));
      rows.add((
        monthNumber: months,
        date: date,
        openingBalance: bal,
        payment: pay,
        principal: prin,
        interest: interest,
        closingBalance: closing,
        ratePct: rate,
      ));
      bal = closing;
      totalInterest += interest;
      totalPaid += pay;
    }

    return (
      rows: rows,
      totalInterest: r2(totalInterest),
      totalPayment: r2(totalPaid),
      isNeverPayingOff: bal > 0.01,
    );
  }

  static bool isPrepaymentTxn(Txn tx, String loanAccountId) {
    if (tx.type != TxnType.transfer || tx.toAccountId != loanAccountId) return false;
    final tagsLower = parseTags(tx.tag).map((t) => t.toLowerCase());
    return tagsLower.contains('prepayment') || tx.note.toLowerCase().contains('prepay');
  }

  static bool isDisbursementTxn(Txn tx, LoanMeta meta, String loanAccountId) {
    final noteLower = tx.note.toLowerCase();
    final tagsLower = parseTags(tx.tag).map((t) => t.toLowerCase());
    if (tx.type == TxnType.transfer && tx.accountId == loanAccountId) {
      if (meta.interestAccountId != null && tx.toAccountId == meta.interestAccountId) {
        return false;
      }
      if (tagsLower.contains('disbursement') || noteLower.contains('disburs')) {
        return true;
      }
      // Treat any non-interest, non-sync outgoing Loan transfer as a manual disbursement.
      return !noteLower.contains('interest') && !noteLower.contains('sync');
    }
    if (tx.type == TxnType.expense && tx.accountId == loanAccountId) {
      return tagsLower.contains('disbursement') || noteLower.contains('disburs');
    }
    return false;
  }

  /// Returns the next sequential EMI number (`paid regular EMIs + offset + 1`).
  static int nextEmiNumber(LoanMeta meta, List<Txn> accountTxns) {
    int count = 0;
    for (final tx in accountTxns) {
      if (tx.type == TxnType.transfer &&
          tx.toAccountId == meta.accountId &&
          !isPrepaymentTxn(tx, meta.accountId)) {
        count++;
      }
    }
    return count + meta.paidEmiCountOffset + 1;
  }

  /// Computes progress, sanctioned vs disbursed metrics, prepayments, next EMI #,
  /// interest paid so far, and sign-warning flag dynamically from live balance & txns.
  /// Counts both Loan -> Interest Account transfers AND historical Loan interest expenses.
  static ({
    double outstanding,
    double originalPrincipal,
    double sanctionedAmount,
    double totalDisbursed,
    double remainingToDisburse,
    double totalPrepayments,
    int emiCountPaid,
    int nextEmiNumber,
    double principalPaid,
    double interestPaid,
    double progressPct,
    bool hasNegativeBalanceWarning,
  }) summary({
    required LoanMeta meta,
    required Account account,
    required List<Txn> accountTxns,
  }) {
    final negWarn = account.balance < -0.01;
    final outstanding = math.max(0.0, account.balance);

    double disbursedFromTxns = 0;
    double totalPrepayments = 0;
    int emiPaidCount = 0;
    double interestPaid = 0;

    for (final tx in accountTxns) {
      if (isPrepaymentTxn(tx, account.id)) {
        totalPrepayments += tx.amount;
        continue;
      }
      if (tx.type == TxnType.transfer && tx.toAccountId == account.id) {
        emiPaidCount++;
        continue;
      }
      if (isDisbursementTxn(tx, meta, account.id)) {
        disbursedFromTxns += tx.amount;
        continue;
      }
      if (tx.type == TxnType.transfer &&
          meta.interestAccountId != null &&
          tx.accountId == account.id &&
          tx.toAccountId == meta.interestAccountId) {
        interestPaid += tx.amount;
      } else if (tx.type == TxnType.expense) {
        if (meta.interestCategoryId == null ||
            tx.categoryId == meta.interestCategoryId ||
            tx.accountId == account.id) {
          interestPaid += tx.amount;
        }
      }
    }

    // Disbursed = initial pre-Ledgr disbursed principal + all logged disbursement txns.
    // Never add `outstanding` on top of `disbursedFromTxns` (prevents double counting!),
    // and never shrink `totalDisbursed` when EMI/prepayments lower `outstanding`.
    final double totalDisbursed;
    if (meta.originalPrincipal > 0 || disbursedFromTxns > 0) {
      totalDisbursed = meta.originalPrincipal + disbursedFromTxns;
    } else {
      totalDisbursed = outstanding;
    }
    final sanctioned = meta.sanctionedAmount;
    final remainingToDisburse =
        sanctioned > 0 ? math.max(0.0, sanctioned - totalDisbursed) : 0.0;
    final principalPaid = math.max(0.0, totalDisbursed - outstanding);
    final pct = totalDisbursed > 0 ? (principalPaid / totalDisbursed).clamp(0.0, 1.0) : 0.0;
    final totalEmisPaid = emiPaidCount + meta.paidEmiCountOffset;

    return (
      outstanding: outstanding,
      originalPrincipal: totalDisbursed,
      sanctionedAmount: sanctioned,
      totalDisbursed: totalDisbursed,
      remainingToDisburse: remainingToDisburse,
      totalPrepayments: totalPrepayments,
      emiCountPaid: totalEmisPaid,
      nextEmiNumber: totalEmisPaid + 1,
      principalPaid: principalPaid,
      interestPaid: interestPaid,
      progressPct: pct,
      hasNegativeBalanceWarning: negWarn,
    );
  }

  /// Computes next EMI due date & status pill for a loan account.
  /// Detects if a regular (non-prepayment) transfer INTO the loan occurred in the current cycle window.
  static ({
    DateTime dueDate,
    int daysDelta,
    bool paidThisCycle,
    bool isOverdue,
    bool isDueSoon,
    String statusText,
  }) emiDueStatus({
    required LoanMeta meta,
    required List<Txn> accountTxns,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueThisMonth = clampedMonthDate(today.year, today.month, meta.dueDay);
    final cycleStart = clampedMonthDate(today.year, today.month - 1, meta.dueDay)
        .add(const Duration(days: 1));
    final cycleEndExcl = dueThisMonth.add(const Duration(days: 1));

    final paidThisCycle = accountTxns.any(
      (t) =>
          t.type == TxnType.transfer &&
          t.toAccountId == meta.accountId &&
          !isPrepaymentTxn(t, meta.accountId) &&
          !t.date.isBefore(cycleStart) &&
          t.date.isBefore(cycleEndExcl),
    );

    if (paidThisCycle) {
      final nextDue = clampedMonthDate(today.year, today.month + 1, meta.dueDay);
      final daysNext = nextDue.difference(today).inDays;
      return (
        dueDate: nextDue,
        daysDelta: daysNext,
        paidThisCycle: true,
        isOverdue: false,
        isDueSoon: false,
        statusText: 'Paid · Next in ${daysNext}d',
      );
    }

    final daysDelta = dueThisMonth.difference(today).inDays;
    if (daysDelta < 0) {
      return (
        dueDate: dueThisMonth,
        daysDelta: daysDelta,
        paidThisCycle: false,
        isOverdue: true,
        isDueSoon: true,
        statusText: '${-daysDelta}d overdue',
      );
    }
    if (daysDelta == 0) {
      return (
        dueDate: dueThisMonth,
        daysDelta: 0,
        paidThisCycle: false,
        isOverdue: false,
        isDueSoon: true,
        statusText: 'EMI due today',
      );
    }
    return (
      dueDate: dueThisMonth,
      daysDelta: daysDelta,
      paidThisCycle: false,
      isOverdue: false,
      isDueSoon: daysDelta <= meta.alertDaysBefore,
      statusText: 'EMI in ${daysDelta}d',
    );
  }
}
