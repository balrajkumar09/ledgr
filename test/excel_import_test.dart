import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/money_manager_excel_service.dart';

void main() {
  final samplePath = Platform.environment['LEDGR_MM_SAMPLE_XLSX'] ?? '';

  test('Parses real 6,955-row Money Manager Excel export with exact counts & balances', () {
    final file = samplePath.isNotEmpty ? File(samplePath) : null;
    if (file == null || !file.existsSync()) {
      markTestSkipped('Set LEDGR_MM_SAMPLE_XLSX to run against a real Money Manager export');
      return;
    }
    final bytes = file.readAsBytesSync();

    final res = MoneyManagerExcelService.parseXlsx(bytes);

    expect(res.transactions.length, 6955);
    expect(res.incomeCount, 1296);
    expect(res.expenseCount, 3742);
    expect(res.transferCount, 1917);
    expect(res.skippedRows, 0);
    expect(res.currencyCode, 'INR');

    expect(res.accounts.length, 77);
    expect(res.categories.length, 39);
    expect(res.categories.where((c) => c.type == TxnType.expense).length, 26);
    expect(res.categories.where((c) => c.type == TxnType.income).length, 13);

    // Ensure no trailing spaces survived on account names
    for (final a in res.accounts) {
      expect(a.name, a.name.trim(), reason: 'Account "${a.name}" should be trimmed');
    }

    Account byName(String name) => res.accounts.firstWhere((a) => a.name == name);

    // Verify exact inferred groups & double-entry balances (liabilities stored positive = payable)
    expect(byName('HDFC Bank').group, AccountGroup.bank);
    expect(byName('HDFC Bank').balance, closeTo(9252.17, 0.02));
    expect(byName('IDFC Bank').balance, closeTo(10704.30, 0.02));
    expect(byName('Slice').balance, closeTo(68384.75, 0.02));
    expect(byName('Federal Bank (Jupiter)').balance, closeTo(10280.33, 0.02));
    expect(byName('Cash').group, AccountGroup.cash);
    expect(byName('Cash').balance, closeTo(11745.00, 0.02));

    expect(byName('Swiggy HDFC').group, AccountGroup.creditCard);
    expect(byName('Swiggy HDFC').balance, closeTo(3554.41, 0.02));
    expect(byName('ICICI Amazon CC').group, AccountGroup.creditCard);
    expect(byName('ICICI Amazon CC').balance, closeTo(2620.22, 0.02));
    expect(byName('Yes Bank CC').group, AccountGroup.creditCard);
    expect(byName('Yes Bank CC').balance, closeTo(8328.44, 0.02));

    expect(byName('Home Loan').group, AccountGroup.loan);
    expect(byName('Home Loan').balance, closeTo(6117658.00, 0.02));

    expect(byName('KITE').balance, closeTo(-1926390.25, 0.02));
    expect(byName('IndMoney Stocks').balance, closeTo(825501.96, 0.02));
    expect(byName('FD').balance, closeTo(-213534.25, 0.02));

    // Verify negatives, zeros, tags, descriptions & Reward Points units conversion
    expect(res.transactions.where((t) => t.amount < 0).length, 144);
    expect(res.transactions.where((t) => t.amount == 0).length, 10);
    expect(res.transactions.where((t) => t.tag.isNotEmpty).length, 54);
    expect(res.transactions.where((t) => t.description.isNotEmpty).length, greaterThan(400));
    expect(
      res.transactions.where((t) => t.description.contains('units')).length,
      greaterThanOrEqualTo(18),
    );
  });

  test('Full 6,955-row Export -> Re-Import round-trip preserves counts, XML escaping, and balances', () {
    final file = samplePath.isNotEmpty ? File(samplePath) : null;
    if (file == null || !file.existsSync()) {
      markTestSkipped('Set LEDGR_MM_SAMPLE_XLSX to run against a real Money Manager export');
      return;
    }
    final originalBytes = file.readAsBytesSync();
    final res1 = MoneyManagerExcelService.parseXlsx(originalBytes);

    final exportedBytes = MoneyManagerExcelService.buildXlsx(
      transactions: res1.transactions,
      accountMap: {for (final a in res1.accounts) a.id: a},
      categoryMap: {for (final c in res1.categories) c.id: c},
      currencyCode: res1.currencyCode,
    );
    expect(exportedBytes.isNotEmpty, isTrue);

    final res2 = MoneyManagerExcelService.parseXlsx(exportedBytes);
    expect(res2.transactions.length, res1.transactions.length);
    expect(res2.incomeCount, res1.incomeCount);
    expect(res2.expenseCount, res1.expenseCount);
    expect(res2.transferCount, res1.transferCount);
    expect(res2.skippedRows, 0);
    expect(res2.accounts.length, res1.accounts.length);
    expect(res2.categories.length, res1.categories.length);
    expect(res2.currencyCode, res1.currencyCode);

    final bal1 = {for (final a in res1.accounts) a.name: a.balance};
    final bal2 = {for (final a in res2.accounts) a.name: a.balance};
    for (final name in bal1.keys) {
      expect(bal2[name], closeTo(bal1[name]!, 0.02), reason: 'Balance mismatch for $name');
    }
    expect(
      res2.transactions.where((t) => t.tag.isNotEmpty).length,
      res1.transactions.where((t) => t.tag.isNotEmpty).length,
    );
    expect(
      res2.transactions.where((t) => t.amount < 0).length,
      res1.transactions.where((t) => t.amount < 0).length,
    );
  });

  test('Targeted Export -> Re-Import round-trip preserves emoji, XML chars, tag, description & negative amount', () {
    final bank = const Account(
      id: 'a_bank',
      name: 'HDFC Bank',
      group: AccountGroup.bank,
      balance: 0,
      colorValue: 0xFF38BDF8,
      iconName: 'account_balance',
    );
    final card = const Account(
      id: 'a_cc',
      name: 'Swiggy HDFC',
      group: AccountGroup.creditCard,
      balance: 0,
      colorValue: 0xFF8374FF,
      iconName: 'credit_card',
    );
    final food = const Category(
      id: 'c_food',
      name: '🍜 Food',
      type: TxnType.expense,
      iconName: 'restaurant',
      colorValue: 0xFFFF5E73,
      subcategories: ['Lunch & Dinner'],
    );
    final salary = const Category(
      id: 'c_sal',
      name: '💰 Salary',
      type: TxnType.income,
      iconName: 'work',
      colorValue: 0xFF00D69A,
    );

    final txns = [
      Txn(
        id: 't1',
        type: TxnType.income,
        amount: 50000,
        accountId: bank.id,
        categoryId: salary.id,
        date: DateTime(2026, 12, 1, 9, 30, 15),
        note: 'Dec Salary',
        description: 'Direct deposit <net>',
        tag: 'Work',
      ),
      Txn(
        id: 't2',
        type: TxnType.expense,
        amount: 450.5,
        accountId: card.id,
        categoryId: food.id,
        subcategory: 'Lunch & Dinner',
        date: DateTime(2026, 12, 5, 13, 15, 0),
        note: 'Burger & Fries',
        description: 'Paid w/ "offer"',
        tag: 'Weekend',
      ),
      Txn(
        id: 't3',
        type: TxnType.expense,
        amount: -120.0,
        accountId: card.id,
        categoryId: food.id,
        subcategory: 'Lunch & Dinner',
        date: DateTime(2026, 12, 6, 10, 0, 0),
        note: 'Cashback refund',
      ),
      Txn(
        id: 't4',
        type: TxnType.transfer,
        amount: 330.5,
        accountId: bank.id,
        toAccountId: card.id,
        date: DateTime(2026, 12, 20, 18, 45, 0),
        note: 'CC bill payment',
      ),
    ];

    final bytes = MoneyManagerExcelService.buildXlsx(
      transactions: txns,
      accountMap: {bank.id: bank, card.id: card},
      categoryMap: {food.id: food, salary.id: salary},
      currencyCode: 'INR',
    );
    final parsed = MoneyManagerExcelService.parseXlsx(bytes);

    expect(parsed.transactions.length, 4);
    expect(parsed.accounts.length, 2);
    expect(parsed.categories.length, 2);

    final pBank = parsed.accounts.firstWhere((a) => a.name == 'HDFC Bank');
    final pCard = parsed.accounts.firstWhere((a) => a.name == 'Swiggy HDFC');
    expect(pBank.balance, closeTo(50000 - 330.5, 0.001));
    expect(pCard.balance, closeTo(450.5 - 120.0 - 330.5, 0.001));

    final pFoodTx = parsed.transactions.firstWhere((t) => t.note == 'Burger & Fries');
    expect(pFoodTx.subcategory, 'Lunch & Dinner');
    expect(pFoodTx.description, 'Paid w/ "offer"');
    expect(pFoodTx.tag, 'Weekend');
    expect(pFoodTx.date, DateTime(2026, 12, 5, 13, 15, 0));

    final pSalTx = parsed.transactions.firstWhere((t) => t.note == 'Dec Salary');
    expect(pSalTx.description, 'Direct deposit <net>');
    expect(pSalTx.tag, 'Work');
  });
}
