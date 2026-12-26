import 'dart:io';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';
import '../widgets/bank_card_widget.dart';
import '../widgets/category_icon.dart';

/// Parsed result from a Realbyte Money Manager SQLite backup (`money_android.sqlite`, `user_version = 19`).
class MoneyManagerSqliteData {
  const MoneyManagerSqliteData({
    required this.accounts,
    required this.customAccountGroups,
    required this.accountGroupOrder,
    required this.categories,
    required this.transactions,
    required this.budgets,
    required this.recurringRules,
    required this.bookmarks,
    required this.quickNotes,
    required this.customCurrencies,
    required this.primaryCurrency,
    this.monthStartDay,
    required this.stats,
  });

  final List<Account> accounts;
  final List<CustomAccountGroup> customAccountGroups;
  final List<String> accountGroupOrder;
  final List<Category> categories;
  final List<Txn> transactions;
  final List<Budget> budgets;
  final List<RecurringRule> recurringRules;
  final List<Bookmark> bookmarks;
  final List<QuickNote> quickNotes;
  final List<CustomCurrency> customCurrencies;
  final String primaryCurrency;
  final int? monthStartDay;
  final MoneyManagerSqliteStats stats;
}

class MoneyManagerSqliteStats {
  const MoneyManagerSqliteStats({
    required this.groupsCount,
    required this.accountsCount,
    required this.disabledAccountsCount,
    required this.excludedAccountsCount,
    required this.categoriesCount,
    required this.subcategoriesCount,
    required this.transactionsCount,
    required this.transfersCount,
    required this.feesMergedCount,
    required this.openingAdjustmentsCount,
    required this.budgetsCount,
    required this.recurringCount,
    required this.notesCount,
    required this.tagsCount,
    required this.currenciesCount,
  });

  final int groupsCount;
  final int accountsCount;
  final int disabledAccountsCount;
  final int excludedAccountsCount;
  final int categoriesCount;
  final int subcategoriesCount;
  final int transactionsCount;
  final int transfersCount;
  final int feesMergedCount;
  final int openingAdjustmentsCount;
  final int budgetsCount;
  final int recurringCount;
  final int notesCount;
  final int tagsCount;
  final int currenciesCount;
}

/// Complete Realbyte Money Manager SQLite (`money_android.sqlite`, `user_version = 19`) importer & exporter.
///
/// Key differences vs Excel export:
/// - Preserves exact `ASSETGROUP` custom account type names & sort order.
/// - Preserves exact `ASSETS` disabled flag (`ZDATA='1'`), net-worth exclusion (`ZDATA2='1'`),
///   billing/due days (`CARD_DAY_FIN`/`CARD_DAY_PAY`), and card default bill-payment account (`cardAssetUid`).
/// - Preserves exact starting balance adjustments (`INOUTCOME.DO_TYPE = '7'` / `'8'`, `ctgUid = '-4'`)
///   on `Account.openingBalance` & `Account.balance` without polluting monthly Income/Expense stats.
/// - Pairs transfers cleanly via `txUidTrans` (`DO_TYPE='3'` <-> `'4'`) and folds linked fee rows via `txUidFee`.
/// - Imports `ZCATEGORY` hierarchy, `CURRENCY` rates, `BUDGET` (+ subcategory budgets), `REPEATTRANSACTION`,
///   `MEMO` notes, `TAG`/`TX_TAG`, and `ZETC` (`start_day`).
class MoneyManagerSqliteService {
  MoneyManagerSqliteService._();

  static const int schemaVersion = 19;

