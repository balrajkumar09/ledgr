import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/charts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Prototype-faithful design system tokens (v2.6.0)', () {
    test('Atelier provides distinct emerald/berry bento gradients and mint/obsidian FAB', () {
      final dark = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.atelier,
      );
      final light = LedgrPalette.resolve(
        choice: AppThemeChoice.alabaster,
        style: DesignSystemStyle.atelier,
      );
      expect(dark.incCardStart, isNotNull);
      expect(dark.expCardStart, isNotNull);
      expect(dark.incCardStart, isNot(dark.expCardStart));
      expect(dark.fabBg, isNotNull);
      expect(dark.fabInk, isNotNull);
      expect(wcagContrastRatio(dark.fabInk!, dark.fabBg!), greaterThanOrEqualTo(4.5));

      expect(light.incCardStart, isNotNull);
      expect(light.expCardStart, isNotNull);
      expect(light.incCardStart, isNot(light.expCardStart));
      expect(wcagContrastRatio(light.fabInk!, light.fabBg!), greaterThanOrEqualTo(4.5));
    });

    test('Mono provides high-contrast ink/paper FAB and full-bleed entry header gradients', () {
      final dark = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.mono,
        monoAccentHex: '#4B679A',
      );
      final light = LedgrPalette.resolve(
        choice: AppThemeChoice.alabaster,
        style: DesignSystemStyle.mono,
        monoAccentHex: '#4B679A',
      );
      expect(dark.entryHeaderStart, isNotNull);
      expect(dark.entryHeaderEnd, isNotNull);
      expect(wcagContrastRatio(dark.fabInk!, dark.fabBg!), greaterThanOrEqualTo(10.0));

      expect(light.entryHeaderStart, isNotNull);
      expect(light.entryHeaderEnd, isNotNull);
      expect(wcagContrastRatio(light.fabInk!, light.fabBg!), greaterThanOrEqualTo(10.0));
      expect(dark.fabBg, isNot(light.fabBg));
    });

    test('Classic leaves bento, FAB, and entry header overrides null', () {
      final classic = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.classic,
      );
      expect(classic.incCardStart, isNull);
      expect(classic.expCardStart, isNull);
      expect(classic.fabBg, isNull);
      expect(classic.entryHeaderStart, isNull);
    });
  });

  group('Theme-aware charts render cleanly across all styles', () {
    testWidgets('AnimatedDonutChart and Last30DaysBarChart render on Classic, Atelier, Mono',
        (tester) async {
      final styles = [
        LedgrPalette.resolve(choice: AppThemeChoice.obsidian, style: DesignSystemStyle.classic),
        LedgrPalette.resolve(choice: AppThemeChoice.obsidian, style: DesignSystemStyle.atelier),
        LedgrPalette.resolve(choice: AppThemeChoice.alabaster, style: DesignSystemStyle.atelier),
        LedgrPalette.resolve(
          choice: AppThemeChoice.obsidian,
          style: DesignSystemStyle.mono,
          monoCorners: MonoCorners.sharp,
        ),
        LedgrPalette.resolve(
          choice: AppThemeChoice.alabaster,
          style: DesignSystemStyle.mono,
          monoCorners: MonoCorners.soft,
        ),
      ];

      for (final p in styles) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildLedgrTheme(p),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                backgroundColor: p.scaffoldBg,
                body: Column(
                  children: [
                    AnimatedDonutChart(
                      slices: const [
                        DonutSlice(id: '1', label: 'Food', value: 4000, color: Colors.red),
                        DonutSlice(id: '2', label: 'Rent', value: 12000, color: Colors.blue),
                      ],
                      centerTitle: 'Total',
                      centerValue: '₹16K',
                      selectedId: null,
                      onSelect: (_) {},
                    ),
                    Last30DaysBarChart(
                      series: [
                        (date: DateTime(2026, 12, 1), label: '1 Dec', income: 1000.0, expense: 400.0),
                        (date: DateTime(2026, 12, 2), label: '2 Dec', income: 0.0, expense: 850.0),
                      ],
                      formatter: (v) => '₹${v.round()}',
                      showIncome: true,
                      showExpense: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('₹16K'), findsOneWidget);
      }
    });
  });
}
