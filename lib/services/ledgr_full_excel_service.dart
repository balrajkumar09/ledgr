import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import '../models/models.dart';

/// Complete Ledgr backup payload capturing every entity, feature, and preference.
class LedgrFullBackupData {
  const LedgrFullBackupData({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.budgets,
    required this.recurringRules,
    required this.bookmarks,
    required this.quickNotes,
    required this.customAccountGroups,
    required this.settings,
  });

  final List<Account> accounts;
  final List<Category> categories;
  final List<Txn> transactions;
  final List<Budget> budgets;
  final List<RecurringRule> recurringRules;
  final List<Bookmark> bookmarks;
  final List<QuickNote> quickNotes;
  final List<CustomAccountGroup> customAccountGroups;
  final Map<String, String> settings;
}

/// Multi-sheet OpenXML `.xlsx` backup & restore preserving **100%** of Ledgr data:
/// - `Transactions` (incl. fee, description, tag, receipt path, recurring link)
/// - `Accounts` (incl. disabled flag, limits, bill/due days, custom groups, skins, order)
/// - `Categories` (incl. subcategories, icons, colors, order)
/// - `Budgets` (incl. subcategory budgets, thresholds, rollover)
/// - `Recurring`
/// - `Bookmarks`
/// - `Notes`
/// - `CustomTypes`
/// - `Settings`
class LedgrFullExcelService {
  LedgrFullExcelService._();

  static const _txHeaders = [
    'id',
    'type',
    'amount',
    'account_id',
    'to_account_id',
    'fee',
    'category_id',
    'subcategory',
    'date_ms',
    'date_iso',
    'note',
    'description',
    'tag',
    'currency',
    'original_amount',
    'receipt_path',
    'is_recurring_instance',
    'recurring_rule_id',
    'is_starred',
    'created_at_ms',
  ];

  static const _accHeaders = [
    'id',
    'name',
    'account_group',
    'balance',
    'color_value',
    'icon_name',
    'currency',
    'last_four',
    'credit_limit',
    'billing_day',
    'payment_due_day',
    'include_in_total',
    'is_disabled',
    'logo_key',
    'default_pay_account_id',
    'opening_balance',
    'last_verified_at_ms',
    'verify_valid_days',
    'min_balance',
    'note',
    'sort_order',
    'skin_index',
  ];

  static const _catHeaders = [
    'id',
    'name',
    'type',
    'icon_name',
    'color_value',
    'sort_order',
    'subcategories',
    'sub_icons',
  ];

  static const _budgetHeaders = [
    'id',
    'category_id',
    'subcategory',
    'limit_amount',
    'alert_threshold',
    'rollover',
  ];

  static const _recHeaders = [
    'id',
    'title',
    'type',
    'amount',
    'account_id',
    'to_account_id',
    'fee',
    'category_id',
    'subcategory',
    'note',
    'frequency',
    'next_due_ms',
    'end_date_ms',
    'is_active',
    'icon_name',
    'month_days',
  ];

  static const _bmHeaders = [
    'id',
    'label',
    'type',
    'amount',
    'account_id',
    'to_account_id',
    'category_id',
    'subcategory',
    'note',
    'sort_order',
  ];

  static const _noteHeaders = [
    'id',
    'title',
    'body',
    'created_at_ms',
    'is_pinned',
  ];

  static const _customTypeHeaders = [
    'id',
    'name',
    'iconName',
    'isLiability',
  ];

  static const _settingsHeaders = ['key', 'value'];

