import '../models/models.dart';

class SeedData {
  static List<Category> defaultCategories() => const [
        // Expense categories
        Category(
          id: 'cat_food',
          name: 'Food',
          type: TxnType.expense,
          iconName: 'restaurant',
          colorValue: 0xFFFF5E73,
          sortOrder: 0,
          subcategories: ['Dining Out', 'Groceries', 'Coffee & Tea', 'Delivery', 'Snacks'],
        ),
        Category(
          id: 'cat_transport',
          name: 'Transport',
          type: TxnType.expense,
          iconName: 'directions_car',
          colorValue: 0xFF38BDF8,
          sortOrder: 1,
          subcategories: ['Cab / Auto', 'Metro / Train', 'Fuel', 'Parking', 'Service'],
        ),
        Category(
          id: 'cat_shopping',
          name: 'Shopping',
          type: TxnType.expense,
          iconName: 'shopping_bag',
          colorValue: 0xFF8374FF,
          sortOrder: 2,
          subcategories: ['Apparel', 'Electronics', 'Home Goods', 'Accessories'],
        ),
        Category(
          id: 'cat_bills',
          name: 'Bills & Rent',
          type: TxnType.expense,
          iconName: 'home',
          colorValue: 0xFFF5C451,
          sortOrder: 3,
          subcategories: ['House Rent', 'Electricity', 'Internet / WiFi', 'Mobile', 'Gas'],
        ),
        Category(
          id: 'cat_ent',
          name: 'Entertainment',
          type: TxnType.expense,
          iconName: 'movie',
          colorValue: 0xFFE879F9,
          sortOrder: 4,
          subcategories: ['Movies', 'Streaming', 'Games', 'Concerts', 'Outings'],
        ),
        Category(
          id: 'cat_health',
          name: 'Health',
          type: TxnType.expense,
          iconName: 'medical_services',
          colorValue: 0xFF2DD4BF,
          sortOrder: 5,
          subcategories: ['Pharmacy', 'Doctor', 'Fitness / Gym', 'Diagnostics'],
        ),
        Category(
          id: 'cat_travel',
          name: 'Travel',
          type: TxnType.expense,
          iconName: 'flight',
          colorValue: 0xFFFF8A4C,
          sortOrder: 6,
          subcategories: ['Flights', 'Hotels', 'Trips', 'Visa'],
        ),
        Category(
          id: 'cat_subs',
          name: 'Subscriptions',
          type: TxnType.expense,
          iconName: 'subscriptions',
          colorValue: 0xFFC084FC,
          sortOrder: 7,
          subcategories: ['Cloud & Apps', 'Music', 'News', 'Memberships'],
        ),
        Category(
          id: 'cat_edu',
          name: 'Education',
          type: TxnType.expense,
          iconName: 'school',
          colorValue: 0xFF60A5FA,
          sortOrder: 8,
          subcategories: ['Courses', 'Books', 'Tuition', 'Certifications'],
        ),
        Category(
          id: 'cat_gifts',
          name: 'Gifts',
          type: TxnType.expense,
          iconName: 'card_giftcard',
          colorValue: 0xFFFB7185,
          sortOrder: 9,
          subcategories: ['Family', 'Friends', 'Charity'],
        ),
        Category(
          id: 'cat_other_exp',
          name: 'Other',
          type: TxnType.expense,
          iconName: 'more_horiz',
          colorValue: 0xFF94A3B8,
          sortOrder: 10,
          subcategories: ['Fees', 'Misc'],
        ),
        // Income categories
        Category(
          id: 'cat_salary',
          name: 'Salary',
          type: TxnType.income,
          iconName: 'work',
          colorValue: 0xFF00E5A0,
          sortOrder: 0,
          subcategories: ['Monthly Pay', 'Reimbursement', 'Overtime'],
        ),
        Category(
          id: 'cat_freelance',
          name: 'Freelance',
          type: TxnType.income,
          iconName: 'laptop_mac',
          colorValue: 0xFF38BDF8,
          sortOrder: 1,
          subcategories: ['Consulting', 'Design', 'Development'],
        ),
        Category(
          id: 'cat_invest_inc',
          name: 'Dividends',
          type: TxnType.income,
          iconName: 'trending_up',
          colorValue: 0xFFA3E635,
          sortOrder: 2,
          subcategories: ['Equity Dividend', 'FD Interest', 'Cashback'],
        ),
        Category(
          id: 'cat_bonus',
          name: 'Bonus',
          type: TxnType.income,
          iconName: 'workspace_premium',
          colorValue: 0xFFF5C451,
          sortOrder: 3,
          subcategories: ['Performance', 'Festival', 'Referral'],
        ),
        Category(
          id: 'cat_other_inc',
          name: 'Other Income',
          type: TxnType.income,
          iconName: 'monetization_on',
          colorValue: 0xFF8374FF,
          sortOrder: 4,
          subcategories: ['Refund', 'Gift Received', 'Misc'],
        ),
      ];

