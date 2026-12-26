import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../theme/ledgr_theme.dart';
import 'category_icon.dart';

enum BrandLogoCategory { bank, card, wallet, invest, other }

extension BrandLogoCategoryMeta on BrandLogoCategory {
  String get label => switch (this) {
        BrandLogoCategory.bank => 'Banks',
        BrandLogoCategory.card => 'Cards',
        BrandLogoCategory.wallet => 'Wallets & UPI',
        BrandLogoCategory.invest => 'Brokers & Funds',
        BrandLogoCategory.other => 'Other',
      };
}

class BrandLogoDef {
  const BrandLogoDef({
    required this.key,
    required this.name,
    required this.category,
    required this.keywords,
    required this.bg,
    required this.fg,
    this.monogram = '',
    this.accent,
  });

  final String key;
  final String name;
  final BrandLogoCategory category;
  final List<String> keywords;
  final Color bg;
  final Color fg;
  final String monogram;
  final Color? accent;
}

/// Sentinel stored in `Account.logoKey` when the user explicitly opts out of brand logos.
const String kForceGenericIconKey = '__icon__';

/// Comprehensive offline registry of 65+ Indian banks, co-branded cards, wallets, UPI apps,
/// brokers, crypto platforms, and mutual fund houses.
const List<BrandLogoDef> kIndianBrandLogos = [
  // ---- CO-BRANDED CARDS & NETWORKS (checked before parent banks for accurate auto-match) ----
  BrandLogoDef(key: 'swiggy', name: 'Swiggy HDFC', category: BrandLogoCategory.card, keywords: ['swiggy'], bg: Color(0xFFFC8019), fg: Colors.white, monogram: 'S'),
  BrandLogoDef(key: 'amazon_icici', name: 'Amazon Pay ICICI', category: BrandLogoCategory.card, keywords: ['amazon icici', 'icici amazon'], bg: Color(0xFF232F3E), fg: Color(0xFFFF9900), monogram: 'a'),
  BrandLogoDef(key: 'tata_neu', name: 'Tata Neu', category: BrandLogoCategory.card, keywords: ['tata neu', 'tataneu'], bg: Color(0xFF3E1361), fg: Color(0xFFFF4DA6), monogram: 'neu'),
  BrandLogoDef(key: 'flipkart', name: 'Flipkart Axis', category: BrandLogoCategory.card, keywords: ['flipkart'], bg: Color(0xFF2874F0), fg: Color(0xFFFFE500), monogram: 'fk'),
  BrandLogoDef(key: 'scapia', name: 'Scapia', category: BrandLogoCategory.card, keywords: ['scapia'], bg: Color(0xFFFF5A36), fg: Colors.white, monogram: 'SC'),
  BrandLogoDef(key: 'supercard', name: 'super.money Card', category: BrandLogoCategory.card, keywords: ['supercard', 'super.money', 'super money'], bg: Color(0xFF4F2BFF), fg: Color(0xFFD5FF00), monogram: r'S$'),
  BrandLogoDef(key: 'eazydiner', name: 'EazyDiner', category: BrandLogoCategory.card, keywords: ['eazydiner'], bg: Color(0xFFD9261C), fg: Colors.white, monogram: 'ED'),
  BrandLogoDef(key: 'onecard', name: 'OneCard', category: BrandLogoCategory.card, keywords: ['onecard', 'one card'], bg: Color(0xFF141418), fg: Colors.white, monogram: '1C', accent: Color(0xFF00B4D8)),
  BrandLogoDef(key: 'rupay', name: 'RuPay', category: BrandLogoCategory.card, keywords: ['rupay'], bg: Color(0xFF0D2E6E), fg: Colors.white, monogram: 'Ru'),
  BrandLogoDef(key: 'amex', name: 'American Express', category: BrandLogoCategory.card, keywords: ['amex', 'american express'], bg: Color(0xFF006FCF), fg: Colors.white, monogram: 'AX'),
  BrandLogoDef(key: 'mastercard', name: 'Mastercard', category: BrandLogoCategory.card, keywords: ['mastercard', 'master card'], bg: Color(0xFF1B1B22), fg: Colors.white, monogram: 'MC'),
  BrandLogoDef(key: 'visa', name: 'Visa', category: BrandLogoCategory.card, keywords: ['visa'], bg: Color(0xFF1434CB), fg: Color(0xFFF7B600), monogram: 'V'),

  // ---- MUTUAL FUNDS / AMCS (before parent banks so "HDFC Midcap Fund" gets HDFC MF!) ----
  BrandLogoDef(key: 'ppfas', name: 'Parag Parikh MF', category: BrandLogoCategory.invest, keywords: ['parag parikh', 'ppfas'], bg: Color(0xFF006838), fg: Colors.white, monogram: 'PP', accent: Color(0xFF8CC63F)),
  BrandLogoDef(key: 'mirae', name: 'Mirae Asset', category: BrandLogoCategory.invest, keywords: ['mirae'], bg: Color(0xFF004C97), fg: Color(0xFFF37021), monogram: 'MA'),
  BrandLogoDef(key: 'motilal', name: 'Motilal Oswal', category: BrandLogoCategory.invest, keywords: ['motilal'], bg: Color(0xFF1D1D1F), fg: Color(0xFFFDB913), monogram: 'MO'),
  BrandLogoDef(key: 'nippon', name: 'Nippon India MF', category: BrandLogoCategory.invest, keywords: ['nippon'], bg: Color(0xFFED1C24), fg: Colors.white, monogram: 'NI'),
  BrandLogoDef(key: 'quant', name: 'Quant MF', category: BrandLogoCategory.invest, keywords: ['quant'], bg: Color(0xFF111115), fg: Color(0xFF00E5A0), monogram: 'Q'),
  BrandLogoDef(key: 'pgim', name: 'PGIM India MF', category: BrandLogoCategory.invest, keywords: ['pgim'], bg: Color(0xFF0072CE), fg: Colors.white, monogram: 'PG'),
  BrandLogoDef(key: 'uti', name: 'UTI Mutual Fund', category: BrandLogoCategory.invest, keywords: ['uti nifty', 'uti mf', 'uti '], bg: Color(0xFF0B4EA2), fg: Color(0xFFF58220), monogram: 'UTI'),
  BrandLogoDef(key: 'hdfc_mf', name: 'HDFC Mutual Fund', category: BrandLogoCategory.invest, keywords: ['hdfc midcap', 'hdfc mf', 'hdfc fund', 'hdfc flexi'], bg: Color(0xFF004C8F), fg: Colors.white, monogram: 'HM', accent: Color(0xFFED232A)),
  BrandLogoDef(key: 'axis_mf', name: 'Axis Mutual Fund', category: BrandLogoCategory.invest, keywords: ['axis bluechip', 'axis small cap', 'axis mf', 'axis midcap'], bg: Color(0xFF97144D), fg: Colors.white, monogram: 'AM'),
  BrandLogoDef(key: 'sbi_mf', name: 'SBI Mutual Fund', category: BrandLogoCategory.invest, keywords: ['sbi mf', 'sbi fund', 'sbi nifty'], bg: Color(0xFF280071), fg: Color(0xFF00B5EF), monogram: 'SM'),
  BrandLogoDef(key: 'icici_mf', name: 'ICICI Pru MF', category: BrandLogoCategory.invest, keywords: ['icici pru', 'icici mf'], bg: Color(0xFFB02A30), fg: Color(0xFFF37E20), monogram: 'IP'),

  // ---- BROKERS & CRYPTO ----
  BrandLogoDef(key: 'kite', name: 'Zerodha Kite', category: BrandLogoCategory.invest, keywords: ['kite', 'zerodha'], bg: Color(0xFF1A1A22), fg: Color(0xFFFF5722), monogram: 'Z'),
  BrandLogoDef(key: 'indmoney', name: 'INDmoney', category: BrandLogoCategory.invest, keywords: ['indmoney', 'ind money', 'us stock'], bg: Color(0xFF0A1D2B), fg: Color(0xFF00D09C), monogram: 'IND'),
  BrandLogoDef(key: 'groww', name: 'Groww', category: BrandLogoCategory.invest, keywords: ['groww'], bg: Color(0xFF111827), fg: Color(0xFF00D09C), monogram: 'G', accent: Color(0xFF5367FF)),
  BrandLogoDef(key: 'coindcx', name: 'CoinDCX', category: BrandLogoCategory.invest, keywords: ['coindcx', 'crypto'], bg: Color(0xFF0B2E59), fg: Color(0xFF00D2FF), monogram: 'DCX'),
  BrandLogoDef(key: 'upstox', name: 'Upstox', category: BrandLogoCategory.invest, keywords: ['upstox'], bg: Color(0xFF421C78), fg: Colors.white, monogram: 'UP'),
  BrandLogoDef(key: 'angelone', name: 'Angel One', category: BrandLogoCategory.invest, keywords: ['angel one', 'angelone'], bg: Color(0xFF123E8C), fg: Color(0xFFFF7A00), monogram: 'A1'),
  BrandLogoDef(key: 'gold', name: 'Gold / SGB', category: BrandLogoCategory.invest, keywords: ['gold', 'sgb'], bg: Color(0xFF2B2108), fg: Color(0xFFFFC93C), monogram: 'Au'),
  BrandLogoDef(key: 'fd', name: 'Fixed Deposit / PPF', category: BrandLogoCategory.invest, keywords: ['fd', 'fixed deposit', 'ppf', 'pot', 'education'], bg: Color(0xFF16332D), fg: Color(0xFF2DD4BF), monogram: 'FD'),

  // ---- WALLETS, UPI & PAYMENTS ----
  BrandLogoDef(key: 'paytm_bank', name: 'Paytm Bank / Wallet', category: BrandLogoCategory.wallet, keywords: ['paytm'], bg: Color(0xFF002970), fg: Color(0xFF00BAF2), monogram: 'Pt'),
  BrandLogoDef(key: 'phonepe', name: 'PhonePe', category: BrandLogoCategory.wallet, keywords: ['phonepe', 'phone pe'], bg: Color(0xFF5F259F), fg: Colors.white, monogram: 'पे'),
  BrandLogoDef(key: 'gpay', name: 'Google Pay', category: BrandLogoCategory.wallet, keywords: ['gpay', 'google pay'], bg: Colors.white, fg: Color(0xFF4285F4), monogram: 'G'),
  BrandLogoDef(key: 'bhim', name: 'BHIM UPI', category: BrandLogoCategory.wallet, keywords: ['bhim', 'upi lite'], bg: Color(0xFFF4F6FA), fg: Color(0xFF007B3A), monogram: 'BH'),
  BrandLogoDef(key: 'amazon', name: 'Amazon Pay', category: BrandLogoCategory.wallet, keywords: ['amazon pay', 'amazon'], bg: Color(0xFF131921), fg: Color(0xFFFF9900), monogram: 'a'),
  BrandLogoDef(key: 'payzapp', name: 'PayZapp', category: BrandLogoCategory.wallet, keywords: ['payzapp'], bg: Color(0xFF004C8F), fg: Color(0xFF38BDF8), monogram: 'PZ'),
  BrandLogoDef(key: 'cred', name: 'CRED', category: BrandLogoCategory.wallet, keywords: ['cred'], bg: Color(0xFF0A0A0D), fg: Colors.white, monogram: 'C'),
  BrandLogoDef(key: 'mobikwik', name: 'MobiKwik', category: BrandLogoCategory.wallet, keywords: ['mobikwik'], bg: Color(0xFF0062D1), fg: Colors.white, monogram: 'MK'),
  BrandLogoDef(key: 'freecharge', name: 'Freecharge', category: BrandLogoCategory.wallet, keywords: ['freecharge'], bg: Color(0xFFE37222), fg: Colors.white, monogram: 'FC'),
  BrandLogoDef(key: 'irctc', name: 'IRCTC', category: BrandLogoCategory.wallet, keywords: ['irctc'], bg: Color(0xFF003A8F), fg: Color(0xFFFF7A00), monogram: 'IR'),
  BrandLogoDef(key: 'cash', name: 'Cash', category: BrandLogoCategory.wallet, keywords: ['cash'], bg: Color(0xFF0C3B2E), fg: Color(0xFF00E5A0), monogram: '₹'),

  // ---- INDIAN BANKS ----
  BrandLogoDef(key: 'hdfc', name: 'HDFC Bank', category: BrandLogoCategory.bank, keywords: ['hdfc'], bg: Color(0xFF004C8F), fg: Colors.white, accent: Color(0xFFED232A)),
  BrandLogoDef(key: 'icici', name: 'ICICI Bank', category: BrandLogoCategory.bank, keywords: ['icici'], bg: Color(0xFFF37E20), fg: Color(0xFF8C1D24), monogram: 'i'),
  BrandLogoDef(key: 'sbi', name: 'State Bank of India', category: BrandLogoCategory.bank, keywords: ['sbi', 'state bank'], bg: Color(0xFF280071), fg: Color(0xFF00B5EF)),
  BrandLogoDef(key: 'axis', name: 'Axis Bank', category: BrandLogoCategory.bank, keywords: ['axis'], bg: Color(0xFF97144D), fg: Colors.white),
  BrandLogoDef(key: 'kotak', name: 'Kotak Mahindra', category: BrandLogoCategory.bank, keywords: ['kotak'], bg: Color(0xFFED1C24), fg: Colors.white, accent: Color(0xFF003874)),
  BrandLogoDef(key: 'idfc', name: 'IDFC FIRST Bank', category: BrandLogoCategory.bank, keywords: ['idfc'], bg: Color(0xFF9C1D26), fg: Colors.white),
  BrandLogoDef(key: 'jupiter', name: 'Jupiter', category: BrandLogoCategory.bank, keywords: ['jupiter'], bg: Color(0xFF1F1630), fg: Color(0xFFE85D3F)),
  BrandLogoDef(key: 'fi', name: 'Fi Money', category: BrandLogoCategory.bank, keywords: ['(fi)', 'fi money'], bg: Color(0xFF0B2E2B), fg: Color(0xFF00B5A5), monogram: 'fi'),
  BrandLogoDef(key: 'federal', name: 'Federal Bank', category: BrandLogoCategory.bank, keywords: ['federal'], bg: Color(0xFF004C97), fg: Color(0xFFFFC107)),
  BrandLogoDef(key: 'slice', name: 'Slice', category: BrandLogoCategory.bank, keywords: ['slice'], bg: Color(0xFF6B39F4), fg: Colors.white),
  BrandLogoDef(key: 'canara', name: 'Canara Bank', category: BrandLogoCategory.bank, keywords: ['canara'], bg: Color(0xFF0093DD), fg: Color(0xFFFFD100)),
  BrandLogoDef(key: 'yes', name: 'Yes Bank', category: BrandLogoCategory.bank, keywords: ['yes bank', 'yes '], bg: Color(0xFF0052A1), fg: Color(0xFFE31E24)),
  BrandLogoDef(key: 'indusind', name: 'IndusInd Bank', category: BrandLogoCategory.bank, keywords: ['indusind'], bg: Color(0xFF8C1D24), fg: Color(0xFFF4E1C1), monogram: 'IB'),
  BrandLogoDef(key: 'rbl', name: 'RBL Bank', category: BrandLogoCategory.bank, keywords: ['rbl'], bg: Color(0xFF1E3A8A), fg: Color(0xFFEF4444), monogram: 'RBL'),
  BrandLogoDef(key: 'hsbc', name: 'HSBC', category: BrandLogoCategory.bank, keywords: ['hsbc'], bg: Colors.white, fg: Color(0xFFDB0011)),
  BrandLogoDef(key: 'airtel', name: 'Airtel Payments Bank', category: BrandLogoCategory.bank, keywords: ['airtel'], bg: Color(0xFFE40000), fg: Colors.white),
  BrandLogoDef(key: 'csb', name: 'CSB Bank', category: BrandLogoCategory.bank, keywords: ['csb'], bg: Color(0xFF004A8F), fg: Color(0xFFFFC107), monogram: 'CSB'),
  BrandLogoDef(key: 'pnb', name: 'Punjab National Bank', category: BrandLogoCategory.bank, keywords: ['pnb', 'punjab national'], bg: Color(0xFF911938), fg: Color(0xFFFBB034), monogram: 'PNB'),
  BrandLogoDef(key: 'bob', name: 'Bank of Baroda', category: BrandLogoCategory.bank, keywords: ['bob', 'baroda'], bg: Color(0xFFF26522), fg: Colors.white, monogram: 'BoB'),
  BrandLogoDef(key: 'union', name: 'Union Bank', category: BrandLogoCategory.bank, keywords: ['union bank'], bg: Color(0xFF00539F), fg: Color(0xFFE31E24), monogram: 'UBI'),
  BrandLogoDef(key: 'indian', name: 'Indian Bank', category: BrandLogoCategory.bank, keywords: ['indian bank'], bg: Color(0xFF0047AB), fg: Color(0xFFFFC107), monogram: 'IB'),
  BrandLogoDef(key: 'boi', name: 'Bank of India', category: BrandLogoCategory.bank, keywords: ['bank of india'], bg: Color(0xFF0055A4), fg: Color(0xFFFF8C00), monogram: 'BOI'),
  BrandLogoDef(key: 'idbi', name: 'IDBI Bank', category: BrandLogoCategory.bank, keywords: ['idbi'], bg: Color(0xFF007A5E), fg: Color(0xFFF58220), monogram: 'IDB'),
  BrandLogoDef(key: 'cbi', name: 'Central Bank of India', category: BrandLogoCategory.bank, keywords: ['central bank'], bg: Color(0xFF005BAC), fg: Color(0xFFED1C24), monogram: 'CBI'),
  BrandLogoDef(key: 'sib', name: 'South Indian Bank', category: BrandLogoCategory.bank, keywords: ['south indian'], bg: Color(0xFF8E1B20), fg: Colors.white, monogram: 'SIB'),
  BrandLogoDef(key: 'ktk', name: 'Karnataka Bank', category: BrandLogoCategory.bank, keywords: ['karnataka'], bg: Color(0xFF6B1D7A), fg: Color(0xFFFFC107), monogram: 'KBL'),
  BrandLogoDef(key: 'au', name: 'AU Small Finance', category: BrandLogoCategory.bank, keywords: ['au bank', 'au small', ' au '], bg: Color(0xFF6E1E62), fg: Color(0xFFF58220), monogram: 'AU'),
  BrandLogoDef(key: 'equitas', name: 'Equitas Bank', category: BrandLogoCategory.bank, keywords: ['equitas'], bg: Color(0xFF0A4D8C), fg: Color(0xFF8DC63F), monogram: 'EQ'),
  BrandLogoDef(key: 'bandhan', name: 'Bandhan Bank', category: BrandLogoCategory.bank, keywords: ['bandhan'], bg: Color(0xFF004F8C), fg: Color(0xFFEF4444), monogram: 'BB'),
  BrandLogoDef(key: 'ujjivan', name: 'Ujjivan SFB', category: BrandLogoCategory.bank, keywords: ['ujjivan'], bg: Color(0xFF008C8C), fg: Color(0xFFFF9900), monogram: 'UJ'),
  BrandLogoDef(key: 'citi', name: 'Citibank', category: BrandLogoCategory.bank, keywords: ['citi'], bg: Color(0xFF003B70), fg: Colors.white, accent: Color(0xFFD9261C)),
  BrandLogoDef(key: 'sc', name: 'Standard Chartered', category: BrandLogoCategory.bank, keywords: ['standard chartered'], bg: Color(0xFF0072AA), fg: Color(0xFF21AA47), monogram: 'SC'),
  BrandLogoDef(key: 'dbs', name: 'DBS Bank', category: BrandLogoCategory.bank, keywords: ['dbs', 'digibank'], bg: Color(0xFF1A1A22), fg: Color(0xFFFF3333), monogram: 'DBS'),

  // ---- OTHER ----
  BrandLogoDef(key: 'home_loan', name: 'Home Loan', category: BrandLogoCategory.other, keywords: ['home loan'], bg: Color(0xFF331820), fg: Color(0xFFFF5E73), monogram: 'HL'),
  BrandLogoDef(key: 'insurance', name: 'Insurance', category: BrandLogoCategory.other, keywords: ['insurance'], bg: Color(0xFF132D46), fg: Color(0xFF38BDF8), monogram: 'INS'),
  BrandLogoDef(key: 'tax', name: 'Tax', category: BrandLogoCategory.other, keywords: ['tax'], bg: Color(0xFF2A2416), fg: Color(0xFFF5C451), monogram: 'TAX'),
];

