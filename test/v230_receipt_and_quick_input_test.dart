import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/draft_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/tx_receipt_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('v2.3.0 TxReceiptSheet & Quick Parse Box drafts pipeline', () {
    testWidgets('TxReceiptSheet renders full untruncated details, FittedBox amount, and Delete/Copy/Edit actions', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      ctrl.accounts = const [
        Account(
          id: 'a_hdfc',
          name: 'HDFC Bank Savings',
          group: AccountGroup.bank,
          balance: 50000,
          colorValue: 0xFF1F6FEB,
          iconName: 'account_balance',
          lastFour: '4321',
        ),
      ];
      ctrl.categories = const [
        Category(
          id: 'c_food',
          name: 'Food & Dining',
          type: TxnType.expense,
          iconName: 'restaurant',
          colorValue: 0xFFFF6B6B,
          subcategories: ['Coffee & Tea'],
        ),
      ];

      final tx = Txn(
        id: 'tx_huge',
        type: TxnType.expense,
        amount: 123456789.50,
        accountId: 'a_hdfc',
        categoryId: 'c_food',
        subcategory: 'Coffee & Tea',
        date: DateTime(2026, 12, 31, 14, 30),
        note: 'Very long receipt note explaining team celebration dinner at rooftop cafe',
        description: 'Full detailed description with invoice reference #INV-2026-998811 and split notes that must wrap cleanly without ellipsis.',
        tag: 'office, team, celebration',
        createdAt: DateTime(2026, 12, 31, 14, 32),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.obsidian),
          home: Scaffold(
            body: TxReceiptSheet(
              ctrl: ctrl,
              tx: tx,
              balanceAfterText: '₹42,000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Big amount fits via FittedBox with zero overflow exceptions
      expect(find.byType(FittedBox), findsOneWidget);
      expect(find.textContaining('12,34,56,789.50'), findsOneWidget);
      expect(find.text('Tap amount to edit'), findsOneWidget);
      // Full untruncated details + tags + running balance
      expect(find.textContaining('team celebration dinner at rooftop cafe'), findsOneWidget);
      expect(find.textContaining('invoice reference #INV-2026-998811'), findsOneWidget);
      expect(find.text('HDFC Bank Savings ••4321'), findsOneWidget);
      expect(find.text('Food & Dining'), findsOneWidget);
      expect(find.text('Coffee & Tea'), findsOneWidget);
      expect(find.text('#office'), findsOneWidget);
      expect(find.text('#team'), findsOneWidget);
      expect(find.text('#celebration'), findsOneWidget);
      expect(find.text('₹42,000'), findsOneWidget);
      // Bottom actions present
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
    });

    testWidgets('TxReceiptSheet masks amount, foreign originalAmount, and fee when privacy mode is active', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      ctrl.hideBalances = true;
      ctrl.accounts = const [
        Account(
          id: 'a1',
          name: 'HDFC Bank',
          group: AccountGroup.bank,
          balance: 10000,
          colorValue: 0xFF1F6FEB,
          iconName: 'account_balance',
        ),
        Account(
          id: 'a2',
          name: 'Wise',
          group: AccountGroup.wallet,
          balance: 2000,
          colorValue: 0xFF1FD18B,
          iconName: 'account_balance_wallet',
        ),
      ];

      final tx = Txn(
        id: 'tx_priv',
        type: TxnType.transfer,
        amount: 8400,
        accountId: 'a1',
        toAccountId: 'a2',
        fee: 25,
        currency: 'USD',
        originalAmount: 100,
        date: DateTime(2026, 12, 31),
        note: 'Private Wire',
        createdAt: DateTime(2026, 12, 31),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.alabaster),
          home: Scaffold(body: TxReceiptSheet(ctrl: ctrl, tx: tx)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₹•••••'), findsWidgets);
      expect(find.text('Original: •••• USD'), findsOneWidget);
      expect(find.text('8,400'), findsNothing);
      expect(find.textContaining('100 USD'), findsNothing);
      expect(find.textContaining('25'), findsNothing);
    });

    test('ingestQuickInputTexts parses "chai 40 hdfc bank" straight into pendingDrafts (Bell icon)', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      ctrl.accounts = const [
        Account(
          id: 'acc_hdfc',
          name: 'HDFC Bank',
          group: AccountGroup.bank,
          balance: 15000,
          colorValue: 0xFF1F6FEB,
          iconName: 'account_balance',
        ),
      ];
      ctrl.categories = const [
        Category(
          id: 'cat_food',
          name: 'Food & Drinks',
          type: TxnType.expense,
          iconName: 'restaurant',
          colorValue: 0xFFFF6B6B,
          subcategories: ['Chai'],
        ),
      ];
      ctrl.localAiEnabled = false;

      final added = await ctrl.ingestQuickInputTexts(['chai 40 hdfc bank']);
      expect(added, 1);
      expect(ctrl.pendingDraftCount, 1);
      final d = ctrl.pendingDrafts.first;
      expect(d.source, DraftSource.voice);
      expect(d.amount, 40);
      expect(d.type, TxnType.expense);
      expect(d.accountId, 'acc_hdfc');
      expect(d.categoryId, 'cat_food');
      expect(d.rawText, 'chai 40 hdfc bank');
    });
  });
}
