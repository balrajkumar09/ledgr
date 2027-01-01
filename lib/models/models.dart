import 'package:material_ui/material_ui.dart';

enum TxnType { expense, income, transfer }

/// Defines how the financial month start date is resolved for each month.
/// Saturday and Sunday are treated as non-working days for working-day modes.
enum MonthStartMode {
  fixedDay,
  lastWorkingDay,
  secondLastWorkingDay,
}

extension MonthStartModeMeta on MonthStartMode {
  String get label {
    switch (this) {
      case MonthStartMode.fixedDay:
        return 'Fixed Date';
      case MonthStartMode.lastWorkingDay:
        return 'Last Working Day';
      case MonthStartMode.secondLastWorkingDay:
        return '2nd Last Working Day';
    }
  }

  String get shortLabel {
    switch (this) {
      case MonthStartMode.fixedDay:
        return 'Fixed';
      case MonthStartMode.lastWorkingDay:
        return 'Last workday';
      case MonthStartMode.secondLastWorkingDay:
        return '2nd last workday';
    }
  }

  static MonthStartMode fromName(String? raw) {
    for (final m in MonthStartMode.values) {
      if (m.name == raw) return m;
    }
    return MonthStartMode.fixedDay;
  }
}

enum AccountGroup {
  cash,
  bank,
  creditCard,
  wallet,
  savings,
  investment,
  loan,
  other,
}

extension AccountGroupMeta on AccountGroup {
  String get label {
    switch (this) {
      case AccountGroup.cash:
        return 'Cash';
      case AccountGroup.bank:
        return 'Bank Accounts';
      case AccountGroup.creditCard:
        return 'Credit Cards';
      case AccountGroup.wallet:
        return 'Wallets & UPI';
      case AccountGroup.savings:
        return 'Savings & FD';
      case AccountGroup.investment:
        return 'Investments';
      case AccountGroup.loan:
        return 'Loans & Dues';
      case AccountGroup.other:
        return 'Other';
    }
  }

  String get shortLabel {
    switch (this) {
      case AccountGroup.cash:
        return 'Cash';
      case AccountGroup.bank:
        return 'Bank';
      case AccountGroup.creditCard:
        return 'Card';
      case AccountGroup.wallet:
        return 'Wallet';
      case AccountGroup.savings:
        return 'Savings';
      case AccountGroup.investment:
        return 'Invest';
      case AccountGroup.loan:
        return 'Loan';
      case AccountGroup.other:
        return 'Other';
    }
  }

  bool get isLiability => this == AccountGroup.creditCard || this == AccountGroup.loan;

  String get defaultIcon {
    switch (this) {
      case AccountGroup.cash:
        return 'payments';
      case AccountGroup.bank:
        return 'account_balance';
      case AccountGroup.creditCard:
        return 'credit_card';
      case AccountGroup.wallet:
        return 'account_balance_wallet';
      case AccountGroup.savings:
        return 'savings';
      case AccountGroup.investment:
        return 'trending_up';
      case AccountGroup.loan:
        return 'receipt_long';
      case AccountGroup.other:
        return 'wallet';
    }
  }
}

/// User-created custom account group (e.g., Crypto, Gold, PPF, Business).
class CustomAccountGroup {
  const CustomAccountGroup({
    required this.id,
    required this.name,
    required this.iconName,
    this.isLiability = false,
  });

  /// Always stored in accounts.account_group as `custom:<id>`.
  final String id;
  final String name;
  final String iconName;
  final bool isLiability;

  String get storageKey => 'custom:$id';

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'iconName': iconName,
        'isLiability': isLiability,
      };

  static CustomAccountGroup fromJson(Map<String, dynamic> m) => CustomAccountGroup(
        id: m['id'] as String,
        name: m['name'] as String,
        iconName: (m['iconName'] as String?) ?? 'wallet',
        isLiability: (m['isLiability'] as bool?) ?? false,
      );
}

enum RecurringFrequency { daily, weekly, biweekly, monthly, customDays, yearly }

extension RecurringFrequencyMeta on RecurringFrequency {
  String get label {
    switch (this) {
      case RecurringFrequency.daily:
        return 'Daily';
      case RecurringFrequency.weekly:
        return 'Weekly';
      case RecurringFrequency.biweekly:
        return 'Every 2 Weeks';
      case RecurringFrequency.monthly:
        return 'Monthly';
      case RecurringFrequency.customDays:
        return 'Specific Days';
      case RecurringFrequency.yearly:
        return 'Yearly';
    }
  }
}

