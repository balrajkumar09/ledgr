import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/state/app_controller.dart';

Account _acc({
  required String id,
  required String name,
  AccountGroup group = AccountGroup.bank,
  double balance = 0,
  double? minBalance,
  bool isDisabled = false,
  int billingDay = 26,
  int paymentDueDay = 7,
}) {
  return Account(
    id: id,
    name: name,
    group: group,
    balance: balance,
    colorValue: 0xFF38BDF8,
    iconName: 'account_balance',
    minBalance: minBalance,
    isDisabled: isDisabled,
    billingDay: group == AccountGroup.creditCard ? billingDay : null,
    paymentDueDay: group == AccountGroup.creditCard ? paymentDueDay : null,
  );
}

void main() {
  group('Account.minBalance model & backup round-trip', () {
    test('toMap / fromMap / copyWith preserve and clear minBalance', () {
      final a = _acc(id: 'a1', name: 'HDFC', balance: 7500, minBalance: 10000);
      final map = a.toMap();
      expect(map['min_balance'], 10000.0);

      final restored = Account.fromMap(map);
      expect(restored.minBalance, 10000.0);

      final cleared = restored.copyWith(clearMinBalance: true);
      expect(cleared.minBalance, isNull);
    });

    test('LedgrFullExcelService round-trips minBalance accurately', () {
      final data = LedgrFullBackupData(
        accounts: [
          _acc(id: 'hdfc', name: 'HDFC Bank', balance: 6200, minBalance: 10000),
          _acc(id: 'cash', name: 'Cash', group: AccountGroup.cash, balance: 1500),
        ],
        categories: const [],
        transactions: const [],
        budgets: const [],
        recurringRules: const [],
        bookmarks: const [],
        quickNotes: const [],
        customAccountGroups: const [],
        settings: const {},
      );

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(data);
      final parsed = LedgrFullExcelService.parseFullBackupXlsx(bytes);
      expect(parsed.accounts.length, 2);
      expect(parsed.accounts.first.minBalance, 10000.0);
      expect(parsed.accounts.last.minBalance, isNull);
    });
  });

  group('Low balance alerts', () {
    test('flags active non-liability accounts strictly below minBalance, sorted by shortfall', () {
      final accounts = [
        _acc(id: 'ok', name: 'ICICI', balance: 10000, minBalance: 10000),
        _acc(id: 'low1', name: 'HDFC', balance: 6500, minBalance: 10000), // shortfall 3500
        _acc(id: 'low2', name: 'SBI', balance: 1200, minBalance: 5000), // shortfall 3800
        _acc(id: 'unset', name: 'Axis', balance: 0, minBalance: null),
        _acc(id: 'zero', name: 'Kotak', balance: -50, minBalance: 0),
        _acc(id: 'dis', name: 'Old Bank', balance: 100, minBalance: 5000, isDisabled: true),
        _acc(id: 'cc', name: 'Card', group: AccountGroup.creditCard, balance: 0, minBalance: 5000),
      ];

      final alerts = AppController.computeLowBalanceAlerts(accounts);
      expect(alerts.map((a) => a.account.id).toList(), ['low2', 'low1']);
      expect(alerts[0].shortfall, 3800);
      expect(alerts[1].shortfall, 3500);
    });
  });

  group('Urgent credit card due alerts', () {
    test('flags unpaid billed cards due in <= 5 days or overdue, sorted most urgent first', () {
      final now = DateTime(2026, 12, 30);
      final lastBill = DateTime(2026, 12, 26);
      final nextBill = DateTime(2027, 1, 26);

      final overdue = _acc(id: 'c_over', name: 'Overdue Card', group: AccountGroup.creditCard, billingDay: 15, paymentDueDay: 28);
      final due3d = _acc(id: 'c_3d', name: 'Due 3d Card', group: AccountGroup.creditCard, billingDay: 26, paymentDueDay: 2);
      final due5d = _acc(id: 'c_5d', name: 'Due 5d Card', group: AccountGroup.creditCard, billingDay: 26, paymentDueDay: 4);
      final due8d = _acc(id: 'c_8d', name: 'Due 8d Card', group: AccountGroup.creditCard, billingDay: 26, paymentDueDay: 7);
      final paid = _acc(id: 'c_paid', name: 'Paid Card', group: AccountGroup.creditCard, billingDay: 26, paymentDueDay: 2);

      final alerts = AppController.computeUrgentCardAlerts(
        accounts: [due5d, due8d, paid, overdue, due3d],
        maxDaysLeft: 5,
        nowOverride: now,
        splitFor: (c) {
          final isPaid = c.id == 'c_paid';
          final lb = c.id == 'c_over' ? DateTime(2026, 12, 15) : lastBill;
          return (
            billed: isPaid ? 0.0 : 5000.0,
            unbilled: 1200.0,
            lastBillDate: lb,
            nextBillDate: nextBill,
            nextDue: DateTime(2027, 1, 7),
          );
        },
      );

      expect(alerts.map((a) => a.card.id).toList(), ['c_over', 'c_3d', 'c_5d']);
      expect(alerts[0].isOverdue, isTrue);
      expect(alerts[0].statusText, '2d overdue');
      expect(alerts[1].statusText, '3d left');
      expect(alerts[2].statusText, '5d left');
    });
  });

  group('Category drilldown financial month parity', () {
    test('secondLastWorkingDay after 15th maps cycle start date to next month label', () {
      // Nov 2026: 30 Nov is Monday (last working day), 27 Nov is Friday (2nd last working day).
      final start = DateTime(2026, 11, 27);
      final labeled = financialMonthForDate(start, 1, mode: MonthStartMode.secondLastWorkingDay);
      expect(labeled.year, 2026);
      expect(labeled.month, 12);
    });
  });
}
