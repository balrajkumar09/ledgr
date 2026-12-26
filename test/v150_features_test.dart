import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/services/money_manager_excel_service.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:xml/xml.dart';

void main() {
  test('Money Manager export matches exact Realbyte OpenXML template structure', () {
    final bank = const Account(
      id: 'a1',
      name: 'HDFC Bank',
      group: AccountGroup.bank,
      balance: 1000,
      colorValue: 0xFF38BDF8,
      iconName: 'account_balance',
    );
    final cc = const Account(
      id: 'a2',
      name: 'Swiggy HDFC',
      group: AccountGroup.creditCard,
      balance: 250,
      colorValue: 0xFF8374FF,
      iconName: 'credit_card',
    );
    final cat = const Category(
      id: 'c1',
      name: 'Food',
      type: TxnType.expense,
      iconName: 'restaurant',
      colorValue: 0xFFFF5E73,
      subcategories: ['Dining'],
    );
    final txns = [
      Txn(
        id: 't1',
        type: TxnType.expense,
        amount: 250,
        accountId: cc.id,
        categoryId: cat.id,
        subcategory: 'Dining',
        date: DateTime(2026, 12, 20, 19, 30, 0),
        note: 'Dinner',
        tag: 'Friends',
        description: 'Split bill',
      ),
      Txn(
        id: 't2',
        type: TxnType.transfer,
        amount: 100,
        accountId: bank.id,
        toAccountId: cc.id,
        date: DateTime(2026, 12, 21, 9, 0, 0),
        note: 'Part payment',
      ),
    ];

    final bytes = MoneyManagerExcelService.buildXlsx(
      transactions: txns,
      accountMap: {bank.id: bank, cc.id: cc},
      categoryMap: {cat.id: cat},
      currencyCode: 'INR',
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = archive.files.map((f) => f.name).toSet();

    // Exact ZIP parts present in Realbyte Money Manager exports
    expect(names, containsAll([
      'xl/worksheets/sheet1.xml',
      'xl/sharedStrings.xml',
      'xl/styles.xml',
      'xl/workbook.xml',
      'xl/_rels/workbook.xml.rels',
      '[Content_Types].xml',
      '_rels/.rels',
      'docProps/core.xml',
      'docProps/app.xml',
    ]));

    // Verify workbook sheet name & date1904=false
    final wbXml = XmlDocument.parse(utf8.decode(archive.findFile('xl/workbook.xml')!.content as List<int>));
    expect(wbXml.findAllElements('sheet').first.getAttribute('name'), 'Money Manager');
    expect(wbXml.findAllElements('workbookPr').first.getAttribute('date1904'), 'false');

    // Verify styles contain #C0C0C0 header fill and dd/MM/yyyy HH:mm:ss numFmtId=165
    final stylesStr = utf8.decode(archive.findFile('xl/styles.xml')!.content as List<int>);
    expect(stylesStr, contains('numFmtId="165" formatCode="dd/MM/yyyy HH:mm:ss"'));
    expect(stylesStr, contains('rgb="C0C0C0"'));

    // Verify row 1 header cells use s="1" t="s" and L1 reuses B1 "Account" index (1)
    final sheetXml = XmlDocument.parse(utf8.decode(archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>));
    final rows = sheetXml.findAllElements('row').toList();
    expect(rows.length, 3);
    final headerCells = rows.first.findElements('c').toList();
    expect(headerCells.length, 12);
    expect(headerCells[1].getAttribute('s'), '1');
    expect(headerCells[1].getAttribute('t'), 's');
    expect(headerCells[11].getAttribute('r'), 'L1');
    expect(headerCells[11].getElement('v')!.innerText, headerCells[1].getElement('v')!.innerText);

    // Verify row 2 data cell types: A=n(s=2), F=n, L=n, text cols=s
    final dataCells = {for (final c in rows[1].findElements('c')) c.getAttribute('r')!: c};
    expect(dataCells['A2']!.getAttribute('s'), '2');
    expect(dataCells['A2']!.getAttribute('t'), 'n');
    expect(dataCells['F2']!.getAttribute('t'), 'n');
    expect(dataCells['L2']!.getAttribute('t'), 'n');
    expect(dataCells['B2']!.getAttribute('t'), 's');
    expect(dataCells['G2']!.getAttribute('t'), 's');
    expect(dataCells['J2']!.getAttribute('t'), 's');
    expect(dataCells['K2']!.getAttribute('t'), 's');
  });

  test('Full Ledgr Backup multi-sheet .xlsx round-trips 100% of entities, disabled accounts, and settings', () {
    final data = LedgrFullBackupData(
      accounts: [
        const Account(
          id: 'a1',
          name: 'Main Bank',
          group: AccountGroup.bank,
          balance: 50000,
          colorValue: 0xFF38BDF8,
          iconName: 'account_balance',
          lastFour: '4321',
          sortOrder: 0,
        ),
        const Account(
          id: 'a2',
          name: 'Closed Card',
          group: AccountGroup.creditCard,
          balance: 0,
          colorValue: 0xFF8374FF,
          iconName: 'credit_card',
          creditLimit: 100000,
          billingDay: 18,
          paymentDueDay: 6,
          isDisabled: true,
          sortOrder: 1,
          skinIndex: 3,
        ),
      ],
      categories: [
        const Category(
          id: 'c1',
          name: 'Food',
          type: TxnType.expense,
          iconName: 'restaurant',
          colorValue: 0xFFFF5E73,
          subcategories: ['Dining', 'Coffee'],
        ),
      ],
      transactions: [
        Txn(
          id: 't1',
          type: TxnType.transfer,
          amount: 1200,
          accountId: 'a1',
          toAccountId: 'a2',
          fee: 15,
          date: DateTime(2026, 12, 15, 14, 22, 0),
          note: 'Final settlement',
          description: 'Card closure payment',
          tag: 'Admin',
          receiptPath: '/tmp/rcpt.jpg',
          isRecurringInstance: true,
          recurringRuleId: 'r1',
          createdAt: DateTime(2026, 12, 15, 14, 22, 0),
        ),
      ],
      budgets: const [
        Budget(
          id: 'b1',
          categoryId: 'c1',
          subcategory: 'Dining',
          limitAmount: 5000,
          alertThreshold: 0.75,
          rollover: true,
        ),
      ],
      recurringRules: [
        RecurringRule(
          id: 'r1',
          title: 'Rent',
          type: TxnType.expense,
          amount: 20000,
          accountId: 'a1',
          categoryId: 'c1',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2027, 1, 1),
          isActive: true,
        ),
      ],
      bookmarks: const [
        Bookmark(
          id: 'bm1',
          label: 'Chai',
          type: TxnType.expense,
          amount: 25,
          accountId: 'a1',
          categoryId: 'c1',
          subcategory: 'Coffee',
          note: 'Evening chai',
        ),
      ],
      quickNotes: [
        QuickNote(
          id: 'n1',
          title: 'Trip split',
          body: 'Alex owes 500',
          createdAt: DateTime(2026, 12, 10, 10, 0),
          isPinned: true,
        ),
      ],
      customAccountGroups: const [
        CustomAccountGroup(id: 'cg1', name: 'Crypto', iconName: 'trending_up', isLiability: false),
      ],
      settings: const {
        'theme': 'oled',
        'tx_bar_show_income': '0',
        'tx_bar_show_expense': '1',
      },
    );

    final bytes = LedgrFullExcelService.buildFullBackupXlsx(data);
    final restored = LedgrFullExcelService.parseFullBackupXlsx(bytes);

    expect(restored.accounts.length, 2);
    expect(restored.accounts[1].isDisabled, isTrue);
    expect(restored.accounts[1].creditLimit, 100000);
    expect(restored.accounts[1].billingDay, 18);
    expect(restored.accounts[1].paymentDueDay, 6);
    expect(restored.accounts[1].skinIndex, 3);
    expect(restored.categories.first.subcategories, ['Dining', 'Coffee']);
    expect(restored.transactions.first.fee, 15);
    expect(restored.transactions.first.description, 'Card closure payment');
    expect(restored.transactions.first.tag, 'Admin');
    expect(restored.transactions.first.receiptPath, '/tmp/rcpt.jpg');
    expect(restored.transactions.first.isRecurringInstance, isTrue);
    expect(restored.transactions.first.recurringRuleId, 'r1');
    expect(restored.budgets.first.subcategory, 'Dining');
    expect(restored.budgets.first.rollover, isTrue);
    expect(restored.recurringRules.first.title, 'Rent');
    expect(restored.bookmarks.first.label, 'Chai');
    expect(restored.quickNotes.first.isPinned, isTrue);
    expect(restored.customAccountGroups.first.name, 'Crypto');
    expect(restored.settings['theme'], 'oled');
    expect(restored.settings['tx_bar_show_income'], '0');
    expect(restored.settings['tx_bar_show_expense'], '1');
  });

  test('parseFullBackupXlsx rejects single-sheet Money Manager Excel cleanly', () {
    final samplePath = Platform.environment['LEDGR_MM_SAMPLE_XLSX'] ?? '';
    if (samplePath.isEmpty || !File(samplePath).existsSync()) {
      markTestSkipped('Set LEDGR_MM_SAMPLE_XLSX to run against a real Money Manager export');
      return;
    }
    final bytes = File(samplePath).readAsBytesSync();
    expect(
      () => LedgrFullExcelService.parseFullBackupXlsx(bytes),
      throwsA(isA<FormatException>()),
    );
  });

  test('Account.isDisabled defaults false for legacy DB maps and round-trips true', () {
    final legacy = Account.fromMap({
      'id': 'leg1',
      'name': 'Old Cash',
      'account_group': 'cash',
      'balance': 500.0,
      'color_value': 0xFF00D69A,
      'icon_name': 'payments',
    });
    expect(legacy.isDisabled, isFalse);

    final disabled = legacy.copyWith(isDisabled: true);
    expect(Account.fromMap(disabled.toMap()).isDisabled, isTrue);
  });

  test('runningBalancesForAccount computes exact balance after every transaction for assets & liabilities', () {
    final ctrl = AppController();
    ctrl.accounts = const [
      Account(
        id: 'bank',
        name: 'Bank',
        group: AccountGroup.bank,
        balance: 1450, // started 1000, +1000 income, -300 expense, -250 transfer (incl. 10 fee)
        colorValue: 0xFF38BDF8,
        iconName: 'account_balance',
      ),
      Account(
        id: 'card',
        name: 'Card',
        group: AccountGroup.creditCard,
        balance: 260, // started 0, +500 spend, -240 payment from bank
        colorValue: 0xFF8374FF,
        iconName: 'credit_card',
      ),
    ];

    final bankTxnsNewestFirst = [
      Txn(
        id: 'b3',
        type: TxnType.transfer,
        amount: 240,
        fee: 10,
        accountId: 'bank',
        toAccountId: 'card',
        date: DateTime(2026, 12, 3),
      ),
      Txn(
        id: 'b2',
        type: TxnType.expense,
        amount: 300,
        accountId: 'bank',
        date: DateTime(2026, 12, 2),
      ),
      Txn(
        id: 'b1',
        type: TxnType.income,
        amount: 1000,
        accountId: 'bank',
        date: DateTime(2026, 12, 1),
      ),
    ];
    final bankBal = ctrl.runningBalancesForAccount('bank', bankTxnsNewestFirst);
    expect(bankBal['b3'], closeTo(1450, 0.001));
    expect(bankBal['b2'], closeTo(1700, 0.001));
    expect(bankBal['b1'], closeTo(2000, 0.001));

    final cardTxnsNewestFirst = [
      Txn(
        id: 'c2',
        type: TxnType.transfer,
        amount: 240,
        accountId: 'bank',
        toAccountId: 'card',
        date: DateTime(2026, 12, 3),
      ),
      Txn(
        id: 'c1',
        type: TxnType.expense,
        amount: 500,
        accountId: 'card',
        date: DateTime(2026, 12, 1),
      ),
    ];
    final cardBal = ctrl.runningBalancesForAccount('card', cardTxnsNewestFirst);
    expect(cardBal['c2'], closeTo(260, 0.001));
    expect(cardBal['c1'], closeTo(500, 0.001));
  });
}
