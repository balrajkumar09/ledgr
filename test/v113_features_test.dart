import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/formatters.dart';

void main() {
  group('v1.13.0 Money Manager SQLite export Android compatibility', () {
    test('idempotently creates schema even when android_metadata already exists (Android sqflite behavior)', () async {
      final src = File('lib/services/money_manager_sqlite_service.dart').readAsStringSync();
      final schemaStart = src.indexOf('static Future<void> _createMoneyManagerSchema');
      expect(schemaStart, greaterThan(-1));
      final schemaBlock = src.substring(schemaStart);

      final stmtRegex = RegExp(r"'(CREATE [^']+)'");
      final stmts = stmtRegex.allMatches(schemaBlock).map((m) => m.group(1)!).toList();
      expect(stmts.length, greaterThan(30));
      for (final s in stmts) {
        expect(s.contains('IF NOT EXISTS'), isTrue, reason: 'Missing IF NOT EXISTS in: $s');
      }

      // Execute every DDL statement inside Python sqlite3 AFTER pre-creating android_metadata
      // exactly like Android SQLiteDatabase.openOrCreateDatabase() does!
      final tmp = await Directory.systemTemp.createTemp('ledgr_mm_ddl_');
      addTearDown(() => tmp.delete(recursive: true));
      final scriptFile = File('${tmp.path}/check.py');
      final ddlLines = stmts.map((s) => '    ${_pyString(s)},').join('\n');
      scriptFile.writeAsStringSync('''
import sqlite3
con = sqlite3.connect(':memory:')
con.execute('CREATE TABLE android_metadata (locale TEXT)')
con.execute("INSERT INTO android_metadata (locale) VALUES ('en_US')")
stmts = [
$ddlLines
]
for s in stmts:
    con.execute(s)
con.execute('DELETE FROM android_metadata')
con.execute("INSERT INTO android_metadata (locale) VALUES ('en_IN')")
row = con.execute('SELECT locale FROM android_metadata').fetchall()
assert row == [('en_IN',)], f'Unexpected metadata: {row}'
print('OK', len(stmts))
''');
      final res = await Process.run('python3', [scriptFile.path]);
      expect(res.exitCode, 0, reason: res.stderr.toString());
      expect(res.stdout.toString().trim(), startsWith('OK'));
    });
  });

  group('v1.13.0 Tags parsing, normalization & filter model', () {
    test('parseTags and joinTags strip #, trim, and deduplicate case-insensitively', () {
      expect(parseTags(''), isEmpty);
      expect(parseTags('   , ,  '), isEmpty);
      expect(parseTags('#Goa, friends, goa , #Office , Friends'), ['Goa', 'friends', 'Office']);
      expect(joinTags(['#Trip', 'trip', '  Food  ']), 'Trip, Food');
    });

    test('TxFilter.tags participates in isEmpty, activeCount, and copyWith', () {
      const empty = TxFilter();
      expect(empty.isEmpty, isTrue);
      expect(empty.activeCount, 0);

      final withTags = empty.copyWith(tags: ['Goa', 'Friends']);
      expect(withTags.isEmpty, isFalse);
      expect(withTags.activeCount, 2);

      final cleared = withTags.copyWith(tags: const []);
      expect(cleared.isEmpty, isTrue);
      expect(cleared.activeCount, 0);
    });
  });
}

String _pyString(String s) => "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