  static List<Account> defaultAccounts({bool withBalances = false}) => [
        Account(
          id: 'acc_cash',
          name: 'Cash Wallet',
          group: AccountGroup.cash,
          balance: withBalances ? 6450 : 0,
          colorValue: 0xFF00D69A,
          iconName: 'payments',
          skinIndex: 2,
          sortOrder: 0,
        ),
        Account(
          id: 'acc_hdfc',
          name: 'HDFC Salary',
          group: AccountGroup.bank,
          balance: withBalances ? 184250 : 0,
          colorValue: 0xFF38BDF8,
          iconName: 'account_balance',
          lastFour: '4821',
          skinIndex: 0,
          sortOrder: 1,
        ),
        Account(
          id: 'acc_icici_cc',
          name: 'CRED × ICICI',
          group: AccountGroup.creditCard,
          balance: withBalances ? 28490 : 0, // outstanding payable
          colorValue: 0xFF8374FF,
          iconName: 'credit_card',
          lastFour: '9034',
          creditLimit: 250000,
          billingDay: 15,
          paymentDueDay: 5,
          skinIndex: 1,
          sortOrder: 2,
        ),
        Account(
          id: 'acc_upi',
          name: 'Slice UPI',
          group: AccountGroup.wallet,
          balance: withBalances ? 14800 : 0,
          colorValue: 0xFFA78BFA,
          iconName: 'account_balance_wallet',
          lastFour: '7712',
          skinIndex: 3,
          sortOrder: 3,
        ),
        Account(
          id: 'acc_fd',
          name: 'Emergency FD',
          group: AccountGroup.savings,
          balance: withBalances ? 350000 : 0,
          colorValue: 0xFFF5C451,
          iconName: 'savings',
          skinIndex: 4,
          sortOrder: 4,
        ),
        Account(
          id: 'acc_zerodha',
          name: 'Equity & SIP',
          group: AccountGroup.investment,
          balance: withBalances ? 426500 : 0,
          colorValue: 0xFF2DD4BF,
          iconName: 'trending_up',
          skinIndex: 0,
          sortOrder: 5,
        ),
      ];

