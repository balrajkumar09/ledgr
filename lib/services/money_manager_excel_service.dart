import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import '../models/models.dart';
import '../widgets/category_icon.dart';

/// Parsed result inferred from a single Money Manager `.xlsx` worksheet.
class MoneyManagerImportResult {
  const MoneyManagerImportResult({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.currencyCode,
    required this.skippedRows,
    required this.earliestDate,
    required this.latestDate,
    required this.expenseCount,
    required this.incomeCount,
    required this.transferCount,
  });

  final List<Account> accounts;
  final List<Category> categories;
  final List<Txn> transactions;
  final String currencyCode;
  final int skippedRows;
  final DateTime? earliestDate;
  final DateTime? latestDate;
  final int expenseCount;
  final int incomeCount;
  final int transferCount;
}

/// Pure-Dart, high-speed reader & writer compatible with Realbyte Money Manager `.xlsx` exports.
///
/// Exact 12-column format verified against real exports:
/// A: Date (Excel serial date w/ time fraction)
/// B: Account (source account name)
/// C: Category (or destination account name for Transfer-Out)
/// D: Subcategory
/// E: Note
/// F: `<Currency>` (normalized value in primary currency, e.g., INR)
/// G: Income/Expense (`Income` | `Expense` | `Transfer-Out`)
/// H: Tag
/// I: Description
/// J: Amount (raw amount in original unit/points)
/// K: Currency
/// L: Account (duplicate numeric amount column from Money Manager)
class MoneyManagerExcelService {
  MoneyManagerExcelService._();

  /// Parses an `.xlsx` byte buffer into inferred accounts, categories/subcategories, and transactions.
  static MoneyManagerImportResult parseXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    // 1. Read shared strings table (if present)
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

    // 2. Locate first worksheet (prefer one named "Money Manager")
    String sheetPath = 'xl/worksheets/sheet1.xml';
    final wbFile = archive.findFile('xl/workbook.xml');
    if (wbFile != null) {
      final wbXml = XmlDocument.parse(utf8.decode(wbFile.content as List<int>));
      final sheets = wbXml.findAllElements('sheet').toList();
      var chosenIdx = 0;
      for (var i = 0; i < sheets.length; i++) {
        final name = (sheets[i].getAttribute('name') ?? '').toLowerCase();
        if (name.contains('money manager')) {
          chosenIdx = i;
          break;
        }
      }
      final candidate = 'xl/worksheets/sheet${chosenIdx + 1}.xml';
      if (archive.findFile(candidate) != null) {
        sheetPath = candidate;
      }
    }

    final sheetFile = archive.findFile(sheetPath);
    if (sheetFile == null) {
      throw const FormatException('Could not locate worksheet inside Excel file.');
    }

    final sheetXml = XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
    final rowNodes = sheetXml.findAllElements('row').toList();
    if (rowNodes.isEmpty) {
      throw const FormatException('Excel worksheet is empty.');
    }

    Map<String, String> readRow(XmlElement row) {
      final out = <String, String>{};
      for (final cell in row.findElements('c')) {
        final ref = cell.getAttribute('r') ?? '';
        final col = _extractColLetters(ref);
        if (col.isEmpty) continue;
        final t = cell.getAttribute('t') ?? '';
        String val = '';
        if (t == 's') {
          final vEl = cell.getElement('v');
          if (vEl != null) {
            final idx = int.tryParse(vEl.innerText.trim());
            if (idx != null && idx >= 0 && idx < sharedStrings.length) {
              val = sharedStrings[idx];
            }
          }
        } else if (t == 'inlineStr') {
          final buf = StringBuffer();
          for (final tEl in cell.findAllElements('t')) {
            buf.write(tEl.innerText);
          }
          val = buf.toString();
        } else {
          final vEl = cell.getElement('v');
          if (vEl != null) val = vEl.innerText;
        }
        out[col] = val;
      }
      return out;
    }

