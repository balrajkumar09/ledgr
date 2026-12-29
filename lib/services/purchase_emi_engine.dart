import 'dart:math' as math;
import '../models/models.dart';
import '../models/purchase_emi_models.dart';
import 'formatters.dart';

/// One monthly installment row in a Purchase EMI amortization schedule.
class PurchaseEmiScheduleRow {
  const PurchaseEmiScheduleRow({
    required this.monthNumber,
    required this.date,
    required this.openingBalance,
    required this.principal,
    required this.interest,
    required this.gstOnInterest,
    required this.closingBalance,
  });

  final int monthNumber;
  final DateTime date;
  final double openingBalance;
  final double principal;
  final double interest;
  final double gstOnInterest;
  final double closingBalance;

  /// Bank's EMI debit before GST (`principal + interest`).
  double get emiAmount => _r2(principal + interest);

  /// Total billed for this month including GST on interest.
  double get totalMonthlyOutflow => _r2(principal + interest + gstOnInterest);
}

/// Complete calculated breakdown for a Purchase EMI plan.
class PurchaseEmiBreakdown {
  const PurchaseEmiBreakdown({
    required this.computedEmi,
    required this.usedEmi,
    required this.processingFee,
    required this.processingFeeGst,
    required this.totalPrincipal,
    required this.totalInterest,
    required this.totalInterestGst,
    required this.rows,
    required this.hasBalloonFinalMonth,
    required this.clearsEarly,
  });

  final double computedEmi;
  final double usedEmi;
  final double processingFee;
  final double processingFeeGst;
  final double totalPrincipal;
  final double totalInterest;
  final double totalInterestGst;
  final List<PurchaseEmiScheduleRow> rows;
  final bool hasBalloonFinalMonth;
  final bool clearsEarly;

  double get totalGst => _r2(processingFeeGst + totalInterestGst);
  double get grandTotal => _r2(totalPrincipal + totalInterest + processingFee + totalGst);
  double get extraCostOverPrincipal => _r2(totalInterest + processingFee + totalGst);

  int get expectedTransactionCount {
    int count = 0;
    if (processingFee > 0.005) count++;
    if (processingFeeGst > 0.005) count++;
    for (final row in rows) {
      if (row.principal > 0.005) count++;
      if (row.interest > 0.005) count++;
      if (row.gstOnInterest > 0.005) count++;
    }
    return count;
  }
}

/// Live remaining/completed status snapshot for an active Purchase EMI plan.
class PurchaseEmiStatus {
  const PurchaseEmiStatus({
    required this.monthsElapsed,
    required this.monthsLeft,
    required this.principalPaid,
    required this.principalLeft,
    required this.totalPayableLeft,
    required this.totalPaidSoFar,
    required this.progressPct,
    required this.isCompleted,
    this.nextEmiDate,
    this.nextEmiTotal,
  });

  final int monthsElapsed;
  final int monthsLeft;
  final double principalPaid;
  final double principalLeft;
  final double totalPayableLeft;
  final double totalPaidSoFar;
  final double progressPct;
  final bool isCompleted;
  final DateTime? nextEmiDate;
  final double? nextEmiTotal;
}

double _r2(double x) => (x * 100.0).round() / 100.0;

/// Pure, unit-testable math engine for Credit Card / Account Purchase EMIs
/// (reducing balance interest + GST on interest & processing fee).
class PurchaseEmiEngine {
  PurchaseEmiEngine._();

  /// Computes standard reducing-balance monthly EMI (`P * r * (1+r)^n / ((1+r)^n - 1)`).
  static double computeEmi({
    required double principal,
    required double annualRatePct,
    required int tenureMonths,
  }) {
    if (principal <= 0 || tenureMonths <= 0) return 0.0;
    if (annualRatePct <= 0) return _r2(principal / tenureMonths);
    final r = annualRatePct / 1200.0;
    final factor = math.pow(1.0 + r, tenureMonths).toDouble();
    final denom = factor - 1.0;
    if (denom <= 0) return _r2(principal / tenureMonths);
    return _r2(principal * r * factor / denom);
  }