  static List<Txn> sampleTransactions() {
    final now = DateTime.now();
    DateTime d(int monthsAgo, int day, [int hour = 13, int min = 15]) {
      final raw = DateTime(now.year, now.month - monthsAgo, 1);
      final maxDay = DateTime(raw.year, raw.month + 1, 0).day;
      final clampedDay = day.clamp(1, monthsAgo == 0 ? now.day : maxDay);
      return DateTime(raw.year, raw.month, clampedDay, hour, min);
    }

    final list = <Txn>[
      // Current month
      Txn(id: 'tx_s1', type: TxnType.income, amount: 145000, accountId: 'acc_hdfc', categoryId: 'cat_salary', subcategory: 'Monthly Pay', date: d(0, 1, 9, 30), note: 'December Salary Credit'),
      Txn(id: 'tx_s2', type: TxnType.expense, amount: 28000, accountId: 'acc_hdfc', categoryId: 'cat_bills', subcategory: 'House Rent', date: d(0, 2, 10, 0), note: '2BHK Indiranagar Rent', isRecurringInstance: true),
      Txn(id: 'tx_s3', type: TxnType.expense, amount: 420, accountId: 'acc_upi', categoryId: 'cat_food', subcategory: 'Coffee & Tea', date: d(0, now.day, 9, 45), note: 'Third Wave Cold Brew'),
      Txn(id: 'tx_s4', type: TxnType.expense, amount: 1850, accountId: 'acc_icici_cc', categoryId: 'cat_food', subcategory: 'Dining Out', date: d(0, now.day, 20, 30), note: 'Dinner at Toit with team'),
      Txn(id: 'tx_s5', type: TxnType.expense, amount: 640, accountId: 'acc_upi', categoryId: 'cat_transport', subcategory: 'Cab / Auto', date: d(0, (now.day - 1).clamp(1, 28), 18, 12), note: 'Uber Premier airport drop'),
      Txn(id: 'tx_s6', type: TxnType.expense, amount: 3420, accountId: 'acc_icici_cc', categoryId: 'cat_food', subcategory: 'Groceries', date: d(0, (now.day - 2).clamp(1, 28), 11, 25), note: 'Blinkit weekly essentials'),
      Txn(id: 'tx_s7', type: TxnType.expense, amount: 649, accountId: 'acc_icici_cc', categoryId: 'cat_subs', subcategory: 'Music', date: d(0, (now.day - 3).clamp(1, 28), 8, 0), note: 'Netflix 4K Plan', isRecurringInstance: true),
      Txn(id: 'tx_s8', type: TxnType.expense, amount: 5499, accountId: 'acc_icici_cc', categoryId: 'cat_shopping', subcategory: 'Apparel', date: d(0, (now.day - 4).clamp(1, 28), 16, 40), note: 'Running shoes · Nike'),
      Txn(id: 'tx_s9', type: TxnType.expense, amount: 2150, accountId: 'acc_hdfc', categoryId: 'cat_bills', subcategory: 'Electricity', date: d(0, (now.day - 5).clamp(1, 28), 14, 15), note: 'BESCOM Monthly Bill'),
      Txn(id: 'tx_s10', type: TxnType.expense, amount: 1179, accountId: 'acc_hdfc', categoryId: 'cat_bills', subcategory: 'Internet / WiFi', date: d(0, (now.day - 6).clamp(1, 28), 12, 0), note: 'ACT Fibernet Gigabit'),
      Txn(id: 'tx_s11', type: TxnType.transfer, amount: 25000, accountId: 'acc_hdfc', toAccountId: 'acc_zerodha', date: d(0, (now.day - 7).clamp(1, 28), 10, 5), note: 'Monthly Nifty 50 SIP'),
      Txn(id: 'tx_s12', type: TxnType.expense, amount: 3200, accountId: 'acc_cash', categoryId: 'cat_transport', subcategory: 'Fuel', date: d(0, (now.day - 8).clamp(1, 28), 19, 10), note: 'Full tank petrol'),
      Txn(id: 'tx_s13', type: TxnType.income, amount: 18500, accountId: 'acc_hdfc', categoryId: 'cat_freelance', subcategory: 'Design', date: d(0, (now.day - 9).clamp(1, 28), 15, 20), note: 'Mobile UI Audit Sprint'),
      Txn(id: 'tx_s14', type: TxnType.expense, amount: 1490, accountId: 'acc_icici_cc', categoryId: 'cat_ent', subcategory: 'Movies', date: d(0, (now.day - 10).clamp(1, 28), 21, 0), note: 'IMAX tickets + popcorn'),
      Txn(id: 'tx_s15', type: TxnType.expense, amount: 2500, accountId: 'acc_upi', categoryId: 'cat_health', subcategory: 'Fitness / Gym', date: d(0, (now.day - 11).clamp(1, 28), 7, 30), note: 'Cult.fit Elite Monthly'),
      Txn(id: 'tx_s16', type: TxnType.income, amount: 1240, accountId: 'acc_upi', categoryId: 'cat_invest_inc', subcategory: 'Cashback', date: d(0, (now.day - 12).clamp(1, 28), 13, 0), note: 'CRED & Slice rewards'),
      Txn(id: 'tx_s17', type: TxnType.transfer, amount: 12000, accountId: 'acc_hdfc', toAccountId: 'acc_upi', date: d(0, (now.day - 13).clamp(1, 28), 11, 0), note: 'Top-up UPI spending wallet'),
      Txn(id: 'tx_s18', type: TxnType.expense, amount: 8900, accountId: 'acc_icici_cc', categoryId: 'cat_travel', subcategory: 'Flights', date: d(0, (now.day - 14).clamp(1, 28), 22, 18), note: 'IndiGo BLR → GOA return'),

      // Last month (1 month ago)
      Txn(id: 'tx_p1', type: TxnType.income, amount: 145000, accountId: 'acc_hdfc', categoryId: 'cat_salary', subcategory: 'Monthly Pay', date: d(1, 1, 9, 30), note: 'November Salary Credit'),
      Txn(id: 'tx_p2', type: TxnType.expense, amount: 28000, accountId: 'acc_hdfc', categoryId: 'cat_bills', subcategory: 'House Rent', date: d(1, 2, 10, 0), note: '2BHK Indiranagar Rent'),
      Txn(id: 'tx_p3', type: TxnType.expense, amount: 14200, accountId: 'acc_icici_cc', categoryId: 'cat_shopping', subcategory: 'Electronics', date: d(1, 8, 17, 40), note: 'Mechanical Keyboard'),
      Txn(id: 'tx_p4', type: TxnType.expense, amount: 9600, accountId: 'acc_icici_cc', categoryId: 'cat_food', subcategory: 'Dining Out', date: d(1, 14, 21, 15), note: 'Birthday dinner + weekend cafés'),
      Txn(id: 'tx_p5', type: TxnType.expense, amount: 4850, accountId: 'acc_upi', categoryId: 'cat_transport', subcategory: 'Fuel', date: d(1, 19, 18, 0), note: 'Highway road trip fuel'),
      Txn(id: 'tx_p6', type: TxnType.expense, amount: 6100, accountId: 'acc_hdfc', categoryId: 'cat_health', subcategory: 'Diagnostics', date: d(1, 22, 9, 0), note: 'Annual health checkup'),
      Txn(id: 'tx_p7', type: TxnType.income, amount: 22000, accountId: 'acc_hdfc', categoryId: 'cat_bonus', subcategory: 'Performance', date: d(1, 25, 16, 0), note: 'Quarterly Spot Bonus'),
      Txn(id: 'tx_p8', type: TxnType.expense, amount: 3800, accountId: 'acc_upi', categoryId: 'cat_ent', subcategory: 'Concerts', date: d(1, 26, 20, 0), note: 'Live gig passes'),

      // 2 months ago
      Txn(id: 'tx_q1', type: TxnType.income, amount: 140000, accountId: 'acc_hdfc', categoryId: 'cat_salary', subcategory: 'Monthly Pay', date: d(2, 1, 9, 30), note: 'October Salary Credit'),
      Txn(id: 'tx_q2', type: TxnType.expense, amount: 28000, accountId: 'acc_hdfc', categoryId: 'cat_bills', subcategory: 'House Rent', date: d(2, 2, 10, 0), note: '2BHK Indiranagar Rent'),
      Txn(id: 'tx_q3', type: TxnType.expense, amount: 11800, accountId: 'acc_icici_cc', categoryId: 'cat_travel', subcategory: 'Hotels', date: d(2, 11, 14, 0), note: 'Coorg weekend homestay'),
      Txn(id: 'tx_q4', type: TxnType.expense, amount: 7400, accountId: 'acc_upi', categoryId: 'cat_food', subcategory: 'Groceries', date: d(2, 15, 12, 30), note: 'Monthly pantry stock'),
      Txn(id: 'tx_q5', type: TxnType.expense, amount: 4500, accountId: 'acc_cash', categoryId: 'cat_gifts', subcategory: 'Family', date: d(2, 20, 19, 0), note: 'Festive sweets & gifts'),
      Txn(id: 'tx_q6', type: TxnType.expense, amount: 3400, accountId: 'acc_hdfc', categoryId: 'cat_edu', subcategory: 'Courses', date: d(2, 24, 21, 0), note: 'System Design course'),
      Txn(id: 'tx_q7', type: TxnType.income, amount: 8500, accountId: 'acc_hdfc', categoryId: 'cat_invest_inc', subcategory: 'FD Interest', date: d(2, 28, 10, 0), note: 'Quarterly FD payout'),
    ];
    return list;
  }

