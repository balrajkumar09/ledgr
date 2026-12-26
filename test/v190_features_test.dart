import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';

void main() {
  group('v1.9.0 specific days 1..31 clamping', () {
    test('nextRecurringDate clamps 29/30/31 to last day of Feb (non-leap & leap) and Apr', () {
      // Jan 15, 2025 -> Jan 31, 2025
      expect(
        nextRecurringDate(DateTime(2025, 1, 15), RecurringFrequency.customDays, monthDays: [31]),
        DateTime(2025, 1, 31),
      );

      // Jan 31, 2025 (non-leap) -> Feb 28, 2025
      expect(
        nextRecurringDate(DateTime(2025, 1, 31), RecurringFrequency.customDays, monthDays: [31]),
        DateTime(2025, 2, 28),
      );

      // Jan 31, 2024 (leap year) -> Feb 29, 2024
      expect(
        nextRecurringDate(DateTime(2024, 1, 31), RecurringFrequency.customDays, monthDays: [31]),
        DateTime(2024, 2, 29),
      );

      // Feb 1, 2025 with [29, 30, 31] -> Feb 28, 2025
      expect(
        nextRecurringDate(DateTime(2025, 2, 1), RecurringFrequency.customDays, monthDays: [29, 30, 31]),
        DateTime(2025, 2, 28),
      );

      // Mar 31, 2025 with [31] -> Apr 30, 2025
      expect(
        nextRecurringDate(DateTime(2025, 3, 31), RecurringFrequency.customDays, monthDays: [31]),
        DateTime(2025, 4, 30),
      );

      // Apr 15, 2025 with [10, 20, 31] -> Apr 20, 2025
      expect(
        nextRecurringDate(DateTime(2025, 4, 15), RecurringFrequency.customDays, monthDays: [10, 20, 31]),
        DateTime(2025, 4, 20),
      );
    });

    test('RecurringRule.fromMap preserves days 29, 30, 31 without clamping to 28', () {
      final rule = RecurringRule(
        id: 'rec_sip',
        title: 'End-of-month SIP',
        type: TxnType.transfer,
        amount: 5000,
        accountId: 'acc_hdfc',
        toAccountId: 'acc_mf',
        frequency: RecurringFrequency.customDays,
        monthDays: [10, 29, 30, 31],
        nextDueDate: DateTime(2025, 1, 31),
      );

      final roundTrip = RecurringRule.fromMap(rule.toMap());
      expect(roundTrip.monthDays, [10, 29, 30, 31]);
      expect(roundTrip.scheduleLabel, contains('31'));
    });
  });

  group('v1.9.0 starred transactions & filter', () {
    test('Txn.isStarred persists across toMap/fromMap and Full Excel Backup round-trip', () {
      final starred = Txn(
        id: 'tx_star',
        type: TxnType.expense,
        amount: 1299,
        accountId: 'acc_1',
        categoryId: 'cat_1',
        date: DateTime(2026, 12, 20),
        note: 'Annual Subscription',
        isStarred: true,
      );
      final normal = Txn(
        id: 'tx_norm',
        type: TxnType.expense,
        amount: 80,
        accountId: 'acc_1',
        categoryId: 'cat_1',
        date: DateTime(2026, 12, 21),
        note: 'Tea',
      );

      expect(Txn.fromMap(starred.toMap()).isStarred, isTrue);
      expect(Txn.fromMap(normal.toMap()).isStarred, isFalse);

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(LedgrFullBackupData(
        accounts: [
          Account(
            id: 'acc_1',
            name: 'HDFC',
            group: AccountGroup.bank,
            balance: 10000,
            iconName: 'account_balance',
            colorValue: 0xFF004C8F,
          ),
        ],
        customAccountGroups: const [],
        categories: [
          Category(id: 'cat_1', name: 'Bills', type: TxnType.expense, iconName: 'receipt', colorValue: 0xFF8374FF),
        ],
        transactions: [starred, normal],
        budgets: const [],
        recurringRules: const [],
        bookmarks: const [],
        quickNotes: const [],
        settings: const {},
      ));

      final restored = LedgrFullExcelService.parseFullBackupXlsx(bytes);
      final rStar = restored.transactions.firstWhere((t) => t.id == 'tx_star');
      final rNorm = restored.transactions.firstWhere((t) => t.id == 'tx_norm');
      expect(rStar.isStarred, isTrue);
      expect(rNorm.isStarred, isFalse);
    });

    test('TxFilter.starredOnly counts in isEmpty and activeCount', () {
      const empty = TxFilter();
      expect(empty.isEmpty, isTrue);
      expect(empty.activeCount, 0);

      final onlyStarred = empty.copyWith(starredOnly: true);
      expect(onlyStarred.isEmpty, isFalse);
      expect(onlyStarred.activeCount, 1);

      final cleared = onlyStarred.copyWith(starredOnly: false);
      expect(cleared.isEmpty, isTrue);
      expect(cleared.activeCount, 0);
    });
  });
}
