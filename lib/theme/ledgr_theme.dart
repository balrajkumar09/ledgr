import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';

/// Curated editorial hues for the Mono design system (plus any custom hex picker color).
const List<({String name, String hex})> kMonoAccentPresets = [
  (name: 'Slate Blue', hex: '#4B679A'),
  (name: 'Pine Sage', hex: '#2D6A5B'),
  (name: 'Terracotta', hex: '#B35D4C'),
  (name: 'Warm Plum', hex: '#7C5388'),
  (name: 'Ochre', hex: '#A4783A'),
  (name: 'Charcoal', hex: '#4A4E58'),
];

/// Parses a `#RRGGBB` or `#RGB` hex string into a [Color] (falls back to Slate Blue).
Color parseHexColor(String hex, {Color fallback = const Color(0xFF4B679A)}) {
  var c = hex.trim().replaceFirst('#', '');
  if (c.length == 3) {
    c = c.split('').map((ch) => '$ch$ch').join();
  }
  if (c.length == 6) {
    final v = int.tryParse(c, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  if (c.length == 8) {
    final v = int.tryParse(c, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

/// Formats an opaque [Color] as uppercase `#RRGGBB`.
String colorToHex(Color c) {
  final rgb = c.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

double _channelLuminance(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// WCAG 2.1 relative luminance (`0.0` black → `1.0` white).
double relativeLuminance(Color c) =>
    0.2126 * _channelLuminance(c.r) +
    0.7152 * _channelLuminance(c.g) +
    0.0722 * _channelLuminance(c.b);

/// WCAG 2.1 contrast ratio (`1.0` → `21.0`).
double wcagContrastRatio(Color a, Color b) {
  final l1 = relativeLuminance(a);
  final l2 = relativeLuminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

/// Nudges HSL lightness until [color] reaches at least [minRatio] contrast against [bg].
Color ensureContrastColor(
  HSLColor base,
  Color bg, {
  required bool isLightBg,
  double minRatio = 4.6,
}) {
  var l = base.lightness.clamp(0.08, 0.94);
  for (var i = 0; i < 48; i++) {
    final candidate = base.withLightness(l).toColor();
    if (wcagContrastRatio(candidate, bg) >= minRatio) return candidate;
    l = isLightBg ? math.max(0.10, l - 0.02) : math.min(0.94, l + 0.02);
  }
  return base.withLightness(isLightBg ? 0.12 : 0.92).toColor();
}

/// Complete theme token contract supporting:
/// - **Classic**: Original Ledgr Obsidian / OLED / Alabaster / Porcelain palettes (unchanged).
/// - **Atelier**: Tactile glass, `24–28px` curves, soft aurora mesh, crisp Inter display font.
/// - **Mono**: Grid-free matte paper/slate, custom hue w/ live WCAG AA auto-contrast,
///   Soft vs. Sharp corners, and Inter + Playfair Display Italic + JetBrains Mono tri-stack.
@immutable
class LedgrPalette extends ThemeExtension<LedgrPalette> {
  const LedgrPalette({
    required this.isDark,
    required this.isOled,
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceGlass,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.income,
    required this.expense,
    required this.transfer,
    required this.accent,
    required this.warning,
    required this.dockBg,
    required this.heroStart,
    required this.heroEnd,
    // Design-system extension tokens (defaults preserve Classic 1:1)
    this.style = DesignSystemStyle.classic,
    this.monoCorners = MonoCorners.soft,
    this.accentInk = Colors.white,
    this._heroAccent,
    this.bgWordColor = const Color(0x284B679A),
    this.chartRamp = const [
      Color(0xFF6EA8FE),
      Color(0xFF818CF8),
      Color(0xFF00E5A0),
      Color(0xFFF5C451),
    ],
    this.meshColors = const [],
    this.cardRadius = 22.0,
    this.heroRadius = 24.0,
    this.rowRadius = 14.0,
    this.buttonRadius = 11.0,
    this.minContrastRatio = 4.6,
    this.displayFont,
    this.serifFont,
    this.monoFont,
    this.useHairlineRows = false,
    this.monoToneHex = '#4B679A',
    this.incCardStart,
    this.incCardEnd,
    this.expCardStart,
    this.expCardEnd,
    this.fabBg,
    this.fabInk,
    this.entryHeaderStart,
    this.entryHeaderEnd,
    this.entryHeaderGlow,
  });

  final bool isDark;
  final bool isOled;
  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceGlass;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color income;
  final Color expense;
  final Color transfer;
  final Color accent;
  final Color warning;
  final Color dockBg;
  final Color heroStart;
  final Color heroEnd;

  // Extended tokens for Atelier & Mono customization
  final DesignSystemStyle style;
  final MonoCorners monoCorners;
  final Color accentInk;
  final Color? _heroAccent;
  Color get heroAccent => _heroAccent ?? textPrimary;
  final Color bgWordColor;
  final List<Color> chartRamp;
  final List<Color> meshColors;
  final double cardRadius;
  final double heroRadius;
  final double rowRadius;
  final double buttonRadius;
  final double minContrastRatio;
  final String? displayFont;
  final String? serifFont;
  final String? monoFont;
  final bool useHairlineRows;
  final String monoToneHex;
  final Color? incCardStart;
  final Color? incCardEnd;
  final Color? expCardStart;
  final Color? expCardEnd;
  final Color? fabBg;
  final Color? fabInk;
  final Color? entryHeaderStart;
  final Color? entryHeaderEnd;
  final Color? entryHeaderGlow;

  bool get isClassic => style == DesignSystemStyle.classic;
  bool get isAtelier => style == DesignSystemStyle.atelier;
  bool get isMono => style == DesignSystemStyle.mono;
  bool get isSharpMono => isMono && monoCorners == MonoCorners.sharp;
  /// Transparent when a mesh backdrop is active so Atelier/Mono washes shine through.
  Color get scaffoldBg => meshColors.isNotEmpty ? Colors.transparent : bg;

  static const obsidian = LedgrPalette(
    isDark: true,
    isOled: false,
    bg: Color(0xFF0A0A0E),
    surface: Color(0xFF13131A),
    surfaceElevated: Color(0xFF1C1C26),
    surfaceGlass: Color(0x14FFFFFF),
    border: Color(0x17FFFFFF),
    borderStrong: Color(0x2EFFFFFF),
    textPrimary: Color(0xFFF6F6F9),
    textSecondary: Color(0xFF9A9AA9),
    textTertiary: Color(0xFF636373),
    income: Color(0xFF00E5A0),
    expense: Color(0xFFFF5E73),
    transfer: Color(0xFF8374FF),
    accent: Color(0xFF8374FF),
    warning: Color(0xFFF5C451),
    dockBg: Color(0xEB15151E),
    heroStart: Color(0xFF191926),
    heroEnd: Color(0xFF0F1016),
  );

  /// True pitch-black OLED theme for Samsung AMOLED displays.
  static const oled = LedgrPalette(
    isDark: true,
    isOled: true,
    bg: Color(0xFF000000),
    surface: Color(0xFF09090C),
    surfaceElevated: Color(0xFF121218),
    surfaceGlass: Color(0x12FFFFFF),
    border: Color(0xFF1C1C24),
    borderStrong: Color(0xFF2E2E3A),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF9C9CAD),
    textTertiary: Color(0xFF616170),
    income: Color(0xFF00F0A8),
    expense: Color(0xFFFF5A72),
    transfer: Color(0xFF8C7DFF),
    accent: Color(0xFF8C7DFF),
    warning: Color(0xFFFFCA4F),
    dockBg: Color(0xF507070A),
    heroStart: Color(0xFF0E0E14),
    heroEnd: Color(0xFF000000),
  );

  static const alabaster = LedgrPalette(
    isDark: false,
    isOled: false,
    bg: Color(0xFFF4F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEDEEF5),
    surfaceGlass: Color(0x0A111322),
    border: Color(0xFFE5E7F0),
    borderStrong: Color(0xFFD0D4E4),
    textPrimary: Color(0xFF101223),
    textSecondary: Color(0xFF5E637A),
    textTertiary: Color(0xFF8E93A8),
    income: Color(0xFF00A878),
    expense: Color(0xFFE5435B),
    transfer: Color(0xFF635BFF),
    accent: Color(0xFF635BFF),
    warning: Color(0xFFD99000),
    dockBg: Color(0xF0FFFFFF),
    heroStart: Color(0xFF16182A),
    heroEnd: Color(0xFF282B4A),
  );

  /// Ultra-crisp pure white light theme for high-clarity daylight reading.
  static const porcelain = LedgrPalette(
    isDark: false,
    isOled: false,
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFF7F8FC),
    surfaceElevated: Color(0xFFEEF0F7),
    surfaceGlass: Color(0x0D0F172A),
    border: Color(0xFFE6E9F2),
    borderStrong: Color(0xFFCCD2E3),
    textPrimary: Color(0xFF0C1020),
    textSecondary: Color(0xFF525870),
    textTertiary: Color(0xFF8890A8),
    income: Color(0xFF009A6E),
    expense: Color(0xFFDF3650),
    transfer: Color(0xFF5B50F5),
    accent: Color(0xFF5B50F5),
    warning: Color(0xFFC98500),
    dockBg: Color(0xF2FFFFFF),
    heroStart: Color(0xFF111428),
    heroEnd: Color(0xFF232746),
  );

  static LedgrPalette forChoice(AppThemeChoice c) => switch (c) {
        AppThemeChoice.oled => oled,
        AppThemeChoice.alabaster => alabaster,
        AppThemeChoice.porcelain => porcelain,
        AppThemeChoice.obsidian || AppThemeChoice.system => obsidian,
      };

  /// Resolves the full theme palette from the user's mode + design system + customizations.
  static LedgrPalette resolve({
    required AppThemeChoice choice,
    required DesignSystemStyle style,
    String monoAccentHex = '#4B679A',
    MonoCorners monoCorners = MonoCorners.soft,
    AtelierMeshIntensity atelierMesh = AtelierMeshIntensity.subtle,
  }) {
    if (style == DesignSystemStyle.classic) {
      return forChoice(choice);
    }
    final isDark = choice == AppThemeChoice.obsidian ||
        choice == AppThemeChoice.oled ||
        choice == AppThemeChoice.system;
    final isOled = choice == AppThemeChoice.oled;
    if (style == DesignSystemStyle.atelier) {
      return _buildAtelier(isDark: isDark, isOled: isOled, mesh: atelierMesh);
    }
    return _buildMono(
      hex: monoAccentHex,
      isDark: isDark,
      isOled: isOled,
      corners: monoCorners,
    );
  }

  static LedgrPalette _buildAtelier({
    required bool isDark,
    required bool isOled,
    required AtelierMeshIntensity mesh,
  }) {
    final rich = mesh == AtelierMeshIntensity.rich;
    if (isDark) {
      final bg = isOled ? const Color(0xFF000000) : const Color(0xFF060811);
      const text3 = Color(0xFF94A0BD);
      final ratio = wcagContrastRatio(text3, bg);
      return LedgrPalette(
        isDark: true,
        isOled: isOled,
        bg: bg,
        surface: isOled ? const Color(0xCC0D101B) : const Color(0xB813172A),
        surfaceElevated: isOled ? const Color(0xD6181D2E) : const Color(0xCC1E243D),
        surfaceGlass: const Color(0x1EFFFFFF),
        border: const Color(0x26FFFFFF),
        borderStrong: const Color(0x3DFFFFFF),
        textPrimary: const Color(0xFFF8FAFC),
        textSecondary: const Color(0xFFBCC6DC),
        textTertiary: text3,
        income: const Color(0xFF34D399),
        expense: const Color(0xFFFF6B81),
        transfer: const Color(0xFF60A5FA),
        accent: const Color(0xFF34D399),
        accentInk: const Color(0xFF052016),
        warning: const Color(0xFFFBBF24),
        dockBg: isOled ? const Color(0xD9080A12) : const Color(0xBF121626),
        heroStart: isOled ? const Color(0xFF0C2620) : const Color(0xFF0F3D31),
        heroEnd: isOled ? const Color(0xFF1A1433) : const Color(0xFF261D4D),
        style: DesignSystemStyle.atelier,
        heroAccent: const Color(0xFFF8FAFC),
        bgWordColor: const Color(0x3834D399),
        chartRamp: const [
          Color(0xFFFF6B81),
          Color(0xFF8B5CF6),
          Color(0xFFFBBF24),
          Color(0xFF38BDF8),
        ],
        meshColors: isOled
            ? [
                Color.fromRGBO(16, 185, 129, rich ? 0.34 : 0.22),
                Color.fromRGBO(99, 102, 241, rich ? 0.36 : 0.24),
                Color.fromRGBO(236, 72, 153, rich ? 0.18 : 0.10),
              ]
            : [
                Color.fromRGBO(16, 185, 129, rich ? 0.44 : 0.30),
                Color.fromRGBO(99, 102, 241, rich ? 0.48 : 0.32),
                Color.fromRGBO(236, 72, 153, rich ? 0.26 : 0.16),
              ],
        cardRadius: 24,
        heroRadius: 28,
        rowRadius: 18,
        buttonRadius: 12,
        minContrastRatio: ratio,
        displayFont: 'Inter',
        incCardStart: isOled ? const Color(0xFF0C2E26) : const Color(0xFF0F3D31),
        incCardEnd: isOled ? const Color(0xFF071A16) : const Color(0xFF09251E),
        expCardStart: isOled ? const Color(0xFF2E141E) : const Color(0xFF421C2B),
        expCardEnd: isOled ? const Color(0xFF1A0B11) : const Color(0xFF261019),
        fabBg: const Color(0xFF6EE7B7),
        fabInk: const Color(0xFF05241A),
        entryHeaderStart: isOled ? const Color(0xFF0E1019) : const Color(0xFF15192B),
        entryHeaderEnd: isOled ? const Color(0xFF050609) : const Color(0xFF0B0D17),
        entryHeaderGlow: const Color(0x38FF6B81),
      );
    }

    const bg = Color(0xFFF5F1E8);
    const text3 = Color(0xFF565A68);
    final ratio = wcagContrastRatio(text3, bg);
    return LedgrPalette(
      isDark: false,
      isOled: false,
      bg: bg,
      surface: const Color(0xE0FFFFFF),
      surfaceElevated: const Color(0xECF1ECE2),
      surfaceGlass: const Color(0x1414151A),
      border: const Color(0x1E14151A),
      borderStrong: const Color(0x3214151A),
      textPrimary: const Color(0xFF111318),
      textSecondary: const Color(0xFF434752),
      textTertiary: text3,
      income: const Color(0xFF047857),
      expense: const Color(0xFFDC2626),
      transfer: const Color(0xFF2563EB),
      accent: const Color(0xFF047857),
      accentInk: Colors.white,
      warning: const Color(0xFFB45309),
      dockBg: const Color(0xDCFFFFFF),
      heroStart: const Color(0xFF103329),
      heroEnd: const Color(0xFF2B2250),
      style: DesignSystemStyle.atelier,
      heroAccent: const Color(0xFF111318),
      bgWordColor: const Color(0x30047857),
      chartRamp: const [
        Color(0xFFFB7185),
        Color(0xFF7C3AED),
        Color(0xFFF59E0B),
        Color(0xFF0EA5E9),
      ],
      meshColors: [
        Color.fromRGBO(52, 211, 153, rich ? 0.56 : 0.36),
        Color.fromRGBO(251, 191, 36, rich ? 0.42 : 0.26),
        Color.fromRGBO(129, 140, 248, rich ? 0.48 : 0.30),
      ],
      cardRadius: 24,
      heroRadius: 28,
      rowRadius: 18,
      buttonRadius: 12,
      minContrastRatio: ratio,
      displayFont: 'Inter',
      incCardStart: const Color(0xFFD9F3E6),
      incCardEnd: const Color(0xFFC1EAD4),
      expCardStart: const Color(0xFFFCE6DC),
      expCardEnd: const Color(0xFFF8D2C2),
      fabBg: const Color(0xFF14151A),
      fabInk: Colors.white,
      entryHeaderStart: const Color(0xFFFFFDF9),
      entryHeaderEnd: const Color(0xFFF3EEE3),
      entryHeaderGlow: const Color(0x3BFB7185),
    );
  }

  static LedgrPalette _buildMono({
    required String hex,
    required bool isDark,
    required bool isOled,
    required MonoCorners corners,
  }) {
    final seed = parseHexColor(hex);
    final hsl = HSLColor.fromColor(seed);
    final h = hsl.hue;
    final toneS = math.min(hsl.saturation, 0.72);
    final softS = math.min(hsl.saturation, 0.44);
    final sharp = corners == MonoCorners.sharp;
    final cardR = sharp ? 4.0 : 24.0;
    final heroR = sharp ? 4.0 : 26.0;
    final rowR = sharp ? 2.0 : 14.0;
    final btnR = sharp ? 4.0 : 999.0;
    final normalizedHex = colorToHex(seed);

    if (!isDark) {
      final bg = HSLColor.fromAHSL(1, h, math.min(softS, 0.16), 0.97).toColor();
      final surface = HSLColor.fromAHSL(0.95, h, math.min(softS, 0.18), 0.93).toColor();
      final surface2 = HSLColor.fromAHSL(1, h, math.min(softS, 0.22), 0.87).toColor();
      final accent = ensureContrastColor(
        HSLColor.fromAHSL(1, h, toneS, 0.36),
        bg,
        isLightBg: true,
        minRatio: 4.8,
      );
      final heroAccent = ensureContrastColor(
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.62), 0.38),
        bg,
        isLightBg: true,
        minRatio: 4.6,
      );
      final income = ensureContrastColor(
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.56), 0.32),
        bg,
        isLightBg: true,
        minRatio: 4.6,
      );
      const text1 = Color(0xFF0E1117);
      const text2 = Color(0xFF3F4654);
      const text3 = Color(0xFF545C6E);
      final minAA = [
        wcagContrastRatio(accent, bg),
        wcagContrastRatio(heroAccent, bg),
        wcagContrastRatio(text3, bg),
        wcagContrastRatio(text2, bg),
      ].reduce(math.min);
      return LedgrPalette(
        isDark: false,
        isOled: false,
        bg: bg,
        surface: surface,
        surfaceElevated: surface2,
        surfaceGlass: const Color(0x0D0E1117),
        border: sharp ? const Color(0x360E1117) : const Color(0x200E1117),
        borderStrong: sharp ? const Color(0x5C0E1117) : const Color(0x360E1117),
        textPrimary: text1,
        textSecondary: text2,
        textTertiary: text3,
        income: income,
        expense: const Color(0xFFB33232),
        transfer: accent,
        accent: accent,
        accentInk: Colors.white,
        warning: const Color(0xFF925E12),
        dockBg: HSLColor.fromAHSL(0.94, h, 0.14, 0.98).toColor(),
        heroStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.58), 0.24).toColor(),
        heroEnd: HSLColor.fromAHSL(1, h, math.min(toneS, 0.42), 0.13).toColor(),
        style: DesignSystemStyle.mono,
        monoCorners: corners,
        heroAccent: heroAccent,
        bgWordColor: HSLColor.fromAHSL(0.28, h, math.min(toneS, 0.52), 0.38).toColor(),
        chartRamp: [
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.48), 0.66).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.58), 0.50).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.66), 0.36).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.70), 0.24).toColor(),
        ],
        meshColors: [
          HSLColor.fromAHSL(0.28, h, math.min(toneS, 0.64), 0.68).toColor(),
          HSLColor.fromAHSL(0.20, h, math.min(softS, 0.46), 0.78).toColor(),
        ],
        cardRadius: cardR,
        heroRadius: heroR,
        rowRadius: rowR,
        buttonRadius: btnR,
        minContrastRatio: minAA,
        displayFont: 'Inter',
        serifFont: 'PlayfairDisplay',
        monoFont: 'JetBrainsMono',
        useHairlineRows: true,
        monoToneHex: normalizedHex,
        fabBg: const Color(0xFF0E1117),
        fabInk: Colors.white,
        entryHeaderStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.54), 0.24).toColor(),
        entryHeaderEnd: HSLColor.fromAHSL(1, h, math.min(toneS, 0.38), 0.44).toColor(),
        entryHeaderGlow: HSLColor.fromAHSL(0.25, h, math.min(toneS, 0.58), 0.60).toColor(),
      );
    }

    final bg = isOled
        ? const Color(0xFF000000)
        : HSLColor.fromAHSL(1, h, math.min(softS, 0.20), 0.06).toColor();
    final surface = isOled
        ? const Color(0xE00A0C12)
        : HSLColor.fromAHSL(0.92, h, math.min(softS, 0.24), 0.11).toColor();
    final surface2 = isOled
        ? const Color(0xEC141722)
        : HSLColor.fromAHSL(0.96, h, math.min(softS, 0.26), 0.16).toColor();
    final accent = ensureContrastColor(
      HSLColor.fromAHSL(1, h, math.min(toneS, 0.68), 0.66),
      bg,
      isLightBg: false,
      minRatio: 4.8,
    );
    final heroAccent = ensureContrastColor(
      HSLColor.fromAHSL(1, h, math.min(toneS, 0.66), 0.72),
      bg,
      isLightBg: false,
      minRatio: 5.2,
    );
    const text1 = Color(0xFFF5F6F9);
    const text2 = Color(0xFFB0B8C9);
    const text3 = Color(0xFF8C96AC);
    final minAA = [
      wcagContrastRatio(accent, bg),
      wcagContrastRatio(heroAccent, bg),
      wcagContrastRatio(text3, bg),
      wcagContrastRatio(text2, bg),
    ].reduce(math.min);
    return LedgrPalette(
      isDark: true,
      isOled: isOled,
      bg: bg,
      surface: surface,
      surfaceElevated: surface2,
      surfaceGlass: const Color(0x18FFFFFF),
      border: sharp ? const Color(0x36FFFFFF) : const Color(0x22FFFFFF),
      borderStrong: sharp ? const Color(0x5CFFFFFF) : const Color(0x38FFFFFF),
      textPrimary: text1,
      textSecondary: text2,
      textTertiary: text3,
      income: accent,
      expense: const Color(0xFFFF7A7A),
      transfer: accent,
      accent: accent,
      accentInk: const Color(0xFF0A0D14),
      warning: const Color(0xFFF0C665),
      dockBg: HSLColor.fromAHSL(isOled ? 0.94 : 0.90, h, 0.18, isOled ? 0.04 : 0.10).toColor(),
      heroStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.56), isOled ? 0.14 : 0.22).toColor(),
      heroEnd: isOled ? const Color(0xFF020204) : HSLColor.fromAHSL(1, h, math.min(toneS, 0.36), 0.09).toColor(),
      style: DesignSystemStyle.mono,
      monoCorners: corners,
      heroAccent: heroAccent,
      bgWordColor: HSLColor.fromAHSL(0.28, h, math.min(toneS, 0.56), 0.72).toColor(),
      chartRamp: [
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.44), 0.36).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.56), 0.50).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.64), 0.64).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.66), 0.79).toColor(),
      ],
      meshColors: isOled
          ? [
              HSLColor.fromAHSL(0.22, h, math.min(toneS, 0.68), 0.46).toColor(),
            ]
          : [
              HSLColor.fromAHSL(0.32, h, math.min(toneS, 0.68), 0.48).toColor(),
              HSLColor.fromAHSL(0.20, h, math.min(softS, 0.46), 0.38).toColor(),
            ],
      cardRadius: cardR,
      heroRadius: heroR,
      rowRadius: rowR,
      buttonRadius: btnR,
      minContrastRatio: minAA,
      displayFont: 'Inter',
      serifFont: 'PlayfairDisplay',
      monoFont: 'JetBrainsMono',
      useHairlineRows: true,
      monoToneHex: normalizedHex,
      fabBg: const Color(0xFFF5F6F9),
      fabInk: const Color(0xFF0E1117),
      entryHeaderStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.56), isOled ? 0.16 : 0.24).toColor(),
      entryHeaderEnd: bg,
      entryHeaderGlow: HSLColor.fromAHSL(0.28, h, math.min(toneS, 0.64), 0.54).toColor(),
    );
  }

  @override
  LedgrPalette copyWith({
    bool? isDark,
    bool? isOled,
    Color? bg,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceGlass,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? income,
    Color? expense,
    Color? transfer,
    Color? accent,
    Color? warning,
    Color? dockBg,
    Color? heroStart,
    Color? heroEnd,
    DesignSystemStyle? style,
    MonoCorners? monoCorners,
    Color? accentInk,
    Color? heroAccent,
    Color? bgWordColor,
    List<Color>? chartRamp,
    List<Color>? meshColors,
    double? cardRadius,
    double? heroRadius,
    double? rowRadius,
    double? buttonRadius,
    double? minContrastRatio,
    String? displayFont,
    String? serifFont,
    String? monoFont,
    bool? useHairlineRows,
    String? monoToneHex,
    Color? incCardStart,
    Color? incCardEnd,
    Color? expCardStart,
    Color? expCardEnd,
    Color? fabBg,
    Color? fabInk,
    Color? entryHeaderStart,
    Color? entryHeaderEnd,
    Color? entryHeaderGlow,
  }) {
    return LedgrPalette(
      isDark: isDark ?? this.isDark,
      isOled: isOled ?? this.isOled,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceGlass: surfaceGlass ?? this.surfaceGlass,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      income: income ?? this.income,
      expense: expense ?? this.expense,
      transfer: transfer ?? this.transfer,
      accent: accent ?? this.accent,
      warning: warning ?? this.warning,
      dockBg: dockBg ?? this.dockBg,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      style: style ?? this.style,
      monoCorners: monoCorners ?? this.monoCorners,
      accentInk: accentInk ?? this.accentInk,
      heroAccent: heroAccent ?? _heroAccent,
      bgWordColor: bgWordColor ?? this.bgWordColor,
      chartRamp: chartRamp ?? this.chartRamp,
      meshColors: meshColors ?? this.meshColors,
      cardRadius: cardRadius ?? this.cardRadius,
      heroRadius: heroRadius ?? this.heroRadius,
      rowRadius: rowRadius ?? this.rowRadius,
      buttonRadius: buttonRadius ?? this.buttonRadius,
      minContrastRatio: minContrastRatio ?? this.minContrastRatio,
      displayFont: displayFont ?? this.displayFont,
      serifFont: serifFont ?? this.serifFont,
      monoFont: monoFont ?? this.monoFont,
      useHairlineRows: useHairlineRows ?? this.useHairlineRows,
      monoToneHex: monoToneHex ?? this.monoToneHex,
      incCardStart: incCardStart ?? this.incCardStart,
      incCardEnd: incCardEnd ?? this.incCardEnd,
      expCardStart: expCardStart ?? this.expCardStart,
      expCardEnd: expCardEnd ?? this.expCardEnd,
      fabBg: fabBg ?? this.fabBg,
      fabInk: fabInk ?? this.fabInk,
      entryHeaderStart: entryHeaderStart ?? this.entryHeaderStart,
      entryHeaderEnd: entryHeaderEnd ?? this.entryHeaderEnd,
      entryHeaderGlow: entryHeaderGlow ?? this.entryHeaderGlow,
    );
  }

  @override
  LedgrPalette lerp(ThemeExtension<LedgrPalette>? other, double t) {
    if (other is! LedgrPalette) return this;
    return LedgrPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      isOled: t < 0.5 ? isOled : other.isOled,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceGlass: Color.lerp(surfaceGlass, other.surfaceGlass, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      dockBg: Color.lerp(dockBg, other.dockBg, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      style: t < 0.5 ? style : other.style,
      monoCorners: t < 0.5 ? monoCorners : other.monoCorners,
      accentInk: Color.lerp(accentInk, other.accentInk, t)!,
      heroAccent: Color.lerp(heroAccent, other.heroAccent, t),
      bgWordColor: Color.lerp(bgWordColor, other.bgWordColor, t)!,
      chartRamp: t < 0.5 ? chartRamp : other.chartRamp,
      meshColors: t < 0.5 ? meshColors : other.meshColors,
      cardRadius: cardRadius + (other.cardRadius - cardRadius) * t,
      heroRadius: heroRadius + (other.heroRadius - heroRadius) * t,
      rowRadius: rowRadius + (other.rowRadius - rowRadius) * t,
      buttonRadius: buttonRadius + (other.buttonRadius - buttonRadius) * t,
      minContrastRatio: minContrastRatio + (other.minContrastRatio - minContrastRatio) * t,
      displayFont: t < 0.5 ? displayFont : other.displayFont,
      serifFont: t < 0.5 ? serifFont : other.serifFont,
      monoFont: t < 0.5 ? monoFont : other.monoFont,
      useHairlineRows: t < 0.5 ? useHairlineRows : other.useHairlineRows,
      monoToneHex: t < 0.5 ? monoToneHex : other.monoToneHex,
      incCardStart: Color.lerp(incCardStart, other.incCardStart, t),
      incCardEnd: Color.lerp(incCardEnd, other.incCardEnd, t),
      expCardStart: Color.lerp(expCardStart, other.expCardStart, t),
      expCardEnd: Color.lerp(expCardEnd, other.expCardEnd, t),
      fabBg: Color.lerp(fabBg, other.fabBg, t),
      fabInk: Color.lerp(fabInk, other.fabInk, t),
      entryHeaderStart: Color.lerp(entryHeaderStart, other.entryHeaderStart, t),
      entryHeaderEnd: Color.lerp(entryHeaderEnd, other.entryHeaderEnd, t),
      entryHeaderGlow: Color.lerp(entryHeaderGlow, other.entryHeaderGlow, t),
    );
  }
}

