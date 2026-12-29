import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/loan_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/loan_engine.dart';

Account _loanAcc({double balance = 1000000}) => Account(
      id: 'loan_1',
      name: 'Home Loan',
      group: AccountGroup.loan,
      balance: balance,
      colorValue: 0xFF8374FF,
      iconName: 'receipt_long',
    );

LoanMeta _sampleMeta({
  double originalPrincipal = 1000000,
  double emiAmount = 20000,
  int dueDay = 5,
  LoanInterestMode mode = LoanInterestMode.reducingMonthly,
  List<LoanRateChange>? rates,
}) =>
    LoanMeta(
      accountId: 'loan_1',
      originalPrincipal: originalPrincipal,
      startDate: DateTime(2025, 1, 5),
      emiAmount: emiAmount,
      dueDay: dueDay,
      interestMode: mode,
      alertDaysBefore: 5,
      rateHistory: rates ??
          [
            LoanRateChange(effectiveDate: DateTime(2026, 6, 1), annualRatePct: 9.25, note: 'Rate hike'),
            LoanRateChange(effectiveDate: DateTime(2025, 1, 1), annualRatePct: 8.50, note: 'Initial'),
            LoanRateChange(effectiveDate: DateTime(2026, 12, 1), annualRatePct: 8.75, note: 'Repo cut'),
          ],
    );

