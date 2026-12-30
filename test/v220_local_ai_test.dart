import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/draft_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/local_ai_tx_parser.dart';
import 'package:ledgr/services/voice_transaction_parser.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final accounts = [
    const Account(
      id: 'acc_hdfc',
      name: 'HDFC Bank',
      group: AccountGroup.bank,
      balance: 25000,
      colorValue: 0xFF1F6FEB,
      iconName: 'account_balance',
      lastFour: '4321',
    ),
    const Account(
      id: 'acc_axis',
      name: 'Axis Ace Card',
      group: AccountGroup.creditCard,
      balance: 5000,
      colorValue: 0xFF97144D,
      iconName: 'credit_card',
      lastFour: '8877',
    ),
  ];

  final categories = [
    const Category(
      id: 'cat_food',
      name: 'Food & Drinks',
      type: TxnType.expense,
      iconName: 'restaurant',
      colorValue: 0xFFFF6B6B,
      subcategories: ['Chai', 'Coffee', 'Dining'],
    ),
    const Category(
      id: 'cat_sal',
      name: 'Salary',
      type: TxnType.income,
      iconName: 'payments',
      colorValue: 0xFF1FD18B,
    ),
  ];

  group('Local AI System Prompt & JSON Parser', () {
    test('builds system prompt containing accounts, lastFour, categories, subcategories, date, and suggestedCategory instruction', () {
      final prompt = buildLocalAiSystemPrompt(
        accounts: accounts,
        categories: categories,
        primaryCurrency: 'INR',
        nowOverride: DateTime(2026, 12, 30),
      );
      expect(prompt, contains('2026-12-30'));
      expect(prompt, contains('INR'));
      expect(prompt, contains('acc_hdfc'));
      expect(prompt, contains('HDFC Bank'));
      expect(prompt, contains('****4321'));
      expect(prompt, contains('cat_food'));
      expect(prompt, contains('Food & Drinks'));
      expect(prompt, contains('Chai, Coffee, Dining'));
      expect(prompt, contains('suggestedCategory'));
    });

    test('parses fenced multi-transaction JSON with exact IDs, suggestedCategory, and statusWarning', () {
      const raw = '''
Here is the JSON:
```json
{
  "transactions": [
    {
      "amount": 20,
      "type": "expense",
      "accountId": "acc_hdfc",
      "categoryId": "cat_food",
      "subcategory": "chai",
      "suggestedCategory": null,
      "note": "Chai",
      "date": "2026-12-30",
      "statusWarning": null
    },
    {
      "amount": 1499,
      "type": "expense",
      "accountId": "Axis Ace Card",
      "categoryId": null,
      "suggestedCategory": "AI Subscriptions",
      "suggestedSubcategory": "Cloud Tools",
      "note": "Cursor Pro",
      "date": "2026-12-29",
      "statusWarning": "Pending payment"
    }
  ]
}
```
''';
      final res = parseLocalAiJsonResponse(
        rawJson: raw,
        accounts: accounts,
        categories: categories,
        receiptPath: '/tmp/shot.jpg',
        nowOverride: DateTime(2026, 12, 30),
      );

      expect(res.parseError, isNull);
      expect(res.drafts.length, 2);

      final d0 = res.drafts[0];
      expect(d0.amount, 20);
      expect(d0.type, TxnType.expense);
      expect(d0.accountId, 'acc_hdfc');
      expect(d0.categoryId, 'cat_food');
      expect(d0.subcategory, 'Chai'); // matched canonical case!
      expect(d0.suggestedCategory, isNull);
      expect(d0.date, DateTime(2026, 12, 30));
      expect(d0.detectedFields.account, isTrue);
      expect(d0.detectedFields.category, isTrue);

      final d1 = res.drafts[1];
      expect(d1.amount, 1499);
      expect(d1.accountId, 'acc_axis'); // fuzzy name fallback
      expect(d1.categoryId, isNull);
      expect(d1.detectedFields.category, isFalse);
      expect(d1.suggestedCategory, 'AI Subscriptions');
      expect(d1.suggestedSubcategory, 'Cloud Tools');
      expect(d1.statusWarning, 'Pending payment');
      expect(d1.receiptPath, '/tmp/shot.jpg');
      expect(d1.date, DateTime(2026, 12, 29));
    });

    test('supports bare JSON array and single transfer object', () {
      final res = parseLocalAiJsonResponse(
        rawJson: '{"amount": 5000, "type": "transfer", "accountId": "acc_hdfc", "toAccountId": "acc_axis", "note": "Card bill", "date": "2026-12-30"}',
        accounts: accounts,
        categories: categories,
      );
      expect(res.drafts.length, 1);
      final d = res.drafts.first;
      expect(d.type, TxnType.transfer);
      expect(d.accountId, 'acc_hdfc');
      expect(d.toAccountId, 'acc_axis');
      expect(d.suggestedCategory, isNull);
    });

    test('PendingDraft preserves suggestedCategory and DraftSource.localAi across JSON round-trip', () {
      final orig = PendingDraft.fromVoiceDraft(
        VoiceTxDraft(
          id: 'ai_1',
          amount: 299,
          type: TxnType.expense,
          accountId: 'acc_hdfc',
          suggestedCategory: 'Pets',
          suggestedSubcategory: 'Vet',
          note: 'Dog treats',
          date: DateTime(2026, 12, 30),
          detectedFields: const VoiceDetectedFields(amount: true, type: true, account: true, note: true, date: true),
        ),
        source: DraftSource.localAi,
        rawText: 'Dog treats 299 hdfc',
      );
      final back = PendingDraft.fromJson(orig.toJson());
      expect(back.source, DraftSource.localAi);
      expect(back.suggestedCategory, 'Pets');
      expect(back.suggestedSubcategory, 'Vet');
    });

    test('local_ai_enabled defaults false and round-trips through buildFullBackupSettings', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      expect(ctrl.localAiEnabled, isFalse);
      expect(ctrl.buildFullBackupSettings()['local_ai_enabled'], '0');
      await ctrl.setLocalAiEnabled(true);
      expect(ctrl.buildFullBackupSettings()['local_ai_enabled'], '1');
    });
  });
}