extension LedgrPaletteContext on BuildContext {
  LedgrPalette get p => Theme.of(this).extension<LedgrPalette>() ?? LedgrPalette.obsidian;
}

ThemeData buildLedgrTheme(LedgrPalette palette) {
  final brightness = palette.isDark ? Brightness.dark : Brightness.light;
  final font = palette.displayFont;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: font,
    scaffoldBackgroundColor: palette.meshColors.isNotEmpty ? Colors.transparent : palette.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.surface,
    ),
    extensions: [palette],
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: palette.meshColors.isNotEmpty ? Colors.transparent : palette.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: palette.textPrimary,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: font,
        color: palette.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: palette.isMono ? -0.6 : -0.4,
      ),
    ),
    dividerColor: palette.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.cardRadius),
        side: BorderSide(color: palette.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(palette.isSharpMono ? 8 : 28),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.isOled
          ? const Color(0xFF14141C)
          : (palette.isDark ? const Color(0xFF23232F) : const Color(0xFF16182A)),
      contentTextStyle: TextStyle(
        fontFamily: font,
        color: const Color(0xFFF6F6F9),
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.isSharpMono ? 4 : 14),
        side: palette.isOled ? const BorderSide(color: Color(0xFF2E2E3A)) : BorderSide.none,
      ),
    ),
    textTheme: base.textTheme.apply(
      fontFamily: font,
      bodyColor: palette.textPrimary,
      displayColor: palette.textPrimary,
    ),
  );
}

