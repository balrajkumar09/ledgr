import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/widgets/category_icon.dart';
import 'package:ledgr/widgets/svg_path_parser.dart';

void main() {
  group('v1.19.0 Brand Logos & SVG Path Parser', () {
    test('every embedded SVG brand logo path parses with non-empty bounds', () {
      var svgCount = 0;
      for (final brand in kCategoryBrandLogos) {
        if (brand.svgPath.isEmpty) continue;
        svgCount++;
        final path = parseSvgPath(brand.svgPath);
        final bounds = path.getBounds();
        expect(
          bounds.isEmpty,
          isFalse,
          reason: 'Brand "${brand.key}" produced empty path bounds',
        );
        expect(
          bounds.width > 0 && bounds.height > 0,
          isTrue,
          reason: 'Brand "${brand.key}" produced degenerate bounds: $bounds',
        );
      }
      expect(svgCount, greaterThanOrEqualTo(150));
      expect(kCategoryBrandLogos.length, greaterThanOrEqualTo(190));
    });

    test('lookupCategoryBrandLogo resolves requested famous sites & services', () {
      const requiredKeys = [
        'brand:netflix',
        'brand:sonyliv',
        'brand:primevideo',
        'brand:jiohotstar',
        'brand:youtube',
        'brand:spotify',
        'brand:amazon',
        'brand:flipkart',
        'brand:myntra',
        'brand:blinkit',
        'brand:zepto',
        'brand:claude',
        'brand:openai',
        'brand:googlegemini',
        'brand:perplexity',
        'brand:uber',
        'brand:rapido',
        'brand:ola',
        'brand:swiggy',
        'brand:zomato',
        'brand:irctc',
        'brand:redbus',
        'brand:makemytrip',
      ];
      for (final key in requiredKeys) {
        expect(lookupCategoryBrandLogo(key), isNotNull, reason: 'Missing $key');
      }
      expect(lookupCategoryBrandLogo('restaurant'), isNull);
      expect(lookupCategoryBrandLogo('brand:does_not_exist'), isNull);
      expect(kIconMetaList.length, greaterThanOrEqualTo(110));
    });

    test('no duplicate brand keys or Material icon keys', () {
      final brandKeys = kCategoryBrandLogos.map((b) => b.key).toList();
      expect(brandKeys.toSet().length, brandKeys.length);

      final iconKeys = kIconMetaList.map((m) => m.key).toList();
      expect(iconKeys.toSet().length, iconKeys.length);
    });
  });

  group('v1.19.0 Credit Card Bill Paid Date', () {
    Account makeCard({double balance = 0, int billingDay = 26, int dueDay = 7}) => Account(
          id: 'cc1',
          name: 'Jupiter Card',
          group: AccountGroup.creditCard,
          balance: balance,
          billingDay: billingDay,
          paymentDueDay: dueDay,
          iconName: 'credit_card',
          colorValue: 0xFF8374FF,
        );

    Txn expense(String id, double amount, DateTime date) => Txn(
          id: id,
          type: TxnType.expense,
          amount: amount,
          date: date,
          accountId: 'cc1',
        );

    Txn pay(String id, double amount, DateTime date) => Txn(
          id: id,
          type: TxnType.transfer,
          amount: amount,
          date: date,
          accountId: 'bank1',
          toAccountId: 'cc1',
        );

    test('returns date of single full payment after bill close', () {
      final card = makeCard(balance: 2000);
      final txns = [
        expense('e1', 10000, DateTime(2026, 12, 10)),
        expense('e2', 2000, DateTime(2026, 12, 28)),
        pay('p1', 10000, DateTime(2026, 12, 29)),
      ];
      final paid = creditCardLastPaidDate(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2027, 1, 3),
      );
      expect(paid, DateTime(2026, 12, 29));
    });

    test('returns date when cumulative partial payments cover billed amount', () {
      final card = makeCard(balance: 1500);
      final txns = [
        expense('e1', 10000, DateTime(2026, 12, 15)),
        expense('e2', 1500, DateTime(2026, 12, 28)),
        pay('p1', 4000, DateTime(2026, 12, 29)),
        pay('p2', 6000, DateTime(2027, 1, 2)),
      ];
      final paid = creditCardLastPaidDate(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2027, 1, 4),
      );
      expect(paid, DateTime(2027, 1, 2));
    });

    test('handles overpaid card (negative balance)', () {
      final card = makeCard(balance: -2000);
      final txns = [
        expense('e1', 10000, DateTime(2026, 12, 12)),
        pay('p1', 12000, DateTime(2026, 12, 30)),
      ];
      final paid = creditCardLastPaidDate(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2027, 1, 2),
      );
      expect(paid, DateTime(2026, 12, 30));
    });

    test('returns advance payment date when settled before bill close', () {
      final card = makeCard(balance: 1500);
      final txns = [
        expense('e1', 5000, DateTime(2026, 12, 12)),
        pay('p1', 5000, DateTime(2026, 12, 22)),
        expense('e2', 1500, DateTime(2026, 12, 28)),
      ];
      final paid = creditCardLastPaidDate(
        card: card,
        allTransactions: txns,
        nowOverride: DateTime(2026, 12, 29),
      );
      expect(paid, DateTime(2026, 12, 22));
    });

    test('returns null when billed amount is still unpaid or no payment exists', () {
      final unpaidCard = makeCard(balance: 5000);
      expect(
        creditCardLastPaidDate(
          card: unpaidCard,
          allTransactions: [expense('e1', 5000, DateTime(2026, 12, 10))],
          nowOverride: DateTime(2026, 12, 29),
        ),
        isNull,
      );

      final unusedCard = makeCard(balance: 0);
      expect(
        creditCardLastPaidDate(
          card: unusedCard,
          allTransactions: const [],
          nowOverride: DateTime(2026, 12, 29),
        ),
        isNull,
      );
    });

    test('formatShortBillDate shows year only when different from current year', () {
      expect(
        formatShortBillDate(DateTime(2026, 12, 28), now: DateTime(2026, 12, 30)),
        '28 Dec',
      );
      expect(
        formatShortBillDate(DateTime(2025, 12, 28), now: DateTime(2026, 1, 2)),
        "28 Dec '25",
      );
    });
  });
}
