import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/tx_row.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Privacy mode compact formatting & leak fixes (v2.2.4)', () {
    test('formatCompact obscures positive and negative amounts without leaking sign or digits', () {
      expect(formatCompact(300000, currencyCode: 'INR'), '₹3.0L');
      expect(formatCompact(-3100, currencyCode: 'INR'), '-₹3.1k');
      expect(formatCompact(300000, currencyCode: 'INR', obscure: true), '₹•••');
      expect(formatCompact(-3100, currencyCode: 'INR', obscure: true), '₹•••');
      expect(formatCompact(1250, currencyCode: 'USD', indianGrouping: false, obscure: true), r'$•••');
    });

    test('AppController.fmtCompact respects hideBalances and allowHide', () {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      expect(ctrl.fmtCompact(300000), '₹3.0L');
      ctrl.hideBalances = true;
      expect(ctrl.fmtCompact(300000), '₹•••');
      expect(ctrl.fmtCompact(-3100), '₹•••');
      expect(ctrl.fmtCompact(25, allowHide: false), '₹25');
    });

    testWidgets('TxRow hides originalAmount and fee when amountText is obscured', (tester) async {
      final tx = Txn(
        id: 't1',
        type: TxnType.transfer,
        amount: 8400,
        accountId: 'a1',
        toAccountId: 'a2',
        fee: 25,
        currency: 'USD',
        originalAmount: 100,
        date: DateTime(2026, 12, 30),
        note: 'Wire',
        createdAt: DateTime(2026, 12, 30),
      );
      const a1 = Account(
        id: 'a1',
        name: 'HDFC',
        group: AccountGroup.bank,
        balance: 50000,
        colorValue: 0xFF1F6FEB,
        iconName: 'account_balance',
      );
      const a2 = Account(
        id: 'a2',
        name: 'Wise',
        group: AccountGroup.wallet,
        balance: 1000,
        colorValue: 0xFF1FD18B,
        iconName: 'account_balance_wallet',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.alabaster),
          home: Scaffold(
            body: TxRow(
              tx: tx,
              account: a1,
              toAccount: a2,
              category: null,
              amountText: '₹•••••',
              onTap: () {},
              onDelete: () {},
              onDuplicate: () {},
            ),
          ),
        ),
      );

      expect(find.text('100 USD'), findsNothing);
      expect(find.text('fee 25'), findsNothing);
      expect(find.text('•••• USD'), findsOneWidget);
      expect(find.text('fee ••'), findsOneWidget);
    });
  });
}