enum AppThemeChoice { obsidian, oled, alabaster, porcelain, system }

extension AppThemeChoiceMeta on AppThemeChoice {
  String get label => switch (this) {
        AppThemeChoice.obsidian => 'Obsidian',
        AppThemeChoice.oled => 'OLED',
        AppThemeChoice.alabaster => 'Alabaster',
        AppThemeChoice.porcelain => 'Porcelain',
        AppThemeChoice.system => 'System',
      };

  bool get isDarkChoice => this == AppThemeChoice.obsidian || this == AppThemeChoice.oled;
  bool get isLightChoice => this == AppThemeChoice.alabaster || this == AppThemeChoice.porcelain;
}

/// Orthogonal design-language layer selectable on top of any light/dark/OLED mode.
/// Classic keeps the exact original Ledgr look and feel.
enum DesignSystemStyle { classic, atelier, mono }

extension DesignSystemStyleMeta on DesignSystemStyle {
  String get label => switch (this) {
        DesignSystemStyle.classic => 'Classic',
        DesignSystemStyle.atelier => 'Atelier',
        DesignSystemStyle.mono => 'Mono',
      };

  String get subtitle => switch (this) {
        DesignSystemStyle.classic => 'Original Ledgr look & feel',
        DesignSystemStyle.atelier => 'Tactile glass & soft aurora mesh',
        DesignSystemStyle.mono => 'Editorial typography & custom hue',
      };
}

enum MonoCorners { soft, sharp }

extension MonoCornersMeta on MonoCorners {
  String get label => switch (this) {
        MonoCorners.soft => 'Soft',
        MonoCorners.sharp => 'Sharp',
      };
}

enum AtelierMeshIntensity { subtle, rich }

extension AtelierMeshIntensityMeta on AtelierMeshIntensity {
  String get label => switch (this) {
        AtelierMeshIntensity.subtle => 'Subtle',
        AtelierMeshIntensity.rich => 'Rich',
      };
}

/// Setting controlling horizontal swipe behavior in Transactions & Stats.
enum SwipeMode { monthSwitch, rowActions }

extension SwipeModeMeta on SwipeMode {
  String get label => switch (this) {
        SwipeMode.monthSwitch => 'Switch Month',
        SwipeMode.rowActions => 'Duplicate / Delete Row',
      };

  String get description => switch (this) {
        SwipeMode.monthSwitch => 'Swipe left/right across screens to change months',
        SwipeMode.rowActions => 'Swipe a transaction row to duplicate or delete it',
      };
}

class CurrencyInfo {
  const CurrencyInfo({
    required this.code,
    required this.symbol,
    required this.name,
    required this.rateToInr,
  });

  final String code;
  final String symbol;
  final String name;
  final double rateToInr;
}

/// User-defined currency or reward-point unit with custom exchange rate into the primary currency.
/// Example: Reward Points `PTS` with `rateToPrimary = 0.25` means `1 PTS = 0.25 INR` (`4 PTS = 1 INR`).
class CustomCurrency {
  const CustomCurrency({
    required this.code,
    required this.symbol,
    required this.name,
    required this.rateToPrimary,
  });

  final String code;
  final String symbol;
  final String name;
  final double rateToPrimary;

  Map<String, Object?> toJson() => {
        'code': code,
        'symbol': symbol,
        'name': name,
        'rateToPrimary': rateToPrimary,
      };

  static CustomCurrency fromJson(Map<String, dynamic> m) => CustomCurrency(
        code: (m['code'] as String).toUpperCase(),
        symbol: (m['symbol'] as String?) ?? (m['code'] as String),
        name: (m['name'] as String?) ?? (m['code'] as String),
        rateToPrimary: ((m['rateToPrimary'] as num?)?.toDouble() ?? 1.0),
      );
}