  /// Calculates full upfront + monthly amortization schedule.
  /// Final month absorbs rounding residue so sum(principal) === exact [principal].
  static PurchaseEmiBreakdown calculate({
    required double principal,
    required double annualRatePct,
    required int tenureMonths,
    required DateTime firstEmiDate,
    double processingFee = 0.0,
    double gstRatePct = 18.0,
    double? overrideMonthlyEmi,
  }) {
    final safeP = _r2(math.max(0.0, principal));
    final safeN = tenureMonths.clamp(1, 120);
    final safeRate = math.max(0.0, annualRatePct);
    final safeGst = math.max(0.0, gstRatePct);
    final fee = _r2(math.max(0.0, processingFee));
    final feeGst = fee > 0 ? _r2(fee * safeGst / 100.0) : 0.0;

    final computed = computeEmi(
      principal: safeP,
      annualRatePct: safeRate,
      tenureMonths: safeN,
    );
    final usedEmi = (overrideMonthlyEmi != null && overrideMonthlyEmi > 0)
        ? _r2(overrideMonthlyEmi)
        : computed;

    final r = safeRate / 1200.0;
    final rows = <PurchaseEmiScheduleRow>[];
    var bal = safeP;
    double totPrin = 0;
    double totInt = 0;
    double totIntGst = 0;
    bool hasBalloon = false;
    bool clearsEarly = false;

    for (var m = 1; m <= safeN; m++) {
      final date = clampedMonthDate(firstEmiDate.year, firstEmiDate.month + (m - 1), firstEmiDate.day);
      final opening = bal;
      if (opening <= 0.005) {
        clearsEarly = true;
        rows.add(PurchaseEmiScheduleRow(
          monthNumber: m,
          date: date,
          openingBalance: 0,
          principal: 0,
          interest: 0,
          gstOnInterest: 0,
          closingBalance: 0,
        ));
        continue;
      }

      final interest = r > 0 ? _r2(opening * r) : 0.0;
      double prin;
      if (m == safeN) {
        prin = opening;
        if (usedEmi > 0 && (prin + interest) > usedEmi + 5.0) {
          hasBalloon = true;
        }
      } else {
        final rawPrin = usedEmi - interest;
        if (rawPrin <= 0) {
          prin = 0.0;
        } else {
          prin = _r2(math.min(opening, rawPrin));
        }
        if (m < safeN && _r2(opening - prin) <= 0.005) {
          clearsEarly = true;
        }
      }
      final gstOnInt = interest > 0 ? _r2(interest * safeGst / 100.0) : 0.0;
      final closing = _r2(math.max(0.0, opening - prin));

      rows.add(PurchaseEmiScheduleRow(
        monthNumber: m,
        date: date,
        openingBalance: opening,
        principal: prin,
        interest: interest,
        gstOnInterest: gstOnInt,
        closingBalance: closing,
      ));

      bal = closing;
      totPrin = _r2(totPrin + prin);
      totInt = _r2(totInt + interest);
      totIntGst = _r2(totIntGst + gstOnInt);
    }

    return PurchaseEmiBreakdown(
      computedEmi: computed,
      usedEmi: usedEmi,
      processingFee: fee,
      processingFeeGst: feeGst,
      totalPrincipal: totPrin,
      totalInterest: totInt,
      totalInterestGst: totIntGst,
      rows: rows,
      hasBalloonFinalMonth: hasBalloon,
      clearsEarly: clearsEarly,
    );
  }

