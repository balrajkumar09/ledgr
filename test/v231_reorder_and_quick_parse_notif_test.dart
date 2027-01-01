import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';

void main() {
  group('Bookmark sortOrder & copyWith', () {
    test('defaults sortOrder to 0 when absent in map', () {
      final bm = Bookmark.fromMap({
        'id': 'bm_1',
        'label': 'Chai',
        'type': 'expense',
        'amount': 20,
        'account_id': 'acc_cash',
        'note': 'Chai',
      });
      expect(bm.sortOrder, 0);
      expect(bm.label, 'Chai');
    });

    test('serializes and copies sortOrder and nullable fields cleanly', () {
      const bm = Bookmark(
        id: 'bm_2',
        label: 'Metro',
        type: TxnType.expense,
        amount: 40,
        accountId: 'acc_hdfc',
        categoryId: 'cat_transport',
        subcategory: 'Metro',
        note: 'Metro card',
        sortOrder: 3,
      );
      final moved = bm.copyWith(sortOrder: 0, subcategory: null);
      expect(moved.sortOrder, 0);
      expect(moved.subcategory, isNull);
      expect(moved.categoryId, 'cat_transport');

      final roundTrip = Bookmark.fromMap(moved.toMap());
      expect(roundTrip.sortOrder, 0);
      expect(roundTrip.label, 'Metro');
      expect(roundTrip.subcategory, isNull);
    });
  });

  group('Full Excel backup preserves Bookmark sort_order', () {
    test('round-trips reordered bookmarks in sortOrder', () {
      const data = LedgrFullBackupData(
        accounts: [
          Account(
            id: 'acc_1',
            name: 'Cash',
            group: AccountGroup.cash,
            balance: 1000,
            colorValue: 0xFF10B981,
            iconName: 'wallet',
          ),
        ],
        categories: [
          Category(
            id: 'cat_food',
            name: 'Food',
            type: TxnType.expense,
            iconName: 'restaurant',
            colorValue: 0xFFEF4444,
            sortOrder: 2,
            subcategories: ['Lunch', 'Coffee'],
            subcategoryIcons: {'Coffee': 'local_cafe', 'Lunch': 'restaurant'},
          ),
        ],
        transactions: [],
        budgets: [],
        recurringRules: [],
        bookmarks: [
          Bookmark(
            id: 'bm_b',
            label: 'Auto',
            type: TxnType.expense,
            amount: 60,
            accountId: 'acc_1',
            categoryId: 'cat_food',
            sortOrder: 0,
          ),
          Bookmark(
            id: 'bm_a',
            label: 'Chai',
            type: TxnType.expense,
            amount: 20,
            accountId: 'acc_1',
            categoryId: 'cat_food',
            sortOrder: 1,
          ),
        ],
        quickNotes: [],
        customAccountGroups: [],
        settings: {'quick_parse_notif_enabled': '1'},
      );

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(data);
      final decoded = LedgrFullExcelService.parseFullBackupXlsx(bytes);

      expect(decoded.bookmarks.length, 2);
      expect(decoded.bookmarks[0].id, 'bm_b');
      expect(decoded.bookmarks[0].sortOrder, 0);
      expect(decoded.bookmarks[1].id, 'bm_a');
      expect(decoded.bookmarks[1].sortOrder, 1);
      expect(decoded.settings['quick_parse_notif_enabled'], '1');

      // Subcategory order & icon lookup stay intact after reorder
      final cat = decoded.categories.single;
      expect(cat.sortOrder, 2);
      expect(cat.subcategories, ['Lunch', 'Coffee']);
      expect(cat.iconForSub('Coffee'), 'local_cafe');
      expect(cat.iconForSub('Lunch'), 'restaurant');
    });
  });

  group('Category & subcategory reorder preserves icons', () {
    test('reordering subcategories list keeps icon mapping synced', () {
      const cat = Category(
        id: 'cat_food',
        name: 'Food',
        type: TxnType.expense,
        iconName: 'restaurant',
        colorValue: 0xFFEF4444,
        subcategories: ['Breakfast', 'Lunch', 'Coffee'],
        subcategoryIcons: {
          'Breakfast': 'bakery_dining',
          'Lunch': 'restaurant',
          'Coffee': 'local_cafe',
        },
      );
      final next = List<String>.from(cat.subcategories);
      final moved = next.removeAt(2);
      next.insert(0, moved);
      final updated = cat.copyWith(subcategories: next);

      expect(updated.subcategories, ['Coffee', 'Breakfast', 'Lunch']);
      expect(updated.iconForSub('Coffee'), 'local_cafe');
      expect(updated.iconForSub('Breakfast'), 'bakery_dining');
      expect(updated.iconForSub('Lunch'), 'restaurant');
    });
  });

  group('Version & DB schema sync guards', () {
    test('BackupMetadata.CURRENT_DB_SCHEMA_VERSION matches DatabaseService version', () {
      final dbSrc = File('lib/services/database_service.dart').readAsStringSync();
      final metaSrc = File('android/app/src/main/kotlin/app/ledgr/ledgr/backup/BackupMetadata.kt').readAsStringSync();
      final dbVer = RegExp(r'version:\s*(\d+),').firstMatch(dbSrc)!.group(1)!;
      final metaVer = RegExp(r'CURRENT_DB_SCHEMA_VERSION\s*=\s*(\d+)').firstMatch(metaSrc)!.group(1)!;
      expect(metaVer, dbVer);
    });

    test('Settings footer version matches pubspec.yaml version name', () {
      final pubSrc = File('pubspec.yaml').readAsStringSync();
      final moreSrc = File('lib/screens/more_screen.dart').readAsStringSync();
      final pubVer = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true).firstMatch(pubSrc)!.group(1)!;
      expect(moreSrc.contains("'LEDGR v$pubVer'"), isTrue, reason: 'Expected LEDGR v$pubVer in more_screen.dart');
    });
  });
}