const List<CurrencyInfo> kDefaultCurrencies = [
  CurrencyInfo(code: 'INR', symbol: '₹', name: 'Indian Rupee', rateToInr: 1.0),
  CurrencyInfo(code: 'USD', symbol: r'$', name: 'US Dollar', rateToInr: 84.5),
  CurrencyInfo(code: 'EUR', symbol: '€', name: 'Euro', rateToInr: 91.2),
  CurrencyInfo(code: 'GBP', symbol: '£', name: 'British Pound', rateToInr: 106.8),
  CurrencyInfo(code: 'AED', symbol: 'د.إ', name: 'UAE Dirham', rateToInr: 23.0),
  CurrencyInfo(code: 'SGD', symbol: r'S$', name: 'Singapore Dollar', rateToInr: 62.5),
  CurrencyInfo(code: 'JPY', symbol: '¥', name: 'Japanese Yen', rateToInr: 0.55),
  CurrencyInfo(code: 'CAD', symbol: r'C$', name: 'Canadian Dollar', rateToInr: 60.4),
  CurrencyInfo(code: 'AUD', symbol: r'A$', name: 'Australian Dollar', rateToInr: 54.2),
];

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.group,
    required this.balance,
    required this.colorValue,
    required this.iconName,
    this.customGroupKey,
    this.currency = 'INR',
    this.lastFour,
    this.creditLimit,
    this.billingDay,
    this.paymentDueDay,
    this.includeInTotal = true,
    this.isDisabled = false,
    this.logoKey,
    this.defaultPayAccountId,
    this.openingBalance = 0,
    this.lastVerifiedAt,
    this.verifyValidDays,
    this.minBalance,
    this.note,
    this.sortOrder = 0,
    this.skinIndex = 0,
  });

  final String id;
  final String name;
  final AccountGroup group;
  /// When non-null, holds `custom:<id>` identifying a user-created account type.
  final String? customGroupKey;
  final double balance;
  final int colorValue;
  final String iconName;
  final String currency;
  final String? lastFour;
  final double? creditLimit;
  final int? billingDay;
  final int? paymentDueDay;
  final bool includeInTotal;
  /// Soft-deleted / archived account: hidden from Assets list & pickers while keeping all transactions.
  final bool isDisabled;
  /// Optional user-selected Indian bank/card/wallet/fund logo key (`'__icon__'` forces generic icon).
  final String? logoKey;
  /// For credit cards: default bank/cash account auto-selected when paying bills.
  final String? defaultPayAccountId;
  /// Initial / starting balance adjustment imported from Money Manager (`DO_TYPE=7`/`8`).
  final double openingBalance;
  /// Last time the user explicitly verified this account's real-world balance.
  final DateTime? lastVerifiedAt;
  /// Optional per-account validity override (days); null uses global setting (default 6).
  final int? verifyValidDays;
  /// Optional minimum balance threshold; triggers a home-page alert if balance drops below this value.
  final double? minBalance;
  final String? note;
  final int sortOrder;
  final int skinIndex;

  /// Canonical group key used for section ordering & lookup.
  String get groupKey => customGroupKey ?? group.name;

  /// Balance verification badge & workflow applies only to built-in Bank and Wallet types.
  bool get supportsBalanceVerification =>
      customGroupKey == null && (group == AccountGroup.bank || group == AccountGroup.wallet);

  /// Returns verification validity info.
  /// Valid for `validDays` (default 6 days: days 0..6 show green verified tick).
  /// Starting day `validDays + 1` (e.g. day 7), [isExpired] becomes true and UI shows `Verified Xd ago`.
  ({bool hasEverVerified, bool isValid, bool isExpired, int daysSince, int validDays})
      balanceVerificationStatus({required int defaultValidDays, DateTime? nowOverride}) {
    final validDays = (verifyValidDays ?? defaultValidDays).clamp(1, 365);
    if (lastVerifiedAt == null) {
      return (
        hasEverVerified: false,
        isValid: false,
        isExpired: false,
        daysSince: 0,
        validDays: validDays,
      );
    }
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final vDay = DateTime(lastVerifiedAt!.year, lastVerifiedAt!.month, lastVerifiedAt!.day);
    final diff = today.difference(vDay).inDays;
    final daysSince = diff < 0 ? 0 : diff;
    final isValid = daysSince <= validDays;
    return (
      hasEverVerified: true,
      isValid: isValid,
      isExpired: !isValid,
      daysSince: daysSince,
      validDays: validDays,
    );
  }

  Color get color => Color(colorValue);

  Account copyWith({
    String? id,
    String? name,
    AccountGroup? group,
    String? customGroupKey,
    bool clearCustomGroupKey = false,
    double? balance,
    int? colorValue,
    String? iconName,
    String? currency,
    String? lastFour,
    double? creditLimit,
    int? billingDay,
    int? paymentDueDay,
    bool? includeInTotal,
    bool? isDisabled,
    String? logoKey,
    bool clearLogoKey = false,
    String? defaultPayAccountId,
    bool clearDefaultPayAccountId = false,
    double? openingBalance,
    DateTime? lastVerifiedAt,
    bool clearLastVerifiedAt = false,
    int? verifyValidDays,
    bool clearVerifyValidDays = false,
    double? minBalance,
    bool clearMinBalance = false,
    String? note,
    int? sortOrder,
    int? skinIndex,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      group: group ?? this.group,
      customGroupKey: clearCustomGroupKey ? null : (customGroupKey ?? this.customGroupKey),
      balance: balance ?? this.balance,
      colorValue: colorValue ?? this.colorValue,
      iconName: iconName ?? this.iconName,
      currency: currency ?? this.currency,
      lastFour: lastFour ?? this.lastFour,
      creditLimit: creditLimit ?? this.creditLimit,
      billingDay: billingDay ?? this.billingDay,
      paymentDueDay: paymentDueDay ?? this.paymentDueDay,
      includeInTotal: includeInTotal ?? this.includeInTotal,
      isDisabled: isDisabled ?? this.isDisabled,
      logoKey: clearLogoKey ? null : (logoKey ?? this.logoKey),
      defaultPayAccountId: clearDefaultPayAccountId ? null : (defaultPayAccountId ?? this.defaultPayAccountId),
      openingBalance: openingBalance ?? this.openingBalance,
      lastVerifiedAt: clearLastVerifiedAt ? null : (lastVerifiedAt ?? this.lastVerifiedAt),
      verifyValidDays: clearVerifyValidDays ? null : (verifyValidDays ?? this.verifyValidDays),
      minBalance: clearMinBalance ? null : (minBalance ?? this.minBalance),
      note: note ?? this.note,
      sortOrder: sortOrder ?? this.sortOrder,
      skinIndex: skinIndex ?? this.skinIndex,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'account_group': groupKey,
        'balance': balance,
        'color_value': colorValue,
        'icon_name': iconName,
        'currency': currency,
        'last_four': lastFour,
        'credit_limit': creditLimit,
        'billing_day': billingDay,
        'payment_due_day': paymentDueDay,
        'include_in_total': includeInTotal ? 1 : 0,
        'is_disabled': isDisabled ? 1 : 0,
        'logo_key': logoKey,
        'default_pay_account_id': defaultPayAccountId,
        'opening_balance': openingBalance,
        'last_verified_at_ms': lastVerifiedAt?.millisecondsSinceEpoch,
        'verify_valid_days': verifyValidDays,
        'min_balance': minBalance,
        'note': note,
        'sort_order': sortOrder,
        'skin_index': skinIndex,
      };

  static Account fromMap(Map<String, Object?> m) {
    final rawGroup = (m['account_group'] as String?) ?? 'other';
    final isCustom = rawGroup.startsWith('custom:');
    final lvMs = m['last_verified_at_ms'] as int?;
    return Account(
      id: m['id'] as String,
      name: m['name'] as String,
      group: isCustom
          ? AccountGroup.other
          : AccountGroup.values.firstWhere(
              (g) => g.name == rawGroup,
              orElse: () => AccountGroup.other,
            ),
      customGroupKey: isCustom ? rawGroup : null,
      balance: (m['balance'] as num).toDouble(),
      colorValue: m['color_value'] as int,
      iconName: m['icon_name'] as String,
      currency: (m['currency'] as String?) ?? 'INR',
      lastFour: m['last_four'] as String?,
      creditLimit: (m['credit_limit'] as num?)?.toDouble(),
      billingDay: m['billing_day'] as int?,
      paymentDueDay: m['payment_due_day'] as int?,
      includeInTotal: ((m['include_in_total'] as int?) ?? 1) == 1,
      isDisabled: ((m['is_disabled'] as int?) ?? 0) == 1,
      logoKey: m['logo_key'] as String?,
      defaultPayAccountId: m['default_pay_account_id'] as String?,
      openingBalance: (m['opening_balance'] as num?)?.toDouble() ?? 0,
      lastVerifiedAt: lvMs != null && lvMs > 0 ? DateTime.fromMillisecondsSinceEpoch(lvMs) : null,
      verifyValidDays: m['verify_valid_days'] as int?,
      minBalance: (m['min_balance'] as num?)?.toDouble(),
      note: m['note'] as String?,
      sortOrder: (m['sort_order'] as int?) ?? 0,
      skinIndex: (m['skin_index'] as int?) ?? 0,
    );
  }
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.iconName,
    required this.colorValue,
    this.sortOrder = 0,
    this.subcategories = const [],
    this.subcategoryIcons = const {},
  });

  final String id;
  final String name;
  final TxnType type;
  final String iconName;
  final int colorValue;
  final int sortOrder;
  final List<String> subcategories;
  /// Optional per-subcategory icon registry keys (`{'Coffee': 'local_cafe'}`).
  final Map<String, String> subcategoryIcons;

  Color get color => Color(colorValue);

  String iconForSub(String sub) => subcategoryIcons[sub] ?? iconName;

  Category copyWith({
    String? id,
    String? name,
    TxnType? type,
    String? iconName,
    int? colorValue,
    int? sortOrder,
    List<String>? subcategories,
    Map<String, String>? subcategoryIcons,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      iconName: iconName ?? this.iconName,
      colorValue: colorValue ?? this.colorValue,
      sortOrder: sortOrder ?? this.sortOrder,
      subcategories: subcategories ?? this.subcategories,
      subcategoryIcons: subcategoryIcons ?? this.subcategoryIcons,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'type': type.name,
        'icon_name': iconName,
        'color_value': colorValue,
        'sort_order': sortOrder,
        'subcategories': subcategories.join('||'),
        'sub_icons': subcategoryIcons.entries.map((e) => '${e.key}::${e.value}').join('||'),
      };

  static Category fromMap(Map<String, Object?> m) {
    final raw = (m['subcategories'] as String?) ?? '';
    final rawIcons = (m['sub_icons'] as String?) ?? '';
    final iconMap = <String, String>{};
    if (rawIcons.isNotEmpty) {
      for (final pair in rawIcons.split('||')) {
        final idx = pair.lastIndexOf('::');
        if (idx > 0 && idx + 2 < pair.length) {
          iconMap[pair.substring(0, idx)] = pair.substring(idx + 2);
        }
      }
    }
    return Category(
      id: m['id'] as String,
      name: m['name'] as String,
      type: m['type'] == 'income' ? TxnType.income : TxnType.expense,
      iconName: m['icon_name'] as String,
      colorValue: m['color_value'] as int,
      sortOrder: (m['sort_order'] as int?) ?? 0,
      subcategories: raw.isEmpty ? const [] : raw.split('||'),
      subcategoryIcons: iconMap,
    );
  }
}