    // 3. Parse header row dynamically to support column order variations & currency detection
    final headerMap = readRow(rowNodes.first);
    String colDate = 'A';
    String colAccount = 'B';
    String colCategory = 'C';
    String colSubcat = 'D';
    String colNote = 'E';
    String colPrimaryAmt = 'F';
    String colType = 'G';
    String colTag = 'H';
    String colDesc = 'I';
    String colRawAmt = 'J';
    String colCurrency = 'K';
    String detectedCurrency = 'INR';
    bool headerHadCurrency = false;

    final knownCurrencyCodes = kDefaultCurrencies.map((c) => c.code.toUpperCase()).toSet();

    for (final e in headerMap.entries) {
      final h = e.value.trim().toLowerCase();
      if (h == 'date') {
        colDate = e.key;
      } else if (h == 'account' && e.key == 'B') {
        colAccount = e.key;
      } else if (h == 'category') {
        colCategory = e.key;
      } else if (h == 'subcategory') {
        colSubcat = e.key;
      } else if (h == 'note') {
        colNote = e.key;
      } else if (knownCurrencyCodes.contains(h.toUpperCase())) {
        colPrimaryAmt = e.key;
        detectedCurrency = h.toUpperCase();
        headerHadCurrency = true;
      } else if (h.contains('income/expense') || h == 'type') {
        colType = e.key;
      } else if (h == 'tag') {
        colTag = e.key;
      } else if (h == 'description' || h == 'desc') {
        colDesc = e.key;
      } else if (h == 'amount') {
        colRawAmt = e.key;
      } else if (h == 'currency') {
        colCurrency = e.key;
      }
    }

    // 4. Infer accounts, categories, subcategories, balances & transactions in one fast pass
    final accountSignedBal = <String, double>{}; // positive = asset balance, negative = owed
    final accountIds = <String, String>{};
    final expCatSubs = <String, Set<String>>{};
    final incCatSubs = <String, Set<String>>{};
    final expCatIds = <String, String>{};
    final incCatIds = <String, String>{};
    final txns = <Txn>[];

    int skipped = 0;
    int expCount = 0;
    int incCount = 0;
    int trCount = 0;
    DateTime? earliest;
    DateTime? latest;

    String ensureAccountId(String name) {
      return accountIds.putIfAbsent(name, () => _slugId('acc', name));
    }

    String ensureCatId(String name, TxnType type) {
      if (type == TxnType.income) {
        incCatSubs.putIfAbsent(name, () => <String>{});
        return incCatIds.putIfAbsent(name, () => _slugId('cat_i', name));
      } else {
        expCatSubs.putIfAbsent(name, () => <String>{});
        return expCatIds.putIfAbsent(name, () => _slugId('cat_e', name));
      }
    }