final Map<String, BrandLogoDef> _kLogoByKey = {
  for (final d in kIndianBrandLogos) d.key: d,
};

BrandLogoDef? brandLogoByKey(String? key) => key == null ? null : _kLogoByKey[key];

/// Resolves the logo key to display for [account]:
/// - Explicit user choice (`account.logoKey`) always wins (`'__icon__'` forces generic icon).
/// - Otherwise auto-matches from `account.name` (most specific brand first).
String? resolveAccountLogoKey(Account account) {
  if (account.logoKey != null && account.logoKey!.isNotEmpty) {
    if (account.logoKey == kForceGenericIconKey) return null;
    return _kLogoByKey.containsKey(account.logoKey) ? account.logoKey : null;
  }
  final n = account.name.trim().toLowerCase();
  if (n.isEmpty) return null;
  if (n == 'fi') return 'fi';
  if (n == 'fd') return 'fd';
  if (n == 'cash') return 'cash';
  for (final def in kIndianBrandLogos) {
    for (final kw in def.keywords) {
      if (n.contains(kw)) return def.key;
    }
  }
  return null;
}

/// Renders either the resolved authentic Indian brand logo badge or falls back to [CategoryBadge].
class AccountLogoBadge extends StatelessWidget {
  const AccountLogoBadge({
    super.key,
    required this.account,
    this.size = 40,
    this.radius = 12,
  });