  static Uint8List buildFullBackupXlsx(LedgrFullBackupData data) {
    final sheets = <({String name, List<String> headers, List<List<Object?>> rows})>[
      (
        name: 'Transactions',
        headers: _txHeaders,
        rows: data.transactions.map((t) {
          final m = t.toMap();
          return _txHeaders.map((h) => h == 'date_iso' ? t.date.toIso8601String() : m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Accounts',
        headers: _accHeaders,
        rows: data.accounts.map((a) {
          final m = a.toMap();
          return _accHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Categories',
        headers: _catHeaders,
        rows: data.categories.map((c) {
          final m = c.toMap();
          return _catHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Budgets',
        headers: _budgetHeaders,
        rows: data.budgets.map((b) {
          final m = b.toMap();
          return _budgetHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Recurring',
        headers: _recHeaders,
        rows: data.recurringRules.map((r) {
          final m = r.toMap();
          return _recHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Bookmarks',
        headers: _bmHeaders,
        rows: data.bookmarks.map((b) {
          final m = b.toMap();
          return _bmHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'Notes',
        headers: _noteHeaders,
        rows: data.quickNotes.map((n) {
          final m = n.toMap();
          return _noteHeaders.map((h) => m[h]).toList();
        }).toList(),
      ),
      (
        name: 'CustomTypes',
        headers: _customTypeHeaders,
        rows: data.customAccountGroups
            .map((g) => [g.id, g.name, g.iconName, g.isLiability ? 1 : 0])
            .toList(),
      ),
      (
        name: 'Settings',
        headers: _settingsHeaders,
        rows: data.settings.entries.map((e) => <Object?>[e.key, e.value]).toList(),
      ),
    ];

    final sharedStrings = <String>[];
    final ssIndex = <String, int>{};
    int ss(String s) => ssIndex.putIfAbsent(s, () {
          sharedStrings.add(s);
          return sharedStrings.length - 1;
        });

    final archive = Archive();
    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    for (var si = 0; si < sheets.length; si++) {
      final sheet = sheets[si];
      final buf = StringBuffer();
      buf.write('<?xml version="1.0" encoding="UTF-8"?>');
      buf.write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');

      buf.write('<row r="1">');
      for (var c = 0; c < sheet.headers.length; c++) {
        buf.write('<c r="${_colLetter(c)}1" s="1" t="s"><v>${ss(sheet.headers[c])}</v></c>');
      }
      buf.write('</row>');

      for (var ri = 0; ri < sheet.rows.length; ri++) {
        final rowIdx = ri + 2;
        final row = sheet.rows[ri];
        buf.write('<row r="$rowIdx">');
        for (var ci = 0; ci < row.length; ci++) {
          final v = row[ci];
          if (v == null) continue;
          final ref = '${_colLetter(ci)}$rowIdx';
          if (v is num) {
            buf.write('<c r="$ref" t="n"><v>$v</v></c>');
          } else {
            buf.write('<c r="$ref" t="s"><v>${ss(v.toString())}</v></c>');
          }
        }
        buf.write('</row>');
      }
      buf.write('</sheetData></worksheet>');
      addXml('xl/worksheets/sheet${si + 1}.xml', buf.toString());
    }

    final ssBuf = StringBuffer();
    ssBuf.write('<?xml version="1.0" encoding="UTF-8"?>');
    ssBuf.write(
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'count="${sharedStrings.length}" uniqueCount="${sharedStrings.length}">',
    );
    for (final s in sharedStrings) {
      ssBuf.write('<si><t xml:space="preserve">${_escapeXml(s)}</t></si>');
    }
    ssBuf.write('</sst>');
    addXml('xl/sharedStrings.xml', ssBuf.toString());

    final overrides = StringBuffer();
    for (var i = 0; i < sheets.length; i++) {
      overrides.write(
        '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    addXml(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '$overrides'
          '</Types>',
    );

    addXml(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
    );

    final wbSheets = StringBuffer();
    final wbRels = StringBuffer();
    wbRels.write('<Relationship Id="rId1" Target="sharedStrings.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings"/>');
    wbRels.write('<Relationship Id="rId2" Target="styles.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"/>');
    for (var i = 0; i < sheets.length; i++) {
      final rid = 'rId${i + 3}';
      wbSheets.write('<sheet name="${sheets[i].name}" sheetId="${i + 1}" r:id="$rid"/>');
      wbRels.write('<Relationship Id="$rid" Target="worksheets/sheet${i + 1}.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"/>');
    }

    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<workbookPr date1904="false"/><sheets>$wbSheets</sheets></workbook>',
    );
    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="no"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$wbRels</Relationships>',
    );
    addXml(
      'xl/styles.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
          '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
          '<fill><patternFill patternType="solid"><fgColor rgb="D9E1F2"/></patternFill></fill></fills>'
          '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
          '<border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
          '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/></cellXfs>'
          '</styleSheet>',
    );

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Parses a Ledgr Full Backup `.xlsx` file.
  static LedgrFullBackupData parseFullBackupXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    final sharedStrings = <String>[];
    final ssFile = archive.findFile('xl/sharedStrings.xml');
    if (ssFile != null) {
      final ssXml = XmlDocument.parse(utf8.decode(ssFile.content as List<int>));
      for (final si in ssXml.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        sharedStrings.add(buf.toString());
      }
    }

    final wbFile = archive.findFile('xl/workbook.xml');
    if (wbFile == null) {
      throw const FormatException('Not a valid Excel workbook.');
    }
    final wbXml = XmlDocument.parse(utf8.decode(wbFile.content as List<int>));
    final sheetMap = <String, String>{};
    final sheetNodes = wbXml.findAllElements('sheet').toList();
    for (var i = 0; i < sheetNodes.length; i++) {
      final name = sheetNodes[i].getAttribute('name') ?? '';
      sheetMap[name.toLowerCase()] = 'xl/worksheets/sheet${i + 1}.xml';
    }

    if (!sheetMap.containsKey('transactions') || !sheetMap.containsKey('accounts')) {
      throw const FormatException(
        'This file is not a Ledgr Full Backup. Use "Import from Money Manager (.xlsx)" for single-sheet Money Manager files.',
      );
    }

    List<Map<String, String>> readSheet(String name) {
      final path = sheetMap[name.toLowerCase()];
      if (path == null) return const [];
      final file = archive.findFile(path);
      if (file == null) return const [];
      final xml = XmlDocument.parse(utf8.decode(file.content as List<int>));
      final rows = xml.findAllElements('row').toList();
      if (rows.length < 2) return const [];

      Map<String, String> readCells(XmlElement row) {
        final out = <String, String>{};
        for (final cell in row.findElements('c')) {
          final col = _extractColLetters(cell.getAttribute('r') ?? '');
          if (col.isEmpty) continue;
          final t = cell.getAttribute('t') ?? '';
          String val = '';
          if (t == 's') {
            final idx = int.tryParse(cell.getElement('v')?.innerText.trim() ?? '');
            if (idx != null && idx >= 0 && idx < sharedStrings.length) {
              val = sharedStrings[idx];
            }
          } else if (t == 'inlineStr') {
            final buf = StringBuffer();
            for (final el in cell.findAllElements('t')) {
              buf.write(el.innerText);
            }
            val = buf.toString();
          } else {
            val = cell.getElement('v')?.innerText ?? '';
          }
          out[col] = val;
        }
        return out;
      }

      final headerCells = readCells(rows.first);
      final out = <Map<String, String>>[];
      for (var i = 1; i < rows.length; i++) {
        final rowCells = readCells(rows[i]);
        final map = <String, String>{};
        for (final h in headerCells.entries) {
          final v = rowCells[h.key];
          if (v != null) map[h.value] = v;
        }
        if (map.isNotEmpty) out.add(map);
      }
      return out;
    }

    int asInt(String? s, [int fallback = 0]) =>
        int.tryParse(s ?? '') ?? double.tryParse(s ?? '')?.round() ?? fallback;
    int? asOptInt(String? s) =>
        (s == null || s.isEmpty) ? null : (int.tryParse(s) ?? double.tryParse(s)?.round());
    double asDouble(String? s, [double fallback = 0]) => double.tryParse(s ?? '') ?? fallback;
    double? asOptDouble(String? s) => (s == null || s.isEmpty) ? null : double.tryParse(s);
    String? asOptStr(String? s) => (s == null || s.isEmpty) ? null : s;

    final accounts = readSheet('Accounts').map((m) => Account.fromMap({
          'id': m['id'] ?? '',
          'name': m['name'] ?? '',
          'account_group': m['account_group'] ?? 'other',
          'balance': asDouble(m['balance']),
          'color_value': asInt(m['color_value'], 0xFF38BDF8),
          'icon_name': m['icon_name'] ?? 'wallet',
          'currency': m['currency'] ?? 'INR',
          'last_four': asOptStr(m['last_four']),
          'credit_limit': asOptDouble(m['credit_limit']),
          'billing_day': asOptInt(m['billing_day']),
          'payment_due_day': asOptInt(m['payment_due_day']),
          'include_in_total': asInt(m['include_in_total'], 1),
          'is_disabled': asInt(m['is_disabled'], 0),
          'logo_key': asOptStr(m['logo_key']),
          'default_pay_account_id': asOptStr(m['default_pay_account_id']),
          'opening_balance': asDouble(m['opening_balance']),
          'last_verified_at_ms': asOptInt(m['last_verified_at_ms']),
          'verify_valid_days': asOptInt(m['verify_valid_days']),
          'min_balance': asOptDouble(m['min_balance']),
          'note': asOptStr(m['note']),
          'sort_order': asInt(m['sort_order']),
          'skin_index': asInt(m['skin_index']),
        })).toList();

    final categories = readSheet('Categories').map((m) => Category.fromMap({
          'id': m['id'] ?? '',
          'name': m['name'] ?? '',
          'type': m['type'] ?? 'expense',
          'icon_name': m['icon_name'] ?? 'more_horiz',
          'color_value': asInt(m['color_value'], 0xFF8374FF),
          'sort_order': asInt(m['sort_order']),
          'subcategories': m['subcategories'] ?? '',
          'sub_icons': m['sub_icons'] ?? '',
        })).toList();

    final transactions = readSheet('Transactions').map((m) => Txn.fromMap({
          'id': m['id'] ?? '',
          'type': m['type'] ?? 'expense',
          'amount': asDouble(m['amount']),
          'account_id': m['account_id'] ?? '',
          'to_account_id': asOptStr(m['to_account_id']),
          'fee': asDouble(m['fee']),
          'category_id': asOptStr(m['category_id']),
          'subcategory': asOptStr(m['subcategory']),
          'date_ms': asInt(m['date_ms']),
          'note': m['note'] ?? '',
          'description': m['description'] ?? '',
          'tag': m['tag'] ?? '',
          'currency': asOptStr(m['currency']),
          'original_amount': asOptDouble(m['original_amount']),
          'receipt_path': asOptStr(m['receipt_path']),
          'is_recurring_instance': asInt(m['is_recurring_instance']),
          'recurring_rule_id': asOptStr(m['recurring_rule_id']),
          'is_starred': asInt(m['is_starred']),
          'created_at_ms': asOptInt(m['created_at_ms']),
        })).toList();

    final budgets = readSheet('Budgets').map((m) => Budget.fromMap({
          'id': m['id'] ?? '',
          'category_id': asOptStr(m['category_id']),
          'subcategory': asOptStr(m['subcategory']),
          'limit_amount': asDouble(m['limit_amount']),
          'alert_threshold': asDouble(m['alert_threshold'], 0.8),
          'rollover': asInt(m['rollover']),
        })).toList();

    final recurring = readSheet('Recurring').map((m) => RecurringRule.fromMap({
          'id': m['id'] ?? '',
          'title': m['title'] ?? '',
          'type': m['type'] ?? 'expense',
          'amount': asDouble(m['amount']),
          'account_id': m['account_id'] ?? '',
          'to_account_id': asOptStr(m['to_account_id']),
          'fee': asDouble(m['fee']),
          'category_id': asOptStr(m['category_id']),
          'subcategory': asOptStr(m['subcategory']),
          'note': m['note'] ?? '',
          'frequency': m['frequency'] ?? 'monthly',
          'next_due_ms': asInt(m['next_due_ms']),
          'end_date_ms': asOptInt(m['end_date_ms']),
          'is_active': asInt(m['is_active'], 1),
          'icon_name': asOptStr(m['icon_name']),
          'month_days': m['month_days'] ?? '',
        })).toList();

    final bookmarks = readSheet('Bookmarks').map((m) => Bookmark.fromMap({
          'id': m['id'] ?? '',
          'label': m['label'] ?? '',
          'type': m['type'] ?? 'expense',
          'amount': asDouble(m['amount']),
          'account_id': m['account_id'] ?? '',
          'to_account_id': asOptStr(m['to_account_id']),
          'category_id': asOptStr(m['category_id']),
          'subcategory': asOptStr(m['subcategory']),
          'note': m['note'] ?? '',
          'sort_order': asInt(m['sort_order']),
        })).toList();

    final notes = readSheet('Notes').map((m) => QuickNote.fromMap({
          'id': m['id'] ?? '',
          'title': m['title'] ?? '',
          'body': m['body'] ?? '',
          'created_at_ms': asInt(m['created_at_ms']),
          'is_pinned': asInt(m['is_pinned']),
        })).toList();

    final customTypes = readSheet('CustomTypes')
        .map((m) => CustomAccountGroup(
              id: m['id'] ?? '',
              name: m['name'] ?? '',
              iconName: m['iconName'] ?? 'wallet',
              isLiability: asInt(m['isLiability']) == 1,
            ))
        .toList();

    final settings = <String, String>{};
    for (final m in readSheet('Settings')) {
      final k = m['key'];
      if (k != null && k.isNotEmpty) settings[k] = m['value'] ?? '';
    }

    return LedgrFullBackupData(
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      budgets: budgets,
      recurringRules: recurring,
      bookmarks: bookmarks,
      quickNotes: notes,
      customAccountGroups: customTypes,
      settings: settings,
    );
  }

  /// Parses a legacy Ledgr JSON backup into the same [LedgrFullBackupData] container.
  static LedgrFullBackupData parseFullBackupJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    List<Map<String, Object?>> listOf(String k) => ((decoded[k] as List?) ?? [])
        .map((e) => Map<String, Object?>.from(e as Map))
        .toList();

    return LedgrFullBackupData(
      accounts: listOf('accounts').map(Account.fromMap).toList(),
      categories: listOf('categories').map(Category.fromMap).toList(),
      transactions: listOf('transactions').map(Txn.fromMap).toList(),
      budgets: listOf('budgets').map(Budget.fromMap).toList(),
      recurringRules: listOf('recurring_rules').map(RecurringRule.fromMap).toList(),
      bookmarks: listOf('bookmarks').map(Bookmark.fromMap).toList(),
      quickNotes: listOf('quick_notes').map(QuickNote.fromMap).toList(),
      customAccountGroups: const [],
      settings: const {},
    );
  }

  static String _colLetter(int idx) {
    final sb = StringBuffer();
    var n = idx;
    while (n >= 0) {
      sb.writeCharCode(65 + (n % 26));
      n = (n ~/ 26) - 1;
    }
    return sb.toString().split('').reversed.join();
  }

  static String _extractColLetters(String cellRef) {
    final buf = StringBuffer();
    for (var i = 0; i < cellRef.length; i++) {
      final code = cellRef.codeUnitAt(i);
      if ((code >= 65 && code <= 90) || (code >= 97 && code <= 122)) {
        buf.writeCharCode(code);
      } else {
        break;
      }
    }
    return buf.toString().toUpperCase();
  }

  static String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
