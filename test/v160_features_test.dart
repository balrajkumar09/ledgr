import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/widgets/brand_logos.dart';

Account _acc(String name, {AccountGroup group = AccountGroup.bank, String? logoKey}) => Account(
      id: 'id_$name',
      name: name,
      group: group,
      balance: 0,
      colorValue: 0xFF38BDF8,
      iconName: 'account_balance',
      logoKey: logoKey,
    );

void main() {
  test('Auto-matches Indian banks, co-branded cards, wallets, UPI, brokers, and mutual funds', () {
    expect(resolveAccountLogoKey(_acc('HDFC Bank')), 'hdfc');
    expect(resolveAccountLogoKey(_acc('ICICI Bank')), 'icici');
    expect(resolveAccountLogoKey(_acc('State Bank of India')), 'sbi');
    expect(resolveAccountLogoKey(_acc('IDFC Bank')), 'idfc');
    expect(resolveAccountLogoKey(_acc('Federal Bank (Jupiter)')), 'jupiter');
    expect(resolveAccountLogoKey(_acc('Federal Bank (Fi)')), 'fi');
    expect(resolveAccountLogoKey(_acc('Fi')), 'fi');
    expect(resolveAccountLogoKey(_acc('Slice')), 'slice');
    expect(resolveAccountLogoKey(_acc('Canara Bank')), 'canara');
    expect(resolveAccountLogoKey(_acc('Yes Bank CC', group: AccountGroup.creditCard)), 'yes');
    expect(resolveAccountLogoKey(_acc('IndusInd CC', group: AccountGroup.creditCard)), 'indusind');
    expect(resolveAccountLogoKey(_acc('RBL CC', group: AccountGroup.creditCard)), 'rbl');
    expect(resolveAccountLogoKey(_acc('HSBC CC', group: AccountGroup.creditCard)), 'hsbc');
    expect(resolveAccountLogoKey(_acc('Airtel Payments Bank')), 'airtel');
    expect(resolveAccountLogoKey(_acc('Paytm Payments Bank')), 'paytm_bank');

    // Co-branded cards match more specific brand before parent bank!
    expect(resolveAccountLogoKey(_acc('Swiggy HDFC', group: AccountGroup.creditCard)), 'swiggy');
    expect(resolveAccountLogoKey(_acc('ICICI Amazon CC', group: AccountGroup.creditCard)), 'amazon_icici');
    expect(resolveAccountLogoKey(_acc('HDFC Tata Neu', group: AccountGroup.creditCard)), 'tata_neu');
    expect(resolveAccountLogoKey(_acc('HDFC Phonepe Ultimo Rupay', group: AccountGroup.creditCard)), 'rupay');
    expect(resolveAccountLogoKey(_acc('Scapia Rupay', group: AccountGroup.creditCard)), 'scapia');
    expect(resolveAccountLogoKey(_acc('SuperCard', group: AccountGroup.creditCard)), 'supercard');
    expect(resolveAccountLogoKey(_acc('IndusInd Eazydiner', group: AccountGroup.creditCard)), 'eazydiner');
    expect(resolveAccountLogoKey(_acc('ICICI Sapphiro Amex', group: AccountGroup.creditCard)), 'amex');
    expect(resolveAccountLogoKey(_acc('ICICI Sapphiro MasterCard', group: AccountGroup.creditCard)), 'mastercard');

    // Wallets & UPI
    expect(resolveAccountLogoKey(_acc('Amazon Pay')), 'amazon');
    expect(resolveAccountLogoKey(_acc('Phonepe UPI Lite')), 'phonepe');
    expect(resolveAccountLogoKey(_acc('BHIM UPI Lite')), 'bhim');
    expect(resolveAccountLogoKey(_acc('Payzapp Wallet')), 'payzapp');
    expect(resolveAccountLogoKey(_acc('IRCTC')), 'irctc');
    expect(resolveAccountLogoKey(_acc('Cash', group: AccountGroup.cash)), 'cash');

    // Brokers, crypto & Mutual Funds
    expect(resolveAccountLogoKey(_acc('KITE', group: AccountGroup.investment)), 'kite');
    expect(resolveAccountLogoKey(_acc('IndMoney Stocks', group: AccountGroup.investment)), 'indmoney');
    expect(resolveAccountLogoKey(_acc('Coindcx Crypto', group: AccountGroup.investment)), 'coindcx');
    expect(resolveAccountLogoKey(_acc('Parag Parikh MF', group: AccountGroup.investment)), 'ppfas');
    expect(resolveAccountLogoKey(_acc('Mirae Asset Tax Saver', group: AccountGroup.investment)), 'mirae');
    expect(resolveAccountLogoKey(_acc('Motilal Oswal Midcap MF', group: AccountGroup.investment)), 'motilal');
    expect(resolveAccountLogoKey(_acc('Nippon India Bluechip MF', group: AccountGroup.investment)), 'nippon');
    expect(resolveAccountLogoKey(_acc('Quant Mid Cap MF', group: AccountGroup.investment)), 'quant');
    expect(resolveAccountLogoKey(_acc('PGIM India Midcap MF', group: AccountGroup.investment)), 'pgim');
    expect(resolveAccountLogoKey(_acc('UTI Nifty 50 MF', group: AccountGroup.investment)), 'uti');
    expect(resolveAccountLogoKey(_acc('HDFC Midcap Fund', group: AccountGroup.investment)), 'hdfc_mf');
    expect(resolveAccountLogoKey(_acc('Axis Bluechip MF', group: AccountGroup.investment)), 'axis_mf');
    expect(resolveAccountLogoKey(_acc('Gold Scheme', group: AccountGroup.investment)), 'gold');
    expect(resolveAccountLogoKey(_acc('FD', group: AccountGroup.savings)), 'fd');
  });

  test('Explicit user logoKey overrides auto-match and generic icon sentinel disables logo', () {
    expect(resolveAccountLogoKey(_acc('My Secret Stash', logoKey: 'kotak')), 'kotak');
    expect(resolveAccountLogoKey(_acc('HDFC Bank', logoKey: 'sbi')), 'sbi');
    expect(resolveAccountLogoKey(_acc('HDFC Bank', logoKey: kForceGenericIconKey)), isNull);
  });

  test('Account.logoKey persists across toMap/fromMap and Full Backup multi-sheet xlsx', () {
    final original = _acc('Family Account', logoKey: 'pnb');
    final fromMap = Account.fromMap(original.toMap());
    expect(fromMap.logoKey, 'pnb');

    // Legacy map without logo_key column
    final legacy = Account.fromMap({
      'id': 'x1',
      'name': 'Old',
      'account_group': 'bank',
      'balance': 0.0,
      'color_value': 0xFF38BDF8,
      'icon_name': 'account_balance',
    });
    expect(legacy.logoKey, isNull);

    // Full Excel Backup round-trip
    final backupBytes = LedgrFullExcelService.buildFullBackupXlsx(LedgrFullBackupData(
      accounts: [original],
      categories: const [],
      transactions: const [],
      budgets: const [],
      recurringRules: const [],
      bookmarks: const [],
      quickNotes: const [],
      customAccountGroups: const [],
      settings: const {},
    ));
    final parsed = LedgrFullExcelService.parseFullBackupXlsx(backupBytes);
    expect(parsed.accounts.single.logoKey, 'pnb');
  });
}