  final Account account;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final key = resolveAccountLogoKey(account);
    if (key == null) {
      return CategoryBadge(
        iconName: account.iconName,
        color: account.color,
        size: size,
        radius: radius,
      );
    }
    return BrandLogoTile(logoKey: key, size: size, radius: radius);
  }
}

/// Standalone crisp vector emblem for any key in [kIndianBrandLogos].
class BrandLogoTile extends StatelessWidget {
  const BrandLogoTile({
    super.key,
    required this.logoKey,
    this.size = 40,
    this.radius = 12,
  });

  final String logoKey;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final def = _kLogoByKey[logoKey];
    if (def == null) {
      return SizedBox(width: size, height: size);
    }

    final custom = _hasCustomPainter(def.key);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: def.bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: (def.bg.computeLuminance() > 0.7 ? Colors.black : Colors.white).withValues(alpha: 0.14),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: custom
          ? CustomPaint(
              size: Size(size, size),
              painter: _BrandVectorPainter(def.key),
            )
          : Text(
              def.monogram,
              style: TextStyle(
                color: def.fg,
                fontSize: def.monogram.length >= 3
                    ? size * 0.28
                    : (def.monogram.length == 2 ? size * 0.34 : size * 0.44),
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
                height: 1.0,
              ),
              textAlign: TextAlign.center,
            ),
    );
  }
}