  /// Generates all expense transactions for a [PurchaseEmiPlan]:
  /// - Upfront processing fee + GST on processing fee (logged on `plan.purchaseDate`)
  /// - Per month: Principal, Interest, and GST on Interest (all `TxnType.expense`)
  /// - Tags every single transaction with `emi` (displayed as `#emi`) + optional `extraTag`.
  static List<Txn> generateTransactions({
    required PurchaseEmiPlan plan,
    required PurchaseEmiBreakdown breakdown,
    String Function(String prefix)? idGenerator,
  }) {
    final makeId = idGenerator ?? generateId;
    final created = DateTime.now();
    final tags = joinTags([
      'emi',
      if (plan.extraTag != null && plan.extraTag!.trim().isNotEmpty) plan.extraTag!,
    ]);
    final chargesCatId = plan.chargesCategoryId ?? plan.categoryId;
    final chargesSub = plan.chargesCategoryId != null ? plan.chargesSubcategory : plan.subcategory;
    final gstLabel = plan.gstRatePct == plan.gstRatePct.roundToDouble()
        ? '${plan.gstRatePct.round()}%'
        : '${plan.gstRatePct.toStringAsFixed(1)}%';
    final detailBase = (plan.note != null && plan.note!.trim().isNotEmpty)
        ? '${plan.note!.trim()} · '
        : '';
    final out = <Txn>[];

    // Upfront Month-1 Processing Fee & GST on Processing Fee
    if (breakdown.processingFee > 0.005) {
      out.add(Txn(
        id: makeId('tx'),
        type: TxnType.expense,
        amount: breakdown.processingFee,
        accountId: plan.accountId,
        categoryId: chargesCatId,
        subcategory: chargesSub,
        date: plan.purchaseDate,
        note: '${plan.title} · Processing Fee',
        description: '${detailBase}EMI upfront charge',
        tag: tags,
        createdAt: created,
      ));
    }
    if (breakdown.processingFeeGst > 0.005) {
      out.add(Txn(
        id: makeId('tx'),
        type: TxnType.expense,
        amount: breakdown.processingFeeGst,
        accountId: plan.accountId,
        categoryId: chargesCatId,
        subcategory: chargesSub,
        date: plan.purchaseDate,
        note: '${plan.title} · GST on Processing Fee',
        description: '$detailBase$gstLabel GST on fee ${_r2(breakdown.processingFee)}',
        tag: tags,
        createdAt: created,
      ));
    }

    // Monthly Principal + Interest + GST triple
    final n = breakdown.rows.length;
    for (final row in breakdown.rows) {
      if (row.principal > 0.005) {
        out.add(Txn(
          id: makeId('tx'),
          type: TxnType.expense,
          amount: row.principal,
          accountId: plan.accountId,
          categoryId: plan.categoryId,
          subcategory: plan.subcategory,
          date: row.date,
          note: '${plan.title} · EMI ${row.monthNumber}/$n (Principal)',
          description: '${detailBase}Opening ${_r2(row.openingBalance)} → Closing ${_r2(row.closingBalance)}',
          tag: tags,
          createdAt: created,
        ));
      }
      if (row.interest > 0.005) {
        out.add(Txn(
          id: makeId('tx'),
          type: TxnType.expense,
          amount: row.interest,
          accountId: plan.accountId,
          categoryId: chargesCatId,
          subcategory: chargesSub,
          date: row.date,
          note: '${plan.title} · EMI ${row.monthNumber}/$n (Interest)',
          description: '$detailBase${plan.annualRatePct.toStringAsFixed(2)}% p.a. reducing',
          tag: tags,
          createdAt: created,
        ));
      }
      if (row.gstOnInterest > 0.005) {
        out.add(Txn(
          id: makeId('tx'),
          type: TxnType.expense,
          amount: row.gstOnInterest,
          accountId: plan.accountId,
          categoryId: chargesCatId,
          subcategory: chargesSub,
          date: row.date,
          note: '${plan.title} · EMI ${row.monthNumber}/$n (GST $gstLabel)',
          description: '$detailBase$gstLabel GST on interest ${_r2(row.interest)}',
          tag: tags,
          createdAt: created,
        ));
      }
    }

    return out;
  }

  /// Evaluates elapsed vs remaining installments as of [nowOverride] (defaults to today).
  static PurchaseEmiStatus statusFor({
    required PurchaseEmiPlan plan,
    PurchaseEmiBreakdown? breakdownOverride,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final bd = breakdownOverride ??
        calculate(
          principal: plan.principalAmount,
          annualRatePct: plan.annualRatePct,
          tenureMonths: plan.tenureMonths,
          firstEmiDate: plan.firstEmiDate,
          processingFee: plan.processingFee,
          gstRatePct: plan.gstRatePct,
          overrideMonthlyEmi: plan.monthlyEmi > 0 ? plan.monthlyEmi : null,
        );

    int elapsed = 0;
    double prinPaid = 0;
    double prinLeft = 0;
    double payPaid = _r2(bd.processingFee + bd.processingFeeGst);
    double payLeft = 0;
    DateTime? nextDate;
    double? nextTotal;

    for (final row in bd.rows) {
      final rowDay = DateTime(row.date.year, row.date.month, row.date.day);
      if (!rowDay.isAfter(today)) {
        elapsed++;
        prinPaid += row.principal;
        payPaid += row.totalMonthlyOutflow;
      } else {
        prinLeft += row.principal;
        payLeft += row.totalMonthlyOutflow;
        nextDate ??= rowDay;
        nextTotal ??= row.totalMonthlyOutflow;
      }
    }

    final monthsLeft = math.max(0, bd.rows.length - elapsed);
    final pct = bd.rows.isNotEmpty ? (elapsed / bd.rows.length).clamp(0.0, 1.0) : 1.0;

    return PurchaseEmiStatus(
      monthsElapsed: elapsed,
      monthsLeft: monthsLeft,
      principalPaid: _r2(prinPaid),
      principalLeft: _r2(prinLeft),
      totalPayableLeft: _r2(payLeft),
      totalPaidSoFar: _r2(payPaid),
      progressPct: pct,
      isCompleted: monthsLeft == 0,
      nextEmiDate: nextDate,
      nextEmiTotal: nextTotal,
    );
  }
}
