import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';

void main() {
  group('v1.11.0 credit card outgoing transfers, backdated entries & due date', () {
    const jupiterCard = Account(
      id: 'cc_jupiter',
      name: 'Jupiter CSB',
      group: AccountGroup.creditCard,
      balance: 11050,
      colorValue: 0xFF6B4EFF,
      iconName: 'credit_card',
      billingDay: 27,
      paymentDueDay: 7,
    );

    test('Jupiter CSB screenshot: outgoing transfer + expense before bill date are ALL unbilled', () {
      final txns = [
        Txn(
          id: 't_food',
          type: TxnType.expense,
          amount: 50,
          accountId: 'cc_jupiter',
          date: DateTime(2026, 12, 6, 10, 0),
          note: 'food test',
        ),
        Txn(
          id: 't_gold',
          type: TxnType.transfer,
          amount: 11000,
          accountId: 'cc_jupiter',
          toAccountId: 'acc_gold',
          date: DateTime(2026, 12, 8, 12, 0),
          note: 'Gold Scheme',
        ),
      ];

      // On Dec 26 (before Dec 27 close): everything is unbilled, NOT overdue.
      final beforeClose = creditCardBilledUnbilled(
        card: jupiterCard,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 26, 16, 16),
      );
      expect(beforeClose.lastBillDate, DateTime(2026, 11, 27));
      expect(beforeClose.nextBillDate, DateTime(2026, 12, 27));
      expect(beforeClose.billed, 0);
      expect(beforeClose.unbilled, 11050);

      final stBefore = creditCardStatusInfo(
        card: jupiterCard,
        split: beforeClose,
        nowOverride: DateTime(2026, 12, 26),
      );
      expect(stBefore.isPaid, isTrue);
      expect(stBefore.isOverdue, isFalse);
      expect(stBefore.pillText, 'Bill in 2d');

      // On Dec 28 (after Dec 27 close): both entries become billed, due Jan 7 (10d left).
      final afterClose = creditCardBilledUnbilled(
        card: jupiterCard,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 28, 9, 0),
      );
      expect(afterClose.lastBillDate, DateTime(2026, 12, 27));
      expect(afterClose.nextDue, DateTime(2027, 1, 7));
      expect(afterClose.billed, 11050);
      expect(afterClose.unbilled, 0);

      final stAfter = creditCardStatusInfo(
        card: jupiterCard,
        split: afterClose,
        nowOverride: DateTime(2026, 12, 28),
      );
      expect(stAfter.isPaid, isFalse);
      expect(stAfter.isOverdue, isFalse);
      expect(stAfter.pillText, '10d left');
    });

    test('backdated expense or transfer added after bill date lands in billed', () {
      final txns = [
        // Existing current-cycle spend after Dec 27 close
        Txn(
          id: 't_new',
          type: TxnType.expense,
          amount: 400,
          accountId: 'cc_jupiter',
          date: DateTime(2026, 12, 28, 11, 0),
        ),
        // Backdated expense on Dec 20 (missed earlier)
        Txn(
          id: 't_back_exp',
          type: TxnType.expense,
          amount: 1500,
          accountId: 'cc_jupiter',
          date: DateTime(2026, 12, 20, 18, 0),
        ),
        // Backdated outgoing transfer right ON bill day Dec 27
        Txn(
          id: 't_back_tr',
          type: TxnType.transfer,
          amount: 1000,
          fee: 25,
          accountId: 'cc_jupiter',
          toAccountId: 'acc_wallet',
          date: DateTime(2026, 12, 27, 23, 59),
        ),
      ];
      final card = jupiterCard.copyWith(balance: 2925);

      final split = creditCardBilledUnbilled(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 29, 10, 0),
      );
      expect(split.billed, 2525); // 1500 + 1000 + 25
      expect(split.unbilled, 400);
      expect(split.nextDue, DateTime(2027, 1, 7));

      final st = creditCardStatusInfo(
        card: card,
        split: split,
        nowOverride: DateTime(2026, 12, 29),
      );
      expect(st.isOverdue, isFalse);
      expect(st.pillText, '9d left');
    });

    test('outgoing transfer with fee and negative refund clamp cleanly in open cycle', () {
      final txns = [
        Txn(
          id: 't_tr',
          type: TxnType.transfer,
          amount: 2000,
          fee: 50,
          accountId: 'cc_jupiter',
          toAccountId: 'acc_wallet',
          date: DateTime(2026, 12, 10),
        ),
        Txn(
          id: 't_refund',
          type: TxnType.expense,
          amount: -250,
          accountId: 'cc_jupiter',
          date: DateTime(2026, 12, 12),
        ),
      ];
      final card = jupiterCard.copyWith(balance: 1800);

      final split = creditCardBilledUnbilled(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 26),
      );
      expect(split.billed, 0);
      expect(split.unbilled, 1800);

      // Even if a refund exceeds current-cycle spends, unbilled clamps to >= 0.
      final refundHeavy = [
        Txn(
          id: 't_big_refund',
          type: TxnType.expense,
          amount: -500,
          accountId: 'cc_jupiter',
          date: DateTime(2026, 12, 12),
        ),
      ];
      final clamped = creditCardBilledUnbilled(
        card: jupiterCard.copyWith(balance: 1000),
        allTransactions: refundHeavy,
        nowOverride: DateTime(2026, 12, 26),
      );
      expect(clamped.unbilled, 0);
      expect(clamped.billed, 1000);
    });
  });
}