bool _hasCustomPainter(String key) => const {
      'hdfc',
      'sbi',
      'axis',
      'icici',
      'kotak',
      'idfc',
      'federal',
      'canara',
      'yes',
      'hsbc',
      'citi',
      'mastercard',
      'rupay',
      'gpay',
      'amazon',
      'amazon_icici',
      'kite',
      'groww',
      'slice',
      'jupiter',
      'airtel',
      'cash',
      'gold',
      'bhim',
      'cred',
    }.contains(key);

class _BrandVectorPainter extends CustomPainter {
  _BrandVectorPainter(this.key);
  final String key;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    switch (key) {
      case 'hdfc':
        // Official HDFC square: red outer ring with white cross & dark blue center block
        canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64), Paint()..color = const Color(0xFFED232A));
        canvas.drawRect(Rect.fromLTWH(w * 0.28, h * 0.28, w * 0.44, h * 0.44), Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(w * 0.45, h * 0.14, w * 0.10, h * 0.72), Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(w * 0.14, h * 0.45, w * 0.72, h * 0.10), Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(w * 0.37, h * 0.37, w * 0.26, h * 0.26), Paint()..color = const Color(0xFF004C8F));
      case 'sbi':
        // Iconic SBI cyan circle with white keyhole
        canvas.drawCircle(Offset(cx, cy), w * 0.34, Paint()..color = const Color(0xFF00B5EF));
        canvas.drawCircle(Offset(cx, cy * 0.94), w * 0.105, Paint()..color = const Color(0xFF280071));
        canvas.drawRect(Rect.fromLTWH(cx - w * 0.036, cy * 0.94, w * 0.072, h * 0.42), Paint()..color = const Color(0xFF280071));
      case 'axis':
        // Iconic Axis burgundy 'A' ribbon
        final p = Path()
          ..moveTo(cx, h * 0.18)
          ..lineTo(w * 0.78, h * 0.78)
          ..lineTo(w * 0.59, h * 0.78)
          ..lineTo(cx, h * 0.46)
          ..lineTo(w * 0.32, h * 0.78)
          ..lineTo(w * 0.22, h * 0.78)
          ..close();
        canvas.drawPath(p, Paint()..color = Colors.white);
      case 'icici':
        // ICICI deep maroon curved swirl + dot i
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF37E20), Color(0xFFB02A30)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        canvas.drawCircle(Offset(cx * 1.04, h * 0.26), w * 0.09, Paint()..color = Colors.white);
        final stroke = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.11
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(cx * 1.04, h * 0.43), Offset(cx * 0.92, h * 0.76), stroke);
        canvas.drawArc(Rect.fromLTWH(w * 0.20, h * 0.40, w * 0.60, h * 0.40), math.pi * 0.85, math.pi * 0.75, false,
            stroke..strokeWidth = w * 0.065);
      case 'kotak':
        // Kotak blue/white infinity mark on red
        final p = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.095;
        canvas.drawCircle(Offset(w * 0.34, cy), w * 0.16, p);
        canvas.drawCircle(Offset(w * 0.66, cy), w * 0.16, p);
        canvas.drawLine(Offset(w * 0.18, h * 0.72), Offset(w * 0.82, h * 0.72),
            Paint()..color = const Color(0xFF003874)..strokeWidth = w * 0.11);
      case 'idfc':
        // IDFC FIRST clean white horizontal stacked bars inside maroon badge
        final bar = Paint()..color = Colors.white;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.25, w * 0.56, h * 0.11), Radius.circular(w * 0.04)), bar);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.45, w * 0.38, h * 0.11), Radius.circular(w * 0.04)), bar);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.65, w * 0.22, h * 0.11), Radius.circular(w * 0.04)), bar);
      case 'federal':
        // Federal blue/gold ribbon F
        canvas.drawRect(Rect.fromLTWH(0, h * 0.72, w, h * 0.28), Paint()..color = const Color(0xFFFFC107));
        final p = Paint()..color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(w * 0.26, h * 0.20, w * 0.14, h * 0.44), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.26, h * 0.20, w * 0.48, h * 0.12), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.26, h * 0.40, w * 0.36, h * 0.11), p);
      case 'canara':
        // Canara interlocking sky-blue & gold triangles
        final yellow = Path()
          ..moveTo(w * 0.20, h * 0.72)
          ..lineTo(cx, h * 0.24)
          ..lineTo(w * 0.68, h * 0.72)
          ..close();
        canvas.drawPath(yellow, Paint()..color = const Color(0xFFFFD100));
        final inner = Path()
          ..moveTo(w * 0.42, h * 0.72)
          ..lineTo(w * 0.62, h * 0.38)
          ..lineTo(w * 0.82, h * 0.72)
          ..close();
        canvas.drawPath(inner, Paint()..color = const Color(0xFF00579E));
      case 'yes':
        // Yes Bank white Y with red tick
        final tick = Paint()
          ..color = const Color(0xFFE31E24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.13
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final path = Path()
          ..moveTo(w * 0.20, h * 0.52)
          ..lineTo(w * 0.42, h * 0.72)
          ..lineTo(w * 0.80, h * 0.28);
        canvas.drawPath(path, tick);
      case 'hsbc':
        // Iconic HSBC red bow-tie hexagons
        final red = Paint()..color = const Color(0xFFDB0011);
        final left = Path()
          ..moveTo(w * 0.12, cy)
          ..lineTo(w * 0.36, h * 0.26)
          ..lineTo(w * 0.36, h * 0.74)
          ..close();
        final right = Path()
          ..moveTo(w * 0.88, cy)
          ..lineTo(w * 0.64, h * 0.26)
          ..lineTo(w * 0.64, h * 0.74)
          ..close();
        final top = Path()
          ..moveTo(w * 0.36, h * 0.26)
          ..lineTo(w * 0.64, h * 0.26)
          ..lineTo(cx, cy)
          ..close();
        final bot = Path()
          ..moveTo(w * 0.36, h * 0.74)
          ..lineTo(w * 0.64, h * 0.74)
          ..lineTo(cx, cy)
          ..close();
        canvas.drawPath(left, red);
        canvas.drawPath(right, red);
        canvas.drawPath(top, red);
        canvas.drawPath(bot, red);
      case 'citi':
        // Citibank white word-arc with iconic red umbrella curve
        final red = Paint()
          ..color = const Color(0xFFD9261C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.09
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.60, h * 0.38), math.pi * 1.1, math.pi * 0.8, false, red);
        final bar = Paint()..color = Colors.white;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.56, w * 0.56, h * 0.12), Radius.circular(w * 0.05)), bar);
      case 'mastercard':
        canvas.drawCircle(Offset(w * 0.38, cy), w * 0.24, Paint()..color = const Color(0xFFEB001B));
        canvas.drawCircle(Offset(w * 0.62, cy), w * 0.24, Paint()..color = const Color(0xFFF79E1B).withValues(alpha: 0.9));
      case 'rupay':
        final p1 = Path()
          ..moveTo(w * 0.26, h * 0.26)
          ..lineTo(w * 0.56, cy)
          ..lineTo(w * 0.26, h * 0.74)
          ..lineTo(w * 0.40, h * 0.74)
          ..lineTo(w * 0.70, cy)
          ..lineTo(w * 0.40, h * 0.26)
          ..close();
        canvas.drawPath(p1, Paint()..color = const Color(0xFF00A859));
        final p2 = Path()
          ..moveTo(w * 0.44, h * 0.26)
          ..lineTo(w * 0.74, cy)
          ..lineTo(w * 0.44, h * 0.74)
          ..lineTo(w * 0.58, h * 0.74)
          ..lineTo(w * 0.88, cy)
          ..lineTo(w * 0.58, h * 0.26)
          ..close();
        canvas.drawPath(p2, Paint()..color = const Color(0xFFFF671F));
      case 'gpay':
        // 4-color Google G arc
        final r = Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.60, h * 0.60);
        final sw = w * 0.13;
        canvas.drawArc(r, -math.pi * 0.15, math.pi * 0.45, false, Paint()..color = const Color(0xFF4285F4)..style = PaintingStyle.stroke..strokeWidth = sw);
        canvas.drawArc(r, math.pi * 0.30, math.pi * 0.45, false, Paint()..color = const Color(0xFF34A853)..style = PaintingStyle.stroke..strokeWidth = sw);
        canvas.drawArc(r, math.pi * 0.75, math.pi * 0.45, false, Paint()..color = const Color(0xFFFBBC05)..style = PaintingStyle.stroke..strokeWidth = sw);
        canvas.drawArc(r, math.pi * 1.20, math.pi * 0.55, false, Paint()..color = const Color(0xFFEA4335)..style = PaintingStyle.stroke..strokeWidth = sw);
        canvas.drawRect(Rect.fromLTWH(cx, cy - sw * 0.45, w * 0.32, sw * 0.9), Paint()..color = const Color(0xFF4285F4));
      case 'amazon':
      case 'amazon_icici':
        // Iconic orange smile arrow
        final smile = Paint()
          ..color = const Color(0xFFFF9900)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.095
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromLTWH(w * 0.18, h * 0.28, w * 0.64, h * 0.42), math.pi * 0.18, math.pi * 0.64, false, smile);
        final tip = Path()
          ..moveTo(w * 0.72, h * 0.50)
          ..lineTo(w * 0.84, h * 0.58)
          ..lineTo(w * 0.72, h * 0.70)
          ..close();
        canvas.drawPath(tip, Paint()..color = const Color(0xFFFF9900));
      case 'kite':
        final top = Path()
          ..moveTo(w * 0.20, h * 0.70)
          ..lineTo(w * 0.48, h * 0.20)
          ..lineTo(w * 0.80, h * 0.42)
          ..lineTo(w * 0.48, h * 0.62)
          ..close();
        canvas.drawPath(top, Paint()..color = const Color(0xFFFF5722));
        final wing = Path()
          ..moveTo(w * 0.48, h * 0.62)
          ..lineTo(w * 0.80, h * 0.42)
          ..lineTo(w * 0.56, h * 0.80)
          ..close();
        canvas.drawPath(wing, Paint()..color = const Color(0xFFD84315));
      case 'groww':
        canvas.drawCircle(Offset(cx, cy), w * 0.34, Paint()..color = const Color(0xFF00D09C));
        final wave = Path()
          ..moveTo(w * 0.18, cy * 1.15)
          ..quadraticBezierTo(w * 0.42, h * 0.36, w * 0.56, cy * 1.05)
          ..quadraticBezierTo(w * 0.72, h * 0.68, w * 0.84, h * 0.38)
          ..lineTo(w * 0.84, h * 0.84)
          ..lineTo(w * 0.16, h * 0.84)
          ..close();
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: w * 0.34)));
        canvas.drawPath(wave, Paint()..color = const Color(0xFF5367FF));
        canvas.restore();
      case 'slice':
        final bar = Paint()
          ..color = Colors.white
          ..strokeWidth = w * 0.14
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * 0.28, h * 0.72), Offset(w * 0.72, h * 0.28), bar);
        canvas.drawCircle(Offset(w * 0.30, h * 0.30), w * 0.08, Paint()..color = const Color(0xFF00E5A0));
      case 'jupiter':
        canvas.drawCircle(Offset(cx, cy), w * 0.22, Paint()..color = const Color(0xFFE85D3F));
        canvas.drawArc(
          Rect.fromLTWH(w * 0.14, h * 0.34, w * 0.72, h * 0.32),
          -math.pi * 0.1,
          math.pi * 1.25,
          false,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.07
            ..strokeCap = StrokeCap.round,
        );
      case 'airtel':
        canvas.drawArc(
          Rect.fromLTWH(w * 0.20, h * 0.22, w * 0.60, h * 0.56),
          math.pi * 0.9,
          math.pi * 1.35,
          false,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.12
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(Offset(w * 0.56, h * 0.62), w * 0.09, Paint()..color = Colors.white);
      case 'bhim':
        final p1 = Path()
          ..moveTo(w * 0.26, h * 0.24)
          ..lineTo(w * 0.54, cy)
          ..lineTo(w * 0.26, h * 0.76)
          ..close();
        canvas.drawPath(p1, Paint()..color = const Color(0xFFFF7A00));
        final p2 = Path()
          ..moveTo(w * 0.48, h * 0.24)
          ..lineTo(w * 0.76, cy)
          ..lineTo(w * 0.48, h * 0.76)
          ..close();
        canvas.drawPath(p2, Paint()..color = const Color(0xFF007B3A));
      case 'cred':
        final shield = Path()
          ..moveTo(w * 0.24, h * 0.20)
          ..lineTo(w * 0.76, h * 0.20)
          ..lineTo(w * 0.76, h * 0.56)
          ..lineTo(cx, h * 0.80)
          ..lineTo(w * 0.24, h * 0.56)
          ..close();
        canvas.drawPath(
          shield,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.08,
        );
        canvas.drawLine(Offset(w * 0.36, h * 0.40), Offset(w * 0.64, h * 0.40),
            Paint()..color = Colors.white..strokeWidth = w * 0.065);
        canvas.drawLine(Offset(w * 0.42, h * 0.54), Offset(w * 0.58, h * 0.54),
            Paint()..color = Colors.white..strokeWidth = w * 0.065);
      case 'cash':
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.28, w * 0.68, h * 0.44), Radius.circular(w * 0.08)),
          Paint()
            ..color = const Color(0xFF00E5A0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.075,
        );
        canvas.drawCircle(Offset(cx, cy), w * 0.11, Paint()..color = const Color(0xFF00E5A0));
      case 'gold':
        final bar = Path()
          ..moveTo(w * 0.26, h * 0.36)
          ..lineTo(w * 0.74, h * 0.36)
          ..lineTo(w * 0.84, h * 0.68)
          ..lineTo(w * 0.16, h * 0.68)
          ..close();
        canvas.drawPath(
          bar,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFE57F), Color(0xFFFFB300)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _BrandVectorPainter old) => old.key != key;
}

