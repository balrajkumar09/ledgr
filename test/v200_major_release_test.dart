import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/investment_models.dart';
import 'package:ledgr/models/loan_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/models/purchase_emi_models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/services/loan_engine.dart';

void main() {
  group('v2.0.0 Loan disbursement double-counting fix', () {
    test('fresh loan (originalPrincipal=0) with logged disbursement NEVER doubles disbursed amount', () {
      final meta = LoanMeta(
        accountId: 'loan_fix',
        originalPrincipal: 0,
        sanctionedAmount: 5000000,
        startDate: DateTime(2026, 1, 1),
        emiAmount: 40000,
        interestAccountId: 'acc_int',
      );
      final disb1 = Txn(
        id: 'd1',
        type: TxnType.transfer,
        amount: 1000000,
        accountId: 'loan_fix',
        toAccountId: 'bank_1',
        date: DateTime(2026, 1, 5),
        note: 'Home Loan Disbursement #1',
        tag: 'disbursement',
        createdAt: DateTime(2026, 1, 5),
      );

      // Step 1: Just after ₹10L disbursement (balance = 10L)
      final s1 = LoanEngine.summary(
        meta: meta,
        account: Account(
          id: 'loan_fix',
          name: 'Home Loan',
          group: AccountGroup.loan,
          balance: 1000000,
          colorValue: 0xFFFF5E73,
          iconName: 'home',
        ),
        accountTxns: [disb1],
      );
      expect(s1.sanctionedAmount, 5000000);
      expect(s1.totalDisbursed, 1000000); // NOT 20,00,000!
      expect(s1.remainingToDisburse, 4000000);
      expect(s1.principalPaid, 0);
      expect(s1.progressPct, 0.0);

      // Step 2: After ₹2L payment (balance = 8L) — totalDisbursed MUST stay ₹10L!
      final pay1 = Txn(
        id: 'p1',
        type: TxnType.transfer,
        amount: 200000,
        accountId: 'bank_1',
        toAccountId: 'loan_fix',
        date: DateTime(2026, 2, 5),
        note: 'Home Loan · EMI #1',
        createdAt: DateTime(2026, 2, 5),
      );
      final s2 = LoanEngine.summary(
        meta: meta,
        account: Account(
          id: 'loan_fix',
          name: 'Home Loan',
          group: AccountGroup.loan,
          balance: 800000,
          colorValue: 0xFFFF5E73,
          iconName: 'home',
        ),
        accountTxns: [disb1, pay1],
      );
      expect(s2.totalDisbursed, 1000000);
      expect(s2.principalPaid, 200000);
      expect(s2.progressPct, closeTo(0.20, 0.0001)); // (10L - 8L) / 10L = 20%
      expect(s2.remainingToDisburse, 4000000);

      // Step 3: Second ₹5L disbursement (balance = 13L) — totalDisbursed = ₹15L, paid = ₹2L
      final disb2 = Txn(
        id: 'd2',
        type: TxnType.transfer,
        amount: 500000,
        accountId: 'loan_fix',
        toAccountId: 'bank_1',
        date: DateTime(2026, 3, 1),
        note: 'Home Loan Disbursement #2',
        tag: 'disbursement',
        createdAt: DateTime(2026, 3, 1),
      );
      final s3 = LoanEngine.summary(
        meta: meta,
        account: Account(
          id: 'loan_fix',
          name: 'Home Loan',
          group: AccountGroup.loan,
          balance: 1300000,
          colorValue: 0xFFFF5E73,
          iconName: 'home',
        ),
        accountTxns: [disb1, pay1, disb2],
      );
      expect(s3.totalDisbursed, 1500000);
      expect(s3.remainingToDisburse, 3500000);
      expect(s3.principalPaid, 200000);
      expect(s3.progressPct, closeTo(200000 / 1500000, 0.0001));

      // Step 4: Interest accrual pushing balance above disbursed MUST NOT inflate totalDisbursed
      final s4 = LoanEngine.summary(
        meta: meta,
        account: Account(
          id: 'loan_fix',
          name: 'Home Loan',
          group: AccountGroup.loan,
          balance: 1510000,
          colorValue: 0xFFFF5E73,
          iconName: 'home',
        ),
        accountTxns: [disb1, disb2],
      );
      expect(s4.totalDisbursed, 1500000);
      expect(s4.principalPaid, 0);
      expect(s4.progressPct, 0.0);
    });
  });

  group('v2.0.0 Stopped SIP & full backup/restore verification', () {
    test('stopped InvestmentSipPlan preserves history metadata through JSON round-trip', () {
      final stoppedAt = DateTime(2026, 12, 29, 10, 30);
      final sip = InvestmentSipPlan(
        id: 'sip_stop',
        accountId: 'inv_1',
        title: 'Axis Bluechip',
        recurringRuleId: '',
        linkedHistoricalTxnIds: const ['tx1', 'tx2', 'tx3'],
        isStopped: true,
        stoppedAt: stoppedAt,
        stoppedAfterCount: 3,
        stoppedTotalAmount: 15000,
        createdAt: DateTime(2026, 9, 10),
      );
      final restored = InvestmentSipPlan.fromJson(sip.toJson());
      expect(restored.isStopped, isTrue);
      expect(restored.stoppedAfterCount, 3);
      expect(restored.stoppedTotalAmount, 15000);
      expect(restored.stoppedAt?.millisecondsSinceEpoch, stoppedAt.millisecondsSinceEpoch);
      expect(restored.linkedHistoricalTxnIds, ['tx1', 'tx2', 'tx3']);
      expect(restored.recurringRuleId, '');
    });

    test('Full Excel backup round-trips ALL v2.0.0 metadata settings without loss', () {
      final loanMeta = LoanMeta(
        accountId: 'loan_1',
        originalPrincipal: 0,
        sanctionedAmount: 5000000,
        startDate: DateTime(2026, 1, 1),
        emiAmount: 42000,
        disbursementAccountId: 'bank_1',
        interestAccountId: 'acc_int',
        paidEmiCountOffset: 4,
        rateHistory: [
          LoanRateChange(effectiveDate: DateTime(2026, 1, 1), annualRatePct: 8.5, note: 'Initial'),
        ],
      );
      final emiPlan = PurchaseEmiPlan(
        id: 'emi_1',
        accountId: 'card_1',
        title: 'Phone 16',
        principalAmount: 60000,
        annualRatePct: 15,
        tenureMonths: 6,
        monthlyEmi: 10442.03,
        processingFee: 199,
        gstRatePct: 18,
        purchaseDate: DateTime(2026, 1, 1),
        firstEmiDate: DateTime(2026, 2, 1),
        linkedTxnIds: const ['t1', 't2'],
        createdAt: DateTime(2026, 1, 1),
      );
      final invMeta = const InvestmentMeta(
        accountId: 'inv_1',
        defaultSourceAccountId: 'bank_1',
        defaultWithdrawAccountId: 'bank_2',
      );
      final sip = InvestmentSipPlan(
        id: 'sip_1',
        accountId: 'inv_1',
        title: 'PPFAS Flexi',
        recurringRuleId: '',
        linkedHistoricalTxnIds: const ['s1', 's2'],
        isStopped: true,
        stoppedAt: DateTime(2026, 12, 1),
        stoppedAfterCount: 2,
        stoppedTotalAmount: 20000,
        createdAt: DateTime(2026, 10, 1),
      );

      final data = LedgrFullBackupData(
        accounts: [
          Account(
            id: 'bank_1',
            name: 'HDFC',
            group: AccountGroup.bank,
            balance: 100000,
            colorValue: 0xFF1E88E5,
            iconName: 'account_balance',
            minBalance: 10000,
          ),
        ],
        categories: const [],
        transactions: const [],
        budgets: const [],
        recurringRules: const [],
        bookmarks: const [],
        quickNotes: const [],
        customAccountGroups: const [],
        settings: {
          'theme': 'system',
          'default_dark_theme': 'oledBlack',
          'default_light_theme': 'porcelain',
          'liquid_glass_enabled': '1',
          'show_net_worth_card': '0',
          'haptics': '1',
          'default_verify_valid_days': '10',
          'widget_account_group_key': 'bank',
          'managed_tags': jsonEncode(['emi', 'sip', 'prepayment']),
          'loan_meta_map': jsonEncode({'loan_1': loanMeta.toJson()}),
          'purchase_emi_plans': jsonEncode([emiPlan.toJson()]),
          'investment_meta_map': jsonEncode({'inv_1': invMeta.toJson()}),
          'investment_sip_plans': jsonEncode([sip.toJson()]),
        },
      );

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(data);
      final parsed = LedgrFullExcelService.parseFullBackupXlsx(bytes);

      expect(parsed.accounts.single.minBalance, 10000);
      expect(parsed.settings['default_dark_theme'], 'oledBlack');
      expect(parsed.settings['default_light_theme'], 'porcelain');
      expect(parsed.settings['liquid_glass_enabled'], '1');
      expect(parsed.settings['show_net_worth_card'], '0');
      expect(parsed.settings['default_verify_valid_days'], '10');
      expect(parsed.settings['haptics'], '1');
      expect(parsed.settings['widget_account_group_key'], 'bank');

      final lm = LoanMeta.fromJson(
        Map<String, dynamic>.from((jsonDecode(parsed.settings['loan_meta_map']!) as Map)['loan_1'] as Map),
      );
      expect(lm.sanctionedAmount, 5000000);
      expect(lm.interestAccountId, 'acc_int');
      expect(lm.disbursementAccountId, 'bank_1');
      expect(lm.paidEmiCountOffset, 4);

      final ep = PurchaseEmiPlan.fromJson(
        Map<String, dynamic>.from((jsonDecode(parsed.settings['purchase_emi_plans']!) as List).single as Map),
      );
      expect(ep.title, 'Phone 16');
      expect(ep.linkedTxnIds, ['t1', 't2']);

      final im = InvestmentMeta.fromJson(
        Map<String, dynamic>.from((jsonDecode(parsed.settings['investment_meta_map']!) as Map)['inv_1'] as Map),
      );
      expect(im.defaultWithdrawAccountId, 'bank_2');

      final sp = InvestmentSipPlan.fromJson(
        Map<String, dynamic>.from((jsonDecode(parsed.settings['investment_sip_plans']!) as List).single as Map),
      );
      expect(sp.isStopped, isTrue);
      expect(sp.stoppedAfterCount, 2);
      expect(sp.stoppedTotalAmount, 20000);
      expect(sp.linkedHistoricalTxnIds, ['s1', 's2']);
    });
  });
}
