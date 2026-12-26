import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:ledgr/widgets/category_icon.dart';

void main() {
  group('v1.7.0 Recurring customDays & scheduleLabel', () {
    test('advances 10th -> 20th -> next month 10th', () {
      final d1 = DateTime(2026, 3, 10);
      final next1 = nextRecurringDate(d1, RecurringFrequency.customDays, monthDays: [10, 20]);
      expect(next1, DateTime(2026, 3, 20));

      final next2 = nextRecurringDate(next1, RecurringFrequency.customDays, monthDays: [10, 20]);
      expect(next2, DateTime(2026, 4, 10));

      final fromMid = DateTime(2026, 3, 14);
      final nextMid = nextRecurringDate(fromMid, RecurringFrequency.customDays, monthDays: [20, 10]);
      expect(nextMid, DateTime(2026, 3, 20));
    });

    test('falls back to monthly when customDays is empty', () {
      final d = DateTime(2026, 5, 15);
      final next = nextRecurringDate(d, RecurringFrequency.customDays, monthDays: const []);
      expect(next, DateTime(2026, 6, 15));
    });

    test('scheduleLabel formats ordinal days cleanly', () {
      final rule = RecurringRule(
        id: 'r1',
        title: 'NIFTY SIP',
        type: TxnType.transfer,
        amount: 5000,
        accountId: 'a1',
        toAccountId: 'a2',
        frequency: RecurringFrequency.customDays,
        monthDays: [10, 20],
        nextDueDate: DateTime(2026, 4, 10),
      );
      expect(rule.scheduleLabel, contains('10'));
      expect(rule.scheduleLabel, contains('20'));
    });
  });

  group('v1.7.0 CustomCurrency & conversion', () {
    test('serializes and converts reward points (4 PTS = 1 INR)', () {
      final pts = CustomCurrency(
        code: 'PTS',
        symbol: '★',
        name: 'Reward Points',
        rateToPrimary: 0.25,
      );
      final roundTrip = CustomCurrency.fromJson(pts.toJson());
      expect(roundTrip.code, 'PTS');
      expect(roundTrip.symbol, '★');
      expect(roundTrip.rateToPrimary, 0.25);

      final ctrl = AppController();
      ctrl.customCurrencies.add(pts);
      expect(ctrl.rateToPrimaryFor('PTS'), 0.25);
      expect(ctrl.symbolForCurrency('PTS'), '★');
      expect(400 * ctrl.rateToPrimaryFor('PTS'), 100.0);
    });
  });

  group('v1.7.0 Category subcategoryIcons & searchable icon library', () {
    test('serializes sub_icons and falls back to parent iconName', () {
      final cat = Category(
        id: 'c1',
        name: 'Food',
        type: TxnType.expense,
        iconName: 'restaurant',
        colorValue: 0xFFFF5E73,
        subcategories: const ['Coffee', 'Dinner'],
        subcategoryIcons: const {'Coffee': 'local_cafe'},
      );
      expect(cat.iconForSub('Coffee'), 'local_cafe');
      expect(cat.iconForSub('Dinner'), 'restaurant');

      final restored = Category.fromMap(cat.toMap());
      expect(restored.iconForSub('Coffee'), 'local_cafe');
      expect(restored.iconForSub('Dinner'), 'restaurant');
      expect(kIconMetaList.length, greaterThanOrEqualTo(60));
    });
  });

  group('v1.7.0 CreditCard status edge cases', () {
    test('reports days left, due today, overdue, bill countdown, and all paid', () {
      final card = Account(
        id: 'cc1',
        name: 'HDFC Regalia',
        group: AccountGroup.creditCard,
        balance: 5000,
        colorValue: 0xFF4F46E5,
        iconName: 'credit_card',
        billingDay: 15,
        paymentDueDay: 5,
      );

      // Billed 5000, bill generated 15 Mar, due 5 Apr. On 30 Mar -> 6d left.
      final splitDueSoon = creditCardBilledUnbilled(
        card: card,
        allTransactions: const [],
        nowOverride: DateTime(2026, 3, 30),
      );
      final st1 = creditCardStatusInfo(card: card, split: splitDueSoon, nowOverride: DateTime(2026, 3, 30));
      expect(st1.isPaid, isFalse);
      expect(st1.pillText, '6d left');
      expect(st1.isOverdue, isFalse);

      // On 5 Apr -> Due today
      final st2 = creditCardStatusInfo(card: card, split: splitDueSoon, nowOverride: DateTime(2026, 4, 5));
      expect(st2.isPaid, isFalse);
      expect(st2.pillText, 'Due today');

      // On 8 Apr -> 3d overdue
      final st3 = creditCardStatusInfo(card: card, split: splitDueSoon, nowOverride: DateTime(2026, 4, 8));
      expect(st3.isPaid, isFalse);
      expect(st3.isOverdue, isTrue);
      expect(st3.pillText, '3d overdue');

      // Paid billed, has unbilled spend -> Bill in Xd
      final unbilledTx = Txn(
        id: 't1',
        type: TxnType.expense,
        amount: 1200,
        accountId: 'cc1',
        date: DateTime(2026, 3, 20),
      );
      final cardUnbilledOnly = card.copyWith(balance: 1200);
      final splitPaidUnbilled = creditCardBilledUnbilled(
        card: cardUnbilledOnly,
        allTransactions: [unbilledTx],
        nowOverride: DateTime(2026, 3, 25),
      );
      final st4 = creditCardStatusInfo(
        card: cardUnbilledOnly,
        split: splitPaidUnbilled,
        nowOverride: DateTime(2026, 3, 25),
      );
      expect(st4.isPaid, isTrue);
      expect(st4.showBillCountdown, isTrue);
      expect(st4.pillText, 'Bill in 22d');

      // Completely zero balance -> All paid
      final zeroCard = card.copyWith(balance: 0);
      final splitZero = creditCardBilledUnbilled(
        card: zeroCard,
        allTransactions: const [],
        nowOverride: DateTime(2026, 3, 25),
      );
      final st5 = creditCardStatusInfo(
        card: zeroCard,
        split: splitZero,
        nowOverride: DateTime(2026, 3, 25),
      );
      expect(st5.isPaid, isTrue);
      expect(st5.pillText, 'All paid');
    });
  });

  group('v1.7.0 Model & Full Backup Excel round-trip', () {
    test('preserves defaultPayAccountId, sub_icons, currency, originalAmount, iconName, monthDays', () {
      final accBank = Account(
        id: 'bank1',
        name: 'ICICI Savings',
        group: AccountGroup.bank,
        balance: 50000,
        colorValue: 0xFF00A86B,
        iconName: 'account_balance',
      );
      final accCard = Account(
        id: 'card1',
        name: 'Axis Atlas',
        group: AccountGroup.creditCard,
        balance: 8000,
        colorValue: 0xFF881337,
        iconName: 'credit_card',
        defaultPayAccountId: 'bank1',
      );
      final cat = Category(
        id: 'cat1',
        name: 'Dining',
        type: TxnType.expense,
        iconName: 'restaurant',
        colorValue: 0xFFFF5E73,
        subcategories: const ['Cafe'],
        subcategoryIcons: const {'Cafe': 'local_cafe'},
      );
      final tx = Txn(
        id: 'tx1',
        type: TxnType.expense,
        amount: 250,
        currency: 'PTS',
        originalAmount: 1000,
        accountId: 'card1',
        categoryId: 'cat1',
        subcategory: 'Cafe',
        date: DateTime(2026, 6, 10),
        note: 'Airport Lounge',
        description: 'Paid via reward points',
      );
      final rule = RecurringRule(
        id: 'rec1',
        title: 'Dual SIP',
        type: TxnType.transfer,
        amount: 10000,
        accountId: 'bank1',
        toAccountId: 'card1',
        iconName: 'trending_up',
        frequency: RecurringFrequency.customDays,
        monthDays: const [10, 20],
        nextDueDate: DateTime(2026, 6, 20),
      );

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(LedgrFullBackupData(
        accounts: [accBank, accCard],
        categories: [cat],
        transactions: [tx],
        budgets: const [],
        quickNotes: const [],
        bookmarks: const [],
        recurringRules: [rule],
        customAccountGroups: const [],
        settings: const {},
      ));
      final parsed = LedgrFullExcelService.parseFullBackupXlsx(Uint8List.fromList(bytes));
      expect(parsed.accounts.firstWhere((a) => a.id == 'card1').defaultPayAccountId, 'bank1');
      expect(parsed.categories.first.iconForSub('Cafe'), 'local_cafe');
      expect(parsed.transactions.first.currency, 'PTS');
      expect(parsed.transactions.first.originalAmount, 1000);
      expect(parsed.recurringRules.first.iconName, 'trending_up');
      expect(parsed.recurringRules.first.monthDays, [10, 20]);
    });
  });

  group('v1.7.0 dailyBarsForAccount, Budget Alerts, Top 20', () {
    test('computes scoped liability bars, sorted alerts, and descending top N', () {
      final ctrl = AppController();
      final now = DateTime.now();
      ctrl.selectedMonth = DateTime(now.year, now.month);
      ctrl.accounts.addAll([
        Account(id: 'bank', name: 'Bank', group: AccountGroup.bank, balance: 10000, colorValue: 0xFF000000, iconName: 'wallet'),
        Account(id: 'cc', name: 'Card', group: AccountGroup.creditCard, balance: 3000, colorValue: 0xFF000000, iconName: 'credit_card'),
      ]);
      ctrl.categories.add(Category(id: 'c1', name: 'Food', type: TxnType.expense, iconName: 'restaurant', colorValue: 0xFFFF0000));
      ctrl.categories.add(Category(id: 'c2', name: 'Travel', type: TxnType.expense, iconName: 'flight', colorValue: 0xFF00FF00));

      for (var i = 1; i <= 25; i++) {
        ctrl.transactions.add(Txn(
          id: 't$i',
          type: TxnType.expense,
          amount: i * 100.0,
          accountId: i.isEven ? 'cc' : 'bank',
          categoryId: i <= 20 ? 'c1' : 'c2',
          date: DateTime(now.year, now.month, now.day),
        ));
      }
      // Pay card (should appear as inflow on credit card chart)
      ctrl.transactions.add(Txn(
        id: 'pay1',
        type: TxnType.transfer,
        amount: 500,
        accountId: 'bank',
        toAccountId: 'cc',
        date: DateTime(now.year, now.month, now.day),
      ));

      final ccBars = ctrl.dailyBarsForAccount(accountId: 'cc', endDate: now, days: 30);
      expect(ccBars.last.income, 500);
      expect(ccBars.last.expense, greaterThan(0));

      ctrl.budgets.addAll([
        Budget(id: 'b1', categoryId: 'c1', limitAmount: 10000, alertThreshold: 0.8), // exceeded
        Budget(id: 'b2', categoryId: 'c2', limitAmount: 13000, alertThreshold: 0.8), // warning (11500/13000 = 88.5%)
      ]);
      final alerts = ctrl.triggeredBudgetAlerts();
      expect(alerts.length, 2);
      expect(alerts.first.isExceeded, isTrue);
      expect(alerts.first.budget.id, 'b1');
      expect(alerts.last.isExceeded, isFalse);
      expect(alerts.last.budget.id, 'b2');

      final top20 = ctrl.topTransactionsForRange(
        start: DateTime(now.year, now.month, 1),
        end: DateTime(now.year, now.month + 1, 1),
        type: TxnType.expense,
        limit: 20,
      );
      expect(top20.length, 20);
      expect(top20.first.amount, 2500.0);
      expect(top20.last.amount, 600.0);
    });
  });
}
