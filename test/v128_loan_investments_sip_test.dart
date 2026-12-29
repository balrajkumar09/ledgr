import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/investment_models.dart';
import 'package:ledgr/models/loan_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/loan_engine.dart';
import 'package:ledgr/state/app_controller.dart';

void main() {
  group('v1.28.0 Home Loan sanctioned/disbursed, prepayments & EMI numbering', () {
    test('LoanMeta persists sanctionedAmount, disbursementAccountId, and paidEmiCountOffset', () {
      final meta = LoanMeta(
        accountId: 'loan_h1',
        originalPrincipal: 2000000,
        sanctionedAmount: 5000000,
        startDate: DateTime(2025, 1, 1),
        emiAmount: 42000,
        disbursementAccountId: 'bank_hdfc',
        interestAccountId: 'acc_interest',
        paidEmiCountOffset: 10,
      );
      final restored = LoanMeta.fromJson(meta.toJson());
      expect(restored.sanctionedAmount, 5000000);
      expect(restored.originalPrincipal, 2000000);
      expect(restored.disbursementAccountId, 'bank_hdfc');
      expect(restored.interestAccountId, 'acc_interest');
      expect(restored.paidEmiCountOffset, 10);
    });

    test('summary tracks disbursements, prepayments, interest transfers, and next EMI # dynamically', () {
      final loan = Account(
        id: 'loan_h1',
        name: 'Home Loan',
        group: AccountGroup.loan,
        balance: 2350000, // 20L init + 5L disb - 1.5L paid
        colorValue: 0xFFFF5E73,
        iconName: 'home',
      );
      final meta = LoanMeta(
        accountId: 'loan_h1',
        originalPrincipal: 2000000,
        sanctionedAmount: 5000000,
        startDate: DateTime(2026, 1, 1),
        emiAmount: 40000,
        dueDay: 5,
        interestAccountId: 'acc_int',
        paidEmiCountOffset: 5,
      );
      final txns = [
        // Tranche disbursement (Loan -> Bank)
        Txn(
          id: 'd1',
          type: TxnType.transfer,
          amount: 500000,
          accountId: 'loan_h1',
          toAccountId: 'bank_1',
          date: DateTime(2026, 3, 1),
          note: 'Home Loan Disbursement Tranche 2',
          tag: 'disbursement',
          createdAt: DateTime(2026, 3, 1),
        ),
        // Regular EMI #6 (Bank -> Loan)
        Txn(
          id: 'e1',
          type: TxnType.transfer,
          amount: 40000,
          accountId: 'bank_1',
          toAccountId: 'loan_h1',
          date: DateTime(2026, 3, 5),
          note: 'Home Loan · EMI #6',
          createdAt: DateTime(2026, 3, 5),
        ),
        // Interest transfer (Loan -> Interest Account)
        Txn(
          id: 'i1',
          type: TxnType.transfer,
          amount: 16000,
          accountId: 'loan_h1',
          toAccountId: 'acc_int',
          date: DateTime(2026, 3, 5),
          note: 'Home Loan · EMI #6 Interest',
          createdAt: DateTime(2026, 3, 5),
        ),
        // Extra prepayment (Bank -> Loan) — MUST NOT bump EMI count!
        Txn(
          id: 'p1',
          type: TxnType.transfer,
          amount: 100000,
          accountId: 'bank_1',
          toAccountId: 'loan_h1',
          date: DateTime(2026, 4, 2),
          note: 'Home Loan Prepayment',
          tag: 'prepayment',
          createdAt: DateTime(2026, 4, 2),
        ),
      ];

      final sum = LoanEngine.summary(meta: meta, account: loan, accountTxns: txns);
      expect(sum.sanctionedAmount, 5000000);
      expect(sum.totalDisbursed, 2500000);
      expect(sum.remainingToDisburse, 2500000);
      expect(sum.principalPaid, 150000);
      expect(sum.interestPaid, 16000);
      expect(sum.totalPrepayments, 100000);
      expect(sum.emiCountPaid, 6); // offset 5 + 1 regular EMI
      expect(sum.nextEmiNumber, 7);

      // Prepayment on April 2 MUST NOT mark April 5 regular EMI as paid!
      final aprilStatus = LoanEngine.emiDueStatus(
        meta: meta,
        accountTxns: txns,
        nowOverride: DateTime(2026, 4, 3),
      );
      expect(aprilStatus.paidThisCycle, isFalse);
      expect(aprilStatus.daysDelta, 2);

      // March 5 regular EMI marks March cycle paid
      final marchStatus = LoanEngine.emiDueStatus(
        meta: meta,
        accountTxns: txns,
        nowOverride: DateTime(2026, 3, 5),
      );
      expect(marchStatus.paidThisCycle, isTrue);
    });

    test('manual disbursement transfer without tag is still counted in totalDisbursed', () {
      final loan = Account(
        id: 'loan_m',
        name: 'Construction Loan',
        group: AccountGroup.loan,
        balance: 1500000,
        colorValue: 0xFFFF5E73,
        iconName: 'home',
      );
      final meta = LoanMeta(
        accountId: 'loan_m',
        originalPrincipal: 1000000,
        sanctionedAmount: 3000000,
        startDate: DateTime(2026, 1, 1),
        interestAccountId: 'acc_int',
      );
      final txns = [
        Txn(
          id: 'manual_d',
          type: TxnType.transfer,
          amount: 500000,
          accountId: 'loan_m',
          toAccountId: 'bank_1',
          date: DateTime(2026, 2, 10),
          note: 'Bank credit tranche',
          createdAt: DateTime(2026, 2, 10),
        ),
      ];
      final sum = LoanEngine.summary(meta: meta, account: loan, accountTxns: txns);
      expect(sum.totalDisbursed, 1500000);
      expect(sum.remainingToDisburse, 1500000);
      expect(sum.interestPaid, 0);
    });
  });

  group('v1.28.0 Investments models & account type matching', () {
    test('InvestmentMeta and InvestmentSipPlan round-trip cleanly through JSON', () {
      final meta = InvestmentMeta(
        accountId: 'inv_1',
        defaultSourceAccountId: 'bank_hdfc',
        defaultWithdrawAccountId: 'bank_icici',
        note: 'Core MF folio',
      );
      final m2 = InvestmentMeta.fromJson(meta.toJson());
      expect(m2.accountId, 'inv_1');
      expect(m2.defaultSourceAccountId, 'bank_hdfc');
      expect(m2.defaultWithdrawAccountId, 'bank_icici');

      final sip = InvestmentSipPlan(
        id: 'sip_1',
        accountId: 'inv_1',
        title: 'Parag Parikh Flexi',
        recurringRuleId: 'rec_99',
        linkedHistoricalTxnIds: const ['tx_a', 'tx_b'],
        note: '10th monthly',
        createdAt: DateTime(2026, 1, 1),
      );
      final s2 = InvestmentSipPlan.fromJson(sip.toJson());
      expect(s2.id, 'sip_1');
      expect(s2.accountId, 'inv_1');
      expect(s2.recurringRuleId, 'rec_99');
      expect(s2.linkedHistoricalTxnIds, ['tx_a', 'tx_b']);
      expect(s2.note, '10th monthly');
    });

    test('isInvestmentAccount matches built-in investment group AND custom group named Investments', () {
      final ctrl = AppController();
      ctrl.customAccountGroups = [
        const CustomAccountGroup(
          id: 'cg_inv',
          name: 'Investments',
          iconName: 'trending_up',
        ),
        const CustomAccountGroup(
          id: 'cg_other',
          name: 'Crypto',
          iconName: 'wallet',
        ),
      ];

      final builtIn = Account(
        id: 'a1',
        name: 'Zerodha',
        group: AccountGroup.investment,
        balance: 100000,
        colorValue: 0xFF10B981,
        iconName: 'trending_up',
      );
      final customNamed = Account(
        id: 'a2',
        name: 'Groww MF',
        group: AccountGroup.other,
        customGroupKey: 'custom:cg_inv',
        balance: 50000,
        colorValue: 0xFF10B981,
        iconName: 'trending_up',
      );
      final customOther = Account(
        id: 'a3',
        name: 'CoinDCX',
        group: AccountGroup.other,
        customGroupKey: 'custom:cg_other',
        balance: 20000,
        colorValue: 0xFF7CA4FF,
        iconName: 'wallet',
      );

      expect(ctrl.isInvestmentAccount(builtIn), isTrue);
      expect(ctrl.isInvestmentAccount(customNamed), isTrue);
      expect(ctrl.isInvestmentAccount(customOther), isFalse);
    });
  });
}
