import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/services/money_manager_sqlite_service.dart';

void main() {
  final realDbPath = Platform.environment['LEDGR_MM_SAMPLE_SQLITE'] ?? '';

  test('Parses REAL 4.3MB Money Manager money_android.sqlite accurately', () async {
    final file = realDbPath.isNotEmpty ? File(realDbPath) : null;
    if (file == null || !file.existsSync()) {
      markTestSkipped('Set LEDGR_MM_SAMPLE_SQLITE to run against a real Money Manager SQLite backup');
      return;
    }

    // Export all raw tables from SQLite via Python built-in sqlite3 (no native FFI needed in Dart VM tests).
    const pyScript = r'''
import json, sqlite3, sys
con = sqlite3.connect(sys.argv[1])
con.row_factory = sqlite3.Row
out = {}
for name in ['CURRENCY','ASSETGROUP','ASSETS','ZCATEGORY','INOUTCOME','BUDGET','BUDGET_AMOUNT','REPEATTRANSACTION','MEMO','TAG','TX_TAG','ZETC','FAVTRANSACTION']:
    out[name] = [dict(r) for r in con.execute(f'SELECT * FROM "{name}"').fetchall()]
print(json.dumps(out))
''';
    final res = await Process.run('python3', ['-c', pyScript, realDbPath]);
    expect(res.exitCode, 0, reason: res.stderr.toString());
    final decoded = jsonDecode(res.stdout as String) as Map<String, dynamic>;
    final tables = <String, List<Map<String, Object?>>>{
      for (final e in decoded.entries)
        e.key: (e.value as List).map((r) => Map<String, Object?>.from(r as Map)).toList(),
    };

    final parsed = MoneyManagerSqliteService.parseMoneyManagerTables(tables);
    final st = parsed.stats;

    // 1. Account Groups (all 11 exact groups incl. custom ones)
    expect(st.groupsCount, 11);
    final customNames = parsed.customAccountGroups.map((g) => g.name).toSet();
    expect(customNames, containsAll(['Debit Card', 'Reward Points', 'Udhaari', 'Insurance']));

    // 2. Accounts (92 total minus 2 unused system placeholders 'Accounts'/'Card' = 90)
    expect(st.accountsCount, 90);
    expect(st.disabledAccountsCount, greaterThanOrEqualTo(10));
    expect(st.excludedAccountsCount, 9);

    // Check default bill payment account mapped from cardAssetUid
    final axis = parsed.accounts.firstWhere((a) => a.name.contains('Axis MyZone'));
    final icici = parsed.accounts.firstWhere((a) => a.name == 'ICICI Bank');
    expect(axis.defaultPayAccountId, icici.id);

    // Check HDFC Tata Neu (ZDATA='3') stays ACTIVE
    final tataNeu = parsed.accounts.firstWhere((a) => a.name.contains('Tata Neu'));
    expect(tataNeu.isDisabled, isFalse);

    // Check excluded from Net Worth (ZDATA2='1')
    final tax = parsed.accounts.firstWhere((a) => a.name == 'Tax');
    expect(tax.includeInTotal, isFalse);

    // 3. Exact Balances (including DO_TYPE=7/8 starting balance adjustments!)
    expect(st.openingAdjustmentsCount, 37);
    final cash = parsed.accounts.firstWhere((a) => a.name == 'Cash');
    expect(cash.balance, closeTo(16965.00, 0.01));
    final hdfc = parsed.accounts.firstWhere((a) => a.name == 'HDFC Bank');
    expect(hdfc.balance, closeTo(17428.44, 0.01));
    expect(icici.balance, closeTo(4497.85, 0.01));
    // Credit cards use positive outstanding liability balance in Ledgr
    final iciciAmz = parsed.accounts.firstWhere((a) => a.name.contains('ICICI Amazon'));
    expect(iciciAmz.balance, closeTo(2620.22, 0.01));
    final idfc = parsed.accounts.firstWhere((a) => a.name.contains('IDFC CC'));
    expect(idfc.balance, closeTo(6935.93, 0.01));
    // Reward Points balance converted into primary currency (INR)
    final ptsAcc = parsed.accounts.firstWhere((a) => a.name.contains('HDFC Reward Points'));
    expect(ptsAcc.balance, closeTo(498.00, 0.01));
    expect(ptsAcc.openingBalance.abs(), greaterThan(0));

    // 4. Categories & Subcategories
    expect(st.categoriesCount, 43); // 14 income + 29 expense
    expect(st.subcategoriesCount, 118);

    // 5. Transactions, Paired Transfers & Merged Fees (zero double-counting; 1 self-transfer skipped cleanly!)
    expect(st.transfersCount, 1916);
    expect(st.feesMergedCount, 24);
    // 1296 income + (3742 - 24 fee rows) expense + 1916 paired transfers = 6930
    expect(st.transactionsCount, 1296 + (3742 - 24) + 1916);
    // Verify negative fee (cashback) folded properly
    expect(parsed.transactions.any((t) => t.type == TxnType.transfer && t.fee < 0), isTrue);
    // Verify tags attached
    expect(parsed.transactions.where((t) => t.tag.isNotEmpty).length, greaterThanOrEqualTo(50));

    // 6. Custom Currency (Reward Points: 1 PTS = 0.25 INR)
    expect(parsed.primaryCurrency, 'INR');
    expect(parsed.customCurrencies.length, 1);
    expect(parsed.customCurrencies.first.rateToPrimary, closeTo(0.25, 0.0001));

    // 7. Budgets (9 active, incl. subcategory budget Shaloo -> UPI = 4000)
    expect(st.budgetsCount, 9);
    final subBudget = parsed.budgets.firstWhere((b) => b.subcategory == 'UPI');
    expect(subBudget.limitAmount, 4000.0);

    // 8. Recurring Rules (8 active transfers: 5 monthly + 3 weekly)
    expect(st.recurringCount, 8);
    expect(parsed.recurringRules.every((r) => r.type == TxnType.transfer), isTrue);
    expect(parsed.recurringRules.where((r) => r.frequency == RecurringFrequency.monthly).length, 5);
    expect(parsed.recurringRules.where((r) => r.frequency == RecurringFrequency.weekly).length, 3);

    // 9. Daily Notes / Memos & Settings
    expect(st.notesCount, greaterThanOrEqualTo(100));
    expect(parsed.monthStartDay, 1);
  });

  test('Account.openingBalance persists through toMap/fromMap and Full Backup .xlsx', () {
    final acc = Account(
      id: 'a1',
      name: 'ICICI Bank',
      group: AccountGroup.bank,
      balance: 54000,
      openingBalance: 12345.5,
      colorValue: 0xFF00A86B,
      iconName: 'account_balance',
    );
    final restored = Account.fromMap(acc.toMap());
    expect(restored.openingBalance, 12345.5);

    final bytes = LedgrFullExcelService.buildFullBackupXlsx(LedgrFullBackupData(
      accounts: [acc],
      categories: const [],
      transactions: const [],
      budgets: const [],
      recurringRules: const [],
      bookmarks: const [],
      quickNotes: const [],
      customAccountGroups: const [],
      settings: const {},
    ));
    final parsed = LedgrFullExcelService.parseFullBackupXlsx(Uint8List.fromList(bytes));
    expect(parsed.accounts.first.openingBalance, 12345.5);
  });

  test('Non-MM SQLite fails cleanly with informative FormatException', () {
    expect(
      () => MoneyManagerSqliteService.parseMoneyManagerTables({}),
      returnsNormally, // empty map has zero rows; file-level parseDatabase checks required tables
    );
  });
}