  static List<Budget> sampleBudgets() => const [
        Budget(id: 'b_total', categoryId: null, limitAmount: 75000, alertThreshold: 0.8),
        Budget(id: 'b_food', categoryId: 'cat_food', limitAmount: 14000, alertThreshold: 0.8),
        Budget(id: 'b_transport', categoryId: 'cat_transport', limitAmount: 6000, alertThreshold: 0.8),
        Budget(id: 'b_shopping', categoryId: 'cat_shopping', limitAmount: 10000, alertThreshold: 0.75),
        Budget(id: 'b_ent', categoryId: 'cat_ent', limitAmount: 5000, alertThreshold: 0.8),
        Budget(id: 'b_bills', categoryId: 'cat_bills', limitAmount: 35000, alertThreshold: 0.9),
      ];

  static List<RecurringRule> sampleRecurring() {
    final now = DateTime.now();
    final nextMonth = DateTime(now.year, now.month + 1, 1, 9, 30);
    return [
      RecurringRule(
        id: 'rec_salary',
        title: 'Monthly Salary',
        type: TxnType.income,
        amount: 145000,
        accountId: 'acc_hdfc',
        categoryId: 'cat_salary',
        subcategory: 'Monthly Pay',
        note: 'Auto-logged salary',
        frequency: RecurringFrequency.monthly,
        nextDueDate: nextMonth,
      ),
      RecurringRule(
        id: 'rec_rent',
        title: 'House Rent',
        type: TxnType.expense,
        amount: 28000,
        accountId: 'acc_hdfc',
        categoryId: 'cat_bills',
        subcategory: 'House Rent',
        note: '2BHK Indiranagar Rent',
        frequency: RecurringFrequency.monthly,
        nextDueDate: DateTime(now.year, now.month + 1, 2, 10, 0),
      ),
      RecurringRule(
        id: 'rec_netflix',
        title: 'Netflix 4K',
        type: TxnType.expense,
        amount: 649,
        accountId: 'acc_icici_cc',
        categoryId: 'cat_subs',
        subcategory: 'Music',
        note: 'Netflix subscription',
        frequency: RecurringFrequency.monthly,
        nextDueDate: DateTime(now.year, now.month + 1, 12, 8, 0),
      ),
      RecurringRule(
        id: 'rec_sip',
        title: 'Nifty 50 SIP',
        type: TxnType.transfer,
        amount: 25000,
        accountId: 'acc_hdfc',
        toAccountId: 'acc_zerodha',
        note: 'Automated index SIP',
        frequency: RecurringFrequency.monthly,
        nextDueDate: DateTime(now.year, now.month + 1, 5, 10, 5),
      ),
    ];
  }

