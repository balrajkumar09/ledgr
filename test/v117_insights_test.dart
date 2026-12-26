import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/insights_engine.dart';

void main() {
  final catFood = const Category(
    id: 'food',
    name: 'Food',
    type: TxnType.expense,
    iconName: 'restaurant',
    colorValue: 0xFFFF5A72,
    subcategories: ['Dining', 'Groceries'],
  );
  final catBills = const Category(
    id: 'bills',
    name: 'Bills',
    type: TxnType.expense,
    iconName: 'receipt',
    colorValue: 0xFF8374FF,
  );
  final catMap = {'food': catFood, 'bills': catBills};

  final bank = const Account(
    id: 'hdfc',
    name: 'HDFC',
    group: AccountGroup.bank,
    balance: 50000,
    colorValue: 0xFF004C8F,
    iconName: 'account_balance',
  );
  final card = const Account(
    id: 'icici',
    name: 'ICICI Card',
    group: AccountGroup.creditCard,
    balance: 10000,
    colorValue: 0xFFFF6600,
    iconName: 'credit_card',
    creditLimit: 50000,
    billingDay: 20,
    paymentDueDay: 5,
  );

  final txns = [
    Txn(
      id: 't1',
      type: TxnType.income,
      amount: 80000,
      accountId: 'hdfc',
      date: DateTime(2026, 12, 1),
      note: 'Salary',
    ),
    Txn(
      id: 't2',
      type: TxnType.expense,
      amount: 12000,
      accountId: 'hdfc',
      categoryId: 'bills',
      date: DateTime(2026, 12, 3),
      note: 'Rent',
      isRecurringInstance: true,
    ),
    Txn(
      id: 't3',
      type: TxnType.expense,
      amount: 3000,
      accountId: 'icici',
      categoryId: 'food',
      subcategory: 'Dining',
      date: DateTime(2026, 12, 5),
      note: 'Swiggy',
      tag: 'weekend,treat',
    ),
    Txn(
      id: 't4',
      type: TxnType.transfer,
      amount: 5000,
      fee: 100,
      accountId: 'hdfc',
      toAccountId: 'icici',
      date: DateTime(2026, 12, 6),
      note: 'Card payment',
    ),
  ];

  group('v1.17.0 InsightsEngine Phases 1-3', () {
    test('Phase 1: Sankey, SpendingPace, FixedVsVariable, Waterfall, Fees', () {
      final sankey = InsightsEngine.computeCashFlowSankey(cycleTxns: txns, categoryMap: catMap);
      expect(sankey.totalIncome, 80000);
      expect(sankey.totalExpense, 15100); // 12k + 3k + 100 fee
      expect(sankey.targets.any((t) => t.isSavings), isTrue);

      final pace = InsightsEngine.computeSpendingPace(
        cycleTxns: txns,
        windowStart: DateTime(2026, 12, 1),
        windowEnd: DateTime(2027, 1, 1),
        budgetLimit: 40000,
        nowOverride: DateTime(2026, 12, 10),
      );
      expect(pace.elapsedDays, 10);
      expect(pace.totalSpent, 15000);
      expect(pace.status, 'fast'); // projected 46.5k > 40k * 1.05

      final fv = InsightsEngine.computeFixedVsVariable(txns);
      expect(fv.fixedAmount, 12000);
      expect(fv.variableAmount, 3000);

      final wf = InsightsEngine.computeNetWorthWaterfall(
        cycleTxns: txns,
        endingNetWorth: 40000,
        accMap: {'hdfc': bank, 'icici': card},
        customGroups: const [],
      );
      expect(wf.any((s) => s.label == 'Fees' && s.delta == -100), isTrue);
    });

    test('Phase 2: Heatmap, Weekday, Histogram, Tags, Treemap', () {
      final hm = InsightsEngine.computeSpendingHeatmap(
        transactions: txns,
        weeks: 4,
        nowOverride: DateTime(2026, 12, 10),
      );
      expect(hm.cells.length, 28);
      expect(hm.currentNoSpendStreak, 5); // Dec 6..10 have no expense

      final hist = InsightsEngine.computeExpenseHistogram(txns);
      expect(hist.fold<int>(0, (s, b) => s + b.count), 2);

      final tags = InsightsEngine.computeTagAnalytics(txns);
      expect(tags.map((t) => t.tag).toSet(), {'weekend', 'treat'});

      final tm = InsightsEngine.computeTreemapItems(
        currTxns: txns,
        prevTxns: const [],
        categoryMap: catMap,
      );
      expect(tm.first.label, 'Bills');
    });

    test('Phase 3: Budget bullet matrix, running balance curve, 7-day streak & 30d sparkline', () {
      final budgetData = InsightsEngine.computeBudgetDeepDive(
        budgets: const [
          Budget(id: 'b1', categoryId: 'food', limitAmount: 5000, alertThreshold: 0.8),
        ],
        transactions: txns,
        categoryMap: catMap,
        anchorMonth: DateTime(2026, 12),
        monthStartDay: 1,
        nowOverride: DateTime(2026, 12, 10),
      );
      expect(budgetData.items.first.spent, 3000);
      expect(budgetData.items.first.history6m.length, 6);
      expect(budgetData.unbudgetedSpend, 12000);

      final curve = InsightsEngine.computeAccountRunningCurve(
        account: bank,
        customGroups: const [],
        transactions: txns,
        days: 15,
        nowOverride: DateTime(2026, 12, 10),
      );
      expect(curve.length, 15);
      expect(curve.last.balance, 50000);

      final s7 = InsightsEngine.computeSevenDayStreak(txns, nowOverride: DateTime(2026, 12, 10));
      expect(s7.levels.length, 7);
      expect(s7.streak, 5);

      final spark = InsightsEngine.computeNetWorthSparkline30d(
        accounts: [bank, card],
        customGroups: const [],
        transactions: txns,
        nowOverride: DateTime(2026, 12, 10),
      );
      expect(spark.length, 30);
      expect(spark.last, 40000);
    });

    test('v1.18.0 Custom date ranges, Fixed categories & Sankey fees toggle', () {
      final now = DateTime(2026, 12, 26);
      final r30 = InsightsEngine.resolveRange(preset: InsightsRangePreset.days30, nowOverride: now);
      expect(r30.days, 30);
      expect(r30.label, '30D');

      final rFy = InsightsEngine.resolveRange(preset: InsightsRangePreset.fy, nowOverride: now);
      expect(rFy.start, DateTime(2026, 4, 1));
      expect(rFy.months, 9); // Apr..Dec

      final rCustom = InsightsEngine.resolveRange(
        preset: InsightsRangePreset.custom,
        customStart: DateTime(2026, 12, 10),
        customEnd: DateTime(2026, 12, 1), // intentionally reversed
        nowOverride: now,
      );
      expect(rCustom.days, 10);
      expect(rCustom.start, DateTime(2026, 12, 1));

      final fvCustom = InsightsEngine.computeFixedVsVariable(
        txns,
        fixedCategoryIds: {'food'},
        includeRecurring: false,
      );
      expect(fvCustom.fixedAmount, 3000);
      expect(fvCustom.variableAmount, 12000);

      final sankeyNoFees = InsightsEngine.computeCashFlowSankey(
        cycleTxns: txns,
        categoryMap: catMap,
        includeFees: false,
      );
      expect(sankeyNoFees.totalExpense, 15000);
      expect(sankeyNoFees.targets.any((t) => t.label == 'Fees'), isFalse);

      final hmCustom = InsightsEngine.computeSpendingHeatmap(
        transactions: txns,
        startOverride: DateTime(2026, 12, 1),
        endOverride: DateTime(2026, 12, 10),
      );
      expect(hmCustom.cells.length, 10);
    });
  });
}