void main() {
  group('LoanMeta JSON serialization & floating rate history', () {
    test('round-trips LoanMeta and sorts rateHistory chronologically', () {
      final meta = _sampleMeta();
      final json = meta.toJson();
      final restored = LoanMeta.fromJson(Map<String, dynamic>.from(json));

      expect(restored.accountId, 'loan_1');
      expect(restored.originalPrincipal, 1000000);
      expect(restored.emiAmount, 20000);
      expect(restored.dueDay, 5);
      expect(restored.interestMode, LoanInterestMode.reducingMonthly);
      expect(restored.sortedRates.map((r) => r.annualRatePct).toList(), [8.50, 9.25, 8.75]);
    });

    test('activeRateOn picks exact effective rate across floating-rate changes', () {
      final meta = _sampleMeta();
      expect(LoanEngine.activeRateOn(meta, DateTime(2024, 12, 31)), 8.50);
      expect(LoanEngine.activeRateOn(meta, DateTime(2025, 5, 10)), 8.50);
      expect(LoanEngine.activeRateOn(meta, DateTime(2026, 6, 1)), 9.25);
      expect(LoanEngine.activeRateOn(meta, DateTime(2026, 11, 30)), 9.25);
      expect(LoanEngine.activeRateOn(meta, DateTime(2026, 12, 1)), 8.75);
      expect(LoanEngine.activeRateOn(meta, DateTime(2027, 3, 15)), 8.75);
    });
  });

  group('LoanEngine interest, EMI split, payoff & prepayment math', () {
    test('estimateMonthlyInterest respects reducing, flat, and manual modes', () {
      final reducing = _sampleMeta(mode: LoanInterestMode.reducingMonthly);
      // 800,000 * 8.75% / 12 = 5833.33
      expect(
        LoanEngine.estimateMonthlyInterest(
          meta: reducing,
          outstandingBalance: 800000,
          asOf: DateTime(2026, 12, 15),
        ),
        closeTo(5833.33, 0.01),
      );

      final flat = _sampleMeta(mode: LoanInterestMode.flatAnnual, originalPrincipal: 1000000);
      // 1,000,000 * 8.75% / 12 = 7291.67
      expect(
        LoanEngine.estimateMonthlyInterest(
          meta: flat,
          outstandingBalance: 800000,
          asOf: DateTime(2026, 12, 15),
        ),
        closeTo(7291.67, 0.01),
      );

      final manual = _sampleMeta(mode: LoanInterestMode.manualOnly);
      expect(
        LoanEngine.estimateMonthlyInterest(
          meta: manual,
          outstandingBalance: 800000,
          asOf: DateTime(2026, 12, 15),
        ),
        0.0,
      );
    });

    test('estimateEmiSplit splits EMI cleanly into principal and interest', () {
      final meta = _sampleMeta(emiAmount: 20000);
      final split = LoanEngine.estimateEmiSplit(
        meta: meta,
        outstandingBalance: 800000,
        paymentDate: DateTime(2026, 12, 15),
      );
      expect(split.interest, closeTo(5833.33, 0.01));
      expect(split.principal, closeTo(14166.67, 0.01));
      expect(split.principal + split.interest, closeTo(20000, 0.02));
    });

    test('projectPayoff and comparePrepayment quantify months and interest saved', () {
      final meta = _sampleMeta(emiAmount: 20000);
      final base = LoanEngine.projectPayoff(
        meta: meta,
        outstandingBalance: 800000,
        startFrom: DateTime(2026, 12, 1),
      );
      expect(base.isNeverPayingOff, isFalse);
      expect(base.monthsRemaining, greaterThan(35));
      expect(base.totalRemainingInterest, greaterThan(100000));

      final cmp = LoanEngine.comparePrepayment(
        meta: meta,
        outstandingBalance: 800000,
        lumpSumPrepay: 100000,
        extraMonthly: 5000,
        startFrom: DateTime(2026, 12, 1),
      );
      expect(cmp.valid, isTrue);
      expect(cmp.monthsSaved, greaterThan(10));
      expect(cmp.interestSaved, greaterThan(50000));
    });

    test('projectPayoff guards against EMI <= monthly interest', () {
      final meta = _sampleMeta(emiAmount: 3000);
      final res = LoanEngine.projectPayoff(
        meta: meta,
        outstandingBalance: 1000000,
        startFrom: DateTime(2026, 12, 1),
      );
      expect(res.isNeverPayingOff, isTrue);
      expect(res.payoffDate, isNull);
    });
  });

  group('LoanEngine summary & due alerts', () {
    test('summary flags negative balance warning inside built-in Loan liability', () {
      final meta = _sampleMeta();
      final negSummary = LoanEngine.summary(meta: meta, account: _loanAcc(balance: -500000), accountTxns: const []);
      expect(negSummary.hasNegativeBalanceWarning, isTrue);

      final posSummary = LoanEngine.summary(
        meta: meta,
        account: _loanAcc(balance: 700000),
        accountTxns: [
          Txn(
            id: 'tx1',
            type: TxnType.expense,
            amount: 5500,
            accountId: 'loan_1',
            date: DateTime(2026, 12, 5),
            createdAt: DateTime(2026, 12, 5),
          ),
        ],
      );
      expect(posSummary.hasNegativeBalanceWarning, isFalse);
      expect(posSummary.principalPaid, 300000);
      expect(posSummary.progressPct, closeTo(0.30, 0.001));
      expect(posSummary.interestPaid, 5500);
    });

    test('emiDueStatus detects upcoming, due today, overdue, and paid-this-cycle states', () {
      final meta = _sampleMeta(dueDay: 10);
      final soon = LoanEngine.emiDueStatus(meta: meta, accountTxns: const [], nowOverride: DateTime(2026, 12, 7));
      expect(soon.isDueSoon, isTrue);
      expect(soon.isOverdue, isFalse);
      expect(soon.statusText, 'EMI in 3d');

      final over = LoanEngine.emiDueStatus(meta: meta, accountTxns: const [], nowOverride: DateTime(2026, 12, 12));
      expect(over.isOverdue, isTrue);
      expect(over.statusText, '2d overdue');

      final paid = LoanEngine.emiDueStatus(
        meta: meta,
        nowOverride: DateTime(2026, 12, 7),
        accountTxns: [
          Txn(
            id: 'emi1',
            type: TxnType.transfer,
            amount: 20000,
            accountId: 'bank1',
            toAccountId: 'loan_1',
            date: DateTime(2026, 12, 5),
            createdAt: DateTime(2026, 12, 5),
          ),
        ],
      );
      expect(paid.paidThisCycle, isTrue);
      expect(paid.isDueSoon, isFalse);
    });
  });
}