  static List<Bookmark> sampleBookmarks() => const [
        Bookmark(
          id: 'bm_coffee',
          label: 'Coffee',
          type: TxnType.expense,
          amount: 280,
          accountId: 'acc_upi',
          categoryId: 'cat_food',
          subcategory: 'Coffee & Tea',
          note: 'Specialty coffee',
        ),
        Bookmark(
          id: 'bm_lunch',
          label: 'Lunch',
          type: TxnType.expense,
          amount: 350,
          accountId: 'acc_upi',
          categoryId: 'cat_food',
          subcategory: 'Dining Out',
          note: 'Office lunch',
        ),
        Bookmark(
          id: 'bm_metro',
          label: 'Metro',
          type: TxnType.expense,
          amount: 60,
          accountId: 'acc_upi',
          categoryId: 'cat_transport',
          subcategory: 'Metro / Train',
          note: 'Metro ride',
        ),
        Bookmark(
          id: 'bm_fuel',
          label: 'Fuel',
          type: TxnType.expense,
          amount: 2000,
          accountId: 'acc_icici_cc',
          categoryId: 'cat_transport',
          subcategory: 'Fuel',
          note: 'Petrol refill',
        ),
      ];

  static List<QuickNote> sampleNotes() {
    final now = DateTime.now();
    return [
      QuickNote(
        id: 'note_1',
        title: 'Goa Trip Budget Split',
        body: 'Flights booked on CRED × ICICI (₹8,900). Villa deposit ₹6,000 pending split with Kabir & Rhea.',
        createdAt: now.subtract(const Duration(days: 2)),
        isPinned: true,
      ),
      QuickNote(
        id: 'note_2',
        title: 'Tax Saving Checklist (80C)',
        body: '• ELSS top-up: ₹35,000 left\n• Term insurance due Jan 18\n• Rent receipts Q3 saved',
        createdAt: now.subtract(const Duration(days: 6)),
      ),
    ];
  }
}
