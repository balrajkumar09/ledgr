import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';
import 'ledgr_full_excel_service.dart';
import 'money_manager_excel_service.dart';
import 'money_manager_sqlite_service.dart';
import 'seed_data.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'ledgr_v1.db');
    _db = await openDatabase(
      path,
      version: 11,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  /// Closes the live SQLite connection cleanly prior to an atomic native restore swap.
  Future<void> closeForRestore() async {
    final existing = _db;
    _db = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE budgets ADD COLUMN subcategory TEXT');
      } catch (_) {}
    }
    if (oldVersion < 3) {
      for (final stmt in const [
        "ALTER TABLE transactions ADD COLUMN description TEXT NOT NULL DEFAULT ''",
        "ALTER TABLE transactions ADD COLUMN tag TEXT NOT NULL DEFAULT ''",
      ]) {
        try {
          await db.execute(stmt);
        } catch (_) {}
      }
    }
    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE accounts ADD COLUMN is_disabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (oldVersion < 5) {
      try {
        await db.execute('ALTER TABLE accounts ADD COLUMN logo_key TEXT');
      } catch (_) {}
    }
    if (oldVersion < 6) {
      for (final stmt in const [
        'ALTER TABLE accounts ADD COLUMN default_pay_account_id TEXT',
        "ALTER TABLE categories ADD COLUMN sub_icons TEXT NOT NULL DEFAULT ''",
        'ALTER TABLE transactions ADD COLUMN currency TEXT',
        'ALTER TABLE transactions ADD COLUMN original_amount REAL',
        'ALTER TABLE recurring_rules ADD COLUMN icon_name TEXT',
        "ALTER TABLE recurring_rules ADD COLUMN month_days TEXT NOT NULL DEFAULT ''",
      ]) {
        try {
          await db.execute(stmt);
        } catch (_) {}
      }
    }
    if (oldVersion < 7) {
      try {
        await db.execute('ALTER TABLE accounts ADD COLUMN opening_balance REAL NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (oldVersion < 8) {
      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN is_starred INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (oldVersion < 9) {
      for (final stmt in const [
        'ALTER TABLE accounts ADD COLUMN last_verified_at_ms INTEGER',
        'ALTER TABLE accounts ADD COLUMN verify_valid_days INTEGER',
      ]) {
        try {
          await db.execute(stmt);
        } catch (_) {}
      }
    }
    if (oldVersion < 10) {
      try {
        await db.execute('ALTER TABLE accounts ADD COLUMN min_balance REAL');
      } catch (_) {}
    }
    if (oldVersion < 11) {
      try {
        await db.execute('ALTER TABLE bookmarks ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        account_group TEXT NOT NULL,
        balance REAL NOT NULL DEFAULT 0,
        color_value INTEGER NOT NULL,
        icon_name TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        last_four TEXT,
        credit_limit REAL,
        billing_day INTEGER,
        payment_due_day INTEGER,
        include_in_total INTEGER NOT NULL DEFAULT 1,
        is_disabled INTEGER NOT NULL DEFAULT 0,
        logo_key TEXT,
        default_pay_account_id TEXT,
        opening_balance REAL NOT NULL DEFAULT 0,
        last_verified_at_ms INTEGER,
        verify_valid_days INTEGER,
        min_balance REAL,
        note TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        skin_index INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        icon_name TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        subcategories TEXT NOT NULL DEFAULT '',
        sub_icons TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        account_id TEXT NOT NULL,
        to_account_id TEXT,
        fee REAL NOT NULL DEFAULT 0,
        category_id TEXT,
        subcategory TEXT,
        date_ms INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        tag TEXT NOT NULL DEFAULT '',
        currency TEXT,
        original_amount REAL,
        receipt_path TEXT,
        is_recurring_instance INTEGER NOT NULL DEFAULT 0,
        recurring_rule_id TEXT,
        is_starred INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_tx_date ON transactions(date_ms DESC)');
    await db.execute('CREATE INDEX idx_tx_account ON transactions(account_id)');

    await db.execute('''
      CREATE TABLE budgets (
        id TEXT PRIMARY KEY,
        category_id TEXT,
        subcategory TEXT,
        limit_amount REAL NOT NULL,
        alert_threshold REAL NOT NULL DEFAULT 0.8,
        rollover INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE recurring_rules (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        account_id TEXT NOT NULL,
        to_account_id TEXT,
        fee REAL NOT NULL DEFAULT 0,
        category_id TEXT,
        subcategory TEXT,
        note TEXT NOT NULL DEFAULT '',
        frequency TEXT NOT NULL,
        next_due_ms INTEGER NOT NULL,
        end_date_ms INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1,
        icon_name TEXT,
        month_days TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE bookmarks (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        account_id TEXT NOT NULL,
        to_account_id TEXT,
        category_id TEXT,
        subcategory TEXT,
        note TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE quick_notes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL,
        is_pinned INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Seed initial realistic Money Manager workspace.
    await _seedSample(db);
  }

  Future<void> _seedSample(Database db) async {
    final batch = db.batch();
    for (final c in SeedData.defaultCategories()) {
      batch.insert('categories', c.toMap());
    }
    for (final a in SeedData.defaultAccounts(withBalances: true)) {
      batch.insert('accounts', a.toMap());
    }
    for (final t in SeedData.sampleTransactions()) {
      batch.insert('transactions', t.toMap());
    }
    for (final b in SeedData.sampleBudgets()) {
      batch.insert('budgets', b.toMap());
    }
    for (final r in SeedData.sampleRecurring()) {
      batch.insert('recurring_rules', r.toMap());
    }
    for (final bm in SeedData.sampleBookmarks()) {
      batch.insert('bookmarks', bm.toMap());
    }
    for (final n in SeedData.sampleNotes()) {
      batch.insert('quick_notes', n.toMap());
    }
    await batch.commit(noResult: true);
  }

  /// Clears everything and resets to empty clean workspace (keeping default categories + basic accounts).
  Future<void> resetToEmpty() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      await txn.delete('bookmarks');
      await txn.delete('quick_notes');
      await txn.delete('accounts');
      await txn.delete('categories');
      for (final c in SeedData.defaultCategories()) {
        await txn.insert('categories', c.toMap());
      }
      for (final a in SeedData.defaultAccounts(withBalances: false)) {
        await txn.insert('accounts', a.toMap());
      }
    });
  }

  Future<void> reloadSampleData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      await txn.delete('bookmarks');
      await txn.delete('quick_notes');
      await txn.delete('accounts');
      await txn.delete('categories');
      for (final c in SeedData.defaultCategories()) {
        await txn.insert('categories', c.toMap());
      }
      for (final a in SeedData.defaultAccounts(withBalances: true)) {
        await txn.insert('accounts', a.toMap());
      }
      for (final t in SeedData.sampleTransactions()) {
        await txn.insert('transactions', t.toMap());
      }
      for (final b in SeedData.sampleBudgets()) {
        await txn.insert('budgets', b.toMap());
      }
      for (final r in SeedData.sampleRecurring()) {
        await txn.insert('recurring_rules', r.toMap());
      }
      for (final bm in SeedData.sampleBookmarks()) {
        await txn.insert('bookmarks', bm.toMap());
      }
      for (final n in SeedData.sampleNotes()) {
        await txn.insert('quick_notes', n.toMap());
      }
    });
  }

  // ---- LOAD ----
  Future<List<Account>> loadAccounts() async {
    final db = await database;
    final rows = await db.query('accounts', orderBy: 'sort_order ASC, name ASC');
    return rows.map(Account.fromMap).toList();
  }

  Future<List<Category>> loadCategories() async {
    final db = await database;
    final rows = await db.query('categories', orderBy: 'sort_order ASC, name ASC');
    return rows.map(Category.fromMap).toList();
  }

  Future<List<Txn>> loadTransactions() async {
    final db = await database;
    final rows = await db.query('transactions', orderBy: 'date_ms DESC, created_at_ms DESC');
    return rows.map(Txn.fromMap).toList();
  }

  Future<List<Budget>> loadBudgets() async {
    final db = await database;
    final rows = await db.query('budgets');
    return rows.map(Budget.fromMap).toList();
  }

  Future<List<RecurringRule>> loadRecurringRules() async {
    final db = await database;
    final rows = await db.query('recurring_rules', orderBy: 'next_due_ms ASC');
    return rows.map(RecurringRule.fromMap).toList();
  }

  Future<List<Bookmark>> loadBookmarks() async {
    final db = await database;
    final rows = await db.query('bookmarks', orderBy: 'sort_order ASC, rowid ASC');
    return rows.map(Bookmark.fromMap).toList();
  }

  Future<List<QuickNote>> loadQuickNotes() async {
    final db = await database;
    final rows = await db.query('quick_notes', orderBy: 'is_pinned DESC, created_at_ms DESC');
    return rows.map(QuickNote.fromMap).toList();
  }

  // ---- DOUBLE-ENTRY BALANCE HELPERS ----
  /// Applies (or reverts when [sign] == -1) a transaction's effect on account balances.
  /// For liability accounts (credit cards, loans), balance represents *amount owed* (payable).
  Future<void> _applyBalanceDelta(DatabaseExecutor db, Txn tx, {required int sign}) async {
    final srcRows = await db.query('accounts', where: 'id = ?', whereArgs: [tx.accountId]);
    if (srcRows.isNotEmpty) {
      final src = Account.fromMap(srcRows.first);
      final srcLiab = src.group.isLiability;
      double delta = 0;
      switch (tx.type) {
        case TxnType.expense:
          // Spending on a liability increases debt owed; spending from asset decreases balance.
          delta = srcLiab ? tx.amount : -tx.amount;
        case TxnType.income:
          delta = srcLiab ? -tx.amount : tx.amount;
        case TxnType.transfer:
          delta = srcLiab ? (tx.amount + tx.fee) : -(tx.amount + tx.fee);
      }
      await db.update(
        'accounts',
        {'balance': src.balance + delta * sign},
        where: 'id = ?',
        whereArgs: [src.id],
      );
    }

    if (tx.type == TxnType.transfer && tx.toAccountId != null) {
      final dstRows = await db.query('accounts', where: 'id = ?', whereArgs: [tx.toAccountId]);
      if (dstRows.isNotEmpty) {
        final dst = Account.fromMap(dstRows.first);
        final dstLiab = dst.group.isLiability;
        // Transferring money INTO a credit card pays down its outstanding balance!
        final delta = dstLiab ? -tx.amount : tx.amount;
        await db.update(
          'accounts',
          {'balance': dst.balance + delta * sign},
          where: 'id = ?',
          whereArgs: [dst.id],
        );
      }
    }
  }

  // ---- TRANSACTIONS CRUD ----
  Future<void> insertTransaction(Txn tx) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('transactions', tx.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await _applyBalanceDelta(txn, tx, sign: 1);
    });
  }

  Future<void> updateTransaction(Txn oldTx, Txn newTx) async {
    final db = await database;
    await db.transaction((txn) async {
      await _applyBalanceDelta(txn, oldTx, sign: -1);
      await txn.update('transactions', newTx.toMap(), where: 'id = ?', whereArgs: [newTx.id]);
      await _applyBalanceDelta(txn, newTx, sign: 1);
    });
  }

  Future<void> deleteTransaction(Txn tx) async {
    final db = await database;
    await db.transaction((txn) async {
      await _applyBalanceDelta(txn, tx, sign: -1);
      await txn.delete('transactions', where: 'id = ?', whereArgs: [tx.id]);
    });
  }

  Future<void> deleteTransactionsBatch(List<Txn> list) async {
    if (list.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (final tx in list) {
        await _applyBalanceDelta(txn, tx, sign: -1);
        await txn.delete('transactions', where: 'id = ?', whereArgs: [tx.id]);
      }
    });
  }

  Future<void> restoreTransactionsBatch(List<Txn> list) async {
    if (list.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (final tx in list) {
        await txn.insert('transactions', tx.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        await _applyBalanceDelta(txn, tx, sign: 1);
      }
    });
  }

  /// Updates only the `tag` column for the given transaction ID -> tag string pairs atomically.
  Future<void> updateTransactionTagsBatch(Map<String, String> txTagUpdates) async {
    if (txTagUpdates.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final e in txTagUpdates.entries) {
        batch.update(
          'transactions',
          {'tag': e.value},
          where: 'id = ?',
          whereArgs: [e.key],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Atomically applies category/subcategory/tag migration across transactions,
  /// categories, bookmarks, recurring rules, and budgets inside one SQLite transaction.
  Future<void> applyCategoryMigrationBatch({
    required List<({String id, String? categoryId, String? subcategory, String tag})> txUpdates,
    List<Category> upsertCategories = const [],
    List<String> deleteCategoryIds = const [],
    List<Bookmark> upsertBookmarks = const [],
    List<RecurringRule> upsertRecurring = const [],
    List<Budget> upsertBudgets = const [],
    List<String> deleteBudgetIds = const [],
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final u in txUpdates) {
        batch.update(
          'transactions',
          {
            'category_id': u.categoryId,
            'subcategory': u.subcategory,
            'tag': u.tag,
          },
          where: 'id = ?',
          whereArgs: [u.id],
        );
      }
      for (final c in upsertCategories) {
        batch.insert('categories', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final id in deleteCategoryIds) {
        batch.delete('categories', where: 'id = ?', whereArgs: [id]);
      }
      for (final b in upsertBookmarks) {
        batch.insert('bookmarks', b.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final r in upsertRecurring) {
        batch.insert('recurring_rules', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final bg in upsertBudgets) {
        batch.insert('budgets', bg.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final id in deleteBudgetIds) {
        batch.delete('budgets', where: 'id = ?', whereArgs: [id]);
      }
      await batch.commit(noResult: true);
    });
  }

  // ---- ACCOUNTS CRUD ----
  Future<void> upsertAccount(Account a) async {
    final db = await database;
    await db.insert('accounts', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteAccount(String id) async {
    final db = await database;
    await db.delete('accounts', where: 'id = ?', whereArgs: [id]);
  }

  // ---- CATEGORIES CRUD ----
  Future<void> upsertCategory(Category c) async {
    final db = await database;
    await db.insert('categories', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteCategory(String id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // ---- BUDGETS CRUD ----
  Future<void> upsertBudget(Budget b) async {
    final db = await database;
    await db.insert('budgets', b.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteBudget(String id) async {
    final db = await database;
    await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  // ---- RECURRING CRUD ----
  Future<void> upsertRecurringRule(RecurringRule r) async {
    final db = await database;
    await db.insert('recurring_rules', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteRecurringRule(String id) async {
    final db = await database;
    await db.delete('recurring_rules', where: 'id = ?', whereArgs: [id]);
  }

  // ---- BOOKMARKS CRUD ----
  Future<void> upsertBookmark(Bookmark b) async {
    final db = await database;
    await db.insert('bookmarks', b.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteBookmark(String id) async {
    final db = await database;
    await db.delete('bookmarks', where: 'id = ?', whereArgs: [id]);
  }

  // ---- QUICK NOTES CRUD ----
  Future<void> upsertQuickNote(QuickNote n) async {
    final db = await database;
    await db.insert('quick_notes', n.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteQuickNote(String id) async {
    final db = await database;
    await db.delete('quick_notes', where: 'id = ?', whereArgs: [id]);
  }

  // ---- FULL JSON BACKUP / RESTORE ----
  Future<String> exportJsonBackup() async {
    final payload = {
      'app': 'Ledgr',
      'schema_version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'accounts': (await loadAccounts()).map((e) => e.toMap()).toList(),
      'categories': (await loadCategories()).map((e) => e.toMap()).toList(),
      'transactions': (await loadTransactions()).map((e) => e.toMap()).toList(),
      'budgets': (await loadBudgets()).map((e) => e.toMap()).toList(),
      'recurring_rules': (await loadRecurringRules()).map((e) => e.toMap()).toList(),
      'bookmarks': (await loadBookmarks()).map((e) => e.toMap()).toList(),
      'quick_notes': (await loadQuickNotes()).map((e) => e.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Replaces accounts, categories, and transactions (and clears ID-linked budgets/rules/bookmarks)
  /// with data inferred from a Money Manager `.xlsx` file in a single fast SQLite batch transaction.
  /// Standalone `quick_notes` are preserved intact.
  Future<void> replaceWithImportedData(MoneyManagerImportResult res) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      await txn.delete('bookmarks');
      await txn.delete('accounts');
      await txn.delete('categories');

      final batch = txn.batch();
      for (final a in res.accounts) {
        batch.insert('accounts', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final c in res.categories) {
        batch.insert('categories', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final t in res.transactions) {
        batch.insert('transactions', t.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Replaces the entire workspace (accounts incl. disabled, categories, transactions,
  /// budgets, recurring rules, bookmarks, and quick notes) in a single atomic batch commit.
  Future<void> replaceWithFullBackup(LedgrFullBackupData data) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      await txn.delete('bookmarks');
      await txn.delete('quick_notes');
      await txn.delete('accounts');
      await txn.delete('categories');

      final batch = txn.batch();
      for (final a in data.accounts) {
        batch.insert('accounts', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final c in data.categories) {
        batch.insert('categories', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final t in data.transactions) {
        batch.insert('transactions', t.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final b in data.budgets) {
        batch.insert('budgets', b.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final r in data.recurringRules) {
        batch.insert('recurring_rules', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final bm in data.bookmarks) {
        batch.insert('bookmarks', bm.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final n in data.quickNotes) {
        batch.insert('quick_notes', n.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Merges Money Manager `.xlsx` data into the existing database:
  /// - Matches existing accounts by trimmed lowercase name; creates missing ones.
  /// - Matches existing categories by `(type, trimmed lowercase name)`; merges subcategories.
  /// - Skips duplicate transactions matching timestamp (minute precision), type, amount, accounts, and note.
  /// - Updates affected account balances atomically in one batch commit.
  Future<({int accountsAdded, int categoriesAdded, int transactionsAdded, int duplicatesSkipped})>
      mergeImportedData(MoneyManagerImportResult res) async {
    final db = await database;
    return db.transaction((txn) async {
      final existingAccounts = (await txn.query('accounts')).map(Account.fromMap).toList();
      final existingCategories = (await txn.query('categories')).map(Category.fromMap).toList();
      final existingTxns = (await txn.query('transactions')).map(Txn.fromMap).toList();

      final accByName = <String, Account>{
        for (final a in existingAccounts) a.name.trim().toLowerCase(): a,
      };
      final catByKey = <String, Category>{
        for (final c in existingCategories) '${c.type.name}:${c.name.trim().toLowerCase()}': c,
      };
      final allAccById = <String, Account>{for (final a in existingAccounts) a.id: a};

      final batch = txn.batch();
      final accIdMap = <String, String>{};
      int accountsAdded = 0;
      int nextAccOrder = existingAccounts.length;

      for (final a in res.accounts) {
        final key = a.name.trim().toLowerCase();
        final existing = accByName[key];
        if (existing != null) {
          accIdMap[a.id] = existing.id;
        } else {
          final created = a.copyWith(balance: 0, sortOrder: nextAccOrder++);
          accIdMap[a.id] = created.id;
          accByName[key] = created;
          allAccById[created.id] = created;
          batch.insert('accounts', created.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          accountsAdded++;
        }
      }

      final catIdMap = <String, String>{};
      int categoriesAdded = 0;
      int nextCatOrder = existingCategories.length;

      for (final c in res.categories) {
        final key = '${c.type.name}:${c.name.trim().toLowerCase()}';
        final existing = catByKey[key];
        if (existing != null) {
          catIdMap[c.id] = existing.id;
          final mergedSubs = <String>{...existing.subcategories, ...c.subcategories}.toList();
          if (mergedSubs.length != existing.subcategories.length) {
            final updated = existing.copyWith(subcategories: mergedSubs);
            catByKey[key] = updated;
            batch.update('categories', updated.toMap(), where: 'id = ?', whereArgs: [updated.id]);
          }
        } else {
          final created = c.copyWith(sortOrder: nextCatOrder++);
          catIdMap[c.id] = created.id;
          catByKey[key] = created;
          batch.insert('categories', created.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          categoriesAdded++;
        }
      }

      String txSig(Txn t) {
        final d = t.date;
        final stamp = '${d.year}-${d.month}-${d.day}-${d.hour}:${d.minute}';
        return '${t.type.name}|$stamp|${t.amount.toStringAsFixed(2)}|${t.accountId}|${t.toAccountId ?? ''}|${t.note.trim().toLowerCase()}';
      }

      final seenSigs = <String>{for (final t in existingTxns) txSig(t)};
      final balDeltas = <String, double>{};
      int transactionsAdded = 0;
      int duplicatesSkipped = 0;

      for (final rawTx in res.transactions) {
        final mappedSrcId = accIdMap[rawTx.accountId] ?? rawTx.accountId;
        final mappedToId = rawTx.toAccountId != null ? (accIdMap[rawTx.toAccountId!] ?? rawTx.toAccountId) : null;
        final mappedCatId = rawTx.categoryId != null ? (catIdMap[rawTx.categoryId!] ?? rawTx.categoryId) : null;

        final tx = rawTx.copyWith(
          id: 'mm_m_${rawTx.id}_${DateTime.now().microsecondsSinceEpoch}',
          accountId: mappedSrcId,
          toAccountId: mappedToId,
          categoryId: mappedCatId,
        );

        final sig = txSig(tx);
        if (!seenSigs.add(sig)) {
          duplicatesSkipped++;
          continue;
        }

        batch.insert('transactions', tx.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        transactionsAdded++;

        final srcAcc = allAccById[tx.accountId];
        if (srcAcc != null) {
          final srcLiab = srcAcc.group.isLiability;
          final delta = switch (tx.type) {
            TxnType.expense => srcLiab ? tx.amount : -tx.amount,
            TxnType.income => srcLiab ? -tx.amount : tx.amount,
            TxnType.transfer => srcLiab ? (tx.amount + tx.fee) : -(tx.amount + tx.fee),
          };
          balDeltas[srcAcc.id] = (balDeltas[srcAcc.id] ?? 0) + delta;
        }
        if (tx.type == TxnType.transfer && tx.toAccountId != null) {
          final dstAcc = allAccById[tx.toAccountId!];
          if (dstAcc != null) {
            final delta = dstAcc.group.isLiability ? -tx.amount : tx.amount;
            balDeltas[dstAcc.id] = (balDeltas[dstAcc.id] ?? 0) + delta;
          }
        }
      }

      for (final entry in balDeltas.entries) {
        final acc = allAccById[entry.key];
        if (acc == null || entry.value == 0) continue;
        batch.update(
          'accounts',
          {'balance': acc.balance + entry.value},
          where: 'id = ?',
          whereArgs: [acc.id],
        );
      }

      await batch.commit(noResult: true);
      return (
        accountsAdded: accountsAdded,
        categoriesAdded: categoriesAdded,
        transactionsAdded: transactionsAdded,
        duplicatesSkipped: duplicatesSkipped,
      );
    });
  }

  Future<int> importJsonBackup(String jsonStr) async {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final accounts = (decoded['accounts'] as List?) ?? [];
    final categories = (decoded['categories'] as List?) ?? [];
    final transactions = (decoded['transactions'] as List?) ?? [];
    final budgets = (decoded['budgets'] as List?) ?? [];
    final recurring = (decoded['recurring_rules'] as List?) ?? [];
    final bookmarks = (decoded['bookmarks'] as List?) ?? [];
    final notes = (decoded['quick_notes'] as List?) ?? [];

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      await txn.delete('bookmarks');
      await txn.delete('quick_notes');
      await txn.delete('accounts');
      await txn.delete('categories');

      for (final m in accounts) {
        await txn.insert('accounts', Map<String, Object?>.from(m as Map));
      }
      for (final m in categories) {
        await txn.insert('categories', Map<String, Object?>.from(m as Map));
      }
      for (final m in transactions) {
        await txn.insert('transactions', Map<String, Object?>.from(m as Map));
      }
      for (final m in budgets) {
        await txn.insert('budgets', Map<String, Object?>.from(m as Map));
      }
      for (final m in recurring) {
        await txn.insert('recurring_rules', Map<String, Object?>.from(m as Map));
      }
      for (final m in bookmarks) {
        await txn.insert('bookmarks', Map<String, Object?>.from(m as Map));
      }
      for (final m in notes) {
        await txn.insert('quick_notes', Map<String, Object?>.from(m as Map));
      }
    });
    return transactions.length;
  }

  /// Non-destructive smart merge of a parsed Realbyte Money Manager SQLite backup.
  ///
  /// Preserves every Ledgr-only field that Money Manager SQLite doesn't store:
  /// - Account: `logoKey`, `skinIndex`, `colorValue`, `iconName`, `creditLimit`, and `defaultPayAccountId` when MM is blank
  /// - Category: `iconName`, `colorValue`, `subcategoryIcons`
  /// - Transaction: `receiptPath`, `isRecurringInstance`, `recurringRuleId`, non-empty `description`
  /// - Budget: `alertThreshold`, `rollover`
  /// - RecurringRule: `iconName`, `monthDays`
  /// - All Ledgr-only bookmarks, notes, custom types, currencies, and app settings remain intact!
  Future<
      ({
        int accountsMerged,
        int accountsAdded,
        int categoriesMerged,
        int categoriesAdded,
        int transactionsAdded,
        int transactionsUpdated,
        int budgetsUpserted,
        int recurringUpserted,
        int notesUpserted,
      })> mergeMoneyManagerSqlite(MoneyManagerSqliteData data) async {
    final db = await database;
    return db.transaction((txn) async {
      final existingAccs = (await txn.query('accounts')).map(Account.fromMap).toList();
      final existingCats = (await txn.query('categories')).map(Category.fromMap).toList();
      final existingTxns = (await txn.query('transactions')).map(Txn.fromMap).toList();
      final existingBudgets = (await txn.query('budgets')).map(Budget.fromMap).toList();
      final existingRecs = (await txn.query('recurring_rules')).map(RecurringRule.fromMap).toList();
      final existingNotes = (await txn.query('quick_notes')).map(QuickNote.fromMap).toList();
      final existingBms = (await txn.query('bookmarks')).map(Bookmark.fromMap).toList();

      final accById = {for (final a in existingAccs) a.id: a};
      final accByNameGroup = {
        for (final a in existingAccs) '${a.name.trim().toLowerCase()}|${a.groupKey}': a,
      };
      final accByName = <String, Account>{};
      for (final a in existingAccs) {
        accByName.putIfAbsent(a.name.trim().toLowerCase(), () => a);
      }

      final catById = {for (final c in existingCats) c.id: c};
      final catByKey = {
        for (final c in existingCats) '${c.type.name}|${c.name.trim().toLowerCase()}': c,
      };

      final txById = {for (final t in existingTxns) t.id: t};
      String txSig(Txn t) {
        final d = t.date;
        final stamp = '${d.year}-${d.month}-${d.day}-${d.hour}:${d.minute}';
        return '${t.type.name}|$stamp|${t.amount.toStringAsFixed(2)}|${t.accountId}|${t.toAccountId ?? ''}|${t.note.trim().toLowerCase()}';
      }
      final existingBySig = <String, Txn>{for (final t in existingTxns) txSig(t): t};

      final budgetByScope = {
        for (final b in existingBudgets) '${b.categoryId ?? '__all__'}|${b.subcategory ?? ''}': b,
      };
      final recById = {for (final r in existingRecs) r.id: r};
      final noteById = {for (final n in existingNotes) n.id: n};
      final bmById = {for (final b in existingBms) b.id: b};

      final accIdMap = <String, String>{};
      final catIdMap = <String, String>{};
      final batch = txn.batch();

      int accountsMerged = 0;
      int accountsAdded = 0;
      // First pass: map all MM account IDs to final Ledgr IDs (so defaultPayAccountId remaps accurately).
      final pendingAccounts = <({Account incoming, Account? existing, String finalId})>[];
      for (final inc in data.accounts) {
        final existing = accById[inc.id] ??
            accByNameGroup['${inc.name.trim().toLowerCase()}|${inc.groupKey}'] ??
            accByName[inc.name.trim().toLowerCase()];
        final finalId = existing?.id ?? inc.id;
        accIdMap[inc.id] = finalId;
        pendingAccounts.add((incoming: inc, existing: existing, finalId: finalId));
      }

      for (final item in pendingAccounts) {
        final inc = item.incoming;
        final ex = item.existing;
        final remappedPay = inc.defaultPayAccountId != null
            ? (accIdMap[inc.defaultPayAccountId!] ?? inc.defaultPayAccountId)
            : null;
        if (ex != null) {
          final merged = ex.copyWith(
            name: inc.name,
            group: inc.group,
            customGroupKey: inc.customGroupKey,
            clearCustomGroupKey: inc.customGroupKey == null,
            balance: inc.balance,
            openingBalance: inc.openingBalance,
            currency: inc.currency,
            billingDay: inc.billingDay ?? ex.billingDay,
            paymentDueDay: inc.paymentDueDay ?? ex.paymentDueDay,
            includeInTotal: inc.includeInTotal,
            isDisabled: inc.isDisabled,
            defaultPayAccountId: remappedPay ?? ex.defaultPayAccountId,
            sortOrder: inc.sortOrder,
            // Explicitly preserve Ledgr-only customizations: logoKey, skinIndex, colorValue, iconName, creditLimit, lastFour!
          );
          batch.update('accounts', merged.toMap(), where: 'id = ?', whereArgs: [ex.id]);
          accountsMerged++;
        } else {
          final created = inc.copyWith(
            id: item.finalId,
            defaultPayAccountId: remappedPay,
            clearDefaultPayAccountId: remappedPay == null,
          );
          batch.insert('accounts', created.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          accountsAdded++;
        }
      }

      int categoriesMerged = 0;
      int categoriesAdded = 0;
      for (final inc in data.categories) {
        final key = '${inc.type.name}|${inc.name.trim().toLowerCase()}';
        final ex = catById[inc.id] ?? catByKey[key];
        if (ex != null) {
          catIdMap[inc.id] = ex.id;
          final mergedSubs = <String>{...ex.subcategories, ...inc.subcategories}.toList();
          final merged = ex.copyWith(
            subcategories: mergedSubs,
            // Explicitly preserve Ledgr-only iconName, colorValue, subcategoryIcons!
          );
          batch.update('categories', merged.toMap(), where: 'id = ?', whereArgs: [ex.id]);
          categoriesMerged++;
        } else {
          catIdMap[inc.id] = inc.id;
          batch.insert('categories', inc.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          categoriesAdded++;
        }
      }

      int txAdded = 0;
      int txUpdated = 0;
      for (final raw in data.transactions) {
        final srcId = accIdMap[raw.accountId] ?? raw.accountId;
        final dstId = raw.toAccountId != null ? (accIdMap[raw.toAccountId!] ?? raw.toAccountId) : null;
        final catId = raw.categoryId != null ? (catIdMap[raw.categoryId!] ?? raw.categoryId) : null;
        final mapped = raw.copyWith(
          accountId: srcId,
          toAccountId: dstId,
          categoryId: catId,
        );

        final exById = txById[raw.id];
        final exBySig = exById ?? existingBySig[txSig(mapped)];
        if (exBySig != null) {
          final merged = mapped.copyWith(
            id: exBySig.id,
            description: mapped.description.isNotEmpty ? mapped.description : exBySig.description,
            tag: mapped.tag.isNotEmpty ? mapped.tag : exBySig.tag,
            currency: mapped.currency ?? exBySig.currency,
            originalAmount: mapped.originalAmount ?? exBySig.originalAmount,
            // Preserve Ledgr-only receiptPath and recurring link!
            receiptPath: exBySig.receiptPath,
            isRecurringInstance: exBySig.isRecurringInstance,
            recurringRuleId: exBySig.recurringRuleId,
          );
          batch.update('transactions', merged.toMap(), where: 'id = ?', whereArgs: [exBySig.id]);
          txUpdated++;
        } else {
          batch.insert('transactions', mapped.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          existingBySig[txSig(mapped)] = mapped;
          txAdded++;
        }
      }

      int budgetsUpserted = 0;
      for (final inc in data.budgets) {
        final catId = inc.categoryId != null ? (catIdMap[inc.categoryId!] ?? inc.categoryId) : null;
        final scopeKey = '${catId ?? '__all__'}|${inc.subcategory ?? ''}';
        final ex = budgetByScope[scopeKey];
        if (ex != null) {
          final merged = Budget(
            id: ex.id,
            categoryId: ex.categoryId,
            subcategory: ex.subcategory,
            limitAmount: inc.limitAmount,
            // Preserve Ledgr-only alertThreshold & rollover!
            alertThreshold: ex.alertThreshold,
            rollover: ex.rollover,
          );
          batch.update('budgets', merged.toMap(), where: 'id = ?', whereArgs: [ex.id]);
        } else {
          batch.insert(
            'budgets',
            Budget(
              id: inc.id,
              categoryId: catId,
              subcategory: inc.subcategory,
              limitAmount: inc.limitAmount,
              alertThreshold: inc.alertThreshold,
              rollover: inc.rollover,
            ).toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        budgetsUpserted++;
      }

      int recurringUpserted = 0;
      for (final inc in data.recurringRules) {
        final srcId = accIdMap[inc.accountId] ?? inc.accountId;
        final dstId = inc.toAccountId != null ? (accIdMap[inc.toAccountId!] ?? inc.toAccountId) : null;
        final catId = inc.categoryId != null ? (catIdMap[inc.categoryId!] ?? inc.categoryId) : null;
        final ex = recById[inc.id];
        final merged = RecurringRule(
          id: ex?.id ?? inc.id,
          title: inc.title,
          type: inc.type,
          amount: inc.amount,
          accountId: srcId,
          toAccountId: dstId,
          fee: inc.fee,
          categoryId: catId,
          subcategory: inc.subcategory,
          note: inc.note,
          frequency: inc.frequency,
          nextDueDate: inc.nextDueDate,
          endDate: inc.endDate,
          isActive: inc.isActive,
          // Preserve Ledgr-only custom iconName & monthDays when updating an existing rule!
          iconName: ex?.iconName ?? inc.iconName,
          monthDays: (ex != null && ex.monthDays.isNotEmpty) ? ex.monthDays : inc.monthDays,
        );
        batch.insert('recurring_rules', merged.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        recurringUpserted++;
      }

      int notesUpserted = 0;
      for (final inc in data.quickNotes) {
        final ex = noteById[inc.id];
        final merged = ex != null
            ? QuickNote(
                id: ex.id,
                title: inc.title,
                body: inc.body,
                createdAt: inc.createdAt,
                isPinned: inc.isPinned,
              )
            : inc;
        batch.insert('quick_notes', merged.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        notesUpserted++;
      }

      for (final inc in data.bookmarks) {
        if (bmById.containsKey(inc.id)) continue;
        final srcId = accIdMap[inc.accountId] ?? inc.accountId;
        final dstId = inc.toAccountId != null ? (accIdMap[inc.toAccountId!] ?? inc.toAccountId) : null;
        final catId = inc.categoryId != null ? (catIdMap[inc.categoryId!] ?? inc.categoryId) : null;
        batch.insert(
          'bookmarks',
          Bookmark(
            id: inc.id,
            label: inc.label,
            type: inc.type,
            amount: inc.amount,
            accountId: srcId,
            toAccountId: dstId,
            categoryId: catId,
            subcategory: inc.subcategory,
            note: inc.note,
            sortOrder: inc.sortOrder,
          ).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await batch.commit(noResult: true);
      return (
        accountsMerged: accountsMerged,
        accountsAdded: accountsAdded,
        categoriesMerged: categoriesMerged,
        categoriesAdded: categoriesAdded,
        transactionsAdded: txAdded,
        transactionsUpdated: txUpdated,
        budgetsUpserted: budgetsUpserted,
        recurringUpserted: recurringUpserted,
        notesUpserted: notesUpserted,
      );
    });
  }

  /// Exports a standalone **Full Ledgr SQLite Backup** (`.db`) containing every table
  /// plus `ledgr_meta` with all settings, custom account types, custom currencies, and UI preferences.
  Future<void> exportFullSqliteBackup({
    required String outputPath,
    required Map<String, String> settings,
  }) async {
    final db = await database;
    final accRows = await db.query('accounts');
    final catRows = await db.query('categories');
    final txRows = await db.query('transactions');
    final budgetRows = await db.query('budgets');
    final recRows = await db.query('recurring_rules');
    final bmRows = await db.query('bookmarks');
    final noteRows = await db.query('quick_notes');

    final out = await openDatabase(
      outputPath,
      version: 10,
      onCreate: (target, version) async {
        await target.execute('''
          CREATE TABLE accounts (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            account_group TEXT NOT NULL,
            balance REAL NOT NULL DEFAULT 0,
            color_value INTEGER NOT NULL,
            icon_name TEXT NOT NULL,
            currency TEXT NOT NULL DEFAULT 'INR',
            last_four TEXT,
            credit_limit REAL,
            billing_day INTEGER,
            payment_due_day INTEGER,
            include_in_total INTEGER NOT NULL DEFAULT 1,
            is_disabled INTEGER NOT NULL DEFAULT 0,
            logo_key TEXT,
            default_pay_account_id TEXT,
            opening_balance REAL NOT NULL DEFAULT 0,
            last_verified_at_ms INTEGER,
            verify_valid_days INTEGER,
            min_balance REAL,
            note TEXT,
            sort_order INTEGER NOT NULL DEFAULT 0,
            skin_index INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await target.execute('''
          CREATE TABLE categories (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            icon_name TEXT NOT NULL,
            color_value INTEGER NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0,
            subcategories TEXT NOT NULL DEFAULT '',
            sub_icons TEXT NOT NULL DEFAULT ''
          )
        ''');
        await target.execute('''
          CREATE TABLE transactions (
            id TEXT PRIMARY KEY,
            type TEXT NOT NULL,
            amount REAL NOT NULL,
            account_id TEXT NOT NULL,
            to_account_id TEXT,
            fee REAL NOT NULL DEFAULT 0,
            category_id TEXT,
            subcategory TEXT,
            date_ms INTEGER NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            description TEXT NOT NULL DEFAULT '',
            tag TEXT NOT NULL DEFAULT '',
            currency TEXT,
            original_amount REAL,
            receipt_path TEXT,
            is_recurring_instance INTEGER NOT NULL DEFAULT 0,
            recurring_rule_id TEXT,
            is_starred INTEGER NOT NULL DEFAULT 0,
            created_at_ms INTEGER NOT NULL
          )
        ''');
        await target.execute('''
          CREATE TABLE budgets (
            id TEXT PRIMARY KEY,
            category_id TEXT,
            subcategory TEXT,
            limit_amount REAL NOT NULL,
            alert_threshold REAL NOT NULL DEFAULT 0.8,
            rollover INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await target.execute('''
          CREATE TABLE recurring_rules (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            type TEXT NOT NULL,
            amount REAL NOT NULL,
            account_id TEXT NOT NULL,
            to_account_id TEXT,
            fee REAL NOT NULL DEFAULT 0,
            category_id TEXT,
            subcategory TEXT,
            note TEXT NOT NULL DEFAULT '',
            frequency TEXT NOT NULL,
            next_due_ms INTEGER NOT NULL,
            end_date_ms INTEGER,
            is_active INTEGER NOT NULL DEFAULT 1,
            icon_name TEXT,
            month_days TEXT NOT NULL DEFAULT ''
          )
        ''');
        await target.execute('''
          CREATE TABLE bookmarks (
            id TEXT PRIMARY KEY,
            label TEXT NOT NULL,
            type TEXT NOT NULL,
            amount REAL NOT NULL,
            account_id TEXT NOT NULL,
            to_account_id TEXT,
            category_id TEXT,
            subcategory TEXT,
            note TEXT NOT NULL DEFAULT '',
            sort_order INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await target.execute('''
          CREATE TABLE quick_notes (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            created_at_ms INTEGER NOT NULL,
            is_pinned INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await target.execute('''
          CREATE TABLE ledgr_meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
    );

    try {
      await out.transaction((txn) async {
        final batch = txn.batch();
        for (final r in accRows) {
          batch.insert('accounts', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in catRows) {
          batch.insert('categories', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in txRows) {
          batch.insert('transactions', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in budgetRows) {
          batch.insert('budgets', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in recRows) {
          batch.insert('recurring_rules', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in bmRows) {
          batch.insert('bookmarks', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in noteRows) {
          batch.insert('quick_notes', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final e in settings.entries) {
          batch.insert(
            'ledgr_meta',
            {'key': e.key, 'value': e.value},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
    } finally {
      await out.close();
    }
  }

  /// Restores a **Full Ledgr SQLite Backup** (`.db`) atomically and returns its `ledgr_meta` settings map.
  Future<({LedgrFullBackupData data, Map<String, String> settings})> importFullSqliteBackup(
    String inputPath, {
    Map<String, String> receiptPathMap = const {},
  }) async {
    final src = await openDatabase(inputPath, readOnly: true);
    try {
      final tableRows = await src.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
      final tables = tableRows.map((r) => (r['name'] ?? '').toString()).toSet();
      if (!tables.contains('accounts') || !tables.contains('transactions')) {
        if (tables.contains('INOUTCOME') && tables.contains('ASSETS')) {
          throw const FormatException(
            'This is a Realbyte Money Manager SQLite file! Use "Import from Money Manager (.sqlite)" instead.',
          );
        }
        throw const FormatException('This SQLite file is not a valid Ledgr backup.');
      }

      Future<List<Map<String, Object?>>> safe(String name) async =>
          tables.contains(name) ? src.query(name) : const [];

      final accounts = (await safe('accounts')).map(Account.fromMap).toList();
      final categories = (await safe('categories')).map(Category.fromMap).toList();
      final rawTxns = (await safe('transactions')).map(Txn.fromMap).toList();
      final transactions = receiptPathMap.isEmpty
          ? rawTxns
          : rawTxns.map((t) {
              final remapped = t.receiptPath != null ? receiptPathMap[t.receiptPath!] : null;
              return remapped != null ? t.copyWith(receiptPath: remapped) : t;
            }).toList();
      final budgets = (await safe('budgets')).map(Budget.fromMap).toList();
      final recurring = (await safe('recurring_rules')).map(RecurringRule.fromMap).toList();
      final bookmarks = (await safe('bookmarks')).map(Bookmark.fromMap).toList();
      final notes = (await safe('quick_notes')).map(QuickNote.fromMap).toList();
      final settings = <String, String>{};
      for (final r in await safe('ledgr_meta')) {
        final k = (r['key'] ?? '').toString();
        if (k.isNotEmpty) settings[k] = (r['value'] ?? '').toString();
      }

      final customGroups = <CustomAccountGroup>[];
      if (settings.containsKey('custom_account_groups')) {
        try {
          final list = jsonDecode(settings['custom_account_groups']!) as List;
          customGroups.addAll(
            list.map((e) => CustomAccountGroup.fromJson(Map<String, dynamic>.from(e as Map))),
          );
        } catch (_) {}
      }

      final backup = LedgrFullBackupData(
        accounts: accounts,
        categories: categories,
        transactions: transactions,
        budgets: budgets,
        recurringRules: recurring,
        bookmarks: bookmarks,
        quickNotes: notes,
        customAccountGroups: customGroups,
        settings: settings,
      );
      await replaceWithFullBackup(backup);
      return (data: backup, settings: settings);
    } finally {
      await src.close();
    }
  }
}
