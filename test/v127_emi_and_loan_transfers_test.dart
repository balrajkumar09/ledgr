import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/loan_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/models/purchase_emi_models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/services/loan_engine.dart';
import 'package:ledgr/services/purchase_emi_engine.dart';

void main() {
  group('v1.27.0 Loan interest transfer & schedule', () {
    test('LoanMeta persists interestAccountId through JSON round-trip', () {
      final meta = LoanMeta(
        accountId: 'loan_1',
        originalPrincipal: 500000,
        startDate: DateTime(2025, 1, 1),
        emiAmount: 15000,
        interestAccountId: 'acc_interest',
        rateHistory: [
          LoanRateChange(effectiveDate: DateTime(2025, 1, 1), annualRatePct: 8.5),
        ],
      );
      final restored = LoanMeta.fromJson(meta.toJson());
      expect(restored.interestAccountId, 'acc_interest');
      expect(restored.clearInterestAccountIdCheck, isTrue);
      expect(restored.copyWith(clearInterestAccountId: true).interestAccountId, isNull);
    });

    test('LoanEngine.summary counts Loan -> InterestAccount transfers and legacy expenses', () {
      final loanAcc = Account(
        id: 'loan_1',
        name: 'Home Loan',
        group: AccountGroup.loan,
        balance: 480000,
        colorValue: 0xFF7CA4FF,
        iconName: 'home',
      );
      final meta = LoanMeta(
        accountId: 'loan_1',
        originalPrincipal: 500000,
        startDate: DateTime(2025, 1, 1),
        emiAmount: 15000,
        interestAccountId: 'acc_int',
      );
      final txns = [
        // Bank -> Loan EMI transfer (principal + interest) — NOT counted as interest
        Txn(
          id: 't1',
          type: TxnType.transfer,
          amount: 15000,
          accountId: 'bank_1',
          toAccountId: 'loan_1',
          date: DateTime(2025, 2, 5),
          createdAt: DateTime(2025, 2, 5),
        ),
        // Loan -> Interest account transfer — COUNTED as interest
        Txn(
          id: 't2',
          type: TxnType.transfer,
          amount: 3400,
          accountId: 'loan_1',
          toAccountId: 'acc_int',
          date: DateTime(2025, 2, 5),
          createdAt: DateTime(2025, 2, 5),
        ),
        // Historical expense on loan account — STILL counted
        Txn(
          id: 't3',
          type: TxnType.expense,
          amount: 3500,
          accountId: 'loan_1',
          date: DateTime(2025, 1, 5),
          createdAt: DateTime(2025, 1, 5),
        ),
      ];

      final sum = LoanEngine.summary(meta: meta, account: loanAcc, accountTxns: txns);
      expect(sum.interestPaid, closeTo(6900, 0.01));
      expect(sum.principalPaid, closeTo(20000, 0.01));
    });

    test('LoanEngine.buildSchedule reaches zero balance and prepayment reduces months & interest', () {
      final meta = LoanMeta(
        accountId: 'loan_1',
        originalPrincipal: 200000,
        startDate: DateTime(2026, 1, 1),
        emiAmount: 10000,
        dueDay: 5,
        interestMode: LoanInterestMode.reducingMonthly,
        rateHistory: [
          LoanRateChange(effectiveDate: DateTime(2026, 1, 1), annualRatePct: 10.0),
          LoanRateChange(effectiveDate: DateTime(2026, 7, 1), annualRatePct: 11.0),
        ],
      );

      final base = LoanEngine.buildSchedule(
        meta: meta,
        outstandingBalance: 100000,
        startFrom: DateTime(2026, 1, 1),
      );
      expect(base.isNeverPayingOff, isFalse);
      expect(base.rows, isNotEmpty);
      expect(base.rows.last.closingBalance, 0.0);
      // Rate change kicks in by July 2026
      expect(base.rows.any((r) => r.ratePct == 11.0), isTrue);

      final prepay = LoanEngine.buildSchedule(
        meta: meta,
        outstandingBalance: 100000,
        lumpSumPrepay: 20000,
        extraMonthly: 2000,
        startFrom: DateTime(2026, 1, 1),
      );
      expect(prepay.rows.length, lessThan(base.rows.length));
      expect(prepay.totalInterest, lessThan(base.totalInterest));
    });
  });

  group('v1.27.0 Purchase EMI engine & #emi batch transactions', () {
    test('computeEmi matches standard reducing-balance formula', () {
      // ₹60,000 @ 15% p.a. for 6 months: r = 0.0125
      final emi = PurchaseEmiEngine.computeEmi(
        principal: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
      );
      // Exact standard EMI ≈ 10,442.03
      expect(emi, closeTo(10442.03, 0.05));
    });

    test('calculate sums principal exactly and applies 18% GST on interest & processing fee', () {
      final bd = PurchaseEmiEngine.calculate(
        principal: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
        firstEmiDate: DateTime(2026, 1, 31),
        processingFee: 199,
        gstRatePct: 18,
      );

      expect(bd.rows.length, 6);
      expect(bd.rows.last.closingBalance, 0.0);
      // Month 2 date clamped cleanly to Feb 28 (non-leap year 2026)
      expect(bd.rows[1].date, DateTime(2026, 2, 28));

      final prinSum = bd.rows.fold<double>(0, (s, r) => s + r.principal);
      expect(prinSum, closeTo(60000, 0.01));
      expect(bd.processingFeeGst, closeTo(35.82, 0.01));
      expect(bd.totalGst, closeTo(bd.processingFeeGst + bd.totalInterestGst, 0.01));
      expect(
        bd.grandTotal,
        closeTo(bd.totalPrincipal + bd.totalInterest + bd.processingFee + bd.totalGst, 0.01),
      );
    });

    test('generateTransactions creates 2 upfront + 3 per month expense txns, all tagged #emi', () {
      final plan = PurchaseEmiPlan(
        id: 'emi_1',
        accountId: 'card_1',
        title: 'iPhone 16',
        principalAmount: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
        monthlyEmi: 0,
        processingFee: 199,
        gstRatePct: 18,
        purchaseDate: DateTime(2026, 1, 10),
        firstEmiDate: DateTime(2026, 1, 15),
        categoryId: 'cat_shop',
        chargesCategoryId: 'cat_fees',
        extraTag: 'iphone',
        createdAt: DateTime(2026, 1, 10),
      );
      final bd = PurchaseEmiEngine.calculate(
        principal: plan.principalAmount,
        annualRatePct: plan.annualRatePct,
        tenureMonths: plan.tenureMonths,
        firstEmiDate: plan.firstEmiDate,
        processingFee: plan.processingFee,
        gstRatePct: plan.gstRatePct,
      );

      var seq = 0;
      final txns = PurchaseEmiEngine.generateTransactions(
        plan: plan,
        breakdown: bd,
        idGenerator: (_) => 'tx_${++seq}',
      );

      // 2 upfront (Fee + GST on Fee) + 6 * 3 (Principal + Interest + GST on Interest) = 20
      expect(txns.length, 20);
      expect(bd.expectedTransactionCount, 20);
      for (final t in txns) {
        expect(t.type, TxnType.expense);
        expect(t.accountId, 'card_1');
        final tags = parseTags(t.tag);
        expect(tags, contains('emi'));
        expect(tags, contains('iphone'));
      }
      expect(txns.where((t) => t.note.contains('Processing Fee')).length, 2);
      expect(txns.where((t) => t.note.contains('(Principal)')).length, 6);
      expect(txns.where((t) => t.note.contains('(Interest)')).length, 6);
      expect(txns.where((t) => t.note.contains('(GST 18%)')).length, 6);
    });

    test('zero-interest EMI skips zero interest/GST rows cleanly', () {
      final plan = PurchaseEmiPlan(
        id: 'emi_0',
        accountId: 'card_1',
        title: 'Fridge',
        principalAmount: 30000,
        annualRatePct: 0,
        tenureMonths: 3,
        monthlyEmi: 10000,
        processingFee: 0,
        gstRatePct: 18,
        purchaseDate: DateTime(2026, 1, 1),
        firstEmiDate: DateTime(2026, 2, 1),
        createdAt: DateTime(2026, 1, 1),
      );
      final bd = PurchaseEmiEngine.calculate(
        principal: 30000,
        annualRatePct: 0,
        tenureMonths: 3,
        firstEmiDate: DateTime(2026, 2, 1),
      );
      final txns = PurchaseEmiEngine.generateTransactions(plan: plan, breakdown: bd);
      expect(txns.length, 3);
      expect(bd.expectedTransactionCount, 3);
      expect(bd.totalInterest, 0);
      expect(bd.totalGst, 0);
    });

    test('statusFor tracks ongoing months left and completed state accurately', () {
      final plan = PurchaseEmiPlan(
        id: 'emi_s',
        accountId: 'card_1',
        title: 'Laptop',
        principalAmount: 60000,
        annualRatePct: 12,
        tenureMonths: 6,
        monthlyEmi: 0,
        processingFee: 199,
        gstRatePct: 18,
        purchaseDate: DateTime(2026, 1, 1),
        firstEmiDate: DateTime(2026, 1, 15),
        createdAt: DateTime(2026, 1, 1),
      );
      final mid = PurchaseEmiEngine.statusFor(
        plan: plan,
        nowOverride: DateTime(2026, 3, 20),
      );
      expect(mid.monthsElapsed, 3); // Jan 15, Feb 15, Mar 15
      expect(mid.monthsLeft, 3);
      expect(mid.isCompleted, isFalse);
      expect(mid.nextEmiDate, DateTime(2026, 4, 15));
      expect(mid.totalPayableLeft, greaterThan(0));

      final done = PurchaseEmiEngine.statusFor(
        plan: plan,
        nowOverride: DateTime(2026, 7, 1),
      );
      expect(done.monthsElapsed, 6);
      expect(done.monthsLeft, 0);
      expect(done.isCompleted, isTrue);
      expect(done.totalPayableLeft, 0);
    });

    test('manual EMI override detects balloon final month and early payoff', () {
      final low = PurchaseEmiEngine.calculate(
        principal: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
        firstEmiDate: DateTime(2026, 1, 1),
        overrideMonthlyEmi: 5000,
      );
      expect(low.hasBalloonFinalMonth, isTrue);
      expect(low.rows.last.closingBalance, 0.0);

      final high = PurchaseEmiEngine.calculate(
        principal: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
        firstEmiDate: DateTime(2026, 1, 1),
        overrideMonthlyEmi: 25000,
      );
      expect(high.clearsEarly, isTrue);
      expect(high.rows.last.closingBalance, 0.0);
    });

    test('PurchaseEmiPlan JSON round-trip preserves all fields', () {
      final plan = PurchaseEmiPlan(
        id: 'emi_rt',
        accountId: 'card_9',
        title: 'TV',
        principalAmount: 45000,
        annualRatePct: 14.5,
        tenureMonths: 9,
        monthlyEmi: 5305.2,
        processingFee: 299,
        gstRatePct: 18,
        purchaseDate: DateTime(2026, 4, 1),
        firstEmiDate: DateTime(2026, 5, 1),
        categoryId: 'cat_1',
        subcategory: 'Electronics',
        chargesCategoryId: 'cat_2',
        chargesSubcategory: 'Bank Fees',
        extraTag: 'tv',
        linkedTxnIds: const ['a', 'b', 'c'],
        note: 'No-cost converted',
        createdAt: DateTime(2026, 4, 1),
      );
      final restored = PurchaseEmiPlan.fromJson(plan.toJson());
      expect(restored.id, 'emi_rt');
      expect(restored.accountId, 'card_9');
      expect(restored.principalAmount, 45000);
      expect(restored.tenureMonths, 9);
      expect(restored.processingFee, 299);
      expect(restored.extraTag, 'tv');
      expect(restored.linkedTxnIds, ['a', 'b', 'c']);
      expect(restored.chargesCategoryId, 'cat_2');
    });
  });
}

extension on LoanMeta {
  bool get clearInterestAccountIdCheck => interestAccountId != null;
}
