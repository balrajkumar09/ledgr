import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/ledgr_glass.dart';
import 'package:ledgr/widgets/motion.dart';

void main() {
  group('Theme choices & System default palettes', () {
    test('AppThemeChoice classifies dark and light options accurately', () {
      expect(AppThemeChoice.obsidian.isDarkChoice, isTrue);
      expect(AppThemeChoice.oled.isDarkChoice, isTrue);
      expect(AppThemeChoice.alabaster.isLightChoice, isTrue);
      expect(AppThemeChoice.porcelain.isLightChoice, isTrue);
      expect(AppThemeChoice.system.isDarkChoice, isFalse);
      expect(AppThemeChoice.system.isLightChoice, isFalse);
    });

    test('LedgrPalette.forChoice returns distinct palettes including OLED & Porcelain', () {
      expect(LedgrPalette.forChoice(AppThemeChoice.oled).isOled, isTrue);
      expect(LedgrPalette.forChoice(AppThemeChoice.oled).bg, const Color(0xFF000000));
      expect(LedgrPalette.forChoice(AppThemeChoice.obsidian).isDark, isTrue);
      expect(LedgrPalette.forChoice(AppThemeChoice.obsidian).isOled, isFalse);
      expect(LedgrPalette.forChoice(AppThemeChoice.alabaster).isDark, isFalse);
      expect(LedgrPalette.forChoice(AppThemeChoice.porcelain).isDark, isFalse);
      expect(LedgrPalette.forChoice(AppThemeChoice.porcelain).bg, const Color(0xFFFFFFFF));
    });

    test('AppController defaults & searchFocusTick increment cleanly', () {
      final ctrl = AppController();
      expect(ctrl.liquidGlassEnabled, isTrue);
      expect(ctrl.defaultDarkTheme, AppThemeChoice.obsidian);
      expect(ctrl.defaultLightTheme, AppThemeChoice.alabaster);
      expect(ctrl.searchFocusTick, 0);

      ctrl.requestFocusSearch();
      expect(ctrl.searchFocusTick, 1);

      final exported = ctrl.buildFullBackupSettings();
      expect(exported['default_dark_theme'], 'obsidian');
      expect(exported['default_light_theme'], 'alabaster');
      expect(exported['liquid_glass_enabled'], '1');
    });
  });

  group('Liquid Glass scope switching', () {
    testWidgets('SlidingSegmentedPill upgrades to GlassSegmentedControl when enabled', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.obsidian),
          home: LiquidGlassWidgets.wrap(
            theme: const GlassThemeData.minimal(),
            brightnessResolver: Theme.maybeBrightnessOf,
            child: LedgrGlassScope(
              enabled: true,
              child: Scaffold(
                body: SlidingSegmentedPill<int>(
                  values: const [0, 1, 2],
                  labels: const ['Expense', 'Income', 'Budgets'],
                  selected: 0,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GlassSegmentedControl), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.obsidian),
          home: LedgrGlassScope(
            enabled: false,
            child: Scaffold(
              body: SlidingSegmentedPill<int>(
                values: const [0, 1, 2],
                labels: const ['Expense', 'Income', 'Budgets'],
                selected: 0,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GlassSegmentedControl), findsNothing);
    });

    testWidgets('LedgrGlassSwitchTile swaps between GlassSwitch and SwitchListTile', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.alabaster),
          home: LiquidGlassWidgets.wrap(
            theme: const GlassThemeData.minimal(),
            brightnessResolver: Theme.maybeBrightnessOf,
            child: LedgrGlassScope(
              enabled: true,
              child: Scaffold(
                body: LedgrGlassSwitchTile(
                  secondary: const Icon(Icons.lock),
                  title: const Text('Biometric Lock'),
                  value: true,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GlassSwitch), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.alabaster),
          home: LedgrGlassScope(
            enabled: false,
            child: Scaffold(
              body: LedgrGlassSwitchTile(
                secondary: const Icon(Icons.lock),
                title: const Text('Biometric Lock'),
                value: true,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GlassSwitch), findsNothing);
      expect(find.byType(SwitchListTile), findsOneWidget);
    });

    testWidgets('LedgrGlassHeaderBar renders borderless ProgressiveBlur without GlassContainer rim', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(LedgrPalette.oled),
          home: LiquidGlassWidgets.wrap(
            theme: const GlassThemeData.minimal(),
            brightnessResolver: Theme.maybeBrightnessOf,
            child: const LedgrGlassScope(
              enabled: true,
              child: Scaffold(
                body: LedgrGlassHeaderBar(
                  useBackdrop: true,
                  child: Text('December 2026'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ProgressiveBlur), findsOneWidget);
      expect(find.byType(GlassContainer), findsNothing);
    });

    test('showNetWorthCard defaults true and exports in backup settings', () {
      final ctrl = AppController();
      expect(ctrl.showNetWorthCard, isTrue);
      expect(ctrl.buildFullBackupSettings()['show_net_worth_card'], '1');
    });
  });
}