class Txn {
  const Txn({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.fee = 0,
    this.categoryId,
    this.subcategory,
    required this.date,
    this.note = '',
    this.description = '',
    this.tag = '',
    this.currency,
    this.originalAmount,
    this.receiptPath,
    this.isRecurringInstance = false,
    this.recurringRuleId,
    this.isStarred = false,
    this.createdAt,
  });

  final String id;
  final TxnType type;
  /// Always normalized in the app's primary currency so totals/balances stay consistent.
  final double amount;
  final String accountId;
  final String? toAccountId;
  final double fee;
  final String? categoryId;
  final String? subcategory;
  final DateTime date;
  final String note;
  /// Optional extended memo imported/exported via Money Manager Excel `Description` column.
  final String description;
  /// Optional tag imported/exported via Money Manager Excel `Tag` column.
  final String tag;
  /// Optional non-primary currency or reward-point code (e.g. `PTS`, `USD`).
  final String? currency;
  /// Original entered amount in [currency] before conversion into primary currency.
  final double? originalAmount;
  final String? receiptPath;
  final bool isRecurringInstance;
  final String? recurringRuleId;
  /// Persistent starred/saved flag so important transactions can be bookmarked & filtered later.
  final bool isStarred;
  final DateTime? createdAt;

  Txn copyWith({
    String? id,
    TxnType? type,
    double? amount,
    String? accountId,
    String? toAccountId,
    double? fee,
    String? categoryId,
    String? subcategory,
    DateTime? date,
    String? note,
    String? description,
    String? tag,
    String? currency,
    bool clearCurrency = false,
    double? originalAmount,
    String? receiptPath,
    bool? isRecurringInstance,
    String? recurringRuleId,
    bool? isStarred,
    DateTime? createdAt,
  }) {
    return Txn(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      fee: fee ?? this.fee,
      categoryId: categoryId ?? this.categoryId,
      subcategory: subcategory ?? this.subcategory,
      date: date ?? this.date,
      note: note ?? this.note,
      description: description ?? this.description,
      tag: tag ?? this.tag,
      currency: clearCurrency ? null : (currency ?? this.currency),
      originalAmount: clearCurrency ? null : (originalAmount ?? this.originalAmount),
      receiptPath: receiptPath ?? this.receiptPath,
      isRecurringInstance: isRecurringInstance ?? this.isRecurringInstance,
      recurringRuleId: recurringRuleId ?? this.recurringRuleId,
      isStarred: isStarred ?? this.isStarred,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'fee': fee,
        'category_id': categoryId,
        'subcategory': subcategory,
        'date_ms': date.millisecondsSinceEpoch,
        'note': note,
        'description': description,
        'tag': tag,
        'currency': currency,
        'original_amount': originalAmount,
        'receipt_path': receiptPath,
        'is_recurring_instance': isRecurringInstance ? 1 : 0,
        'recurring_rule_id': recurringRuleId,
        'is_starred': isStarred ? 1 : 0,
        'created_at_ms': (createdAt ?? DateTime.now()).millisecondsSinceEpoch,
      };

  static Txn fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as String,
        type: TxnType.values.firstWhere(
          (t) => t.name == m['type'],
          orElse: () => TxnType.expense,
        ),
        amount: (m['amount'] as num).toDouble(),
        accountId: m['account_id'] as String,
        toAccountId: m['to_account_id'] as String?,
        fee: (m['fee'] as num?)?.toDouble() ?? 0,
        categoryId: m['category_id'] as String?,
        subcategory: m['subcategory'] as String?,
        date: DateTime.fromMillisecondsSinceEpoch(m['date_ms'] as int),
        note: (m['note'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        tag: (m['tag'] as String?) ?? '',
        currency: m['currency'] as String?,
        originalAmount: (m['original_amount'] as num?)?.toDouble(),
        receiptPath: m['receipt_path'] as String?,
        isRecurringInstance: ((m['is_recurring_instance'] as int?) ?? 0) == 1,
        recurringRuleId: m['recurring_rule_id'] as String?,
        isStarred: ((m['is_starred'] as int?) ?? 0) == 1,
        createdAt: m['created_at_ms'] != null
            ? DateTime.fromMillisecondsSinceEpoch(m['created_at_ms'] as int)
            : null,
      );
}

class Budget {
  const Budget({
    required this.id,
    this.categoryId,
    this.subcategory,
    required this.limitAmount,
    this.alertThreshold = 0.8,
    this.rollover = false,
  });

  final String id;
  final String? categoryId;
  /// Optional subcategory inside [categoryId]. Null means whole category (or global if categoryId is null).
  final String? subcategory;
  final double limitAmount;
  final double alertThreshold;
  final bool rollover;

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'subcategory': subcategory,
        'limit_amount': limitAmount,
        'alert_threshold': alertThreshold,
        'rollover': rollover ? 1 : 0,
      };

  static Budget fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as String,
        categoryId: m['category_id'] as String?,
        subcategory: m['subcategory'] as String?,
        limitAmount: (m['limit_amount'] as num).toDouble(),
        alertThreshold: (m['alert_threshold'] as num?)?.toDouble() ?? 0.8,
        rollover: ((m['rollover'] as int?) ?? 0) == 1,
      );
}

