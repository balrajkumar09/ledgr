import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/draft_models.dart';
import 'package:ledgr/models/investment_models.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/receipt_ocr_parser.dart';
import 'package:ledgr/services/voice_transaction_parser.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final accounts = [
    const Account(
      id: 'acc_hdfc',
      name: 'HDFC Savings',
      group: AccountGroup.bank,
      balance: 1500,
      colorValue: 0xFF1F6FEB,
      iconName: 'account_balance',
      lastFour: '4321',
    ),
    const Account(
      id: 'acc_axis',
      name: 'Axis Ace Card',
      group: AccountGroup.creditCard,
      balance: 4000,
      colorValue: 0xFF97144D,
      iconName: 'credit_card',
      lastFour: '8877',
    ),
    const Account(
      id: 'acc_fund',
      name: 'Parag Parikh Flexi Cap',
      group: AccountGroup.investment,
      balance: 25000,
      colorValue: 0xFF1FD18B,
      iconName: 'trending_up',
    ),
    const Account(
      id: 'acc_upi',
      name: 'PhonePe UPI',
      group: AccountGroup.wallet,
      balance: 800,
      colorValue: 0xFF5F259F,
      iconName: 'wallet',
    ),
  ];

  final categories = [
    const Category(
      id: 'cat_food',
      name: 'Food & Drinks',
      type: TxnType.expense,
      iconName: 'restaurant',
      colorValue: 0xFFFF6B6B,
      subcategories: ['Coffee', 'Dining'],
    ),
    const Category(
      id: 'cat_shop',
      name: 'Shopping',
      type: TxnType.expense,
      iconName: 'shopping_bag',
      colorValue: 0xFFFFB547,
    ),
    const Category(
      id: 'cat_refund',
      name: 'Refund',
      type: TxnType.income,
      iconName: 'replay',
      colorValue: 0xFF1FD18B,
    ),
  ];

  group('Receipt OCR Parser (Offline)', () {
    test('detects largest-font ₹ amount, masked last-4 account, merchant, date, and history category', () {
      final history = [
        Txn(
          id: 't1',
          type: TxnType.expense,
          amount: 260,
          accountId: 'acc_hdfc',
          categoryId: 'cat_food',
          subcategory: 'Coffee',
          date: DateTime(2026, 12, 10),
          note: 'Third Wave Coffee',
        ),
      ];

      final draft = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: 'Payment Successful', height: 28, top: 20),
          OcrTextBlock(text: '₹1,250.50', height: 96, top: 80),
          OcrTextBlock(text: 'Paid to Third Wave Coffee', height: 32, top: 200),
          OcrTextBlock(text: 'thirdwave@ybl', height: 22, top: 240),
          OcrTextBlock(text: '29 Dec 2026, 04:15 PM', height: 22, top: 280),
          OcrTextBlock(text: 'UTR: 636312345678', height: 20, top: 320),
          OcrTextBlock(text: 'From HDFC Bank ••••4321', height: 26, top: 360),
        ],
        accounts: accounts,
        categories: categories,
        history: history,
        receiptPath: '/tmp/receipt.jpg',
        nowOverride: DateTime(2026, 12, 29),
      );

      expect(draft.amount, 1250.50);
      expect(draft.detectedFields.amount, isTrue);
      expect(draft.type, TxnType.expense);
      expect(draft.accountId, 'acc_hdfc');
      expect(draft.detectedFields.account, isTrue);
      expect(draft.note, 'Third Wave Coffee');
      expect(draft.categoryId, 'cat_food');
      expect(draft.subcategory, 'Coffee');
      expect(draft.date, DateTime(2026, 12, 29));
      expect(draft.detectedFields.date, isTrue);
      expect(draft.receiptPath, '/tmp/receipt.jpg');
      expect(draft.statusWarning, isNull);
    });

    test('handles Rs. prefix, flags failed screenshot, and detects income refunds', () {
      final draft = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: 'Refund Received', height: 30),
          OcrTextBlock(text: 'Rs. 2,499', height: 78),
          OcrTextBlock(text: 'Received from Amazon India', height: 26),
          OcrTextBlock(text: 'Credited to Axis XX8877', height: 24),
          OcrTextBlock(text: '28/12/2026', height: 22),
          OcrTextBlock(text: 'Ref No: 998877665544', height: 18),
        ],
        accounts: accounts,
        categories: categories,
        nowOverride: DateTime(2026, 12, 29),
      );

      expect(draft.amount, 2499);
      expect(draft.type, TxnType.income);
      expect(draft.accountId, 'acc_axis');
      expect(draft.note, 'Amazon');
      expect(draft.categoryId, 'cat_refund');
      expect(draft.date, DateTime(2026, 12, 28));

      final failed = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: 'Payment Failed', height: 36),
          OcrTextBlock(text: '₹500', height: 80),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(failed.statusWarning, isNotNull);
      expect(failed.statusWarning!.toLowerCase(), contains('failed'));
    });

    test('fixes ML Kit reading ₹ symbol as 7 without breaking genuine 7 amounts', () {
      // ₹1,250 misread as "71,250"
      final d1 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: 'Payment Successful', height: 26),
          OcrTextBlock(text: '71,250', height: 96),
          OcrTextBlock(text: 'Paid to Swiggy', height: 26),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d1.amount, 1250);

      // ₹500 misread as "7 500"
      final d2 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '7 500', height: 90),
          OcrTextBlock(text: 'Paid to Chai Point', height: 24),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d2.amount, 500);

      // ₹750 misread as "7750"
      final d3 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '7750', height: 92),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d3.amount, 750);

      // ₹20 misread as "720"
      final d4 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '720', height: 92),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d4.amount, 20);

      // Genuine 7,500 (dropped ₹) stays 7500
      final d5 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '7,500', height: 92),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d5.amount, 7500);

      // Genuine 700 stays 700
      final d6 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '700', height: 92),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d6.amount, 700);

      // Explicit ₹750 stays 750
      final d7 = parseReceiptOcr(
        blocks: const [
          OcrTextBlock(text: '₹750', height: 92),
        ],
        accounts: accounts,
        categories: categories,
      );
      expect(d7.amount, 750);
    });
  });

  group('PendingDraft serialization & backup exclusion', () {
    test('round-trips PendingDraft JSON cleanly with receiptPath and warning', () {
      final orig = PendingDraft.fromVoiceDraft(
        VoiceTxDraft(
          id: 'dr_1',
          amount: 450,
          type: TxnType.expense,
          accountId: 'acc_hdfc',
          categoryId: 'cat_food',
          note: 'Lunch',
          date: DateTime(2026, 12, 29),
          receiptPath: '/data/receipts/ocr_1.png',
          statusWarning: 'Pending status',
          detectedFields: const VoiceDetectedFields(
            amount: true,
            type: true,
            account: true,
            category: true,
            note: true,
            date: true,
          ),
        ),
        source: DraftSource.ocr,
        rawText: 'Paid ₹450 to Lunch',
      );
      final restored = PendingDraft.fromJson(orig.toJson());
      expect(restored.id, 'dr_1');
      expect(restored.source, DraftSource.ocr);
      expect(restored.amount, 450);
      expect(restored.accountId, 'acc_hdfc');
      expect(restored.categoryId, 'cat_food');
      expect(restored.receiptPath, '/data/receipts/ocr_1.png');
      expect(restored.statusWarning, 'Pending status');
      expect(restored.detectedFields.amount, isTrue);
    });

    test('buildFullBackupSettings excludes pending_drafts and includes all 7 banner toggles + reminders', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      await ctrl.setBannerVisibility('banner_upcoming_sips', false);
      await ctrl.setBannerVisibility('banner_insufficient_sip', false);
      await ctrl.setReminderSettings(enabled: true, hour: 20, minute: 15);
      final settings = ctrl.buildFullBackupSettings();

      expect(settings.containsKey('pending_drafts'), isFalse);
      expect(settings['banner_budget_alerts'], '1');
      expect(settings['banner_low_balance'], '1');
      expect(settings['banner_urgent_cards'], '1');
      expect(settings['banner_upcoming_loan'], '1');
      expect(settings['banner_ongoing_emis'], '1');
      expect(settings['banner_upcoming_sips'], '0');
      expect(settings['banner_insufficient_sip'], '0');
      expect(settings['reminder_enabled'], '1');
      expect(settings['reminder_hour'], '20');
      expect(settings['reminder_minute'], '15');
    });
  });

  group('Upcoming SIPs & Insufficient Balance Alerts', () {
    test('detects remaining SIPs this month and computes source account shortfall', () {
      final ctrl = AppController();
      ctrl.accounts = accounts;
      ctrl.recurringRules = [
        RecurringRule(
          id: 'r_sip_1',
          title: 'PPFAS Monthly',
          type: TxnType.transfer,
          amount: 2000,
          accountId: 'acc_hdfc', // balance is 1500 -> short by 500!
          toAccountId: 'acc_fund',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 30),
          isActive: true,
        ),
        RecurringRule(
          id: 'r_sip_stopped',
          title: 'Stopped SIP',
          type: TxnType.transfer,
          amount: 5000,
          accountId: 'acc_hdfc',
          toAccountId: 'acc_fund',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 31),
          isActive: false,
        ),
      ];
      ctrl.investmentSipPlans = [
        InvestmentSipPlan(
          id: 'sip_1',
          accountId: 'acc_fund',
          title: 'PPFAS Monthly',
          recurringRuleId: 'r_sip_1',
          createdAt: DateTime(2026, 1, 1),
        ),
        InvestmentSipPlan(
          id: 'sip_2',
          accountId: 'acc_fund',
          title: 'Stopped SIP',
          recurringRuleId: 'r_sip_stopped',
          isStopped: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ];

      final upcoming = ctrl.upcomingSipsThisMonth(nowOverride: DateTime(2026, 12, 29));
      expect(upcoming.length, 1);
      expect(upcoming.first.plan.title, 'PPFAS Monthly');
      expect(upcoming.first.amount, 2000);

      final alerts = ctrl.insufficientSipBalanceAlerts(nowOverride: DateTime(2026, 12, 29));
      expect(alerts.length, 1);
      expect(alerts.first.sourceAccount.id, 'acc_hdfc');
      expect(alerts.first.requiredAmount, 2000);
      expect(alerts.first.currentBalance, 1500);
      expect(alerts.first.shortfall, 500);
    });

    test('includes all upcoming SIPs across secondLastWorkingDay cycle boundary and flags shortfall after spend', () {
      final ctrl = AppController();
      ctrl.monthStartMode = MonthStartMode.secondLastWorkingDay;
      ctrl.accounts = [
        const Account(
          id: 'acc_bank',
          name: 'HDFC Bank',
          group: AccountGroup.bank,
          balance: 9200, // spent below 15,000 needed for 2 Jan SIPs
          colorValue: 0xFF1F6FEB,
          iconName: 'account_balance',
        ),
        const Account(
          id: 'acc_mf1',
          name: 'Nifty 50 Index',
          group: AccountGroup.investment,
          balance: 50000,
          colorValue: 0xFF1FD18B,
          iconName: 'trending_up',
        ),
        const Account(
          id: 'acc_mf2',
          name: 'Midcap Fund',
          group: AccountGroup.investment,
          balance: 30000,
          colorValue: 0xFF6EA8FE,
          iconName: 'trending_up',
        ),
      ];
      ctrl.recurringRules = [
        RecurringRule(
          id: 'r_jan5',
          title: 'Nifty SIP',
          type: TxnType.transfer,
          amount: 10000,
          accountId: 'acc_bank',
          toAccountId: 'acc_mf1',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2027, 1, 5),
          isActive: true,
        ),
        RecurringRule(
          id: 'r_jan15',
          title: 'Midcap SIP',
          type: TxnType.transfer,
          amount: 5000,
          accountId: 'acc_bank',
          toAccountId: 'acc_mf2',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2027, 1, 15),
          isActive: true,
        ),
        RecurringRule(
          id: 'r_feb5',
          title: 'Next Cycle SIP',
          type: TxnType.transfer,
          amount: 10000,
          accountId: 'acc_bank',
          toAccountId: 'acc_mf1',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2027, 2, 5),
          isActive: true,
        ),
      ];
      ctrl.investmentSipPlans = [
        InvestmentSipPlan(
          id: 's1',
          accountId: 'acc_mf1',
          title: 'Nifty SIP',
          recurringRuleId: 'r_jan5',
          createdAt: DateTime(2026, 1, 1),
        ),
        InvestmentSipPlan(
          id: 's2',
          accountId: 'acc_mf2',
          title: 'Midcap SIP',
          recurringRuleId: 'r_jan15',
          createdAt: DateTime(2026, 1, 1),
        ),
        InvestmentSipPlan(
          id: 's3',
          accountId: 'acc_mf1',
          title: 'Next Cycle SIP',
          recurringRuleId: 'r_feb5',
          createdAt: DateTime(2026, 1, 1),
        ),
      ];

      final upcoming = ctrl.upcomingSipsThisMonth(nowOverride: DateTime(2026, 12, 30));
      expect(upcoming.map((s) => s.plan.title).toList(), ['Nifty SIP', 'Midcap SIP']);

      final alerts = ctrl.insufficientSipBalanceAlerts(nowOverride: DateTime(2026, 12, 30));
      expect(alerts.length, 1);
      expect(alerts.first.requiredAmount, 15000);
      expect(alerts.first.currentBalance, 9200);
      expect(alerts.first.shortfall, 5800);
      expect(alerts.first.sips.length, 2);
    });
  });
}
