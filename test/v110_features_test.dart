import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';

void main() {
  group('v1.10.0 credit card billing day & next-month due date fix', () {
    test('spend on billing day (26th) stays in same bill; bill generates next day (27th) with due on 7th next month', () {
      const card = Account(
        id: 'cc_26',
        name: 'HDFC Regalia',
        group: AccountGroup.creditCard,
        balance: 15000,
        colorValue: 0xFF004C8F,
        iconName: 'credit_card',
        billingDay: 26,
        paymentDueDay: 7,
      );
      final decTxns = [
        Txn(id: 't1', type: TxnType.expense, amount: 10000, accountId: 'cc_26', date: DateTime(2026, 12, 10)),
        // Spend right ON the billing date (26th Dec, 11 PM)
        Txn(id: 't2', type: TxnType.expense, amount: 5000, accountId: 'cc_26', date: DateTime(2026, 12, 26, 23, 0)),
      ];

      // On Dec 26: bill has NOT generated yet; Dec 26 spend is still in the accumulating cycle.
      final onBillDay = creditCardBilledUnbilled(
        card: card,
        allTransactions: decTxns,
        nowOverride: DateTime(2026, 12, 26, 12, 0),
      );
      expect(onBillDay.lastBillDate, DateTime(2026, 11, 26));
      expect(onBillDay.nextBillDate, DateTime(2026, 12, 26));
      expect(onBillDay.billed, 0);
      expect(onBillDay.unbilled, 15000);
      final stOnBillDay = creditCardStatusInfo(
        card: card,
        split: onBillDay,
        nowOverride: DateTime(2026, 12, 26),
      );
      expect(stOnBillDay.isPaid, isTrue);
      expect(stOnBillDay.pillText, 'Bill tomorrow');

      // On Dec 27: Dec 26 bill HAS generated -> ALL Dec 1..26 spends are BILLED, due Jan 7, 2027 (11d left)!
      final withNewSpend = [
        ...decTxns,
        Txn(id: 't3', type: TxnType.expense, amount: 500, accountId: 'cc_26', date: DateTime(2026, 12, 27, 9, 0)),
      ];
      final cardAfter = card.copyWith(balance: 15500);
      final nextDay = creditCardBilledUnbilled(
        card: cardAfter,
        allTransactions: withNewSpend,
        nowOverride: DateTime(2026, 12, 27, 9, 30),
      );
      expect(nextDay.lastBillDate, DateTime(2026, 12, 26));
      expect(nextDay.nextDue, DateTime(2027, 1, 7));
      expect(nextDay.billed, 15000);
      expect(nextDay.unbilled, 500);

      final stNextDay = creditCardStatusInfo(
        card: cardAfter,
        split: nextDay,
        nowOverride: DateTime(2026, 12, 27),
      );
      expect(stNextDay.isPaid, isFalse);
      expect(stNextDay.isOverdue, isFalse);
      expect(stNextDay.statementDue, DateTime(2027, 1, 7));
      expect(stNextDay.pillText, '11d left');

      // On Jan 7 -> Due today
      final stDue = creditCardStatusInfo(
        card: cardAfter,
        split: nextDay,
        nowOverride: DateTime(2027, 1, 7),
      );
      expect(stDue.pillText, 'Due today');

      // On Jan 8 -> 1d overdue
      final stOver = creditCardStatusInfo(
        card: cardAfter,
        split: nextDay,
        nowOverride: DateTime(2027, 1, 8),
      );
      expect(stOver.isOverdue, isTrue);
      expect(stOver.pillText, '1d overdue');
    });

    test('clampedMonthDate handles day 31 in Feb (non-leap & leap) and April', () {
      expect(clampedMonthDate(2025, 2, 31), DateTime(2025, 2, 28));
      expect(clampedMonthDate(2024, 2, 31), DateTime(2024, 2, 29));
      expect(clampedMonthDate(2026, 4, 31), DateTime(2026, 4, 30));
    });
  });

  group('v1.10.0 balance verification & default account currency', () {
    test('supportsBalanceVerification is enabled only for built-in Bank & Wallet', () {
      const bank = Account(id: '1', name: 'HDFC', group: AccountGroup.bank, balance: 1000, colorValue: 0, iconName: 'account_balance');
      const wallet = Account(id: '2', name: 'Paytm', group: AccountGroup.wallet, balance: 500, colorValue: 0, iconName: 'wallet');
      const card = Account(id: '3', name: 'ICICI', group: AccountGroup.creditCard, balance: 0, colorValue: 0, iconName: 'credit_card');
      const cash = Account(id: '4', name: 'Cash', group: AccountGroup.cash, balance: 200, colorValue: 0, iconName: 'payments');
      const custom = Account(id: '5', name: 'Gold', group: AccountGroup.other, customGroupKey: 'custom:gold', balance: 0, colorValue: 0, iconName: 'savings');

      expect(bank.supportsBalanceVerification, isTrue);
      expect(wallet.supportsBalanceVerification, isTrue);
      expect(card.supportsBalanceVerification, isFalse);
      expect(cash.supportsBalanceVerification, isFalse);
      expect(custom.supportsBalanceVerification, isFalse);
    });

    test('verification valid for 6 days (0..6) and switches to pill starting day 7', () {
      final verifiedOn = DateTime(2026, 12, 20, 14, 0);
      final acc = Account(
        id: 'b1',
        name: 'SBI',
        group: AccountGroup.bank,
        balance: 25000,
        colorValue: 0xFF004C8F,
        iconName: 'account_balance',
        lastVerifiedAt: verifiedOn,
      );

      // Day 0 -> valid
      final d0 = acc.balanceVerificationStatus(defaultValidDays: 6, nowOverride: DateTime(2026, 12, 20));
      expect(d0.isValid, isTrue);
      expect(d0.isExpired, isFalse);
      expect(d0.daysSince, 0);

      // Day 6 -> still valid!
      final d6 = acc.balanceVerificationStatus(defaultValidDays: 6, nowOverride: DateTime(2026, 12, 26));
      expect(d6.isValid, isTrue);
      expect(d6.isExpired, isFalse);
      expect(d6.daysSince, 6);

      // Day 7 -> expired, pill shows "Verified 7d ago"
      final d7 = acc.balanceVerificationStatus(defaultValidDays: 6, nowOverride: DateTime(2026, 12, 27));
      expect(d7.isValid, isFalse);
      expect(d7.isExpired, isTrue);
      expect(d7.daysSince, 7);

      // Per-account override (14 days) keeps day 7 valid!
      final customAcc = acc.copyWith(verifyValidDays: 14);
      final d7Custom = customAcc.balanceVerificationStatus(defaultValidDays: 6, nowOverride: DateTime(2026, 12, 27));
      expect(d7Custom.isValid, isTrue);
      expect(d7Custom.isExpired, isFalse);
      expect(d7Custom.validDays, 14);
    });

    test('verification fields and custom currency persist across toMap/fromMap and Full Excel Backup', () {
      final acc = Account(
        id: 'w_pts',
        name: 'HDFC Reward Points',
        group: AccountGroup.wallet,
        balance: 1000,
        currency: 'PTS',
        colorValue: 0xFFF5C451,
        iconName: 'wallet',
        includeInTotal: false,
        lastVerifiedAt: DateTime(2026, 12, 20, 10, 30),
        verifyValidDays: 10,
      );

      final mapRT = Account.fromMap(acc.toMap());
      expect(mapRT.currency, 'PTS');
      expect(mapRT.includeInTotal, isFalse);
      expect(mapRT.verifyValidDays, 10);
      expect(mapRT.lastVerifiedAt, DateTime(2026, 12, 20, 10, 30));

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(LedgrFullBackupData(
        accounts: [acc],
        categories: const [],
        transactions: const [],
        budgets: const [],
        recurringRules: const [],
        bookmarks: const [],
        quickNotes: const [],
        customAccountGroups: const [],
        settings: const {'default_verify_valid_days': '10'},
      ));
      final restored = LedgrFullExcelService.parseFullBackupXlsx(bytes);
      final rAcc = restored.accounts.single;
      expect(rAcc.currency, 'PTS');
      expect(rAcc.includeInTotal, isFalse);
      expect(rAcc.verifyValidDays, 10);
      expect(rAcc.lastVerifiedAt, DateTime(2026, 12, 20, 10, 30));
      expect(restored.settings['default_verify_valid_days'], '10');
    });
  });
}