class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.title,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.fee = 0,
    this.categoryId,
    this.subcategory,
    this.note = '',
    required this.frequency,
    required this.nextDueDate,
    this.endDate,
    this.isActive = true,
    this.iconName,
    this.monthDays = const [],
  });

  final String id;
  final String title;
  final TxnType type;
  final double amount;
  final String accountId;
  final String? toAccountId;
  final double fee;
  final String? categoryId;
  final String? subcategory;
  final String note;
  final RecurringFrequency frequency;
  final DateTime nextDueDate;
  final DateTime? endDate;
  final bool isActive;
  final String? iconName;
  /// When [frequency] is [RecurringFrequency.customDays], sorted days of month (1..28), e.g. `[10, 20]`.
  final List<int> monthDays;

  String get scheduleLabel {
    if (frequency == RecurringFrequency.customDays && monthDays.isNotEmpty) {
      final sorted = List<int>.from(monthDays)..sort();
      String ord(int d) {
        if (d >= 11 && d <= 13) return '${d}th';
        return switch (d % 10) {
          1 => '${d}st',
          2 => '${d}nd',
          3 => '${d}rd',
          _ => '${d}th',
        };
      }
      return 'Every ${sorted.map(ord).join(', ')}';
    }
    return frequency.label;
  }

  RecurringRule copyWith({
    String? title,
    TxnType? type,
    double? amount,
    String? accountId,
    String? toAccountId,
    bool clearToAccountId = false,
    double? fee,
    String? categoryId,
    bool clearCategoryId = false,
    String? subcategory,
    bool clearSubcategory = false,
    String? note,
    RecurringFrequency? frequency,
    DateTime? nextDueDate,
    DateTime? endDate,
    bool? isActive,
    String? iconName,
    List<int>? monthDays,
  }) {
    return RecurringRule(
      id: id,
      title: title ?? this.title,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      accountId: accountId ?? this.accountId,
      toAccountId: clearToAccountId ? null : (toAccountId ?? this.toAccountId),
      fee: fee ?? this.fee,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      subcategory: clearSubcategory ? null : (subcategory ?? this.subcategory),
      note: note ?? this.note,
      frequency: frequency ?? this.frequency,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
      iconName: iconName ?? this.iconName,
      monthDays: monthDays ?? this.monthDays,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'type': type.name,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'fee': fee,
        'category_id': categoryId,
        'subcategory': subcategory,
        'note': note,
        'frequency': frequency.name,
        'next_due_ms': nextDueDate.millisecondsSinceEpoch,
        'end_date_ms': endDate?.millisecondsSinceEpoch,
        'is_active': isActive ? 1 : 0,
        'icon_name': iconName,
        'month_days': monthDays.join(','),
      };

  static RecurringRule fromMap(Map<String, Object?> m) {
    final rawDays = (m['month_days'] as String?) ?? '';
    final parsedDays = rawDays.isEmpty
        ? <int>[]
        : (rawDays
            .split(',')
            .map((s) => int.tryParse(s.trim()))
            .whereType<int>()
            .map((d) => d.clamp(1, 31))
            .toSet()
            .toList()
          ..sort());
    return RecurringRule(
      id: m['id'] as String,
      title: m['title'] as String,
      type: TxnType.values.firstWhere(
        (t) => t.name == m['type'],
        orElse: () => TxnType.expense,
      ),
      amount: (m['amount'] as num).toDouble(),
      accountId: m['account_id'] as String,
      toAccountId: m['to_account_id'] as String?,
      fee: (m['fee'] as num?)?.toDouble() ?? 0,
      categoryId: m['category_id'] as String?,
      subcategory: m['subcategory'] as String?,
      note: (m['note'] as String?) ?? '',
      frequency: RecurringFrequency.values.firstWhere(
        (f) => f.name == m['frequency'],
        orElse: () => RecurringFrequency.monthly,
      ),
      nextDueDate: DateTime.fromMillisecondsSinceEpoch(m['next_due_ms'] as int),
      endDate: m['end_date_ms'] != null
          ? DateTime.fromMillisecondsSinceEpoch(m['end_date_ms'] as int)
          : null,
      isActive: ((m['is_active'] as int?) ?? 1) == 1,
      iconName: m['icon_name'] as String?,
      monthDays: parsedDays,
    );
  }
}

