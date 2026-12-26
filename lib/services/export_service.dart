import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';
import 'database_service.dart';
import 'ledgr_full_excel_service.dart';
import 'money_manager_excel_service.dart';
import 'money_manager_sqlite_service.dart';

class ExportService {
  static String _csvCell(String raw) {
    final escaped = raw.replaceAll('"', '""');
    return '"$escaped"';
  }

  static Future<String> shareCsvExport({
    required List<Txn> transactions,
    required Map<String, Account> accountMap,
    required Map<String, Category> categoryMap,
    required String currencyCode,
  }) async {
    final buf = StringBuffer();
    buf.writeln('Date,Time,Type,Account,To Account,Category,Subcategory,Amount,Fee,Currency,Note,Tag,Description');
    final df = DateFormat('yyyy-MM-dd');
    final tf = DateFormat('HH:mm');

    for (final tx in transactions) {
      final src = accountMap[tx.accountId]?.name ?? tx.accountId;
      final dst = tx.toAccountId != null ? (accountMap[tx.toAccountId]?.name ?? '') : '';
      final cat = tx.categoryId != null ? (categoryMap[tx.categoryId]?.name ?? '') : '';
      buf.writeln([
        df.format(tx.date),
        tf.format(tx.date),
        tx.type.name.toUpperCase(),
        _csvCell(src),
        _csvCell(dst),
        _csvCell(cat),
        _csvCell(tx.subcategory ?? ''),
        tx.amount.toStringAsFixed(2),
        tx.fee.toStringAsFixed(2),
        currencyCode,
        _csvCell(tx.note),
        _csvCell(tx.tag),
        _csvCell(tx.description),
      ].join(','));
    }

    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File(p.join(dir.path, 'ledgr_expenses_$stamp.csv'));
    await file.writeAsString(buf.toString());

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Ledgr Expense Export ($stamp)',
        text: 'Exported ${transactions.length} transactions from Ledgr.',
      ),
    );
    return file.path;
  }

  /// Generates and shares a Money Manager-compatible `.xlsx` workbook matching Realbyte's exact template.
  static Future<String> shareMoneyManagerExcel({
    required List<Txn> transactions,
    required Map<String, Account> accountMap,
    required Map<String, Category> categoryMap,
    required String currencyCode,
  }) async {
    final bytes = MoneyManagerExcelService.buildXlsx(
      transactions: transactions,
      accountMap: accountMap,
      categoryMap: categoryMap,
      currencyCode: currencyCode,
    );
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('dd-MM-yy-HHmm').format(DateTime.now());
    final file = File(p.join(dir.path, 'Money_Manager_$stamp.xlsx'));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'Money Manager Excel Export ($stamp)',
        text: 'Exported ${transactions.length} entries in exact Money Manager .xlsx template.',
      ),
    );
    return file.path;
  }

  /// Counts existing local receipt attachment files referenced by [transactions].
  static ({int count, int bytes}) countLocalReceipts(Iterable<Txn> transactions) {
    final seen = <String>{};
    int count = 0;
    int bytes = 0;
    for (final tx in transactions) {
      final path = tx.receiptPath;
      if (path == null || path.isEmpty || !seen.add(path)) continue;
      final f = File(path);
      if (f.existsSync()) {
        count++;
        bytes += f.lengthSync();
      }
    }
    return (count: count, bytes: bytes);
  }

  /// Packs a backup file ([payloadBytes], named [payloadName]) together with all existing local
  /// receipt files into a single `.zip` archive with a `manifest.json` path map.
  static Uint8List buildBackupZipWithMedia({
    required String payloadName,
    required Uint8List payloadBytes,
    required Iterable<Txn> transactions,
  }) {
    final archive = Archive();
    archive.addFile(ArchiveFile(payloadName, payloadBytes.length, payloadBytes));

    final usedNames = <String>{};
    final pathToEntry = <String, String>{};
    final seenPaths = <String>{};

    for (final tx in transactions) {
      final rp = tx.receiptPath;
      if (rp == null || rp.isEmpty || !seenPaths.add(rp)) continue;
      final f = File(rp);
      if (!f.existsSync()) continue;
      var base = p.basename(rp);
      if (base.isEmpty) base = 'rcpt_${usedNames.length}.bin';
      if (!usedNames.add(base)) {
        final stem = p.basenameWithoutExtension(base);
        final ext = p.extension(base);
        var idx = 1;
        while (!usedNames.add('${stem}_$idx$ext')) {
          idx++;
        }
        base = '${stem}_$idx$ext';
      }
      final entryPath = 'media/$base';
      final mediaBytes = f.readAsBytesSync();
      archive.addFile(ArchiveFile(entryPath, mediaBytes.length, mediaBytes));
      pathToEntry[rp] = entryPath;
    }

    final manifest = utf8.encode(jsonEncode({
      'format': payloadName,
      'mediaCount': pathToEntry.length,
      'mediaMap': pathToEntry,
    }));
    archive.addFile(ArchiveFile('manifest.json', manifest.length, manifest));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Extracts a `.zip` backup bundle into [receiptsDir], returning the payload bytes, payload name,
  /// and a map of original `receipt_path` -> newly extracted device file path.
  static ({
    String payloadName,
    Uint8List payloadBytes,
    Map<String, String> receiptPathMap,
  }) extractBackupZipWithMedia({
    required Uint8List zipBytes,
    required Directory receiptsDir,
  }) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    if (!receiptsDir.existsSync()) {
      receiptsDir.createSync(recursive: true);
    }

    ArchiveFile? payload;
    Map<String, dynamic> mediaMapRaw = const {};
    final extractedByEntry = <String, String>{};
    final extractedByBase = <String, String>{};

    for (final file in archive) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      if (name == 'manifest.json') {
        try {
          final parsed = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
          final mm = parsed['mediaMap'];
          if (mm is Map<String, dynamic>) mediaMapRaw = mm;
        } catch (_) {}
      } else if (name.startsWith('media/')) {
        final safeBase = p.basename(name);
        if (safeBase.isEmpty) continue;
        final dest = File(p.join(receiptsDir.path, safeBase));
        dest.writeAsBytesSync(file.content as List<int>, flush: true);
        extractedByEntry[name] = dest.path;
        extractedByBase[safeBase] = dest.path;
      } else if (name.endsWith('.db') ||
          name.endsWith('.sqlite') ||
          name.endsWith('.xlsx') ||
          name.endsWith('.json')) {
        payload = file;
      }
    }

    if (payload == null) {
      throw const FormatException('ZIP archive does not contain a Ledgr backup (.db, .xlsx, or .json).');
    }

    final receiptPathMap = <String, String>{};
    for (final e in mediaMapRaw.entries) {
      final entryPath = e.value.toString();
      final mapped = extractedByEntry[entryPath] ?? extractedByBase[p.basename(entryPath)];
      if (mapped != null) {
        receiptPathMap[e.key] = mapped;
      }
    }

    return (
      payloadName: payload.name,
      payloadBytes: Uint8List.fromList(payload.content as List<int>),
      receiptPathMap: receiptPathMap,
    );
  }

  /// Generates and shares a **Full Ledgr Backup (`.xlsx`, or `.zip` when [includeMedia] is true)**.
  static Future<String> shareFullBackupExcel(
    LedgrFullBackupData data, {
    bool includeMedia = false,
  }) async {
    final xlsxBytes = LedgrFullExcelService.buildFullBackupXlsx(data);
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('dd-MM-yy-HHmm').format(DateTime.now());

    if (includeMedia) {
      final zipBytes = buildBackupZipWithMedia(
        payloadName: 'backup.xlsx',
        payloadBytes: xlsxBytes,
        transactions: data.transactions,
      );
      final file = File(p.join(dir.path, 'Ledgr_Full_Backup_Media_$stamp.zip'));
      await file.writeAsBytes(zipBytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: 'Ledgr Full Backup + Media ($stamp)',
          text: 'Full Ledgr Excel backup + media attachments (${data.transactions.length} transactions).',
        ),
      );
      return file.path;
    }

    final file = File(p.join(dir.path, 'Ledgr_Full_Backup_$stamp.xlsx'));
    await file.writeAsBytes(xlsxBytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'Ledgr Full Backup ($stamp)',
        text: 'Full Ledgr backup (${data.transactions.length} transactions, ${data.accounts.length} accounts, budgets, rules, notes & settings).',
      ),
    );
    return file.path;
  }

  /// Opens native picker for a Money Manager `.xlsx` file and parses it in memory.
  static Future<MoneyManagerImportResult?> pickAndParseMoneyManagerExcel() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Money Manager Excel (.xlsx)',
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return MoneyManagerExcelService.parseXlsx(bytes);
  }

  /// Opens native picker for a **Ledgr Full Backup** (`.xlsx`, `.json`, or `.zip` with media).
  static Future<LedgrFullBackupData?> pickAndParseFullBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Ledgr Full Backup (.xlsx, .json, or .zip)',
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'json', 'zip'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final ext = (picked.extension ?? p.extension(picked.name)).toLowerCase().replaceAll('.', '');

    if (ext == 'zip') {
      final docsDir = await getApplicationDocumentsDirectory();
      final extracted = extractBackupZipWithMedia(
        zipBytes: Uint8List.fromList(bytes),
        receiptsDir: Directory(p.join(docsDir.path, 'receipts')),
      );
      final innerExt = p.extension(extracted.payloadName).toLowerCase();
      final parsed = innerExt == '.json'
          ? LedgrFullExcelService.parseFullBackupJson(String.fromCharCodes(extracted.payloadBytes))
          : LedgrFullExcelService.parseFullBackupXlsx(extracted.payloadBytes);
      if (extracted.receiptPathMap.isEmpty) return parsed;
      return LedgrFullBackupData(
        accounts: parsed.accounts,
        categories: parsed.categories,
        transactions: parsed.transactions.map((t) {
          final remapped = t.receiptPath != null ? extracted.receiptPathMap[t.receiptPath!] : null;
          return remapped != null ? t.copyWith(receiptPath: remapped) : t;
        }).toList(),
        budgets: parsed.budgets,
        recurringRules: parsed.recurringRules,
        bookmarks: parsed.bookmarks,
        quickNotes: parsed.quickNotes,
        customAccountGroups: parsed.customAccountGroups,
        settings: parsed.settings,
      );
    }

    if (ext == 'json') {
      return LedgrFullExcelService.parseFullBackupJson(String.fromCharCodes(bytes));
    }
    return LedgrFullExcelService.parseFullBackupXlsx(bytes);
  }

  /// Generates and shares a **Full Ledgr SQLite Backup** (`.db`, or `.zip` when [includeMedia] is true).
  static Future<String> shareFullBackupSqlite({
    required Map<String, String> settings,
    required int txCount,
    List<Txn> transactions = const [],
    bool includeMedia = false,
  }) async {
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('dd-MM-yy-HHmm').format(DateTime.now());
    final dbPath = p.join(dir.path, 'Ledgr_Full_Backup_$stamp.db');
    await DatabaseService.instance.exportFullSqliteBackup(
      outputPath: dbPath,
      settings: settings,
    );

    if (includeMedia) {
      final dbBytes = await File(dbPath).readAsBytes();
      final zipBytes = buildBackupZipWithMedia(
        payloadName: 'backup.db',
        payloadBytes: dbBytes,
        transactions: transactions,
      );
      final zipPath = p.join(dir.path, 'Ledgr_Full_Backup_Media_$stamp.zip');
      await File(zipPath).writeAsBytes(zipBytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(zipPath, mimeType: 'application/zip')],
          subject: 'Ledgr Full SQLite Backup + Media ($stamp)',
          text: 'Lossless Ledgr SQLite backup + media attachments ($txCount transactions).',
        ),
      );
      return zipPath;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(dbPath, mimeType: 'application/octet-stream')],
        subject: 'Ledgr Full SQLite Backup ($stamp)',
        text: 'Lossless Ledgr SQLite backup ($txCount transactions + all accounts, rules, notes & settings).',
      ),
    );
    return dbPath;
  }

  /// Generates and shares a **Realbyte Money Manager SQLite Backup** (`money_android_YYYYMMDD.sqlite`, `user_version=19`).
  static Future<String> shareMoneyManagerSqlite({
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
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final outPath = p.join(dir.path, 'money_android_$stamp.sqlite');
    await MoneyManagerSqliteService.exportToFilePath(
      outputPath: outPath,
      accounts: accounts,
      customAccountGroups: customAccountGroups,
      accountGroupOrder: accountGroupOrder,
      categories: categories,
      transactions: transactions,
      budgets: budgets,
      recurringRules: recurringRules,
      bookmarks: bookmarks,
      quickNotes: quickNotes,
      customCurrencies: customCurrencies,
      primaryCurrency: primaryCurrency,
      monthStartDay: monthStartDay,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(outPath, mimeType: 'application/octet-stream')],
        subject: 'Money Manager SQLite Export ($stamp)',
        text: 'Exported ${transactions.length} transactions & ${accounts.length} accounts in Money Manager SQLite format.',
      ),
    );
    return outPath;
  }

  /// Copies a user-picked `.sqlite` / `.db` / `.mmbak` file into temp storage so `sqflite` can read it reliably.
  /// Uses `FileType.any` because Android's DocumentsProvider often hides `.sqlite`/`.mmbak` under `FileType.custom`.
  static Future<String?> _pickSqliteToTempFile(String dialogTitle, String tempPrefix) async {
    final picked = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: FileType.any,
    );
    if (picked == null) return null;
    final dir = await getTemporaryDirectory();
    final dest = File(p.join(dir.path, '${tempPrefix}_${DateTime.now().millisecondsSinceEpoch}.sqlite'));
    if (picked.path != null && await File(picked.path!).exists()) {
      await File(picked.path!).copy(dest.path);
    } else {
      final bytes = await picked.readAsBytes();
      await dest.writeAsBytes(bytes, flush: true);
    }
    return dest.path;
  }

  /// Opens native file picker for a Realbyte Money Manager SQLite backup (`.sqlite` / `.db` / `.mmbak`) and parses it.
  static Future<MoneyManagerSqliteData?> pickAndParseMoneyManagerSqlite() async {
    final tempPath = await _pickSqliteToTempFile(
      'Select Money Manager SQLite (.sqlite / .db / .mmbak)',
      'mm_import',
    );
    if (tempPath == null) return null;
    try {
      return await MoneyManagerSqliteService.importFromFilePath(tempPath);
    } finally {
      try {
        await File(tempPath).delete();
      } catch (_) {}
    }
  }

  /// Opens native file picker for a Full Ledgr SQLite backup (`.db`, `.sqlite`, or `.zip` with media)
  /// and returns the extracted database temp path plus any remapped receipt attachment paths.
  static Future<({String tempPath, Map<String, String> receiptPathMap})?>
      pickLedgrSqliteBackupBundle() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Ledgr Full Backup (.db, .sqlite, or .zip)',
      type: FileType.any,
    );
    if (picked == null) return null;
    final dir = await getTemporaryDirectory();
    final dest = File(p.join(dir.path, 'ledgr_restore_${DateTime.now().millisecondsSinceEpoch}.sqlite'));

    final bytes = (picked.path != null && await File(picked.path!).exists())
        ? await File(picked.path!).readAsBytes()
        : await picked.readAsBytes();

    final isZip = (picked.extension ?? p.extension(picked.name)).toLowerCase().contains('zip') ||
        (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B);
    if (isZip) {
      final docsDir = await getApplicationDocumentsDirectory();
      final extracted = extractBackupZipWithMedia(
        zipBytes: Uint8List.fromList(bytes),
        receiptsDir: Directory(p.join(docsDir.path, 'receipts')),
      );
      await dest.writeAsBytes(extracted.payloadBytes, flush: true);
      return (tempPath: dest.path, receiptPathMap: extracted.receiptPathMap);
    }

    await dest.writeAsBytes(bytes, flush: true);
    return (tempPath: dest.path, receiptPathMap: const <String, String>{});
  }

  /// Opens native file picker for a Full Ledgr SQLite backup (`.db` / `.sqlite`) and returns its temp path.
  static Future<String?> pickLedgrSqliteBackupTempPath() async {
    final b = await pickLedgrSqliteBackupBundle();
    return b?.tempPath;
  }

  static Future<String> shareJsonBackup() async {
    final json = await DatabaseService.instance.exportJsonBackup();
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File(p.join(dir.path, 'ledgr_backup_$stamp.json'));
    await file.writeAsString(json);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Ledgr Full Backup ($stamp)',
        text: 'Ledgr backup file ($stamp).',
      ),
    );
    return file.path;
  }

  /// Opens native picker for a Ledgr JSON backup and restores it.
  static Future<int?> pickAndRestoreJsonBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Ledgr JSON backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final content = String.fromCharCodes(bytes);
    return DatabaseService.instance.importJsonBackup(content);
  }

  /// Lets the user attach a receipt image/file and copies it safely into app storage.
  static Future<String?> pickAndStoreReceipt() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Attach Receipt',
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    );
    if (picked == null) return null;
    final docsDir = await getApplicationDocumentsDirectory();
    final receiptDir = Directory(p.join(docsDir.path, 'receipts'));
    if (!await receiptDir.exists()) {
      await receiptDir.create(recursive: true);
    }
    final ext = picked.extension ?? 'jpg';
    final destPath = p.join(
      receiptDir.path,
      'rcpt_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    final bytes = await picked.readAsBytes();
    await File(destPath).writeAsBytes(bytes);
    return destPath;
  }
}
