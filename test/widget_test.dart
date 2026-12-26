import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';

void main() {
  group('Calculator expression evaluator', () {
    test('evaluates basic arithmetic with precedence', () {
      expect(evaluateExpression('450+120'), 570);
      expect(evaluateExpression('100+50×2'), 200);
      expect(evaluateExpression('1000÷4-50'), 200);
      expect(evaluateExpression('12.5+7.5'), 20);
    });

    test('handles trailing operator gracefully for live preview', () {
      expect(evaluateExpression('250+'), 250);
      expect(evaluateExpression('80×'), 80);
      expect(evaluateExpression(''), 0);
    });

    test('returns null on division by zero', () {
      expect(evaluateExpression('100÷0'), isNull);
    });
  });

  group('Currency formatter', () {
    test('formats Indian grouping correctly', () {
      expect(formatMoney(125000, currencyCode: 'INR', indianGrouping: true), '₹1,25,000');
      expect(formatMoney(1250000.5, currencyCode: 'INR', indianGrouping: true), '₹12,50,000.50');
    });

    test('formats International grouping correctly', () {
      expect(formatMoney(125000, currencyCode: 'USD', indianGrouping: false), r'$125,000');
    });

    test('masks values when obscure is enabled', () {
      expect(formatMoney(50000, currencyCode: 'INR', obscure: true), '₹•••••');
    });

    test('formats compact INR values', () {
      expect(formatCompact(150000, currencyCode: 'INR', indianGrouping: true), '₹1.5L');
      expect(formatCompact(2400, currencyCode: 'INR', indianGrouping: true), '₹2.4k');
    });
  });

  group('Cycle and recurring helpers', () {
    test('calculates custom month cycle window', () {
      final (s, e) = monthCycleWindow(2026, 12, 5);
      expect(s, DateTime(2026, 12, 5));
      expect(e, DateTime(2027, 1, 5));
    });

    test('clamps monthly recurring date across short months', () {
      final jan31 = DateTime(2026, 1, 31, 9, 0);
      final next = nextRecurringDate(jan31, RecurringFrequency.monthly);
      expect(next.year, 2026);
      expect(next.month, 2);
      expect(next.day, 28);
    });

    test('computes credit card billing cycle and due date', () {
      final (cs, ce, due) = creditCardCycle(DateTime(2026, 12, 20), 15, 5);
      // Spends on the 15th stay in the previous bill; new cycle starts 16th and closes next 15th.
      expect(cs, DateTime(2026, 12, 16));
      expect(ce, DateTime(2027, 1, 15));
      expect(due, DateTime(2027, 2, 5));
    });
  });

  group('Credit card Billed vs Unbilled split', () {
    test('separates billed statement from unbilled charges', () {
      const card = Account(
        id: 'cc1',
        name: 'CRED × ICICI',
        group: AccountGroup.creditCard,
        balance: 28490,
        colorValue: 0xFF8374FF,
        iconName: 'credit_card',
        billingDay: 15,
        paymentDueDay: 5,
      );
      final txns = [
        Txn(id: '1', type: TxnType.expense, amount: 20000, accountId: 'cc1', date: DateTime(2026, 12, 10)),
        Txn(id: '2', type: TxnType.expense, amount: 8490, accountId: 'cc1', date: DateTime(2026, 12, 20)),
      ];
      final res = creditCardBilledUnbilled(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 25),
      );
      expect(res.billed, 20000);
      expect(res.unbilled, 8490);
      expect(res.lastBillDate, DateTime(2026, 12, 15));
    });

    test('shows billed as 0 once statement bill is paid off', () {
      const card = Account(
        id: 'cc1',
        name: 'CRED × ICICI',
        group: AccountGroup.creditCard,
        balance: 8490, // 20000 billed was paid
        colorValue: 0xFF8374FF,
        iconName: 'credit_card',
        billingDay: 15,
        paymentDueDay: 5,
      );
      final txns = [
        Txn(id: '1', type: TxnType.expense, amount: 20000, accountId: 'cc1', date: DateTime(2026, 12, 10)),
        Txn(id: '2', type: TxnType.expense, amount: 8490, accountId: 'cc1', date: DateTime(2026, 12, 20)),
        Txn(id: '3', type: TxnType.transfer, amount: 20000, accountId: 'bank1', toAccountId: 'cc1', date: DateTime(2026, 12, 21)),
      ];
      final res = creditCardBilledUnbilled(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 25),
      );
      expect(res.billed, 0);
      expect(res.unbilled, 8490);
    });

    test('handles custom account group serialization round-trip', () {
      const acc = Account(
        id: 'a1',
        name: 'Bitcoin Vault',
        group: AccountGroup.other,
        customGroupKey: 'custom:crypto',
        balance: 50000,
        colorValue: 0xFFF5C451,
        iconName: 'wallet',
      );
      final restored = Account.fromMap(acc.toMap());
      expect(restored.groupKey, 'custom:crypto');
      expect(restored.customGroupKey, 'custom:crypto');
    });
  });

  group('Negative numbers, Financial Year, and subcategory budgets', () {
    test('evaluates negative numbers and expressions', () {
      expect(evaluateExpression('-500'), -500);
      expect(evaluateExpression('-200+50'), -150);
      expect(evaluateExpression('-12.5×2'), -25);
    });

    test('computes Indian Financial Year (1 Apr – 31 Mar)', () {
      final decRange = periodRangeForPreset(
        FilterPeriodPreset.financialYear,
        referenceDate: DateTime(2026, 12, 25),
      )!;
      expect(decRange.$1, DateTime(2026, 4, 1));
      expect(decRange.$2, DateTime(2027, 4, 1));
      expect(financialYearLabel(DateTime(2026, 12, 25)), 'FY 2026–27');

      final febRange = periodRangeForPreset(
        FilterPeriodPreset.financialYear,
        referenceDate: DateTime(2027, 2, 10),
      )!;
      expect(febRange.$1, DateTime(2026, 4, 1));
      expect(febRange.$2, DateTime(2027, 4, 1));
    });

    test('round-trips subcategory budget map cleanly', () {
      const b = Budget(
        id: 'b_sub1',
        categoryId: 'cat_food',
        subcategory: 'Coffee & Tea',
        limitAmount: 2500,
      );
      final restored = Budget.fromMap(b.toMap());
      expect(restored.categoryId, 'cat_food');
      expect(restored.subcategory, 'Coffee & Tea');
      expect(restored.limitAmount, 2500);
    });

    test('returns last 3 Indian Financial Years and resolves explicit fyStartYear', () {
      final years = lastThreeFyStartYears(DateTime(2026, 12, 25));
      expect(years, [2026, 2025, 2024]);
      expect(financialYearLabelForYear(2024), 'FY 2024–25');
      final fy24 = periodRangeForPreset(
        FilterPeriodPreset.financialYear,
        fyStartYear: 2024,
      )!;
      expect(fy24.$1, DateTime(2024, 4, 1));
      expect(fy24.$2, DateTime(2025, 4, 1));
    });
  });
}
