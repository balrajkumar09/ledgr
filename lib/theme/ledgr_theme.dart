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

  bool get isClassic => style == DesignSystemStyle.classic;
  bool get isAtelier => style == DesignSystemStyle.atelier;
  bool get isMono => style == DesignSystemStyle.mono;
  bool get isSharpMono => isMono && monoCorners == MonoCorners.sharp;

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
      final bg = isOled ? const Color(0xFF000000) : const Color(0xFF08090E);
      final text3 = const Color(0xFF8690AA);
      final ratio = wcagContrastRatio(text3, bg);
      return LedgrPalette(
        isDark: true,
        isOled: isOled,
        bg: bg,
        surface: isOled ? const Color(0xD80A0B10) : const Color(0xC7141723),
        surfaceElevated: isOled ? const Color(0xE0141722) : const Color(0xD11E2334),
        surfaceGlass: const Color(0x18FFFFFF),
        border: const Color(0x17FFFFFF),
        borderStrong: const Color(0x29FFFFFF),
        textPrimary: const Color(0xFFF7F8FC),
        textSecondary: const Color(0xFFB0B9CE),
        textTertiary: text3,
        income: const Color(0xFF34D399),
        expense: const Color(0xFFFF7B7B),
        transfer: const Color(0xFF60A5FA),
        accent: const Color(0xFF34D399),
        accentInk: const Color(0xFF062118),
        warning: const Color(0xFFFBBF24),
        dockBg: isOled ? const Color(0xDC08090E) : const Color(0xBC141722),
        heroStart: isOled ? const Color(0xFF0F1F1B) : const Color(0xFF10342B),
        heroEnd: isOled ? const Color(0xFF161326) : const Color(0xFF1D1B36),
        style: DesignSystemStyle.atelier,
        heroAccent: const Color(0xFFF7F8FC),
        bgWordColor: const Color(0x2E34D399),
        chartRamp: const [
          Color(0xFFFF7575),
          Color(0xFF8B5CF6),
          Color(0xFFFBBF24),
          Color(0xFF38BDF8),
        ],
        meshColors: isOled
            ? [
                Color.fromRGBO(16, 185, 129, rich ? 0.14 : 0.08),
                Color.fromRGBO(99, 102, 241, rich ? 0.16 : 0.09),
                Color.fromRGBO(244, 114, 182, rich ? 0.08 : 0.04),
              ]
            : [
                Color.fromRGBO(16, 185, 129, rich ? 0.22 : 0.14),
                Color.fromRGBO(99, 102, 241, rich ? 0.24 : 0.16),
                Color.fromRGBO(244, 114, 182, rich ? 0.12 : 0.07),
              ],
        cardRadius: 24,
        heroRadius: 28,
        rowRadius: 18,
        buttonRadius: 12,
        minContrastRatio: ratio,
        displayFont: 'Inter',
      );
    }

    const bg = Color(0xFFF6F4EF);
    const text3 = Color(0xFF61636F);
    final ratio = wcagContrastRatio(text3, bg);
    return LedgrPalette(
      isDark: false,
      isOled: false,
      bg: bg,
      surface: const Color(0xD6FFFFFF),
      surfaceElevated: const Color(0xE6F1EFEA),
      surfaceGlass: const Color(0x0E14151A),
      border: const Color(0x1414151A),
      borderStrong: const Color(0x2414151A),
      textPrimary: const Color(0xFF14151A),
      textSecondary: const Color(0xFF4F515B),
      textTertiary: text3,
      income: const Color(0xFF0B7A54),
      expense: const Color(0xFFCC412D),
      transfer: const Color(0xFF2759BF),
      accent: const Color(0xFF0B7A54),
      accentInk: Colors.white,
      warning: const Color(0xFFB45309),
      dockBg: const Color(0xC7FFFFFF),
      heroStart: const Color(0xFF1B2B25),
      heroEnd: const Color(0xFF2D2744),
      style: DesignSystemStyle.atelier,
      heroAccent: const Color(0xFF14151A),
      bgWordColor: const Color(0x260B7A54),
      chartRamp: const [
        Color(0xFFFB8C70),
        Color(0xFF8B7AE8),
        Color(0xFFF6C453),
        Color(0xFF56AEE8),
      ],
      meshColors: [
        Color.fromRGBO(167, 243, 208, rich ? 0.65 : 0.42),
        Color.fromRGBO(254, 215, 170, rich ? 0.58 : 0.36),
        Color.fromRGBO(199, 210, 254, rich ? 0.54 : 0.34),
      ],
      cardRadius: 24,
      heroRadius: 28,
      rowRadius: 18,
      buttonRadius: 12,
      minContrastRatio: ratio,
      displayFont: 'Inter',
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
    final toneS = math.min(hsl.saturation, 0.58);
    final softS = math.min(hsl.saturation, 0.36);
    final sharp = corners == MonoCorners.sharp;
    final cardR = sharp ? 4.0 : 24.0;
    final heroR = sharp ? 4.0 : 26.0;
    final rowR = sharp ? 2.0 : 14.0;
    final btnR = sharp ? 4.0 : 999.0;
    final normalizedHex = colorToHex(seed);

    if (!isDark) {
      final bg = HSLColor.fromAHSL(1, h, math.min(softS, 0.14), 0.97).toColor();
      final surface = HSLColor.fromAHSL(1, h, math.min(softS, 0.16), 0.93).toColor();
      final surface2 = HSLColor.fromAHSL(1, h, math.min(softS, 0.18), 0.88).toColor();
      final accent = ensureContrastColor(
        HSLColor.fromAHSL(1, h, toneS, 0.36),
        bg,
        isLightBg: true,
        minRatio: 4.8,
      );
      final heroAccent = ensureContrastColor(
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.46), 0.42),
        bg,
        isLightBg: true,
        minRatio: 4.6,
      );
      final income = ensureContrastColor(
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.42), 0.34),
        bg,
        isLightBg: true,
        minRatio: 4.6,
      );
      const text1 = Color(0xFF11131A);
      const text2 = Color(0xFF4B5263);
      const text3 = Color(0xFF596173);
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
        surfaceGlass: const Color(0x0A11131A),
        border: sharp ? const Color(0x2411131A) : const Color(0x1711131A),
        borderStrong: sharp ? const Color(0x4711131A) : const Color(0x2911131A),
        textPrimary: text1,
        textSecondary: text2,
        textTertiary: text3,
        income: income,
        expense: const Color(0xFFA93F3F),
        transfer: accent,
        accent: accent,
        accentInk: Colors.white,
        warning: const Color(0xFF8A5D1F),
        dockBg: HSLColor.fromAHSL(0.90, h, 0.12, 0.98).toColor(),
        heroStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.44), 0.24).toColor(),
        heroEnd: HSLColor.fromAHSL(1, h, math.min(toneS, 0.30), 0.16).toColor(),
        style: DesignSystemStyle.mono,
        monoCorners: corners,
        heroAccent: heroAccent,
        bgWordColor: HSLColor.fromAHSL(0.24, h, math.min(toneS, 0.38), 0.36).toColor(),
        chartRamp: [
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.36), 0.69).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.44), 0.55).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.50), 0.41).toColor(),
          HSLColor.fromAHSL(1, h, math.min(toneS, 0.54), 0.27).toColor(),
        ],
        meshColors: [
          HSLColor.fromAHSL(0.20, h, math.min(toneS, 0.45), 0.76).toColor(),
          HSLColor.fromAHSL(0.16, h, math.min(softS, 0.32), 0.84).toColor(),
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
      );
    }

    final bg = isOled
        ? const Color(0xFF000000)
        : HSLColor.fromAHSL(1, h, math.min(softS, 0.14), 0.07).toColor();
    final surface = isOled
        ? const Color(0xFF0A0B0F)
        : HSLColor.fromAHSL(1, h, math.min(softS, 0.16), 0.11).toColor();
    final surface2 = isOled
        ? const Color(0xFF13151C)
        : HSLColor.fromAHSL(1, h, math.min(softS, 0.16), 0.15).toColor();
    final accent = ensureContrastColor(
      HSLColor.fromAHSL(1, h, math.min(toneS, 0.48), 0.68),
      bg,
      isLightBg: false,
      minRatio: 4.8,
    );
    final heroAccent = ensureContrastColor(
      HSLColor.fromAHSL(1, h, math.min(toneS, 0.46), 0.74),
      bg,
      isLightBg: false,
      minRatio: 5.2,
    );
    const text1 = Color(0xFFF2F3F6);
    const text2 = Color(0xFFA2AAB8);
    const text3 = Color(0xFF858DA1);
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
      surfaceGlass: const Color(0x14FFFFFF),
      border: sharp ? const Color(0x24FFFFFF) : const Color(0x17FFFFFF),
      borderStrong: sharp ? const Color(0x42FFFFFF) : const Color(0x29FFFFFF),
      textPrimary: text1,
      textSecondary: text2,
      textTertiary: text3,
      income: accent,
      expense: const Color(0xFFE08585),
      transfer: accent,
      accent: accent,
      accentInk: const Color(0xFF0D1016),
      warning: const Color(0xFFDFBA73),
      dockBg: HSLColor.fromAHSL(isOled ? 0.94 : 0.88, h, 0.14, isOled ? 0.03 : 0.10).toColor(),
      heroStart: HSLColor.fromAHSL(1, h, math.min(toneS, 0.36), isOled ? 0.10 : 0.16).toColor(),
      heroEnd: isOled ? const Color(0xFF020203) : HSLColor.fromAHSL(1, h, math.min(toneS, 0.24), 0.09).toColor(),
      style: DesignSystemStyle.mono,
      monoCorners: corners,
      heroAccent: heroAccent,
      bgWordColor: HSLColor.fromAHSL(0.22, h, math.min(toneS, 0.38), 0.72).toColor(),
      chartRamp: [
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.30), 0.34).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.38), 0.48).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.44), 0.64).toColor(),
        HSLColor.fromAHSL(1, h, math.min(toneS, 0.44), 0.81).toColor(),
      ],
      meshColors: isOled
          ? [
              HSLColor.fromAHSL(0.10, h, math.min(toneS, 0.46), 0.42).toColor(),
            ]
          : [
              HSLColor.fromAHSL(0.20, h, math.min(toneS, 0.48), 0.44).toColor(),
              HSLColor.fromAHSL(0.12, h, math.min(softS, 0.32), 0.34).toColor(),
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
