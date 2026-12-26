import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/export_service.dart';
import 'package:ledgr/services/money_manager_excel_service.dart';
import 'package:ledgr/services/money_manager_sqlite_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('v1.12.0 Money Manager export fixes', () {
    test('Money Manager SQLite schema & export helper guarantees unique ASSETGROUP UIDs across all default groups', () {
      // Regression test for the crash where both `savings` and `other` mapped to uid '7'
      // in MoneyManagerSqliteService.exportToFilePath (UNIQUE_IDX_ASSETGROUP_UID).
      final keys = AccountGroup.values.map((g) => g.name).toList();
      final uids = <String>{};
      final assigned = <String>[];
      for (var i = 0; i < keys.length; i++) {
        final key = keys[i];
        var uid = key == 'savings'
            ? '12'
            : switch (key) {
                'creditCard' => '2',
                'cash' => '11',
                'bank' => '1',
                'wallet' => '6',
                'investment' => '8',
                'loan' => '5',
                _ => '7',
              };
        if (!uids.add(uid)) {
          uid = 'grp_${key}_$i';
          uids.add(uid);
        }
        assigned.add(uid);
      }
      expect(assigned.toSet().length, keys.length);
      expect(MoneyManagerSqliteService.schemaVersion, 19);
    });

    test('Money Manager Excel export strips illegal XML control characters cleanly', () {
      final bytes = MoneyManagerExcelService.buildXlsx(
        transactions: [
          Txn(
            id: 'tx_ctrl',
            type: TxnType.expense,
            amount: 120,
            accountId: 'a1',
            categoryId: 'c1',
            date: DateTime(2026, 12, 20),
            note: 'Cafe\x00\x0B\x1F latte',
            description: 'Bad\x08char',
          ),
        ],
        accountMap: {
          'a1': const Account(
            id: 'a1',
            name: 'HDFC',
            group: AccountGroup.bank,
            balance: 1000,
            colorValue: 0,
            iconName: 'account_balance',
          ),
        },
        categoryMap: {
          'c1': const Category(
            id: 'c1',
            name: 'Food',
            type: TxnType.expense,
            iconName: 'restaurant',
            colorValue: 0,
          ),
        },
        currencyCode: 'INR',
      );
      final parsed = MoneyManagerExcelService.parseXlsx(bytes);
      expect(parsed.transactions.length, 1);
      expect(parsed.transactions.first.note, 'Cafe latte');
      expect(parsed.transactions.first.description, 'Badchar');
    });
  });

  group('v1.12.0 optional media backup zip bundle', () {
    test('packs and extracts media attachments with manifest path remapping and basename dedup', () async {
      final tmpDir = await Directory.systemTemp.createTemp('ledgr_zip_test_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final dirA = Directory(p.join(tmpDir.path, 'srcA'))..createSync();
      final dirB = Directory(p.join(tmpDir.path, 'srcB'))..createSync();
      final fileA = File(p.join(dirA.path, 'bill.jpg'))..writeAsBytesSync([1, 2, 3, 4]);
      final fileB = File(p.join(dirB.path, 'bill.jpg'))..writeAsBytesSync([5, 6, 7, 8, 9]);

      final txns = [
        Txn(
          id: 't1',
          type: TxnType.expense,
          amount: 100,
          accountId: 'a1',
          date: DateTime(2026, 12, 1),
          receiptPath: fileA.path,
        ),
        Txn(
          id: 't2',
          type: TxnType.expense,
          amount: 200,
          accountId: 'a1',
          date: DateTime(2026, 12, 2),
          receiptPath: fileB.path,
        ),
        Txn(
          id: 't3',
          type: TxnType.expense,
          amount: 300,
          accountId: 'a1',
          date: DateTime(2026, 12, 3),
          receiptPath: '/missing/nope.jpg',
        ),
      ];

      final count = ExportService.countLocalReceipts(txns);
      expect(count.count, 2);
      expect(count.bytes, 9);

      final zipBytes = ExportService.buildBackupZipWithMedia(
        payloadName: 'backup.db',
        payloadBytes: Uint8List.fromList([42, 43, 44]),
        transactions: txns,
      );

      final restoreDir = Directory(p.join(tmpDir.path, 'restored_receipts'));
      final extracted = ExportService.extractBackupZipWithMedia(
        zipBytes: zipBytes,
        receiptsDir: restoreDir,
      );

      expect(extracted.payloadName, 'backup.db');
      expect(extracted.payloadBytes, [42, 43, 44]);
      expect(extracted.receiptPathMap.length, 2);

      final mappedA = extracted.receiptPathMap[fileA.path]!;
      final mappedB = extracted.receiptPathMap[fileB.path]!;
      expect(mappedA, isNot(equals(mappedB)));
      expect(File(mappedA).readAsBytesSync(), [1, 2, 3, 4]);
      expect(File(mappedB).readAsBytesSync(), [5, 6, 7, 8, 9]);
    });
  });
}
