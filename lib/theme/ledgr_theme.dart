import 'package:material_ui/material_ui.dart';
import '../models/models.dart';

/// Triple fintech theme palette:
/// - Obsidian (CRED-inspired luxury matte dark)
/// - OLED Black (True #000000 AMOLED pitch-black optimized for Samsung OLED screens)
/// - Alabaster (Slice-inspired ultra-clean minimal light)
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
    );
  }
}

extension LedgrPaletteContext on BuildContext {
  LedgrPalette get p => Theme.of(this).extension<LedgrPalette>() ?? LedgrPalette.obsidian;
}

ThemeData buildLedgrTheme(LedgrPalette palette) {
  final brightness = palette.isDark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: palette.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.surface,
    ),
    extensions: [palette],
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: palette.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: palette.textPrimary,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: palette.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    dividerColor: palette.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: palette.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.isOled
          ? const Color(0xFF14141C)
          : (palette.isDark ? const Color(0xFF23232F) : const Color(0xFF16182A)),
      contentTextStyle: const TextStyle(
        color: Color(0xFFF6F6F9),
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: palette.isOled ? const BorderSide(color: Color(0xFF2E2E3A)) : BorderSide.none,
      ),
    ),
    textTheme: base.textTheme.apply(
      bodyColor: palette.textPrimary,
      displayColor: palette.textPrimary,
    ),
  );
}

/// Crisp CRED-style uppercase micro-label style.
TextStyle microLabel(Color color, {double size = 10.5, double spacing = 1.4}) {
  return TextStyle(
    color: color,
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: spacing,
  );
}

/// Tabular numeral text style so animated counters never jitter.
TextStyle numericStyle({
  required Color color,
  required double size,
  FontWeight weight = FontWeight.w700,
  double letterSpacing = -0.5,
}) {
  return TextStyle(
    color: color,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
