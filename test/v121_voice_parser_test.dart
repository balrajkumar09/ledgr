import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/voice_transaction_parser.dart';

void main() {
  final now = DateTime(2026, 12, 27, 14, 0);
  final today = DateTime(2026, 12, 27);
  final yesterday = DateTime(2026, 12, 26);

  final accounts = [
    const Account(id: 'axis_cc', name: 'Axis Credit Card', group: AccountGroup.creditCard, balance: 0, iconName: 'credit_card', colorValue: 0xFF97144D),
    const Account(id: 'hdfc', name: 'HDFC Bank', group: AccountGroup.bank, balance: 10000, iconName: 'account_balance', colorValue: 0xFF004C8F),
    const Account(id: 'sbi', name: 'SBI Bank', group: AccountGroup.bank, balance: 5000, iconName: 'account_balance', colorValue: 0xFF280071),
    const Account(id: 'icici', name: 'ICICI Bank', group: AccountGroup.bank, balance: 8000, iconName: 'account_balance', colorValue: 0xFFF37E20),
    const Account(id: 'cash', name: 'Cash', group: AccountGroup.cash, balance: 2000, iconName: 'payments', colorValue: 0xFF00D69A),
    const Account(id: 'upi', name: 'GPay UPI', group: AccountGroup.wallet, balance: 0, iconName: 'account_balance_wallet', colorValue: 0xFF4285F4),
  ];

  final categories = [
    const Category(id: 'food', name: 'Food & Drinks', type: TxnType.expense, iconName: 'restaurant', colorValue: 0xFFFF5E73),
    const Category(id: 'transport', name: 'Transport', type: TxnType.expense, iconName: 'local_taxi', colorValue: 0xFF38BDF8),
    const Category(id: 'groceries', name: 'Groceries', type: TxnType.expense, iconName: 'shopping_cart', colorValue: 0xFFA3E635),
    const Category(id: 'ent', name: 'Entertainment', type: TxnType.expense, iconName: 'movie', colorValue: 0xFFE879F9),
    const Category(id: 'salary', name: 'Salary', type: TxnType.income, iconName: 'work', colorValue: 0xFF00D69A),
    const Category(id: 'refund', name: 'Refund & Cashback', type: TxnType.income, iconName: 'redeem', colorValue: 0xFFF5C451),
  ];

  group('v1.21.0 Offline Voice Transaction Parser', () {
    test('1. "chai 20 using Axis card" -> expense, amount 20, note Chai, Axis, Food', () {
      final res = parseVoiceTransactions(
        transcript: 'chai 20 using Axis card',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.expense);
      expect(d.amount, 20);
      expect(d.note, 'Chai');
      expect(d.accountId, 'axis_cc');
      expect(d.categoryId, 'food');
      expect(d.detectedFields.amount, isTrue);
      expect(d.detectedFields.account, isTrue);
      expect(d.detectedFields.category, isTrue);
      expect(d.detectedFields.note, isTrue);
    });

    test('2. "spent 450 rupees on uber yesterday via cash" -> expense 450, Uber, Cash, yesterday, Transport', () {
      final res = parseVoiceTransactions(
        transcript: 'spent 450 rupees on uber yesterday via cash',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.expense);
      expect(d.amount, 450);
      expect(d.note, 'Uber');
      expect(d.accountId, 'cash');
      expect(d.date, yesterday);
      expect(d.categoryId, 'transport');
      expect(d.detectedFields.date, isTrue);
      expect(d.detectedFields.account, isTrue);
      expect(d.detectedFields.category, isTrue);
    });

    test('3. "received 5000 salary in HDFC" -> income 5000, Salary, HDFC', () {
      final res = parseVoiceTransactions(
        transcript: 'received 5000 salary in HDFC',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.income);
      expect(d.amount, 5000);
      expect(d.note, 'Salary');
      expect(d.accountId, 'hdfc');
      expect(d.categoryId, 'salary');
      expect(d.detectedFields.account, isTrue);
      expect(d.detectedFields.category, isTrue);
    });

    test('4. "transferred 5000 from HDFC to SBI" -> transfer 5000 HDFC -> SBI', () {
      final res = parseVoiceTransactions(
        transcript: 'transferred 5000 from HDFC to SBI',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.transfer);
      expect(d.amount, 5000);
      expect(d.accountId, 'hdfc');
      expect(d.toAccountId, 'sbi');
      expect(d.categoryId, isNull);
      expect(d.detectedFields.account, isTrue);
      expect(d.detectedFields.toAccount, isTrue);
      expect(d.hasRequiredFields, isTrue);
    });

    test('5. "coffee 120 and metro 40 using UPI" -> 2 expenses sharing UPI account', () {
      final res = parseVoiceTransactions(
        transcript: 'coffee 120 and metro 40 using UPI',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 2);
      expect(res[0].type, TxnType.expense);
      expect(res[0].amount, 120);
      expect(res[0].note, 'Coffee');
      expect(res[0].accountId, 'upi');
      expect(res[0].categoryId, 'food');
      expect(res[0].detectedFields.account, isTrue);

      expect(res[1].type, TxnType.expense);
      expect(res[1].amount, 40);
      expect(res[1].note, 'Metro');
      expect(res[1].accountId, 'upi');
      expect(res[1].categoryId, 'transport');
      expect(res[1].detectedFields.account, isTrue);
    });

    test('6. "bread and butter 50" -> 1 expense, NOT split on "and", account undetected', () {
      final res = parseVoiceTransactions(
        transcript: 'bread and butter 50',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.expense);
      expect(d.amount, 50);
      expect(d.note, 'Bread and butter');
      expect(d.accountId, isNull);
      expect(d.detectedFields.account, isFalse);
      expect(d.categoryId, 'groceries');
    });

    test('7. "chai 20, received 1000 refund in ICICI, and moved 500 from ICICI to Cash" -> 3 txns', () {
      final res = parseVoiceTransactions(
        transcript: 'chai 20, received 1000 refund in ICICI, and moved 500 from ICICI to Cash',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 3);

      expect(res[0].type, TxnType.expense);
      expect(res[0].amount, 20);
      expect(res[0].note, 'Chai');
      expect(res[0].accountId, isNull);
      expect(res[0].detectedFields.account, isFalse);
      expect(res[0].categoryId, 'food');

      expect(res[1].type, TxnType.income);
      expect(res[1].amount, 1000);
      expect(res[1].note, 'Refund');
      expect(res[1].accountId, 'icici');
      expect(res[1].categoryId, 'refund');

      expect(res[2].type, TxnType.transfer);
      expect(res[2].amount, 500);
      expect(res[2].accountId, 'icici');
      expect(res[2].toAccountId, 'cash');
      expect(res[2].detectedFields.account, isTrue);
      expect(res[2].detectedFields.toAccount, isTrue);
    });

    test('spoken numbers, decimals, Indian shorthand, and relative dates', () {
      expect(
        parseVoiceTransactions(transcript: 'chai twenty', accounts: accounts, categories: categories, nowOverride: now).first.amount,
        20,
      );
      expect(
        parseVoiceTransactions(transcript: 'dinner one fifty', accounts: accounts, categories: categories, nowOverride: now).first.amount,
        150,
      );
      expect(
        parseVoiceTransactions(transcript: 'auto two hundred and fifty', accounts: accounts, categories: categories, nowOverride: now).first.amount,
        250,
      );
      expect(
        parseVoiceTransactions(transcript: 'rent half k', accounts: accounts, categories: categories, nowOverride: now).first.amount,
        500,
      );
      expect(
        parseVoiceTransactions(transcript: 'shopping 2k', accounts: accounts, categories: categories, nowOverride: now).first.amount,
        2000,
      );
      final dec = parseVoiceTransactions(
        transcript: 'paid ₹1,200.50 for movie day before yesterday',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      ).first;
      expect(dec.amount, 1200.50);
      expect(dec.categoryId, 'ent');
      expect(dec.date, today.subtract(const Duration(days: 2)));
      expect(dec.detectedFields.date, isTrue);
    });

    test('partial transfer flags missing destination account independently', () {
      final res = parseVoiceTransactions(
        transcript: 'transferred 500 from HDFC to UnknownBank',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.transfer);
      expect(d.accountId, 'hdfc');
      expect(d.toAccountId, isNull);
      expect(d.detectedFields.account, isTrue);
      expect(d.detectedFields.toAccount, isFalse);
      expect(d.hasRequiredFields, isFalse);
    });

    test('Levenshtein fuzzy match tolerates minor STT typo on bank name', () {
      final res = parseVoiceTransactions(
        transcript: 'tea 30 via acis card',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      expect(res.first.accountId, 'axis_cc');
      expect(res.first.detectedFields.account, isTrue);
    });

    test('v1.22.0 preposition-free bank detection: "coffee 120 HDFC Bank"', () {
      final res = parseVoiceTransactions(
        transcript: 'coffee 120 HDFC Bank',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(res.length, 1);
      final d = res.first;
      expect(d.type, TxnType.expense);
      expect(d.amount, 120);
      expect(d.accountId, 'hdfc');
      expect(d.detectedFields.account, isTrue);
      expect(d.note, 'Coffee');
      expect(d.categoryId, 'food');
      expect(d.hasRequiredFields, isTrue);

      // Core short name also matches without preposition
      final shortRes = parseVoiceTransactions(
        transcript: 'coffee 120 hdfc',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(shortRes.first.accountId, 'hdfc');
      expect(shortRes.first.note, 'Coffee');

      // Shared trailing preposition-free bank propagates across multiple items
      final multi = parseVoiceTransactions(
        transcript: 'chai 20 and metro 40 HDFC Bank',
        accounts: accounts,
        categories: categories,
        nowOverride: now,
      );
      expect(multi.length, 2);
      expect(multi[0].accountId, 'hdfc');
      expect(multi[1].accountId, 'hdfc');
      expect(multi[0].note, 'Chai');
      expect(multi[1].note, 'Metro');
    });

    test('v1.22.0 historical notes override keywords with exact category + subcategory', () {
      final history = [
        Txn(
          id: 'h1',
          type: TxnType.expense,
          amount: 180,
          accountId: 'hdfc',
          categoryId: 'food',
          subcategory: 'Cafe',
          date: DateTime(2026, 12, 20),
          note: 'Coffee',
        ),
        Txn(
          id: 'h2',
          type: TxnType.expense,
          amount: 210,
          accountId: 'hdfc',
          categoryId: 'food',
          subcategory: 'Cafe',
          date: DateTime(2026, 12, 24),
          note: 'Coffee',
        ),
        Txn(
          id: 'h3',
          type: TxnType.expense,
          amount: 450,
          accountId: 'axis_cc',
          categoryId: 'ent',
          subcategory: 'OTT',
          date: DateTime(2026, 12, 15),
          note: 'Claude Pro',
        ),
      ];

      final res = parseVoiceTransactions(
        transcript: 'coffee 120 HDFC Bank',
        accounts: accounts,
        categories: categories,
        history: history,
        nowOverride: now,
      );
      expect(res.length, 1);
      expect(res.first.accountId, 'hdfc');
      expect(res.first.categoryId, 'food');
      expect(res.first.subcategory, 'Cafe');
      expect(res.first.detectedFields.category, isTrue);

      // Substring / token-overlap historical match on custom note
      final res2 = parseVoiceTransactions(
        transcript: 'cold coffee 150',
        accounts: accounts,
        categories: categories,
        history: history,
        nowOverride: now,
      );
      expect(res2.first.categoryId, 'food');
      expect(res2.first.subcategory, 'Cafe');

      final res3 = parseVoiceTransactions(
        transcript: 'claude 1800 axis',
        accounts: accounts,
        categories: categories,
        history: history,
        nowOverride: now,
      );
      expect(res3.first.accountId, 'axis_cc');
      expect(res3.first.categoryId, 'ent');
      expect(res3.first.subcategory, 'OTT');
    });
  });
}