    for (var i = 1; i < rowNodes.length; i++) {
      final row = readRow(rowNodes[i]);
      final rawType = (row[colType] ?? '').trim().toLowerCase();
      final srcName = (row[colAccount] ?? '').trim();
      if (srcName.isEmpty || rawType.isEmpty) {
        skipped++;
        continue;
      }

      // Skip Transfer-In duplicates if a variant export contains both Transfer-Out & Transfer-In
      if (rawType == 'transfer-in') {
        skipped++;
        continue;
      }

      final date = _parseExcelDate(row[colDate] ?? '');
      if (date == null) {
        skipped++;
        continue;
      }

      final primaryAmtStr = (row[colPrimaryAmt] ?? '').trim();
      final rawAmtStr = (row[colRawAmt] ?? '').trim();
      final amount = double.tryParse(primaryAmtStr) ?? double.tryParse(rawAmtStr) ?? 0.0;
      final rawAmt = double.tryParse(rawAmtStr);

      final catOrDest = (row[colCategory] ?? '').trim();
      final subcat = (row[colSubcat] ?? '').trim();
      final note = (row[colNote] ?? '').trim();
      final tag = (row[colTag] ?? '').trim();
      var desc = (row[colDesc] ?? '').trim();
      final rowCurr = (row[colCurrency] ?? '').trim().toUpperCase();
      if (!headerHadCurrency && rowCurr.isNotEmpty) {
        detectedCurrency = rowCurr;
        headerHadCurrency = true;
      }

      // Preserve raw units (e.g., Reward Points: 1058 pts = ₹264.50) in description if different.
      if (rawAmt != null && (rawAmt - amount).abs() > 0.01) {
        final ptsLabel = '${rawAmt == rawAmt.roundToDouble() ? rawAmt.toStringAsFixed(0) : rawAmt.toStringAsFixed(2)} units';
        desc = desc.isEmpty ? ptsLabel : '$desc ($ptsLabel)';
      }

      final srcId = ensureAccountId(srcName);

      TxnType txType;
      String? toAccId;
      String? catId;

      if (rawType.contains('transfer')) {
        txType = TxnType.transfer;
        final dstName = catOrDest.isEmpty ? 'Other' : catOrDest;
        toAccId = ensureAccountId(dstName);
        accountSignedBal[srcName] = (accountSignedBal[srcName] ?? 0) - amount;
        accountSignedBal[dstName] = (accountSignedBal[dstName] ?? 0) + amount;
        trCount++;
      } else if (rawType == 'income') {
        txType = TxnType.income;
        final cName = catOrDest.isEmpty ? 'Other Income' : catOrDest;
        catId = ensureCatId(cName, TxnType.income);
        if (subcat.isNotEmpty) incCatSubs[cName]!.add(subcat);
        accountSignedBal[srcName] = (accountSignedBal[srcName] ?? 0) + amount;
        incCount++;
      } else if (rawType == 'expense') {
        txType = TxnType.expense;
        final cName = catOrDest.isEmpty ? 'Other' : catOrDest;
        catId = ensureCatId(cName, TxnType.expense);
        if (subcat.isNotEmpty) expCatSubs[cName]!.add(subcat);
        accountSignedBal[srcName] = (accountSignedBal[srcName] ?? 0) - amount;
        expCount++;
      } else {
        skipped++;
        continue;
      }

      if (earliest == null || date.isBefore(earliest)) earliest = date;
      if (latest == null || date.isAfter(latest)) latest = date;

      txns.add(Txn(
        id: 'mm_${i}_${date.millisecondsSinceEpoch}',
        type: txType,
        amount: amount,
        accountId: srcId,
        toAccountId: toAccId,
        categoryId: catId,
        subcategory: subcat.isEmpty ? null : subcat,
        date: date,
        note: note,
        description: desc,
        tag: tag,
        createdAt: date,
      ));
    }

    // 5. Build inferred Account models with smart AccountGroup classification & exact balances
    final sortedAccNames = accountIds.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final accounts = <Account>[];
    for (var i = 0; i < sortedAccNames.length; i++) {
      final name = sortedAccNames[i];
      final group = inferAccountGroup(name);
      final signedBal = accountSignedBal[name] ?? 0.0;
      // For liabilities (Credit Cards, Loans), Ledgr stores positive balance = amount owed!
      final storedBal = group.isLiability ? -signedBal : signedBal;
      final isCard = group == AccountGroup.creditCard;

      accounts.add(Account(
        id: accountIds[name]!,
        name: name,
        group: group,
        balance: storedBal,
        colorValue: _colorForGroup(group, i),
        iconName: group.defaultIcon,
        currency: detectedCurrency,
        billingDay: isCard ? 15 : null,
        paymentDueDay: isCard ? 5 : null,
        includeInTotal: true,
        skinIndex: i % 5,
        sortOrder: i,
      ));
    }

    // 6. Build inferred Category models with smart icons & colors
    final categories = <Category>[];
    final sortedExp = expCatIds.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    for (var i = 0; i < sortedExp.length; i++) {
      final name = sortedExp[i];
      final subs = expCatSubs[name]!.toList()..sort();
      categories.add(Category(
        id: expCatIds[name]!,
        name: name,
        type: TxnType.expense,
        iconName: inferCategoryIcon(name, TxnType.expense),
        colorValue: kAccentColors[i % kAccentColors.length],
        sortOrder: i,
        subcategories: subs,
      ));
    }
    final sortedInc = incCatIds.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    for (var i = 0; i < sortedInc.length; i++) {
      final name = sortedInc[i];
      final subs = incCatSubs[name]!.toList()..sort();
      categories.add(Category(
        id: incCatIds[name]!,
        name: name,
        type: TxnType.income,
        iconName: inferCategoryIcon(name, TxnType.income),
        colorValue: kAccentColors[(i + 2) % kAccentColors.length],
        sortOrder: i,
        subcategories: subs,
      ));
    }

