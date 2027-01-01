import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/models/models.dart';
import 'package:ledgr/screens/more_screen.dart';
import 'package:ledgr/state/app_controller.dart';
import 'package:ledgr/theme/ledgr_theme.dart';
import 'package:ledgr/widgets/editorial_cover_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('SpendingBehavior adjective mapping', () {
    test('maps monthly spend percentages accurately', () {
      expect(SpendingBehavior.forSpendPct(0).word, 'Monk');
      expect(SpendingBehavior.forSpendPct(25).word, 'Monk');
      expect(SpendingBehavior.forSpendPct(26).word, 'Balanced');
      expect(SpendingBehavior.forSpendPct(45).word, 'Balanced');
      expect(SpendingBehavior.forSpendPct(53).word, 'Mindful');
      expect(SpendingBehavior.forSpendPct(65).word, 'Mindful');
      expect(SpendingBehavior.forSpendPct(72).word, 'Elevated');
      expect(SpendingBehavior.forSpendPct(80).word, 'Elevated');
      expect(SpendingBehavior.forSpendPct(91).word, 'Stretched');
      expect(SpendingBehavior.forSpendPct(100).word, 'Overdrawn');
      expect(SpendingBehavior.forSpendPct(145).word, 'Overdrawn');
      expect(SpendingBehavior.forSpendPct(50, isPrivate: true).word, 'Private');
      expect(SpendingBehavior.forSpendPct(80, isIncome: true).word, 'Steady');
      expect(SpendingBehavior.forSpendPct(110, isIncome: true).word, 'Strong');
    });

    test('maps savings rates accurately', () {
      expect(SpendingBehavior.forSavingsRate(50).word, 'Compound');
      expect(SpendingBehavior.forSavingsRate(30).word, 'Focused');
      expect(SpendingBehavior.forSavingsRate(15).word, 'Steady');
      expect(SpendingBehavior.forSavingsRate(0).word, 'Mindful');
      expect(SpendingBehavior.forSavingsRate(-10).word, 'Watchful');
      expect(SpendingBehavior.forSavingsRate(40, isPrivate: true).word, 'Private');
    });
  });

  group('scaffoldBg transparency for mesh backdrop', () {
    test('Classic stays opaque while Atelier & Mono expose mesh backdrop', () {
      final classic = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.classic,
      );
      final atelier = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.atelier,
      );
      final mono = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.mono,
      );
      expect(classic.scaffoldBg, classic.bg);
      expect(atelier.scaffoldBg, Colors.transparent);
      expect(mono.scaffoldBg, Colors.transparent);
    });
  });

  group('EditorialCoverShell', () {
    testWidgets('bypasses cover entirely when disabled', (tester) async {
      final palette = LedgrPalette.obsidian;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(palette),
          home: Scaffold(
            body: EditorialCoverShell(
              enabled: false,
              eyebrow: 'EXPENSE',
              headingTop: 'Spent in',
              headingBottom: 'December',
              heroValue: 42000,
              heroFormatter: (v) => '₹${v.round()}',
              heroPeriodKey: 'k1',
              behavior: SpendingBehavior.forSpendPct(53),
              metaLine: 'IN ₹80K',
              browseChild: const Text('BROWSE_BODY'),
            ),
          ),
        ),
      );
      expect(find.text('BROWSE_BODY'), findsOneWidget);
      expect(find.text('SWIPE UP TO BROWSE'), findsNothing);
    });

    testWidgets('transitions Cover -> Browse -> Cover on tap and drag',
        (tester) async {
      final palette = LedgrPalette.resolve(
        choice: AppThemeChoice.obsidian,
        style: DesignSystemStyle.mono,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLedgrTheme(palette),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: EditorialCoverShell(
                enabled: true,
                eyebrow: 'EXPENSE · DECEMBER 2026',
                headingTop: 'Spent in',
                headingBottom: 'December',
                heroValue: 42500,
                heroFormatter: (v) => '₹${v.round()}',
                heroPeriodKey: 'dec',
                behavior: SpendingBehavior.forSpendPct(53),
                metaLine: 'IN ₹80K · NET ₹37.5K',
                browseChild: const Center(child: Text('BROWSE_BODY')),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Spent in'), findsOneWidget);
      expect(find.text('December'), findsOneWidget);
      expect(find.text('Mindful'), findsOneWidget);
      expect(find.text('₹42500'), findsOneWidget);
      expect(find.text('SWIPE UP TO BROWSE'), findsOneWidget);

      // Tap swipe-up affordance -> transitions to Browse with compact summary bar
      await tester.tap(find.text('SWIPE UP TO BROWSE'));
      await tester.pumpAndSettle();
      expect(find.text('BROWSE_BODY'), findsOneWidget);
      expect(find.text('SWIPE UP TO BROWSE'), findsNothing);

      // Tap compact bar -> pulls Cover back down
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pumpAndSettle();
      expect(find.text('SWIPE UP TO BROWSE'), findsOneWidget);
    });
  });

  group('MoreScreen Design System switching regression', () {
    testWidgets('switching Classic -> Atelier -> Mono never crashes Settings',
        (tester) async {
      final ctrl = AppController();
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: ctrl,
          builder: (_, _) {
            final palette = LedgrPalette.resolve(
              choice: ctrl.themeChoice,
              style: ctrl.designStyle,
              monoAccentHex: ctrl.monoAccentHex,
              monoCorners: ctrl.monoCorners,
              atelierMesh: ctrl.atelierMeshIntensity,
            );
            return MaterialApp(
              theme: buildLedgrTheme(palette),
              home: MoreScreen(ctrl: ctrl),
            );
          },
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('TRACKING & TOOLS'), findsOneWidget);

      // Switch to Atelier and toggle Rich mesh
      await tester.tap(find.text('Atelier'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.takeException(), isNull);
      expect(find.text('AURORA MESH'), findsOneWidget);
      expect(find.text('TRACKING & TOOLS'), findsOneWidget);

      await tester.tap(find.text('Rich'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Switch to Mono and toggle Sharp corners
      await tester.tap(find.text('Mono'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.takeException(), isNull);
      expect(find.text('MONO TONE'), findsOneWidget);
      expect(find.text('CORNERS'), findsOneWidget);
      expect(find.text('TRACKING & TOOLS'), findsOneWidget);

      await tester.tap(find.text('Sharp'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