/// Searchable, categorized Indian Bank / Card / Wallet / Fund Logo Picker.
/// Returns:
/// - a brand `logoKey` string when user selects a logo
/// - `kForceGenericIconKey` when user chooses generic icon
/// - `''` (empty) when user selects Auto-match
/// - `null` when sheet is dismissed without change
Future<String?> showBrandLogoPickerSheet(
  BuildContext context, {
  required String? currentLogoKey,
  required String accountName,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.p.surface,
    builder: (_) => _BrandLogoPickerBody(
      currentLogoKey: currentLogoKey,
      accountName: accountName,
    ),
  );
}

class _BrandLogoPickerBody extends StatefulWidget {
  const _BrandLogoPickerBody({
    required this.currentLogoKey,
    required this.accountName,
  });

  final String? currentLogoKey;
  final String accountName;

  @override
  State<_BrandLogoPickerBody> createState() => _BrandLogoPickerBodyState();
}

class _BrandLogoPickerBodyState extends State<_BrandLogoPickerBody> {
  final _searchCtrl = TextEditingController();
  BrandLogoCategory? _cat;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = kIndianBrandLogos.where((d) {
      if (_cat != null && d.category != _cat) return false;
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.key.toLowerCase().contains(q) ||
          d.keywords.any((k) => k.contains(q));
    }).toList();

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(context).viewInsets.bottom + 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('CHOOSE BANK / BRAND LOGO', style: microLabel(p.textSecondary)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context, ''),
                    child: Text('Auto', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, kForceGenericIconKey),
                    child: Text('Icon', style: TextStyle(color: p.textSecondary, fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search HDFC, SBI, ICICI, Paytm, Kite, PPFAS...',
                  hintStyle: TextStyle(color: p.textTertiary, fontSize: 12.5),
                  prefixIcon: Icon(Icons.search_rounded, color: p.textTertiary, size: 19),
                  suffixIcon: q.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, size: 17, color: p.textTertiary),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: p.surfaceElevated,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _catChip(p, 'All', null),
                    for (final c in BrandLogoCategory.values) ...[
                      const SizedBox(width: 6),
                      _catChip(p, c.label, c),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  itemCount: items.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.86,
                  ),
                  itemBuilder: (_, i) {
                    final def = items[i];
                    final active = widget.currentLogoKey == def.key;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context, def.key);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        decoration: BoxDecoration(
                          color: active ? p.accent.withValues(alpha: 0.14) : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: active ? p.accent : p.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                BrandLogoTile(logoKey: def.key, size: 38, radius: 11),
                                if (active)
                                  Positioned(
                                    right: -4,
                                    top: -4,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                                      child: const Icon(Icons.check_rounded, size: 10, color: Colors.white),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              def.name,
                              style: TextStyle(
                                color: active ? p.accent : p.textPrimary,
                                fontSize: 9.8,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                              ),
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _catChip(LedgrPalette p, String label, BrandLogoCategory? val) {
    final active = _cat == val;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      visualDensity: VisualDensity.compact,
      selectedColor: p.accent.withValues(alpha: 0.2),
      backgroundColor: p.surfaceElevated,
      side: BorderSide(color: active ? p.accent : p.border),
      labelStyle: TextStyle(
        color: active ? p.accent : p.textSecondary,
        fontSize: 11.2,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => setState(() => _cat = val),
    );
  }
}