    // Sort newest first
    txns.sort((a, b) => b.date.compareTo(a.date));

    return MoneyManagerImportResult(
      accounts: accounts,
      categories: categories,
      transactions: txns,
      currencyCode: detectedCurrency,
      skippedRows: skipped,
      earliestDate: earliest,
      latestDate: latest,
      expenseCount: expCount,
      incomeCount: incCount,
      transferCount: trCount,
    );
  }

  /// Generates a valid OpenXML `.xlsx` matching Realbyte Money Manager's **exact** export template
  /// (verified against real exports: `xl/sharedStrings.xml`, `t="s"`/`t="n"` cell types, silver `#C0C0C0`
  /// centered header row `s="1"`, `dd/MM/yyyy HH:mm:ss` date style `s="2"`, exact column widths,
  /// `workbookPr date1904="false"`, `docProps/core.xml`, and `docProps/app.xml`).
  static Uint8List buildXlsx({
    required List<Txn> transactions,
    required Map<String, Account> accountMap,
    required Map<String, Category> categoryMap,
    required String currencyCode,
  }) {
    final sorted = List<Txn>.from(transactions)..sort((a, b) => b.date.compareTo(a.date));

    // Deduplicated sharedStrings table matching Realbyte's exact `t="s"` convention
    final sharedStrings = <String>[];
    final ssIndex = <String, int>{};
    int ss(String s) => ssIndex.putIfAbsent(s, () {
          sharedStrings.add(s);
          return sharedStrings.length - 1;
        });

    // Seed header indices in exact Money Manager order (L1 reuses index 1 "Account"!)
    final headers = [
      'Date',
      'Account',
      'Category',
      'Subcategory',
      'Note',
      currencyCode,
      'Income/Expense',
      'Tag',
      'Description',
      'Amount',
      'Currency',
      'Account',
    ];
    final headerIds = headers.map(ss).toList();

    final sheetBuf = StringBuffer();
    sheetBuf.write('<?xml version="1.0" encoding="UTF-8"?>');
    sheetBuf.write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
    );
    sheetBuf.write('<sheetPr filterMode="false"><pageSetUpPr fitToPage="false" autoPageBreaks="false"/></sheetPr>');
    sheetBuf.write('<dimension ref="A1"/>');
    sheetBuf.write('<sheetViews><sheetView workbookViewId="0"></sheetView></sheetViews>');
    sheetBuf.write('<sheetFormatPr defaultRowHeight="15.0"/>');
    sheetBuf.write(
      '<cols>'
      '<col min="1" max="1" width="20.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="2" max="2" width="15.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="3" max="3" width="15.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="4" max="4" width="15.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="5" max="5" width="30.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="6" max="6" width="15.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="7" max="7" width="12.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="8" max="8" width="30.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="9" max="9" width="10.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="10" max="10" width="10.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="11" max="11" width="10.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '<col min="12" max="12" width="10.0" outlineLevel="0" customWidth="true" bestFit="false"/>'
      '</cols>',
    );
    sheetBuf.write('<sheetData>');

    // Row 1: Styled Header Row (s="1" silver fill, thin border, centered)
    sheetBuf.write('<row r="1">');
    for (var c = 0; c < headerIds.length; c++) {
      sheetBuf.write('<c r="${_colLetter(c)}1" s="1" t="s"><v>${headerIds[c]}</v></c>');
    }
    sheetBuf.write('</row>');

    final currSsId = ss(currencyCode);
    for (var i = 0; i < sorted.length; i++) {
      final tx = sorted[i];
      final rowIdx = i + 2;
      final srcName = accountMap[tx.accountId]?.name ?? tx.accountId;
      final catOrTo = tx.type == TxnType.transfer
          ? (tx.toAccountId != null ? (accountMap[tx.toAccountId!]?.name ?? '') : 'Other')
          : (tx.categoryId != null ? (categoryMap[tx.categoryId!]?.name ?? 'Other') : 'Other');
      final mmType = switch (tx.type) {
        TxnType.income => 'Income',
        TxnType.expense => 'Expense',
        TxnType.transfer => 'Transfer-Out',
      };
      final serial = _toExcelSerial(tx.date);
      final numStr = tx.amount == tx.amount.roundToDouble()
          ? tx.amount.toStringAsFixed(1)
          : tx.amount.toString();
      final rawAmt = tx.originalAmount ?? tx.amount;
      final rawNumStr = rawAmt == rawAmt.roundToDouble()
          ? rawAmt.toStringAsFixed(1)
          : rawAmt.toString();
      final rowCurrId = (tx.currency != null && tx.currency!.isNotEmpty)
          ? ss(tx.currency!)
          : currSsId;

      sheetBuf.write('<row r="$rowIdx">');
      sheetBuf.write('<c r="A$rowIdx" s="2" t="n"><v>${serial.toStringAsFixed(11)}</v></c>');
      sheetBuf.write('<c r="B$rowIdx" t="s"><v>${ss(srcName)}</v></c>');
      sheetBuf.write('<c r="C$rowIdx" t="s"><v>${ss(catOrTo)}</v></c>');
      sheetBuf.write('<c r="D$rowIdx" t="s"><v>${ss(tx.subcategory ?? '')}</v></c>');
      sheetBuf.write('<c r="E$rowIdx" t="s"><v>${ss(tx.note)}</v></c>');
      sheetBuf.write('<c r="F$rowIdx" t="n"><v>$numStr</v></c>');
      sheetBuf.write('<c r="G$rowIdx" t="s"><v>${ss(mmType)}</v></c>');
      sheetBuf.write('<c r="H$rowIdx" t="s"><v>${ss(tx.tag)}</v></c>');
      sheetBuf.write('<c r="I$rowIdx" t="s"><v>${ss(tx.description)}</v></c>');
      sheetBuf.write('<c r="J$rowIdx" t="s"><v>${ss(rawNumStr)}</v></c>');
      sheetBuf.write('<c r="K$rowIdx" t="s"><v>$rowCurrId</v></c>');
      sheetBuf.write('<c r="L$rowIdx" t="n"><v>$numStr</v></c>');
      sheetBuf.write('</row>');
    }
    sheetBuf.write('</sheetData>');
    sheetBuf.write('<pageMargins bottom="0.75" footer="0.3" header="0.3" left="0.7" right="0.7" top="0.75"/>');
    sheetBuf.write('<pageSetup paperSize="1" scale="100" fitToWidth="1" fitToHeight="1" firstPageNumber="0" useFirstPageNumber="false" blackAndWhite="false" orientation="portrait"/>');
    sheetBuf.write('<headerFooter differentFirst="false" differentOddEven="false"><oddHeader></oddHeader><oddFooter></oddFooter></headerFooter>');
    sheetBuf.write('</worksheet>');

    final ssBuf = StringBuffer();
    ssBuf.write('<?xml version="1.0" encoding="UTF-8"?>');
    ssBuf.write('<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="${sharedStrings.length}" uniqueCount="${sharedStrings.length}">');
    for (final s in sharedStrings) {
      ssBuf.write('<si><t xml:space="preserve">${_escapeXml(s)}</t></si>');
    }
    ssBuf.write('</sst>');

    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
        '</Types>';

    const rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbookXml = '<?xml version="1.0" encoding="UTF-8"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<workbookPr date1904="false"/><bookViews><workbookView activeTab="0"/></bookViews>'
        '<sheets><sheet name="Money Manager" r:id="rId3" sheetId="1"/></sheets>'
        '<definedNames></definedNames></workbook>';

    const workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="no"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Target="sharedStrings.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings"/>'
        '<Relationship Id="rId2" Target="styles.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"/>'
        '<Relationship Id="rId3" Target="worksheets/sheet1.xml" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"/>'
        '</Relationships>';

    const stylesXml = '<?xml version="1.0" encoding="UTF-8"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<numFmts count="2">'
        '<numFmt numFmtId="165" formatCode="dd/MM/yyyy HH:mm:ss"/>'
        '<numFmt numFmtId="166" formatCode="dd/MM/yyyy"/>'
        '</numFmts>'
        '<fonts count="1"><font><sz val="11.00"/><color rgb="FF000000"/><name val="Calibri"/></font></fonts>'
        '<fills count="3">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="C0C0C0"/></patternFill></fill>'
        '</fills>'
        '<borders count="2">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border><left style="thin"></left><right style="thin"></right><top style="thin"></top><bottom style="thin"></bottom><diagonal/></border>'
        '</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="4">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="0" fillId="2" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
        '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '</cellXfs>'
        '<dxfs count="0"></dxfs></styleSheet>';

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final coreXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:creator>Ledgr</dc:creator>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">$nowIso</dcterms:created>'
        '<dcterms:modified xsi:type="dcterms:W3CDTF">$nowIso</dcterms:modified>'
        '</cp:coreProperties>';

    const appXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
        '<Application>Money Manager</Application>'
        '</Properties>';

    final archive = Archive();
    void addXml(String path, String xml) {
      final data = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, data.length, data));
    }

    addXml('[Content_Types].xml', contentTypes);
    addXml('_rels/.rels', rootRels);
    addXml('docProps/core.xml', coreXml);
    addXml('docProps/app.xml', appXml);
    addXml('xl/workbook.xml', workbookXml);
    addXml('xl/_rels/workbook.xml.rels', workbookRels);
    addXml('xl/sharedStrings.xml', ssBuf.toString());
    addXml('xl/styles.xml', stylesXml);
    addXml('xl/worksheets/sheet1.xml', sheetBuf.toString());

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Smart heuristic to classify inferred Money Manager account names into Ledgr AccountGroups.
  static AccountGroup inferAccountGroup(String name) {
    final l = name.trim().toLowerCase();
    if (l.contains('loan') && !l.contains('interest')) return AccountGroup.loan;
    if (l == 'cash' || l.contains('cash wallet')) return AccountGroup.cash;

    // Rewards & Wallets before bank/card rules
    if (l.contains('reward') || l.contains('cashpoint') || l.contains('upi lite') ||
        l.contains('wallet') || l.contains('paytm wallet') || l.contains('payzapp') ||
        l.contains('amazon pay') || l.contains('irctc')) {
      return AccountGroup.wallet;
    }

    // Investments
    if (l.contains('mf') || l.contains('fund') || l.contains('stock') || l.contains('kite') ||
        l.contains('equity') || l.contains('crypto') || l.contains('coindcx') ||
        l.contains('etf') || l.contains('gold scheme') || l.contains('tax saver') ||
        l.contains('bluechip') || l.contains('midcap') || l.contains('small cap')) {
      return AccountGroup.investment;
    }

    // Savings / Deposits
    if (l == 'fd' || l.contains(' fd') || l.contains('deposit') || l.contains('pot') ||
        l.contains('education') || l.contains('ppf')) {
      return AccountGroup.savings;
    }

    // Credit Cards (including popular Indian card names without "CC")
    if (l.contains(' cc') || l.endsWith('cc') || l.contains('credit card') ||
        l.contains('rupay') || l.contains('amex') || l.contains('mastercard') ||
        l.contains('regalia') || l.contains('myzone') || l.contains('rubyx') ||
        l.contains('sapphiro') || l.contains('eazydiner') || l.contains('supercard') ||
        l.contains('swiggy hdfc') || l.contains('tata neu') || l.contains('axis neo')) {
      return AccountGroup.creditCard;
    }

    // Banks
    if (l.contains('bank') || l.contains('slice') || l == 'fi' || l.contains('(fi)') ||
        l.contains('jupiter') || l.contains('sbi')) {
      return AccountGroup.bank;
    }

    return AccountGroup.other;
  }

  static int _colorForGroup(AccountGroup g, int idx) {
    return switch (g) {
      AccountGroup.cash => 0xFF00D69A,
      AccountGroup.bank => 0xFF38BDF8,
      AccountGroup.creditCard => 0xFF8374FF,
      AccountGroup.wallet => 0xFFA78BFA,
      AccountGroup.savings => 0xFFF5C451,
      AccountGroup.investment => 0xFF2DD4BF,
      AccountGroup.loan => 0xFFFF5E73,
      AccountGroup.other => kAccentColors[idx % kAccentColors.length],
    };
  }

  static String inferCategoryIcon(String name, TxnType type) {
    final l = name.toLowerCase();
    if (type == TxnType.income) {
      if (l.contains('salary') || l.contains('pay')) return 'work';
      if (l.contains('dividend') || l.contains('profit') || l.contains('fd')) return 'trending_up';
      if (l.contains('cashback') || l.contains('reward')) return 'redeem';
      if (l.contains('interest')) return 'percent';
      if (l.contains('refund') || l.contains('return')) return 'account_balance';
      return 'monetization_on';
    }
    if (l.contains('food') || l.contains('dining')) return 'restaurant';
    if (l.contains('order')) return 'shopping_bag';
    if (l.contains('transport') || l.contains('cab')) return 'directions_car';
    if (l.contains('trip') || l.contains('travel') || l.contains('flight')) return 'flight';
    if (l.contains('movie') || l.contains('ent') || l.contains('culture')) return 'movie';
    if (l.contains('health') || l.contains('gym')) return 'medical_services';
    if (l.contains('apparel') || l.contains('dress') || l.contains('shaadi')) return 'checkroom';
    if (l.contains('household') || l.contains('rent')) return 'home';
    if (l.contains('education')) return 'school';
    if (l.contains('gift') || l.contains('festiv')) return 'card_giftcard';
    if (l.contains('tech')) return 'devices';
    if (l.contains('beauty')) return 'spa';
    if (l.contains('recharge') || l.contains('bill')) return 'bolt';
    if (l.contains('charge')) return 'percent';
    if (l.contains('invest')) return 'trending_up';
    if (l.contains('social') || l.contains('friend')) return 'favorite';
    return 'more_horiz';
  }

  static final DateTime _excelEpochUtc = DateTime.utc(1899, 12, 30);

  static DateTime? _parseExcelDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final serial = double.tryParse(trimmed);
    if (serial != null && serial > 1000 && serial < 200000) {
      final ms = (serial * 86400000).round();
      final u = _excelEpochUtc.add(Duration(milliseconds: ms));
      return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second, u.millisecond);
    }
    // Fallback for text dates (ISO or dd/mm/yyyy or mm/dd/yyyy)
    final iso = DateTime.tryParse(trimmed);
    if (iso != null) return iso;
    final slashParts = trimmed.split(RegExp(r'[/\- ]'));
    if (slashParts.length >= 3) {
      final a = int.tryParse(slashParts[0]);
      final b = int.tryParse(slashParts[1]);
      final c = int.tryParse(slashParts[2]);
      if (a != null && b != null && c != null) {
        final year = c < 100 ? 2000 + c : c;
        if (b >= 1 && b <= 12 && a >= 1 && a <= 31) {
          return DateTime(year, b, a);
        }
      }
    }
    return null;
  }

  static double _toExcelSerial(DateTime d) {
    final u = DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second, d.millisecond);
    return u.difference(_excelEpochUtc).inMilliseconds / 86400000.0;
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

  static String _colLetter(int idx) {
    final sb = StringBuffer();
    var n = idx;
    while (n >= 0) {
      sb.writeCharCode(65 + (n % 26));
      n = (n ~/ 26) - 1;
    }
    return sb.toString().split('').reversed.join();
  }

  static String _escapeXml(String raw) => raw
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _slugId(String prefix, String raw) {
    final clean = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final hash = raw.codeUnits.fold<int>(0, (h, c) => ((h * 31) + c) & 0xFFFF);
    return '${prefix}_${clean.isEmpty ? "item" : clean}_${hash.toRadixString(16)}';
  }
}