  static int _asInt(Object? v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is num) return v.round();
    final s = v.toString().trim();
    if (s.isEmpty) return fallback;
    return int.tryParse(s) ?? double.tryParse(s)?.round() ?? fallback;
  }

  static double _asDouble(Object? v, [double fallback = 0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    final s = v.toString().trim();
    if (s.isEmpty) return fallback;
    return double.tryParse(s) ?? fallback;
  }

  static String _asStr(Object? v) => (v ?? '').toString();

  static bool _isDeleted(Object? v) => _asInt(v, 0) == 1;

  static DateTime _parseMmDate(Object? zdate, Object? wdate) {
    final ms = _asInt(zdate, 0);
    if (ms > 1000000000) {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final ws = _asStr(wdate).trim();
    if (ws.isNotEmpty) {
      final parsed = DateTime.tryParse(ws);
      if (parsed != null) return parsed;
    }
    return DateTime.now();
  }

  /// Derives a short stable currency code (e.g. `PTS`, `USD`) from a Money Manager `CURRENCY` row.
  static String _deriveCurrencyCode(Map<String, Object?> row) {
    final iso = _asStr(row['ISO']).trim().toUpperCase();
    if (iso.isNotEmpty) return iso;
    final sym = _asStr(row['SYMBOL']).trim().toUpperCase();
    if (sym.length >= 2 && sym.length <= 5 && RegExp(r'^[A-Z0-9]+$').hasMatch(sym)) {
      return sym;
    }
    final name = _asStr(row['NAME']).trim().toUpperCase();
    if (name.contains('POINT')) return 'PTS';
    final letters = name.replaceAll(RegExp(r'[^A-Z]'), '');
    if (letters.length >= 3) return letters.substring(0, 3);
    if (letters.isNotEmpty) return letters;
    return 'FX';
  }

  /// Maps a Money Manager `ASSETGROUP` row to Ledgr built-in `AccountGroup` or a `CustomAccountGroup`.
  static ({AccountGroup? builtIn, String iconName, bool isLiability}) _classifyGroup(
    int mmType,
    String name,
  ) {
    final lower = name.trim().toLowerCase();
    switch (mmType) {
      case 2:
        return (builtIn: AccountGroup.creditCard, iconName: 'credit_card', isLiability: true);
      case 11:
        return (builtIn: AccountGroup.cash, iconName: 'payments', isLiability: false);
      case 1:
        return (builtIn: AccountGroup.bank, iconName: 'account_balance', isLiability: false);
      case 6:
        return (builtIn: AccountGroup.wallet, iconName: 'wallet', isLiability: false);
      case 8:
        return (builtIn: AccountGroup.investment, iconName: 'trending_up', isLiability: false);
      case 5:
        return (builtIn: AccountGroup.loan, iconName: 'request_quote', isLiability: true);
      case 7:
        return (builtIn: AccountGroup.other, iconName: 'more_horiz', isLiability: false);
      case 3:
        return (builtIn: null, iconName: 'credit_card', isLiability: false);
      case 4:
        return (builtIn: null, iconName: 'loyalty', isLiability: false);
      case 9:
        return (builtIn: null, iconName: 'handshake', isLiability: false);
      case 10:
        return (builtIn: null, iconName: 'health_and_safety', isLiability: false);
      default:
        if (lower.contains('loan') || lower.contains('debt')) {
          return (builtIn: null, iconName: 'request_quote', isLiability: true);
        }
        return (builtIn: null, iconName: 'wallet', isLiability: false);
    }
  }

  static int _mmGroupTypeForLedgr(String groupKey, CustomAccountGroup? custom) {
    if (custom != null) {
      final lower = custom.name.trim().toLowerCase();
      if (lower.contains('debit')) return 3;
      if (lower.contains('reward') || lower.contains('point')) return 4;
      if (lower.contains('udhaar') || lower.contains('lend') || lower.contains('friend')) return 9;
      if (lower.contains('insur')) return 10;
      if (custom.isLiability) return 5;
      return 7;
    }
    return switch (groupKey) {
      'creditCard' => 2,
      'cash' => 11,
      'bank' => 1,
      'wallet' => 6,
      'investment' => 8,
      'loan' => 5,
      _ => 7,
    };
  }

  static RecurringFrequency _freqFromMm(int repeatType) {
    return switch (repeatType) {
      5 => RecurringFrequency.daily,
      6 => RecurringFrequency.weekly,
      8 => RecurringFrequency.yearly,
      _ => RecurringFrequency.monthly, // 1 = monthly default
    };
  }

  static int _mmFreqFromLedgr(RecurringFrequency f) {
    return switch (f) {
      RecurringFrequency.daily => 5,
      RecurringFrequency.weekly => 6,
      RecurringFrequency.yearly => 8,
      _ => 1,
    };
  }

  /// Opens a Money Manager SQLite file at [filePath] read-only and parses all tables into [MoneyManagerSqliteData].
  static Future<MoneyManagerSqliteData> importFromFilePath(String filePath) async {
    final db = await openDatabase(filePath, readOnly: true);
    try {
      return await parseDatabase(db);
    } finally {
      await db.close();
    }
  }

  /// Validates and reads all supported Realbyte Money Manager tables from an open [Database].
  static Future<MoneyManagerSqliteData> parseDatabase(Database db) async {
    final tableRows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
    final tableNames = tableRows.map((r) => _asStr(r['name'])).toSet();
    const required = ['ASSETGROUP', 'ASSETS', 'INOUTCOME', 'ZCATEGORY'];
    for (final t in required) {
      if (!tableNames.contains(t)) {
        throw FormatException(
          'This SQLite file is missing Money Manager table "$t". '
          'If this is a Ledgr backup, use "Import Full Backup (.db)".',
        );
      }
    }

    Future<List<Map<String, Object?>>> safeQuery(String table) async {
      if (!tableNames.contains(table)) return const [];
      return db.query(table);
    }

    final raw = <String, List<Map<String, Object?>>>{
      'CURRENCY': await safeQuery('CURRENCY'),
      'ASSETGROUP': await safeQuery('ASSETGROUP'),
      'ASSETS': await safeQuery('ASSETS'),
      'ZCATEGORY': await safeQuery('ZCATEGORY'),
      'INOUTCOME': await safeQuery('INOUTCOME'),
      'BUDGET': await safeQuery('BUDGET'),
      'BUDGET_AMOUNT': await safeQuery('BUDGET_AMOUNT'),
      'REPEATTRANSACTION': await safeQuery('REPEATTRANSACTION'),
      'MEMO': await safeQuery('MEMO'),
      'TAG': await safeQuery('TAG'),
      'TX_TAG': await safeQuery('TX_TAG'),
      'ZETC': await safeQuery('ZETC'),
      'FAVTRANSACTION': await safeQuery('FAVTRANSACTION'),
    };
    return parseMoneyManagerTables(raw);
  }

  /// Pure-Dart parser over raw Money Manager table rows (fully unit-testable without native plugins).
  static MoneyManagerSqliteData parseMoneyManagerTables(
    Map<String, List<Map<String, Object?>>> tables,
  ) {
    // 1. CURRENCY
    String primaryCurrency = 'INR';
    String mainCurrencyUid = 'INR_INR';
    final currencyByUid = <String, ({String code, String symbol, String name, double rate, bool isMain})>{};
    final customCurrencies = <CustomCurrency>[];
    final seenCodes = <String>{};

    for (final r in tables['CURRENCY'] ?? const []) {
      if (_isDeleted(r['IS_DEL'])) continue;
      final uid = _asStr(r['uid']);
      if (uid.isEmpty) continue;
      final isMain = _asInt(r['IS_MAIN_CURRENCY']) == 1;
      final code = _deriveCurrencyCode(r);
      final symbol = _asStr(r['SYMBOL']).trim().isEmpty ? code : _asStr(r['SYMBOL']).trim();
      final name = _asStr(r['NAME']).trim().isEmpty ? code : _asStr(r['NAME']).trim();
      final rate = _asDouble(r['RATE'], 1.0);
      currencyByUid[uid] = (code: code, symbol: symbol, name: name, rate: rate, isMain: isMain);
      if (isMain) {
        primaryCurrency = code;
        mainCurrencyUid = uid;
        seenCodes.add(code);
      }
    }
    for (final entry in currencyByUid.entries) {
      if (entry.value.isMain) continue;
      var code = entry.value.code;
      if (seenCodes.contains(code)) code = '${code}2';
      seenCodes.add(code);
      customCurrencies.add(CustomCurrency(
        code: code,
        symbol: entry.value.symbol,
        name: entry.value.name,
        rateToPrimary: entry.value.rate > 0 ? entry.value.rate : 1.0,
      ));
    }

    // 2. ZETC (month start day)
    int? monthStartDay;
    for (final r in tables['ZETC'] ?? const []) {
      if (_isDeleted(r['isDel'])) continue;
      if (_asStr(r['dataTypeKey']) == 'start_day') {
        final d = _asInt(r['ZDATA'], 1);
        if (d >= 1 && d <= 28) monthStartDay = d;
      }
    }

    // 3. ASSETGROUP (preserves exact custom account types & order)
    final groupRows = (tables['ASSETGROUP'] ?? const [])
        .where((r) => !_isDeleted(r['IS_DEL']))
        .toList()
      ..sort((a, b) => _asInt(a['ORDERSEQ']).compareTo(_asInt(b['ORDERSEQ'])));

    final customGroups = <CustomAccountGroup>[];
    final groupOrder = <String>[];
    final groupInfoByUid = <String, ({AccountGroup group, String? customGroupKey, String iconName, bool isLiability})>{};

    for (final r in groupRows) {
      final uid = _asStr(r['uid']);
      if (uid.isEmpty) continue;
      final name = _asStr(r['ACC_GROUP_NAME']).trim();
      final mmType = _asInt(r['TYPE'], 7);
      final cls = _classifyGroup(mmType, name);
      if (cls.builtIn != null) {
        groupInfoByUid[uid] = (
          group: cls.builtIn!,
          customGroupKey: null,
          iconName: cls.iconName,
          isLiability: cls.isLiability,
        );
        if (!groupOrder.contains(cls.builtIn!.name)) groupOrder.add(cls.builtIn!.name);
      } else {
        final cg = CustomAccountGroup(
          id: 'mmg_$uid',
          name: name.isEmpty ? 'Other' : name,
          iconName: cls.iconName,
          isLiability: cls.isLiability,
        );
        customGroups.add(cg);
        groupInfoByUid[uid] = (
          group: AccountGroup.other,
          customGroupKey: cg.storageKey,
          iconName: cls.iconName,
          isLiability: cls.isLiability,
        );
        if (!groupOrder.contains(cg.storageKey)) groupOrder.add(cg.storageKey);
      }
    }

    // Pre-scan INOUTCOME for active rows, tx counts per asset, balances, opening adjustments & fees
    final txRows = (tables['INOUTCOME'] ?? const [])
        .where((r) => !_isDeleted(r['IS_DEL']))
        .toList();
    final txCountByAsset = <String, int>{};
    for (final r in txRows) {
      final a = _asStr(r['assetUid']);
      final b = _asStr(r['toAssetUid']);
      if (a.isNotEmpty) txCountByAsset[a] = (txCountByAsset[a] ?? 0) + 1;
      if (b.isNotEmpty) txCountByAsset[b] = (txCountByAsset[b] ?? 0) + 1;
    }

    // 4. ASSETS
    final assetRows = (tables['ASSETS'] ?? const []).toList()
      ..sort((a, b) => _asInt(a['ORDERSEQ']).compareTo(_asInt(b['ORDERSEQ'])));

    final accountIds = <String>{};
    final isLiabByAccountId = <String, bool>{};
    final accountsDraft = <Account>[];
    int colorCursor = 0;

    for (final r in assetRows) {
      final uid = _asStr(r['uid']);
      if (uid.isEmpty) continue;
      final zdata = _asStr(r['ZDATA']).trim();
      final isDisabled = zdata == '1';
      final txCount = txCountByAsset[uid] ?? 0;

      // Skip empty system placeholder parent rows (uid '1' Accounts, '2' Card) if unused.
      if (isDisabled && txCount == 0 && (uid == '1' || uid == '2' || uid == '11')) {
        continue;
      }

      final name = _asStr(r['NIC_NAME']).trim();
      if (name.isEmpty) continue;

      final gUid = _asStr(r['groupUid']);
      final gInfo = groupInfoByUid[gUid] ??
          (group: AccountGroup.other, customGroupKey: null, iconName: 'wallet', isLiability: false);
      final includeInTotal = _asStr(r['ZDATA2']).trim() != '1';
      final billDayRaw = _asInt(r['CARD_DAY_FIN'], 0);
      final payDayRaw = _asInt(r['CARD_DAY_PAY'], 0);
      final cardPayUid = _asStr(r['cardAssetUid']).trim();
      final currUid = _asStr(r['currencyUid']).trim();
      final currCode = currencyByUid[currUid]?.code ?? primaryCurrency;
      final isCard = gInfo.group == AccountGroup.creditCard && gInfo.customGroupKey == null;

      accountIds.add(uid);
      isLiabByAccountId[uid] = gInfo.isLiability;

      accountsDraft.add(Account(
        id: uid,
        name: name,
        group: gInfo.group,
        customGroupKey: gInfo.customGroupKey,
        balance: 0,
        colorValue: kAccentColors[colorCursor % kAccentColors.length],
        iconName: gInfo.iconName,
        currency: currCode,
        billingDay: isCard && billDayRaw >= 1 && billDayRaw <= 31 ? billDayRaw : null,
        paymentDueDay: isCard && payDayRaw >= 1 && payDayRaw <= 31 ? payDayRaw : null,
        includeInTotal: includeInTotal,
        isDisabled: isDisabled,
        defaultPayAccountId: (isCard && cardPayUid.isNotEmpty) ? cardPayUid : null,
        sortOrder: accountsDraft.length,
        skinIndex: colorCursor % kCardSkins.length,
      ));
      colorCursor++;
    }

    // 5. ZCATEGORY (roots + subcategories preserving exact order & names)
    final catRows = (tables['ZCATEGORY'] ?? const [])
        .where((r) => !_isDeleted(r['C_IS_DEL']))
        .toList()
      ..sort((a, b) => _asInt(a['ORDERSEQ']).compareTo(_asInt(b['ORDERSEQ'])));

    final rootCats = <String, Category>{};
    final catMetaByUid = <String, ({String name, String pUid, TxnType type})>{};
    final catIdBySubUid = <String, ({String parentId, String subName})>{};
    int catColorIdx = 0;

    for (final r in catRows) {
      final uid = _asStr(r['uid']);
      if (uid.isEmpty) continue;
      final name = _asStr(r['NAME']).trim();
      if (name.isEmpty) continue;
      final type = _asInt(r['TYPE'], 1) == 0 ? TxnType.income : TxnType.expense;
      final pUid = _asStr(r['pUid']).trim();
      catMetaByUid[uid] = (name: name, pUid: pUid, type: type);

      final isRoot = pUid.isEmpty || pUid == '0';
      if (isRoot) {
        rootCats[uid] = Category(
          id: uid,
          name: name,
          type: type,
          iconName: type == TxnType.income ? 'monetization_on' : 'label',
          colorValue: kAccentColors[catColorIdx % kAccentColors.length],
          sortOrder: rootCats.length,
        );
        catColorIdx++;
      }
    }

    final subsByParent = <String, List<String>>{};
    int subCount = 0;
    for (final r in catRows) {
      final uid = _asStr(r['uid']);
      final name = _asStr(r['NAME']).trim();
      final pUid = _asStr(r['pUid']).trim();
      if (uid.isEmpty || name.isEmpty || pUid.isEmpty || pUid == '0') continue;
      if (!rootCats.containsKey(pUid)) continue;
      final list = subsByParent.putIfAbsent(pUid, () => []);
      if (!list.contains(name)) {
        list.add(name);
        subCount++;
      }
      catIdBySubUid[uid] = (parentId: pUid, subName: name);
    }

    final categories = rootCats.values.map((c) {
      final subs = subsByParent[c.id];
      return subs != null ? c.copyWith(subcategories: subs) : c;
    }).toList();

    // 6. TAG & TX_TAG
    final tagNamesByUid = <String, String>{};
    for (final r in tables['TAG'] ?? const []) {
      if (_isDeleted(r['isDel'])) continue;
      final uid = _asStr(r['uid']);
      final name = _asStr(r['name']).trim();
      if (uid.isNotEmpty && name.isNotEmpty) tagNamesByUid[uid] = name;
    }
    final tagsByTxUid = <String, List<String>>{};
    for (final r in tables['TX_TAG'] ?? const []) {
      if (_isDeleted(r['isDel'])) continue;
      final txUid = _asStr(r['txUid']);
      final tagName = tagNamesByUid[_asStr(r['tagUid'])];
      if (txUid.isNotEmpty && tagName != null) {
        tagsByTxUid.putIfAbsent(txUid, () => []).add(tagName);
      }
    }

    // 7. INOUTCOME — compute exact MM net balances, opening balance adjustments, fee folding & transfer pairing
    final mmNetByAsset = <String, double>{};
    final mmOpeningByAsset = <String, double>{};
    final feeByTxUidFee = <String, double>{};
    final transferOutByGroup = <String, Map<String, Object?>>{};
    final feeRowUidsToSkip = <String>{};
    int openingAdjCount = 0;

    for (final r in txRows) {
      final dt = _asStr(r['DO_TYPE']).trim();
      final assetUid = _asStr(r['assetUid']);
      final zMoney = _asDouble(r['ZMONEY']);
      final txUidTrans = _asStr(r['txUidTrans']).trim();

      if (assetUid.isNotEmpty) {
        if (dt == '0' || dt == '4' || dt == '7') {
          mmNetByAsset[assetUid] = (mmNetByAsset[assetUid] ?? 0) + zMoney;
        } else if (dt == '1' || dt == '3' || dt == '8') {
          mmNetByAsset[assetUid] = (mmNetByAsset[assetUid] ?? 0) - zMoney;
        }
      }

      if (dt == '7') {
        if (assetUid.isNotEmpty) {
          mmOpeningByAsset[assetUid] = (mmOpeningByAsset[assetUid] ?? 0) + zMoney;
        }
        openingAdjCount++;
      } else if (dt == '8') {
        if (assetUid.isNotEmpty) {
          mmOpeningByAsset[assetUid] = (mmOpeningByAsset[assetUid] ?? 0) - zMoney;
        }
        openingAdjCount++;
      } else if (dt == '3' && txUidTrans.isNotEmpty) {
        transferOutByGroup[txUidTrans] = r;
      }
    }

    // Fold fee rows linked via txUidFee onto their transfer (prevents double-counting!)
    final transferFeeKeys = <String>{};
    for (final r in transferOutByGroup.values) {
      final fk = _asStr(r['txUidFee']).trim();
      if (fk.isNotEmpty) transferFeeKeys.add(fk);
    }
    int feesMerged = 0;
    for (final r in txRows) {
      if (_asStr(r['DO_TYPE']).trim() != '1') continue;
      final fk = _asStr(r['txUidFee']).trim();
      if (fk.isNotEmpty && transferFeeKeys.contains(fk)) {
        feeByTxUidFee[fk] = (feeByTxUidFee[fk] ?? 0) + _asDouble(r['ZMONEY']);
        feeRowUidsToSkip.add(_asStr(r['uid']));
        feesMerged++;
      }
    }

    final transactions = <Txn>[];
    int transfersCount = 0;

    for (final r in txRows) {
      final uid = _asStr(r['uid']);
      if (uid.isEmpty || feeRowUidsToSkip.contains(uid)) continue;
      final dt = _asStr(r['DO_TYPE']).trim();
      // DO_TYPE 4 is paired half of DO_TYPE 3; DO_TYPE 7/8 are account opening balance adjustments.
      if (dt == '4' || dt == '7' || dt == '8') continue;

      final assetUid = _asStr(r['assetUid']);
      if (!accountIds.contains(assetUid)) continue;

      final date = _parseMmDate(r['ZDATE'], r['WDATE']);
      final zMoney = _asDouble(r['ZMONEY']);
      final currUid = _asStr(r['currencyUid']).trim();
      final isForeign = currUid.isNotEmpty && currUid != mainCurrencyUid && currencyByUid.containsKey(currUid);
      final origAmtRaw = _asDouble(r['AMOUNT_ACCOUNT'], _asDouble(r['IN_ZMONEY'], zMoney));
      final tag = (tagsByTxUid[uid] ?? const []).join(', ');
      final note = _asStr(r['ZCONTENT']).trim();
      final desc = _asStr(r['ZDATA']).trim();
      final utime = _asInt(r['UTIME'], 0);
      final createdAt = utime > 1000000000 ? DateTime.fromMillisecondsSinceEpoch(utime) : date;

      if (dt == '3') {
        final toAssetUid = _asStr(r['toAssetUid']);
        if (toAssetUid.isEmpty || !accountIds.contains(toAssetUid) || toAssetUid == assetUid) {
          continue;
        }
        final fk = _asStr(r['txUidFee']).trim();
        final fee = fk.isNotEmpty ? (feeByTxUidFee[fk] ?? 0.0) : 0.0;
        transactions.add(Txn(
          id: uid,
          type: TxnType.transfer,
          amount: zMoney,
          currency: isForeign ? currencyByUid[currUid]!.code : null,
          originalAmount: isForeign ? origAmtRaw : null,
          accountId: assetUid,
          toAccountId: toAssetUid,
          fee: fee,
          date: date,
          note: note,
          description: desc,
          tag: tag,
          createdAt: createdAt,
        ));
        transfersCount++;
      } else if (dt == '0' || dt == '1') {
        final type = dt == '0' ? TxnType.income : TxnType.expense;
        final ctgUid = _asStr(r['ctgUid']).trim();
        String? catId;
        String? subcat;
        if (rootCats.containsKey(ctgUid)) {
          catId = ctgUid;
        } else if (catIdBySubUid.containsKey(ctgUid)) {
          final pair = catIdBySubUid[ctgUid]!;
          catId = pair.parentId;
          subcat = pair.subName;
        }
        transactions.add(Txn(
          id: uid,
          type: type,
          amount: zMoney,
          currency: isForeign ? currencyByUid[currUid]!.code : null,
          originalAmount: isForeign ? origAmtRaw : null,
          accountId: assetUid,
          categoryId: catId,
          subcategory: subcat,
          date: date,
          note: note,
          description: desc,
          tag: tag,
          createdAt: createdAt,
        ));
      }
    }

    // Apply exact balances & starting balance adjustments to accounts (negating for liabilities!)
    final accounts = accountsDraft.map((a) {
      final isLiab = isLiabByAccountId[a.id] ?? false;
      final mmNet = mmNetByAsset[a.id] ?? 0.0;
      final mmOpen = mmOpeningByAsset[a.id] ?? 0.0;
      final validPay = (a.defaultPayAccountId != null && accountIds.contains(a.defaultPayAccountId))
          ? a.defaultPayAccountId
          : null;
      return a.copyWith(
        balance: isLiab ? -mmNet : mmNet,
        openingBalance: isLiab ? -mmOpen : mmOpen,
        defaultPayAccountId: validPay,
        clearDefaultPayAccountId: validPay == null,
      );
    }).toList();

    // 8. BUDGET + BUDGET_AMOUNT
    final amtByBudgetUid = <String, double>{};
    for (final ba in tables['BUDGET_AMOUNT'] ?? const []) {
      if (_isDeleted(ba['IS_DEL'])) continue;
      final bUid = _asStr(ba['budgetUid']);
      if (bUid.isNotEmpty) amtByBudgetUid[bUid] = _asDouble(ba['AMOUNT']);
    }
    final budgets = <Budget>[];
    for (final b in tables['BUDGET'] ?? const []) {
      if (_isDeleted(b['IS_DEL'])) continue;
      final uid = _asStr(b['uid']);
      final limit = amtByBudgetUid[uid] ?? 0;
      if (uid.isEmpty || limit <= 0) continue;
      final isTotal = _asInt(b['IS_TOTAL']) == 1;
      final targetUid = _asStr(b['targetUid']).trim();
      String? catId;
      String? subcat;
      if (!isTotal && targetUid.isNotEmpty) {
        if (rootCats.containsKey(targetUid)) {
          catId = targetUid;
        } else if (catIdBySubUid.containsKey(targetUid)) {
          final pair = catIdBySubUid[targetUid]!;
          catId = pair.parentId;
          subcat = pair.subName;
        } else {
          continue;
        }
      }
      budgets.add(Budget(
        id: uid,
        categoryId: isTotal ? null : catId,
        subcategory: isTotal ? null : subcat,
        limitAmount: limit,
        alertThreshold: 0.8,
      ));
    }

    // 9. REPEATTRANSACTION (including Transfers!)
    final recurringRules = <RecurringRule>[];
    for (final r in tables['REPEATTRANSACTION'] ?? const []) {
      if (_isDeleted(r['IS_DEL'])) continue;
      final uid = _asStr(r['uid']);
      final assetUid = _asStr(r['assetUid']);
      if (uid.isEmpty || !accountIds.contains(assetUid)) continue;
      final dt = _asInt(r['DO_TYPE'], 1);
      final type = switch (dt) {
        0 => TxnType.income,
        3 => TxnType.transfer,
        _ => TxnType.expense,
      };
      final toAssetUid = _asStr(r['toAssetUid']).trim();
      if (type == TxnType.transfer && (toAssetUid.isEmpty || !accountIds.contains(toAssetUid))) {
        continue;
      }
      final ctgUid = _asStr(r['ctgUid']).trim();
      String? catId;
      String? subcat;
      if (type != TxnType.transfer && ctgUid.isNotEmpty) {
        if (rootCats.containsKey(ctgUid)) {
          catId = ctgUid;
        } else if (catIdBySubUid.containsKey(ctgUid)) {
          catId = catIdBySubUid[ctgUid]!.parentId;
          subcat = catIdBySubUid[ctgUid]!.subName;
        }
      }
      final payee = _asStr(r['PAYEE']).trim();
      final memo = _asStr(r['MEMO']).trim();
      final nextMs = _asInt(r['NEXT_DATE'], 0);
      final endMs = _asInt(r['END_DATE'], 0);
      recurringRules.add(RecurringRule(
        id: uid,
        title: payee.isNotEmpty ? payee : (memo.isNotEmpty ? memo : (subcat ?? 'Recurring')),
        type: type,
        amount: _asDouble(r['AMOUNT_SUB']),
        accountId: assetUid,
        toAccountId: type == TxnType.transfer ? toAssetUid : null,
        categoryId: catId,
        subcategory: subcat,
        note: memo,
        frequency: _freqFromMm(_asInt(r['REPEAT_TYPE'], 1)),
        nextDueDate: nextMs > 1000000000 ? DateTime.fromMillisecondsSinceEpoch(nextMs) : DateTime.now(),
        endDate: endMs > 1000000000 ? DateTime.fromMillisecondsSinceEpoch(endMs) : null,
        isActive: true,
      ));
    }

    // 10. FAVTRANSACTION (Bookmarks)
    final bookmarks = <Bookmark>[];
    for (final r in tables['FAVTRANSACTION'] ?? const []) {
      if (_isDeleted(r['IS_DEL'])) continue;
      final uid = _asStr(r['uid']);
      final assetUid = _asStr(r['assetUid']);
      if (uid.isEmpty || !accountIds.contains(assetUid)) continue;
      final dt = _asInt(r['DO_TYPE'], 1);
      final type = switch (dt) {
        0 => TxnType.income,
        3 => TxnType.transfer,
        _ => TxnType.expense,
      };
      final ctgUid = _asStr(r['ctgUid']).trim();
      String? catId;
      String? subcat;
      if (type != TxnType.transfer && ctgUid.isNotEmpty) {
        if (rootCats.containsKey(ctgUid)) {
          catId = ctgUid;
        } else if (catIdBySubUid.containsKey(ctgUid)) {
          catId = catIdBySubUid[ctgUid]!.parentId;
          subcat = catIdBySubUid[ctgUid]!.subName;
        }
      }
      final payee = _asStr(r['PAYEE']).trim();
      final memo = _asStr(r['MEMO']).trim();
      bookmarks.add(Bookmark(
        id: uid,
        label: payee.isNotEmpty ? payee : (memo.isNotEmpty ? memo : 'Template'),
        type: type,
        amount: _asDouble(r['AMOUNT_SUB']),
        accountId: assetUid,
        toAccountId: type == TxnType.transfer ? _asStr(r['toAssetUid']).trim() : null,
        categoryId: catId,
        subcategory: subcat,
        note: memo,
      ));
    }

    // 11. MEMO (daily notes)
    final quickNotes = <QuickNote>[];
    for (final r in tables['MEMO'] ?? const []) {
      if (_isDeleted(r['isDel'])) continue;
      final uid = _asStr(r['uid']);
      if (uid.isEmpty) continue;
      final title = _asStr(r['title']).trim();
      final body = _asStr(r['content']).trim();
      if (title.isEmpty && body.isEmpty) continue;
      final createdAt = _parseMmDate(r['memoTime'], r['memoDate']);
      quickNotes.add(QuickNote(
        id: uid,
        title: title.isEmpty ? 'Note' : title,
        body: body,
        createdAt: createdAt,
        isPinned: _asInt(r['pinned']) == 1,
      ));
    }

    return MoneyManagerSqliteData(
      accounts: accounts,
      customAccountGroups: customGroups,
      accountGroupOrder: groupOrder,
      categories: categories,
      transactions: transactions,
      budgets: budgets,
      recurringRules: recurringRules,
      bookmarks: bookmarks,
      quickNotes: quickNotes,
      customCurrencies: customCurrencies,
      primaryCurrency: primaryCurrency,
      monthStartDay: monthStartDay,
      stats: MoneyManagerSqliteStats(
        groupsCount: groupOrder.length,
        accountsCount: accounts.length,
        disabledAccountsCount: accounts.where((a) => a.isDisabled).length,
        excludedAccountsCount: accounts.where((a) => !a.includeInTotal).length,
        categoriesCount: categories.length,
        subcategoriesCount: subCount,
        transactionsCount: transactions.length,
        transfersCount: transfersCount,
        feesMergedCount: feesMerged,
        openingAdjustmentsCount: openingAdjCount,
        budgetsCount: budgets.length,
        recurringCount: recurringRules.length,
        notesCount: quickNotes.length,
        tagsCount: tagNamesByUid.length,
        currenciesCount: customCurrencies.length,
      ),
    );
  }

  /// Writes a complete Realbyte Money Manager SQLite database (`user_version = 19`) to [outputPath].
  static Future<void> exportToFilePath({
    required String outputPath,
    required List<Account> accounts,
    required List<CustomAccountGroup> customAccountGroups,
    required List<String> accountGroupOrder,
    required List<Category> categories,
    required List<Txn> transactions,
    required List<Budget> budgets,
    required List<RecurringRule> recurringRules,
    required List<Bookmark> bookmarks,
    required List<QuickNote> quickNotes,
    required List<CustomCurrency> customCurrencies,
    required String primaryCurrency,
    int monthStartDay = 1,
  }) async {
    final outFile = File(outputPath);
    if (!await outFile.parent.exists()) {
      await outFile.parent.create(recursive: true);
    }
    try {
      await deleteDatabase(outputPath);
    } catch (_) {
      if (await outFile.exists()) await outFile.delete();
    }

    final db = await openDatabase(
      outputPath,
      version: schemaVersion,
      onCreate: (db, _) async {
        await _createMoneyManagerSchema(db);
      },
    );

    try {
      await db.transaction((txn) async {
        // Android's SQLiteDatabase pre-creates `android_metadata` automatically before onCreate.
        await txn.delete('android_metadata');
        await txn.insert('android_metadata', {'locale': 'en_IN'});

        // 1. CURRENCY (deduplicate against primaryCurrency and repeated custom codes)
        final mainUid = '${primaryCurrency}_$primaryCurrency';
        final currUidByCode = <String, String>{primaryCurrency: mainUid};
        final seenCurrUids = <String>{mainUid};
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        await txn.insert('CURRENCY', {
          'uid': mainUid,
          'NAME': primaryCurrency,
          'ISO': primaryCurrency,
          'MAIN_ISO': primaryCurrency,
          'IS_DEL': 0,
          'ORDER_SEQ': 0,
          'RATE': 1.0,
          'SYMBOL': kDefaultCurrencies
                  .where((c) => c.code == primaryCurrency)
                  .firstOrNull
                  ?.symbol ??
              primaryCurrency,
          'INSERT_TYPE': 'D',
          'SYMBOL_POSITION': 'P',
          'IS_MAIN_CURRENCY': 1,
          'IS_SHOW': 1,
          'MODIFY_DATE': nowMs,
          'DECIMAL_POINT': 2,
        });
        for (var i = 0; i < customCurrencies.length; i++) {
          final cc = customCurrencies[i];
          if (currUidByCode.containsKey(cc.code)) continue;
          final uid = 'curr_${cc.code}';
          if (!seenCurrUids.add(uid)) continue;
          currUidByCode[cc.code] = uid;
          await txn.insert('CURRENCY', {
            'uid': uid,
            'NAME': cc.name,
            'ISO': cc.code,
            'MAIN_ISO': primaryCurrency,
            'IS_DEL': 0,
            'ORDER_SEQ': i + 1,
            'RATE': cc.rateToPrimary,
            'SYMBOL': cc.symbol,
            'INSERT_TYPE': 'U',
            'SYMBOL_POSITION': 'S',
            'IS_MAIN_CURRENCY': 0,
            'IS_SHOW': 1,
            'MODIFY_DATE': nowMs,
            'DECIMAL_POINT': 2,
          });
        }

        // 2. ASSETGROUP (guarantee unique uid even when both 'savings' & 'other' exist!)
        final customByKey = {for (final g in customAccountGroups) g.storageKey: g};
        final groupUidByKey = <String, String>{};
        final usedGroupUids = <String>{};
        final seenGroupKeys = <String>[
          ...accountGroupOrder,
          ...accounts.map((a) => a.groupKey),
        ];
        final orderedKeys = <String>[];
        for (final k in seenGroupKeys) {
          if (!orderedKeys.contains(k)) orderedKeys.add(k);
        }

        for (var i = 0; i < orderedKeys.length; i++) {
          final key = orderedKeys[i];
          final custom = customByKey[key];
          final mmType = _mmGroupTypeForLedgr(key, custom);
          var uid = custom != null ? custom.id : (key == 'savings' ? '12' : mmType.toString());
          if (!usedGroupUids.add(uid)) {
            uid = 'grp_${key}_$i';
            usedGroupUids.add(uid);
          }
          final label = custom?.name ??
              switch (key) {
                'creditCard' => 'Card',
                'cash' => 'Cash',
                'bank' => 'Accounts',
                'wallet' => 'Wallets',
                'savings' => 'Savings',
                'investment' => 'Investments',
                'loan' => 'Loan',
                _ => 'Others',
              };
          groupUidByKey[key] = uid;
          await txn.insert('ASSETGROUP', {
            'uid': uid,
            'IS_DEL': 0,
            'USETIME': nowMs,
            'ACC_GROUP_NAME': label,
            'TYPE': mmType,
            'ORDERSEQ': i,
          });
        }

        // 3. ASSETS
        final isLiabById = <String, bool>{};
        final seenAccUids = <String>{};
        for (var i = 0; i < accounts.length; i++) {
          final a = accounts[i];
          if (!seenAccUids.add(a.id)) continue;
          final custom = a.customGroupKey != null ? customByKey[a.customGroupKey!] : null;
          isLiabById[a.id] = custom?.isLiability ?? a.group.isLiability;
          await txn.insert('ASSETS', {
            'uid': a.id,
            'groupUid': groupUidByKey[a.groupKey] ?? groupUidByKey.values.firstOrNull ?? '7',
            'NIC_NAME': a.name,
            'CARD_DAY_FIN': (a.billingDay ?? 1).toString(),
            'CARD_DAY_PAY': (a.paymentDueDay ?? 1).toString(),
            'ORDERSEQ': i,
            'ZDATA': a.isDisabled ? '1' : '0',
            'ZDATA1': a.note ?? '',
            'ZDATA2': a.includeInTotal ? '0' : '1',
            'IS_TRANS_EXPENSE': 0,
            'IS_CARD_AUTO_PAY': 0,
            'A_UTIME': nowMs,
            'currencyUid': currUidByCode[a.currency] ?? mainUid,
            'cardAssetUid': a.defaultPayAccountId ?? '',
          });
        }

        // 4. ZCATEGORY (roots + deduplicated subcategories)
        final subUidMap = <String, String>{};
        final seenCatUids = <String>{};
        for (var i = 0; i < categories.length; i++) {
          final c = categories[i];
          if (!seenCatUids.add(c.id)) continue;
          await txn.insert('ZCATEGORY', {
            'uid': c.id,
            'NAME': c.name,
            'ORDERSEQ': i,
            'TYPE': c.type == TxnType.income ? 0 : 1,
            'STATUS': 0,
            'pUid': '0',
            'C_UTIME': nowMs,
          });
          for (var j = 0; j < c.subcategories.length; j++) {
            final sub = c.subcategories[j];
            if (subUidMap.containsKey('${c.id}::$sub')) continue;
            final subUid = '${c.id}__sub_$j';
            if (!seenCatUids.add(subUid)) continue;
            subUidMap['${c.id}::$sub'] = subUid;
            await txn.insert('ZCATEGORY', {
              'uid': subUid,
              'NAME': sub,
              'ORDERSEQ': j,
              'TYPE': c.type == TxnType.income ? 0 : 1,
              'STATUS': 2,
              'pUid': c.id,
              'C_UTIME': nowMs,
            });
          }
        }

        // 5. TAGS
        final tagUidByName = <String, String>{};
        int tagSeq = 1;
        Future<String> ensureTag(String name) async {
          final existing = tagUidByName[name];
          if (existing != null) return existing;
          final uid = 'tag_$tagSeq';
          tagUidByName[name] = uid;
          await txn.insert('TAG', {
            'uid': uid,
            'name': name,
            'orderSeq': tagSeq,
            'isDel': 0,
            'utime': nowMs.toDouble(),
          });
          tagSeq++;
          return uid;
        }

        final wdf = DateFormat('yyyy-MM-dd');
        final accNameMap = {for (final a in accounts) a.id: a.name};
        final catNameMap = {for (final c in categories) c.id: c.name};

        // 6. INOUTCOME — starting balance adjustments (`DO_TYPE=7`/`8`) so balances match 100%!
        for (final a in accounts) {
          final isLiab = isLiabById[a.id] ?? false;
          // Sum transactions touching this account in MM signed terms to compute exact residual opening adjustment.
          double txMmNet = 0;
          DateTime? earliest;
          for (final t in transactions) {
            if (t.accountId == a.id) {
              if (earliest == null || t.date.isBefore(earliest)) earliest = t.date;
              if (t.type == TxnType.income) {
                txMmNet += t.amount;
              } else if (t.type == TxnType.expense) {
                txMmNet -= t.amount;
              } else {
                txMmNet -= (t.amount + t.fee);
              }
            } else if (t.type == TxnType.transfer && t.toAccountId == a.id) {
              if (earliest == null || t.date.isBefore(earliest)) earliest = t.date;
              txMmNet += t.amount;
            }
          }
          final targetMmNet = isLiab ? -a.balance : a.balance;
          final diff = targetMmNet - txMmNet;
          if (diff.abs() > 0.005) {
            final adjDate = (earliest ?? DateTime.now()).subtract(const Duration(seconds: 1));
            final isInc = diff > 0;
            final absAmt = diff.abs();
            await txn.insert('INOUTCOME', {
              'uid': 'open_${a.id}',
              'assetUid': a.id,
              'toAssetUid': '',
              'ctgUid': '-4',
              'ZCONTENT': 'Difference',
              'ZDATE': adjDate.millisecondsSinceEpoch.toString(),
              'WDATE': wdf.format(adjDate),
              'DO_TYPE': isInc ? '7' : '8',
              'ZMONEY': absAmt.toString(),
              'IN_ZMONEY': absAmt.toString(),
              'AMOUNT_ACCOUNT': absAmt,
              'ASSET_NIC': a.name,
              'currencyUid': mainUid,
              'CARDDIVIDMONTH': '0',
              'MARK': 0,
              'IS_DEL': 0,
              'UTIME': nowMs,
            });
          }
        }

        // 7. INOUTCOME — all Income, Expense, Paired Transfers & linked Fees
        for (final tx in transactions) {
          final zDate = tx.date.millisecondsSinceEpoch.toString();
          final wDate = wdf.format(tx.date);
          final cUid = (tx.currency != null && currUidByCode.containsKey(tx.currency))
              ? currUidByCode[tx.currency!]!
              : mainUid;
          final acctAmt = tx.originalAmount ?? tx.amount;

          if (tx.type == TxnType.transfer && tx.toAccountId != null) {
            final transUid = 'tr_${tx.id}';
            final feeUid = tx.fee != 0 ? 'fee_${tx.id}' : '';
            await txn.insert('INOUTCOME', {
              'uid': tx.id,
              'assetUid': tx.accountId,
              'toAssetUid': tx.toAccountId!,
              'ctgUid': '',
              'ZCONTENT': tx.note,
              'ZDATA': tx.description,
              'ZDATE': zDate,
              'WDATE': wDate,
              'DO_TYPE': '3',
              'ZMONEY': tx.amount.toString(),
              'IN_ZMONEY': acctAmt.toString(),
              'AMOUNT_ACCOUNT': acctAmt,
              'ASSET_NIC': accNameMap[tx.accountId] ?? '',
              'txUidTrans': transUid,
              'txUidFee': feeUid,
              'currencyUid': cUid,
              'CARDDIVIDMONTH': '0',
              'MARK': 0,
              'IS_DEL': 0,
              'UTIME': (tx.createdAt ?? tx.date).millisecondsSinceEpoch,
            });
            await txn.insert('INOUTCOME', {
              'uid': '${tx.id}_in',
              'assetUid': tx.toAccountId!,
              'toAssetUid': tx.accountId,
              'ctgUid': '',
              'ZCONTENT': tx.note,
              'ZDATA': tx.description,
              'ZDATE': zDate,
              'WDATE': wDate,
              'DO_TYPE': '4',
              'ZMONEY': tx.amount.toString(),
              'IN_ZMONEY': acctAmt.toString(),
              'AMOUNT_ACCOUNT': acctAmt,
              'ASSET_NIC': accNameMap[tx.toAccountId!] ?? '',
              'txUidTrans': transUid,
              'txUidFee': feeUid,
              'currencyUid': cUid,
              'CARDDIVIDMONTH': '0',
              'MARK': 0,
              'IS_DEL': 0,
              'UTIME': (tx.createdAt ?? tx.date).millisecondsSinceEpoch,
            });
            if (tx.fee != 0) {
              await txn.insert('INOUTCOME', {
                'uid': '${tx.id}_fee',
                'assetUid': tx.accountId,
                'toAssetUid': '',
                'ctgUid': '17',
                'ZCONTENT': 'Transfer fee',
                'ZDATA': '',
                'ZDATE': zDate,
                'WDATE': wDate,
                'DO_TYPE': '1',
                'ZMONEY': tx.fee.toString(),
                'IN_ZMONEY': tx.fee.toString(),
                'AMOUNT_ACCOUNT': tx.fee,
                'ASSET_NIC': accNameMap[tx.accountId] ?? '',
                'txUidTrans': '',
                'txUidFee': feeUid,
                'currencyUid': mainUid,
                'CARDDIVIDMONTH': '0',
                'MARK': 0,
                'IS_DEL': 0,
                'UTIME': (tx.createdAt ?? tx.date).millisecondsSinceEpoch,
              });
            }
          } else {
            final ctgUid = (tx.categoryId != null && tx.subcategory != null)
                ? (subUidMap['${tx.categoryId}::${tx.subcategory}'] ?? tx.categoryId!)
                : (tx.categoryId ?? '');
            await txn.insert('INOUTCOME', {
              'uid': tx.id,
              'assetUid': tx.accountId,
              'toAssetUid': '',
              'ctgUid': ctgUid,
              'ZCONTENT': tx.note,
              'ZDATA': tx.description,
              'ZDATE': zDate,
              'WDATE': wDate,
              'DO_TYPE': tx.type == TxnType.income ? '0' : '1',
              'ZMONEY': tx.amount.toString(),
              'IN_ZMONEY': acctAmt.toString(),
              'AMOUNT_ACCOUNT': acctAmt,
              'ASSET_NIC': accNameMap[tx.accountId] ?? '',
              'CATEGORY_NAME': tx.categoryId != null ? (catNameMap[tx.categoryId!] ?? '') : '',
              'currencyUid': cUid,
              'CARDDIVIDMONTH': '0',
              'MARK': 0,
              'IS_DEL': 0,
              'UTIME': (tx.createdAt ?? tx.date).millisecondsSinceEpoch,
            });
          }

          if (tx.tag.trim().isNotEmpty) {
            final seenTxTags = <String>{};
            for (final rawTag in tx.tag.split(',')) {
              final clean = rawTag.trim();
              if (clean.isEmpty || !seenTxTags.add(clean.toLowerCase())) continue;
              final tUid = await ensureTag(clean);
              await txn.insert(
                'TX_TAG',
                {
                  'uid': 'tt_${tx.id}_$tUid',
                  'txUid': tx.id,
                  'tagUid': tUid,
                  'objName': 'tx',
                  'orderSeq': 0,
                  'isDel': 0,
                  'utime': nowMs.toDouble(),
                },
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          }
        }

        // 8. BUDGET + BUDGET_AMOUNT
        for (var i = 0; i < budgets.length; i++) {
          final b = budgets[i];
          final targetUid = b.categoryId == null
              ? ''
              : (b.subcategory != null
                  ? (subUidMap['${b.categoryId}::${b.subcategory}'] ?? b.categoryId!)
                  : b.categoryId!);
          await txn.insert('BUDGET', {
            'uid': b.id,
            'targetUid': targetUid,
            'DO_TYPE': 1,
            'PERIOD_TYPE': 6,
            'IS_TOTAL': b.categoryId == null ? 1 : 0,
            'IS_DEL': 0,
            'TRANSFER_TYPE': 0,
            'ORDER_SEQ': i,
            'MODIFY_DATE': nowMs,
          });
          await txn.insert('BUDGET_AMOUNT', {
            'uid': 'ba_${b.id}',
            'budgetUid': b.id,
            'IS_DEL': 0,
            'AMOUNT': b.limitAmount,
            'BUDGET_PERIOD': 0,
            'MODIFY_DATE': nowMs,
          });
        }

        // 9. REPEATTRANSACTION
        for (final r in recurringRules) {
          final ctgUid = (r.categoryId != null && r.subcategory != null)
              ? (subUidMap['${r.categoryId}::${r.subcategory}'] ?? r.categoryId!)
              : (r.categoryId ?? '');
          await txn.insert('REPEATTRANSACTION', {
            'uid': r.id,
            'IS_DEL': r.isActive ? 0 : 1,
            'USETIME': nowMs,
            'MARK': 0,
            'END_DATE': r.endDate?.millisecondsSinceEpoch ?? 0,
            'NEXT_DATE': r.nextDueDate.millisecondsSinceEpoch,
            'DO_TYPE': switch (r.type) {
              TxnType.income => 0,
              TxnType.transfer => 3,
              TxnType.expense => 1,
            },
            'REPEAT_TYPE': _mmFreqFromLedgr(r.frequency),
            'assetUid': r.accountId,
            'toAssetUid': r.toAccountId ?? '',
            'ctgUid': r.type == TxnType.transfer ? '' : ctgUid,
            'currencyUid': mainUid,
            'AMOUNT_SUB': r.amount,
            'MEMO': r.note,
            'PAYEE': r.title,
          });
        }

        // 10. FAVTRANSACTION
        for (var i = 0; i < bookmarks.length; i++) {
          final bm = bookmarks[i];
          final ctgUid = (bm.categoryId != null && bm.subcategory != null)
              ? (subUidMap['${bm.categoryId}::${bm.subcategory}'] ?? bm.categoryId!)
              : (bm.categoryId ?? '');
          await txn.insert('FAVTRANSACTION', {
            'uid': bm.id,
            'IS_DEL': 0,
            'USETIME': nowMs,
            'MARK': 0,
            'DO_TYPE': switch (bm.type) {
              TxnType.income => 0,
              TxnType.transfer => 3,
              TxnType.expense => 1,
            },
            'assetUid': bm.accountId,
            'toAssetUid': bm.toAccountId ?? '',
            'ctgUid': bm.type == TxnType.transfer ? '' : ctgUid,
            'AMOUNT_SUB': bm.amount,
            'MEMO': bm.note,
            'PAYEE': bm.label,
            'ORDERSEQ': i,
          });
        }

        // 11. MEMO
        for (var i = 0; i < quickNotes.length; i++) {
          final n = quickNotes[i];
          await txn.insert('MEMO', {
            'uid': n.id,
            'title': n.title,
            'content': n.body,
            'memoTime': n.createdAt.millisecondsSinceEpoch.toDouble(),
            'memoDate': wdf.format(n.createdAt),
            'pinned': n.isPinned ? 1 : 0,
            'pinnedTime': n.isPinned ? n.createdAt.millisecondsSinceEpoch.toDouble() : 0.0,
            'orderSeq': i,
            'color': 'WHITE',
            'isDel': 0,
            'utime': nowMs.toDouble(),
          });
        }

        // 12. ZETC
        await txn.insert('ZETC', {
          'uid': 'etc_start_day',
          'E_UTIME': nowMs,
          'ZDATATYPE': -23459,
          'ZDATA': monthStartDay.toString(),
          'ZZDATA': '',
          'dataTypeKey': 'start_day',
          'isDel': 0,
        });
      });
    } finally {
      await db.close();
    }
  }

  static Future<void> _createMoneyManagerSchema(Database db) async {
    const stmts = [
      'CREATE TABLE IF NOT EXISTS android_metadata (locale TEXT)',
      'CREATE TABLE IF NOT EXISTS ASSETGROUP ( DEVICE_ID INTEGER PRIMARY KEY autoincrement , uid TEXT , IS_DEL INTEGER , USETIME INTEGER , ACC_GROUP_NAME VARCHAR , TYPE INTEGER , ORDERSEQ INTEGER , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS ASSETS (ID integer primary key autoincrement , CARD_DAY_FIN varchar , CARD_DAY_PAY varchar , NIC_NAME varchar , ORDERSEQ integer , ZDATA varchar , ZDATA1 varchar , ZDATA2 varchar , IS_TRANS_EXPENSE INTEGER , IS_CARD_AUTO_PAY INTEGER , APP_PACKAGE varchar , APP_NAME varchar , SMS_TEL varchar , SMS_STRING varchar , A_UTIME INTEGER , CARD_USAGE_HURDLE_TYPE integer , CARD_USAGE_HURDLE_START_DATE real , CARD_USAGE_HURDLE_AMOUNT real , uid TEXT , currencyUid TEXT , cardAssetUid TEXT , groupUid TEXT , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS BUDGET (ID integer primary key autoincrement , uid TEXT , targetUid TEXT , DO_TYPE integer , PERIOD_TYPE integer , IS_TOTAL integer , IS_DEL integer , TRANSFER_TYPE integer , ORDER_SEQ integer , MODIFY_DATE integer , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS BUDGET_AMOUNT (ID integer primary key autoincrement , uid text , budgetUid TEXT , IS_DEL integer , AMOUNT real , BUDGET_PERIOD integer , MODIFY_DATE integer , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS CODE_DATA (id integer primary key autoincrement , uid text , code text , data text , num integer , isDel integer , utime real , ctime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS CODE_LINK (id integer primary key autoincrement , uid text , codeUid text , tableName text , tableUid text , orderSeq integer , isDel integer , utime real , ctime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS CURRENCY (ID integer primary key autoincrement , uid varchar , NAME varchar , ISO varchar , MAIN_ISO varchar , IS_DEL integer , ORDER_SEQ integer , RATE real , SYMBOL varchar , INSERT_TYPE varchar , SYMBOL_POSITION varchar , IS_MAIN_CURRENCY integer , IS_SHOW integer , MODIFY_DATE integer , DECIMAL_POINT integer , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS FAVTRANSACTION ( DEVICE_ID INTEGER PRIMARY KEY autoincrement , uid TEXT , IS_DEL INTEGER , USETIME INTEGER , MARK INTEGER , DO_TYPE INTEGER , assetUid TEXT , toAssetUid TEXT , ctgUid TEXT , AMOUNT_SUB REAL , currencyUid INTEGER , MEMO VARCHAR , PAYEE VARCHAR , ORDERSEQ INTEGER , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS INOUTCOME (AID INTEGER PRIMARY KEY , uid TEXT , assetUid TEXT , CARDDIVIDMONTH VARCHAR , ctgUid TEXT , toAssetUid TEXT , ZCONTENT VARCHAR , ZDATE VARCHAR , WDATE VARCHAR , wtime TEXT , paid TEXT , DO_TYPE VARCHAR , ZMONEY VARCHAR , txUidTrans TEXT , ZDATA VARCHAR , SMS_RDATE VARCHAR , IN_ZMONEY VARCHAR , ASSET_NIC VARCHAR , CATEGORY_NAME VARCHAR , cardDivideUid TEXT , CARD_DIVIDE_MONTH_STR VARCHAR , MARK INTEGER , txUidFee TEXT , SMS_ORIGIN VARCHAR , SMS_PARSE_CONTENT VARCHAR , IS_DEL INTEGER , UTIME INTEGER , currencyUid TEXT , AMOUNT_ACCOUNT REAL , lat TEXT , lng TEXT , gstd TEXT , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS MEMO (id integer primary key autoincrement , uid text , title text , content text , memoTime real , memoDate text , pinned integer , pinnedTime real , orderSeq integer , color text , isDel integer , utime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS MESSAGEMACRO2 ( AID INTEGER PRIMARY KEY autoincrement , uid TEXT , conAssetUid TEXT , MACROASSETNAME VARCHAR , MACROTYPE INTEGER , SMS_TEL VARCHAR , MODIDATE VARCHAR , USEYN VARCHAR , APP_PACKAGE VARCHAR , APP_NAME VARCHAR , ORDERSEQ INTEGER , utime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS PHOTO ( DEVICE_ID INTEGER PRIMARY KEY autoincrement , uid TEXT , IS_DEL INTEGER , USETIME INTEGER , txUid TEXT , FILE_SIZE INTEGER , FILE_PATH VARCHAR , FILE_NAME VARCHAR , ORG_FILE_NAME VARCHAR , ORG_FILE_PATH VARCHAR , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS REPEATTRANSACTION ( DEVICE_ID INTEGER PRIMARY KEY autoincrement , uid TEXT , IS_DEL INTEGER , USETIME INTEGER , MARK INTEGER , END_DATE INTEGER , NEXT_DATE INTEGER , DO_TYPE INTEGER , REPEAT_TYPE INTEGER , assetUid TEXT , toAssetUid TEXT , ctgUid TEXT , currencyUid TEXT , AMOUNT_SUB REAL , MEMO VARCHAR , PAYEE VARCHAR , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS SMS_RAW_READ (ID integer primary key autoincrement , uid TEXT , RDATE varchar , ZDATE integer , TEL varchar , ZDATA varchar , MACROTYPE integer , assetUid TEXT , toAssetUid TEXT , NOTIFY_TYPE integer , AMOUNT varchar , TEXT_PARSING_TIME integer , ASSETNAME varchar , TYPE varchar , MMSID integer , APP_PACKAGE varchar , APP_NAME varchar , SENDER_NAME varchar , IS_DEL integer , utime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS TAG (id integer primary key autoincrement , uid text , name text , orderSeq integer , isDel integer , utime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS TX_TAG (id integer primary key autoincrement , uid text , txUid text , tagUid text , objName text , orderSeq integer , isDel integer , utime real , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS ZCATEGORY (ID integer primary key autoincrement , C_IS_DEL integer , C_UTIME INTEGER , uid TEXT , NAME varchar , ORDERSEQ integer , TYPE integer , STATUS integer , pUid TEXT , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE TABLE IF NOT EXISTS ZETC (Z_PK integer primary key autoincrement , uid TEXT , E_UTIME INTEGER , ZDATATYPE integer , ZDATA varchar , ZZDATA varchar , ZZDATA1 varchar , ZZDATA2 varchar , dataTypeKey varchar , isDel integer , isSynced integer , syncTime real , syncVersion integer )',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_ASSETGROUP_UID ON ASSETGROUP (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_ASSETS_UID ON ASSETS (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_BUDGET_AMT_UID ON BUDGET_AMOUNT (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_BUDGET_UID ON BUDGET (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_CATEGORY_UID ON ZCATEGORY (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_CURRENCY_UID ON CURRENCY (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_ETC_UID ON ZETC (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_FAV_UID ON FAVTRANSACTION (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_INOUTCOME_UID ON INOUTCOME (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_MEMO_UID ON MEMO (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_REPEAT_UID ON REPEATTRANSACTION (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_TAG_UID ON TAG (uid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS UNIQUE_IDX_TX_TAG_UID ON TX_TAG (uid)',
      'CREATE INDEX IF NOT EXISTS INOUTCOME_IDX2 ON INOUTCOME (DO_TYPE)',
      'CREATE INDEX IF NOT EXISTS INOUTCOME_IDX3 ON INOUTCOME (ZDATE)',
      'CREATE INDEX IF NOT EXISTS INOUTCOME_IDX4 ON INOUTCOME (WDATE)',
      'CREATE INDEX IF NOT EXISTS INOUTCOME_IDX7 ON INOUTCOME (assetUid)',
      'CREATE INDEX IF NOT EXISTS INOUTCOME_IDX8 ON INOUTCOME (ctgUid)',
      'CREATE INDEX IF NOT EXISTS TX_TAG_IDX1 ON TX_TAG (txUid)',
    ];
    for (final s in stmts) {
      await db.execute(s);
    }
  }
}
