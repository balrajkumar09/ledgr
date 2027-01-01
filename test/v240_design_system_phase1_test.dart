import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/services/ledgr_full_excel_service.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/motion.dart';

void main() {
  group('Classic theme preservation', () {
    test('Classic resolves identically to static presets', () {
      final pairs = [
        (AppThemeChoice.obsidian, LedgrPalette.obsidian),
        (AppThemeChoice.oled, LedgrPalette.oled),
        (AppThemeChoice.alabaster, LedgrPalette.alabaster),
        (AppThemeChoice.porcelain, LedgrPalette.porcelain),
      ];
      for (final (choice, expected) in pairs) {
        final actual = LedgrPalette.resolve(
          choice: choice,
          style: DesignSystemStyle.classic,
        );
        expect(actual.isClassic, isTrue);
        expect(actual.bg, expected.bg);
        expect(actual.surface, expected.surface);
        expect(actual.accent, expected.accent);
        expect(actual.cardRadius, 22.0);
        expect(actual.buttonRadius, 11.0);
        expect(actual.meshColors, isEmpty);
        expect(actual.displayFont, isNull);
        expect(actual.useHairlineRows, isFalse);
      }
    });
  });

  group('Mono WCAG AA auto-contrast engine', () {
    final tones = [
      ...kMonoAccentPresets.map((p) => p.hex),
      '#FACC15',
      '#67E8F9',
      '#EC4899',
      '#111111',
      '#FFFFFF',
    ];
    final choices = [
      AppThemeChoice.alabaster,
      AppThemeChoice.porcelain,
      AppThemeChoice.obsidian,
      AppThemeChoice.oled,
    ];

    test('maintains >= 4.5:1 contrast across presets and extreme hues', () {
      for (final choice in choices) {
        for (final hex in tones) {
          final p = LedgrPalette.resolve(
            choice: choice,
            style: DesignSystemStyle.mono,
            monoAccentHex: hex,
          );
          final accentRatio = wcagContrastRatio(p.accent, p.bg);
          final heroRatio = wcagContrastRatio(p.heroAccent, p.bg);
          final text2Ratio = wcagContrastRatio(p.textSecondary, p.bg);
          final text3Ratio = wcagContrastRatio(p.textTertiary, p.bg);

          expect(accentRatio, greaterThanOrEqualTo(4.5),
              reason: 'accent $hex on $choice bg gave $accentRatio');
          expect(heroRatio, greaterThanOrEqualTo(4.5),
              reason: 'heroAccent $hex on $choice bg gave $heroRatio');
          expect(text2Ratio, greaterThanOrEqualTo(4.5),
              reason: 'textSecondary $hex on $choice bg gave $text2Ratio');
          expect(text3Ratio, greaterThanOrEqualTo(4.5),
              reason: 'textTertiary $hex on $choice bg gave $text3Ratio');
          expect(p.minContrastRatio, greaterThanOrEqualTo(4.5),
              reason: 'minContrastRatio $hex on $choice gave ${p.minContrastRatio}');
          expect(p.displayFont, 'Inter');
          expect(p.serifFont, 'PlayfairDisplay');
          expect(p.monoFont, 'JetBrainsMono');
          expect(p.useHairlineRows, isTrue);
        }
      }
    });

    test('Mono Soft vs Sharp radius tokens differ cleanly', () {
      final soft = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.mono,
        monoCorners: MonoCorners.soft,
      );
      final sharp = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.mono,
        monoCorners: MonoCorners.sharp,
      );
      expect(soft.isSharpMono, isFalse);
      expect(sharp.isSharpMono, isTrue);
      expect(sharp.cardRadius, lessThan(soft.cardRadius));
      expect(sharp.rowRadius, lessThan(soft.rowRadius));
      expect(sharp.buttonRadius, lessThan(soft.buttonRadius));
    });
  });

  group('Atelier mesh tokens', () {
    test('Subtle vs Rich mesh colors have increasing opacity', () {
      final subtle = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.atelier,
        atelierMesh: AtelierMeshIntensity.subtle,
      );
      final rich = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.atelier,
        atelierMesh: AtelierMeshIntensity.rich,
      );
      expect(subtle.isAtelier, isTrue);
      expect(subtle.meshColors, isNotEmpty);
      expect(rich.meshColors.length, subtle.meshColors.length);
      expect(rich.meshColors.first.a, greaterThan(subtle.meshColors.first.a));
    });
  });

  group('Backup settings round-trip', () {
    test('preserves all Phase 1 design system settings in Full Excel backup', () {
      const settings = {
        'design_style': 'mono',
        'mono_accent_hex': '#FACC15',
        'mono_corners': 'sharp',
        'mono_show_cover': '0',
        'atelier_mesh_intensity': 'rich',
      };
      const data = LedgrFullBackupData(
        accounts: [
          Account(
            id: 'acc_1',
            name: 'HDFC',
            group: AccountGroup.bank,
            balance: 5000,
            colorValue: 0xFF3B82F6,
            iconName: 'account_balance',
          ),
        ],
        categories: [],
        transactions: [],
        budgets: [],
        recurringRules: [],
        bookmarks: [],
        quickNotes: [],
        customAccountGroups: [],
        settings: settings,
      );

      final bytes = LedgrFullExcelService.buildFullBackupXlsx(data);
      final decoded = LedgrFullExcelService.parseFullBackupXlsx(bytes);
      for (final entry in settings.entries) {
        expect(decoded.settings[entry.key], entry.value,
            reason: 'setting ${entry.key} failed round-trip');
      }
    });
  });

  group('Offline font assets', () {
    test('bundled fonts exist and are registered in pubspec.yaml', () {
      for (final rel in [
        'assets/fonts/Inter.ttf',
        'assets/fonts/PlayfairDisplay-Italic.ttf',
        'assets/fonts/JetBrainsMono.ttf',
      ]) {
        final f = File(rel);
        expect(f.existsSync(), isTrue, reason: 'Missing font file: $rel');
        expect(f.lengthSync(), greaterThan(50000),
            reason: 'Font file unexpectedly small: $rel');
      }
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: Inter'));
      expect(pubspec, contains('family: PlayfairDisplay'));
      expect(pubspec, contains('family: JetBrainsMono'));
    });
  });

  group('Reduced-motion safety', () {
    testWidgets('motion primitives render calmly when disableAnimations is true',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.obsidian),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  AnimatedMoneyText(
                    value: 12345,
                    animateFromZero: true,
                    formatter: (v) => '₹${v.round()}',
                    style: const TextStyle(fontSize: 20),
                  ),
                  const EditorialBreath(child: Text('calm')),
                  const PulsingSwipeChevrons(color: Colors.white),
                  BouncyTap(
                    onTap: () {},
                    child: const Text('tap me'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Should jump straight to final value without waiting for tween duration.
      expect(find.text('₹12345'), findsOneWidget);
      expect(find.text('calm'), findsOneWidget);
      expect(find.text('tap me'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNWidgets(2));
    });
  });
}