const Object _bookmarkUnset = Object();

class Bookmark {
  const Bookmark({
    required this.id,
    required this.label,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.subcategory,
    this.note = '',
    this.sortOrder = 0,
  });

  final String id;
  final String label;
  final TxnType type;
  final double amount;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? subcategory;
  final String note;
  final int sortOrder;

  Bookmark copyWith({
    String? id,
    String? label,
    TxnType? type,
    double? amount,
    String? accountId,
    Object? toAccountId = _bookmarkUnset,
    Object? categoryId = _bookmarkUnset,
    Object? subcategory = _bookmarkUnset,
    String? note,
    int? sortOrder,
  }) =>
      Bookmark(
        id: id ?? this.id,
        label: label ?? this.label,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        accountId: accountId ?? this.accountId,
        toAccountId: toAccountId == _bookmarkUnset ? this.toAccountId : toAccountId as String?,
        categoryId: categoryId == _bookmarkUnset ? this.categoryId : categoryId as String?,
        subcategory: subcategory == _bookmarkUnset ? this.subcategory : subcategory as String?,
        note: note ?? this.note,
        sortOrder: sortOrder ?? this.sortOrder,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'label': label,
        'type': type.name,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'category_id': categoryId,
        'subcategory': subcategory,
        'note': note,
        'sort_order': sortOrder,
      };