/// Crisp uppercase micro-label style (automatically adopts JetBrains Mono on Mono theme).
TextStyle microLabel(
  Color color, {
  double size = 10.5,
  double spacing = 1.4,
  String? fontFamily,
}) {
  return TextStyle(
    fontFamily: fontFamily,
    color: color,
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: spacing,
  );
}

/// Palette-aware JetBrains Mono uppercase label helper for Mono & clean caps for Classic/Atelier.
TextStyle monoLabelStyle(
  LedgrPalette p, {
  Color? color,
  double size = 10.0,
  double spacing = 1.2,
}) {
  return TextStyle(
    fontFamily: p.monoFont,
    color: color ?? p.textTertiary,
    fontSize: size,
    fontWeight: FontWeight.w600,
    letterSpacing: p.monoFont != null ? spacing : spacing + 0.1,
  );
}

/// Weighted editorial display heading style (Inter Poster tight tracking).
TextStyle displayHeadingStyle(
  LedgrPalette p, {
  required double size,
  Color? color,
  FontWeight weight = FontWeight.w800,
  double height = 1.04,
}) {
  return TextStyle(
    fontFamily: p.displayFont,
    color: color ?? p.textPrimary,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: size >= 34 ? -1.4 : -0.6,
  );
}

/// Italic serif pull-word style (Playfair Display Italic) for Mono backdrop adjectives.
TextStyle editorialSerifStyle(
  LedgrPalette p, {
  required double size,
  Color? color,
}) {
  return TextStyle(
    fontFamily: p.serifFont ?? 'PlayfairDisplay',
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w400,
    fontSize: size,
    height: 0.96,
    letterSpacing: -0.025 * size,
    color: color ?? p.bgWordColor,
  );
}

/// Tabular numeral text style so animated counters never jitter.
TextStyle numericStyle({
  required Color color,
  required double size,
  FontWeight weight = FontWeight.w700,
  double letterSpacing = -0.5,
  String? fontFamily,
}) {
  return TextStyle(
    fontFamily: fontFamily,
    color: color,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
