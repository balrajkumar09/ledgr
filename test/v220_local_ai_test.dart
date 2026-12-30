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
      id: 'acc_1735234912_hdfc',
      name: 'HDFC Bank',
      group: AccountGroup.bank,
      balance: 25000,
      colorValue: 0xFF1F6FEB,
      iconName: 'account_balance',
      lastFour: '4321',
    ),
    const Account(
      id: 'acc_1735234912_axis',
      name: 'Axis Ace Card',
      group: AccountGroup.creditCard,
      balance: 5000,
      colorValue: 0xFF97144D,
      iconName: 'credit_card',
      lastFour: '8877',
    ),
    const Account(
      id: 'acc_1735234912_sbi',
      name: 'SBI Savings',
      group: AccountGroup.bank,
      balance: 18000,
      colorValue: 0xFF22409A,
      iconName: 'account_balance',
    ),
  ];

  final categories = [
    const Category(
      id: 'cat_1735234912_food',
      name: 'Food & Drinks',
      type: TxnType.expense,
      iconName: 'restaurant',
      colorValue: 0xFFFF6B6B,
      subcategories: ['Chai', 'Coffee', 'Dining'],
    ),
    const Category(
      id: 'cat_1735234912_sal',
      name: 'Salary',
      type: TxnType.income,
      iconName: 'payments',
      colorValue: 0xFF1FD18B,
    ),
  ];

  group('Local AI System Prompt & JSON Parser (v2.2.1 optimized)', () {
    test('system prompt is compact, UUID-free, and covers expense/income/transfer + suggestedCategory', () {
      final prompt = buildLocalAiSystemPrompt(
        accounts: accounts,
        categories: categories,
        primaryCurrency: 'INR',
        nowOverride: DateTime(2026, 12, 30),
      );
      expect(prompt, contains('2026-12-30'));
      expect(prompt, contains('INR'));
      expect(prompt, contains('HDFC Bank'));
      expect(prompt, contains('*4321'));
      expect(prompt, contains('Food & Drinks'));
      expect(prompt, contains('Chai, Coffee, Dining'));
      expect(prompt, contains('Salary'));
      expect(prompt, contains('suggestedCategory'));
      // Explicit formats for all three transaction types
      expect(prompt, contains('1. Expense: {"type":"expense"'));
      expect(prompt, contains('2. Income: {"type":"income"'));
      expect(prompt, contains('3. Transfer: {"type":"transfer"'));
      // Required note + other fields depend on input
      expect(prompt, contains('"note" MUST always be generated'));
      expect(prompt, contains('All other fields depend on the input'));
      // Must NOT leak internal UUIDs/IDs into the prompt!
      expect(prompt, isNot(contains('cat_1735234912_food')));
      expect(prompt, isNot(contains('acc_1735234912_hdfc')));
    });

    test('user prompt wraps typed/spoken text and image requests with explicit instructions', () {
      final textPrompt = buildLocalAiUserPrompt(text: 'chai 20 hdfc');
      expect(textPrompt, contains('Parse the following message'));
      expect(textPrompt, contains('Always generate "note"'));
      expect(textPrompt, contains('Message: chai 20 hdfc'));
      expect(textPrompt, isNot('chai 20 hdfc'));

      final imgPrompt = buildLocalAiUserPrompt(isImage: true);
      expect(imgPrompt, contains('Extract transaction(s) from this payment screenshot'));
      expect(imgPrompt, contains('Always generate "note"'));

      final imgHintPrompt = buildLocalAiUserPrompt(text: 'uber ride', isImage: true);
      expect(imgHintPrompt, contains('Hint: uber ride'));
      expect(imgHintPrompt, contains('Always generate "note"'));
    });

    test('parses raw JSON array with mixed expense, income, and transfer entries', () {
      const raw = '''
[
  {"amount": 20, "type": "expense", "account": "HDFC Bank", "category": "Food & Drinks", "subcategory": "chai", "note": "Chai"},
  {"amount": 1000, "type": "income", "account": "HDFC Bank", "suggestedCategory": "Cashback", "suggestedSubcategory": "Card Rewards", "note": "Cashback credit"},
  {"amount": 500, "type": "transfer", "account": "HDFC Bank", "toAccount": "SBI Savings", "note": "Self transfer"}
]
''';
      final res = parseLocalAiJsonResponse(
        rawJson: raw,
        accounts: accounts,
        categories: categories,
        nowOverride: DateTime(2026, 12, 30),
      );

      expect(res.parseError, isNull);
      expect(res.drafts.length, 3);

      // Expense
      final e = res.drafts[0];
      expect(e.type, TxnType.expense);
      expect(e.amount, 20);
      expect(e.accountId, 'acc_1735234912_hdfc');
      expect(e.categoryId, 'cat_1735234912_food');
      expect(e.subcategory, 'Chai');

      // Income with human-readable suggestedCategory
      final inc = res.drafts[1];
      expect(inc.type, TxnType.income);
      expect(inc.amount, 1000);
      expect(inc.accountId, 'acc_1735234912_hdfc');
      expect(inc.categoryId, isNull);
      expect(inc.suggestedCategory, 'Cashback');
      expect(inc.suggestedSubcategory, 'Card Rewards');

      // Transfer
      final tr = res.drafts[2];
      expect(tr.type, TxnType.transfer);
      expect(tr.amount, 500);
      expect(tr.accountId, 'acc_1735234912_hdfc');
      expect(tr.toAccountId, 'acc_1735234912_sbi');
      expect(tr.categoryId, isNull);
      expect(tr.suggestedCategory, isNull);
    });

    test('strips random UUIDs and internal IDs from suggestedCategory while keeping human labels', () {
      expect(sanitizeSuggestedLabel('550e8400-e29b-41d4-a716-446655440000'), isNull);
      expect(sanitizeSuggestedLabel('cat_1735234912_food'), isNull);
      expect(sanitizeSuggestedLabel('deadbeef123456'), isNull);
      expect(sanitizeSuggestedLabel('ai subscriptions'), 'Ai subscriptions');
      expect(sanitizeSuggestedLabel('Pet Care'), 'Pet Care');

      final res = parseLocalAiJsonResponse(
        rawJson:
            '[{"amount": 499, "type": "expense", "account": "Axis Ace Card", "suggestedCategory": "550e8400-e29b-41d4-a716-446655440000", "suggestedSubcategory": "cat_998877", "note": "Mystery"}]',
        accounts: accounts,
        categories: categories,
      );
      expect(res.drafts.first.suggestedCategory, isNull);
      expect(res.drafts.first.suggestedSubcategory, isNull);
    });

    test('recovers when model puts an existing category ID in suggestedCategory', () {
      final res = parseLocalAiJsonResponse(
        rawJson:
            '[{"amount": 120, "type": "expense", "account": "HDFC Bank", "suggestedCategory": "cat_1735234912_food", "note": "Coffee"}]',
        accounts: accounts,
        categories: categories,
      );
      expect(res.drafts.first.categoryId, 'cat_1735234912_food');
      expect(res.drafts.first.suggestedCategory, isNull);
    });

    test('PendingDraft preserves suggestedCategory and DraftSource.localAi across JSON round-trip', () {
      final orig = PendingDraft.fromVoiceDraft(
        VoiceTxDraft(
          id: 'ai_1',
          amount: 299,
          type: TxnType.expense,
          accountId: 'acc_1735234912_hdfc',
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

    test('parses JSON array keys with leading spaces and mixed capitalization (exact Gemini Nano quirk)', () {
      final testAccounts = [
        const Account(
          id: 'acc_cash',
          name: 'Cash',
          group: AccountGroup.cash,
          balance: 1000,
          colorValue: 0xFF1FD18B,
          iconName: 'payments',
        ),
      ];
      final testCats = [
        const Category(
          id: 'cat_transport',
          name: 'Transport',
          type: TxnType.expense,
          iconName: 'directions_car',
          colorValue: 0xFF6EA8FE,
          subcategories: ['Uber Auto', 'Metro'],
        ),
      ];
      const exactModelJson = '''
[
  {
    " Amount": 450,
    " type": "expense",
    " account": "Cash",
    " category": "Transport",
    " subcategory": "Uber Auto"
  }
]
''';
      final res = parseLocalAiJsonResponse(
        rawJson: exactModelJson,
        accounts: testAccounts,
        categories: testCats,
      );
      expect(res.parseError, isNull);
      expect(res.drafts.length, 1);
      final d = res.drafts.first;
      expect(d.amount, 450);
      expect(d.detectedFields.amount, isTrue);
      expect(d.type, TxnType.expense);
      expect(d.detectedFields.type, isTrue);
      expect(d.accountId, 'acc_cash');
      expect(d.detectedFields.account, isTrue);
      expect(d.categoryId, 'cat_transport');
      expect(d.subcategory, 'Uber Auto');
      expect(d.detectedFields.category, isTrue);
    });
  });
}
