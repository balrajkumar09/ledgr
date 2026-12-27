import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/category_migration.dart';
import 'package:ledgr/services/formatters.dart';

void main() {
  group('v1.20.0 Working-Day Month Start & >15th Next-Month Labeling', () {
    test('resolveWorkingDayOfMonth skips Saturdays and Sundays accurately', () {
      // Nov 2026: Nov 30 = Mon, Nov 29 = Sun, Nov 28 = Sat, Nov 27 = Fri
      expect(resolveWorkingDayOfMonth(2026, 11, nthFromEnd: 1), 30);
      expect(resolveWorkingDayOfMonth(2026, 11, nthFromEnd: 2), 27);

      // Dec 2026: Dec 31 = Thu, Dec 30 = Wed
      expect(resolveWorkingDayOfMonth(2026, 12, nthFromEnd: 1), 31);
      expect(resolveWorkingDayOfMonth(2026, 12, nthFromEnd: 2), 30);

      // Jan 2027: Jan 31 = Sun, Jan 30 = Sat, Jan 29 = Fri, Jan 28 = Thu
      expect(resolveWorkingDayOfMonth(2027, 1, nthFromEnd: 1), 29);
      expect(resolveWorkingDayOfMonth(2027, 1, nthFromEnd: 2), 28);

      // Feb 2027 (non-leap, 28 days): Feb 28 = Sun, Feb 27 = Sat, Feb 26 = Fri, Feb 25 = Thu
      expect(resolveWorkingDayOfMonth(2027, 2, nthFromEnd: 1), 26);
      expect(resolveWorkingDayOfMonth(2027, 2, nthFromEnd: 2), 25);

      // Oct 2026: Oct 31 = Sat, Oct 30 = Fri, Oct 29 = Thu
      expect(resolveWorkingDayOfMonth(2026, 10, nthFromEnd: 1), 30);
      expect(resolveWorkingDayOfMonth(2026, 10, nthFromEnd: 2), 29);
    });

    test('fixed day > 15 maps entries to the NEXT month (17 Nov -> December)', () {
      final (decStart, decEnd) = monthCycleWindow(2026, 12, 17);
      expect(decStart, DateTime(2026, 11, 17));
      expect(decEnd, DateTime(2026, 12, 17));
      expect(
        financialMonthForDate(DateTime(2026, 11, 17), 17),
        DateTime(2026, 12, 1),
      );
      expect(
        financialMonthForDate(DateTime(2026, 11, 16), 17),
        DateTime(2026, 11, 1),
      );
      expect(
        financialMonthForDate(DateTime(2026, 12, 16), 17),
        DateTime(2026, 12, 1),
      );
    });

    test('fixed day <= 15 stays under the same calendar month label', () {
      final (decStart, decEnd) = monthCycleWindow(2026, 12, 5);
      expect(decStart, DateTime(2026, 12, 5));
      expect(decEnd, DateTime(2027, 1, 5));
      expect(
        financialMonthForDate(DateTime(2026, 12, 10), 5),
        DateTime(2026, 12, 1),
      );
    });

    test('secondLastWorkingDay cycles are contiguous with zero gaps or overlaps', () {
      final (decS, decE) = monthCycleWindow(
        2026,
        12,
        1,
        mode: MonthStartMode.secondLastWorkingDay,
      );
      final (janS, janE) = monthCycleWindow(
        2027,
        1,
        1,
        mode: MonthStartMode.secondLastWorkingDay,
      );
      final (febS, febE) = monthCycleWindow(
        2027,
        2,
        1,
        mode: MonthStartMode.secondLastWorkingDay,
      );

      expect(decS, DateTime(2026, 11, 27));
      expect(decE, DateTime(2026, 12, 30));
      expect(janS, decE);
      expect(janE, DateTime(2027, 1, 28));
      expect(febS, janE);
      expect(febE, DateTime(2027, 2, 25));

      expect(
        financialMonthForDate(
          DateTime(2026, 11, 27),
          1,
          mode: MonthStartMode.secondLastWorkingDay,
        ),
        DateTime(2026, 12, 1),
      );
      expect(
        financialMonthForDate(
          DateTime(2026, 12, 29),
          1,
          mode: MonthStartMode.secondLastWorkingDay,
        ),
        DateTime(2026, 12, 1),
      );
      expect(
        financialMonthForDate(
          DateTime(2026, 12, 30),
          1,
          mode: MonthStartMode.secondLastWorkingDay,
        ),
        DateTime(2027, 1, 1),
      );
    });

    test('fixed day 31 clamps cleanly in Feb (non-leap & leap) and April', () {
      final (marS, marE) = monthCycleWindow(2027, 3, 31);
      expect(marS, DateTime(2027, 2, 28));
      expect(marE, DateTime(2027, 3, 31));

      final (marLeapS, marLeapE) = monthCycleWindow(2028, 3, 31);
      expect(marLeapS, DateTime(2028, 2, 29));
      expect(marLeapE, DateTime(2028, 3, 31));

      final (mayS, mayE) = monthCycleWindow(2027, 5, 31);
      expect(mayS, DateTime(2027, 4, 30));
      expect(mayE, DateTime(2027, 5, 31));
    });
  });

  group('v1.20.0 Category Migration Planning & Tag Actions', () {
    final txns = [
      Txn(
        id: 't1',
        type: TxnType.expense,
        amount: 250,
        accountId: 'a1',
        categoryId: 'food',
        subcategory: 'Delivery',
        date: DateTime(2026, 12, 5),
        note: 'Swiggy lunch',
        tag: 'office',
      ),
      Txn(
        id: 't2',
        type: TxnType.expense,
        amount: 600,
        accountId: 'a2',
        categoryId: 'food',
        subcategory: 'Dining',
        date: DateTime(2026, 12, 10),
        note: 'Cafe coffee',
        tag: '',
      ),
      Txn(
        id: 't3',
        type: TxnType.expense,
        amount: 120,
        accountId: 'a1',
        categoryId: 'food',
        subcategory: null,
        date: DateTime(2026, 11, 20),
        note: 'Snacks',
        tag: 'Office, weekend',
      ),
      Txn(
        id: 't4',
        type: TxnType.income,
        amount: 5000,
        accountId: 'a1',
        categoryId: 'food', // wrong type shouldn't match expense migration
        date: DateTime(2026, 12, 12),
      ),
    ];

    test('migrates specific subcategory and adds deduplicated tag', () {
      const plan = CategoryMigrationPlan(
        type: TxnType.expense,
        sourceCategoryId: 'food',
        targetCategoryId: 'lifestyle',
        subScope: MigrationSubScope.specific,
        sourceSubcategories: {'Delivery'},
        targetSubMode: MigrationTargetSubMode.specific,
        targetSubcategory: 'Takeout',
        tagAction: MigrationTagAction.add,
        tags: ['#migrated', 'OFFICE'],
      );
      final changes = previewCategoryMigration(plan: plan, transactions: txns);
      expect(changes.length, 1);
      expect(changes.first.tx.id, 't1');
      expect(changes.first.newCategoryId, 'lifestyle');
      expect(changes.first.newSubcategory, 'Takeout');
      expect(changes.first.newTag, 'office, migrated');

      final remWhole = remainingTxCountInSource(
        plan: plan,
        allTransactions: txns,
        changes: changes,
        wholeCategory: true,
      );
      expect(remWhole, 2); // t2 & t3 remain in food
    });

    test('supports onlyNone scope, keepOriginal sub, and combined filters', () {
      final plan = CategoryMigrationPlan(
        type: TxnType.expense,
        sourceCategoryId: 'food',
        targetCategoryId: 'misc',
        subScope: MigrationSubScope.all,
        targetSubMode: MigrationTargetSubMode.keepOriginal,
        tagAction: MigrationTagAction.remove,
        tags: const ['office'],
        accountIds: const {'a1'},
        dateStart: DateTime(2026, 11, 1),
        dateEndExclusive: DateTime(2026, 12, 1),
        query: 'snack',
      );
      final changes = previewCategoryMigration(plan: plan, transactions: txns);
      expect(changes.length, 1);
      expect(changes.first.tx.id, 't3');
      expect(changes.first.newSubcategory, isNull);
      expect(changes.first.newTag, 'weekend');

      const onlyNonePlan = CategoryMigrationPlan(
        type: TxnType.expense,
        sourceCategoryId: 'food',
        targetCategoryId: 'misc',
        subScope: MigrationSubScope.onlyNone,
      );
      final noneChanges = previewCategoryMigration(plan: onlyNonePlan, transactions: txns);
      expect(noneChanges.map((c) => c.tx.id).toList(), ['t3']);
    });

    test('supports onlyUntagged filter and tag replacement', () {
      const plan = CategoryMigrationPlan(
        type: TxnType.expense,
        sourceCategoryId: 'food',
        targetCategoryId: 'food',
        subScope: MigrationSubScope.all,
        targetSubMode: MigrationTargetSubMode.keepOriginal,
        tagAction: MigrationTagAction.replace,
        tags: ['solo'],
        onlyUntagged: true,
      );
      final changes = previewCategoryMigration(plan: plan, transactions: txns);
      expect(changes.length, 1);
      expect(changes.first.tx.id, 't2');
      expect(changes.first.newTag, 'solo');
    });
  });
}