  static Bookmark fromMap(Map<String, Object?> m) => Bookmark(
        id: m['id'] as String,
        label: m['label'] as String,
        type: TxnType.values.firstWhere(
          (t) => t.name == m['type'],
          orElse: () => TxnType.expense,
        ),
        amount: (m['amount'] as num).toDouble(),
        accountId: m['account_id'] as String,
        toAccountId: m['to_account_id'] as String?,
        categoryId: m['category_id'] as String?,
        subcategory: m['subcategory'] as String?,
        note: (m['note'] as String?) ?? '',
        sortOrder: (m['sort_order'] as int?) ?? 0,
      );
}

class QuickNote {
  const QuickNote({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isPinned = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isPinned;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'created_at_ms': createdAt.millisecondsSinceEpoch,
        'is_pinned': isPinned ? 1 : 0,
      };

  static QuickNote fromMap(Map<String, Object?> m) => QuickNote(
        id: m['id'] as String,
        title: m['title'] as String,
        body: m['body'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at_ms'] as int),
        isPinned: ((m['is_pinned'] as int?) ?? 0) == 1,
      );
}

/// Active undo payload shown in the 30-second countdown bar after a delete.
class PendingUndo {
  PendingUndo({
    required this.token,
    required this.label,
    required this.onUndo,
    required this.expiresAt,
  });

  final int token;
  final String label;
  final Future<void> Function() onUndo;
  final DateTime expiresAt;
}

/// Prebuilt period presets for Search & Transaction filtering.
enum FilterPeriodPreset {
  allTime,
  weekly,
  monthly,
  yearly,
  financialYear,
  custom,
}

extension FilterPeriodPresetMeta on FilterPeriodPreset {
  String get label => switch (this) {
        FilterPeriodPreset.allTime => 'All Time',
        FilterPeriodPreset.weekly => 'This Week',
        FilterPeriodPreset.monthly => 'This Month',
        FilterPeriodPreset.yearly => 'This Year',
        FilterPeriodPreset.financialYear => 'Financial Year',
        FilterPeriodPreset.custom => 'Custom Range',
      };
}

/// Combinable multi-parameter transaction filter shared by Search and Transactions list.
class TxFilter {
  const TxFilter({
    this.query = '',
    this.type,
    this.accountId,
    this.categoryId,
    this.subcategory,
    this.minAmount,
    this.maxAmount,
    this.period = FilterPeriodPreset.allTime,
    this.fyStartYear,
    this.customStart,
    this.customEnd,
    this.starredOnly = false,
    this.tags = const [],
  });

  final String query;
  final TxnType? type;
  final String? accountId;
  final String? categoryId;
  final String? subcategory;
  final double? minAmount;
  final double? maxAmount;
  final FilterPeriodPreset period;
  /// When [period] is [FilterPeriodPreset.financialYear], holds start year (e.g. 2026 for FY 2026–27).
  final int? fyStartYear;
  final DateTime? customStart;
  final DateTime? customEnd;
  final bool starredOnly;
  final List<String> tags;

  bool get isEmpty =>
      query.trim().isEmpty &&
      type == null &&
      accountId == null &&
      categoryId == null &&
      subcategory == null &&
      minAmount == null &&
      maxAmount == null &&
      period == FilterPeriodPreset.allTime &&
      !starredOnly &&
      tags.isEmpty;

  int get activeCount {
    int c = 0;
    if (query.trim().isNotEmpty) c++;
    if (type != null) c++;
    if (accountId != null) c++;
    if (categoryId != null) c++;
    if (subcategory != null) c++;
    if (minAmount != null || maxAmount != null) c++;
    if (period != FilterPeriodPreset.allTime) c++;
    if (starredOnly) c++;
    if (tags.isNotEmpty) c += tags.length;
    return c;
  }

  TxFilter copyWith({
    String? query,
    TxnType? type,
    bool clearType = false,
    String? accountId,
    bool clearAccount = false,
    String? categoryId,
    bool clearCategory = false,
    String? subcategory,
    bool clearSubcategory = false,
    double? minAmount,
    bool clearMin = false,
    double? maxAmount,
    bool clearMax = false,
    FilterPeriodPreset? period,
    int? fyStartYear,
    bool clearFyYear = false,
    DateTime? customStart,
    DateTime? customEnd,
    bool? starredOnly,
    List<String>? tags,
  }) {
    return TxFilter(
      query: query ?? this.query,
      type: clearType ? null : (type ?? this.type),
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      subcategory: clearSubcategory ? null : (subcategory ?? this.subcategory),
      minAmount: clearMin ? null : (minAmount ?? this.minAmount),
      maxAmount: clearMax ? null : (maxAmount ?? this.maxAmount),
      period: period ?? this.period,
      fyStartYear: clearFyYear ? null : (fyStartYear ?? this.fyStartYear),
      customStart: customStart ?? this.customStart,
      customEnd: customEnd ?? this.customEnd,
      starredOnly: starredOnly ?? this.starredOnly,
      tags: tags ?? this.tags,
    );
  }
}
