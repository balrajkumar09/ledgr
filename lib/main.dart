import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'models/models.dart';
import 'screens/home_shell.dart';
import 'services/biometric_service.dart';
import 'services/local_ai_service.dart';
import 'services/reminder_service.dart';
import 'state/app_controller.dart';
import 'theme/ledgr_theme.dart';
import 'widgets/biometric_lock_screen.dart';
import 'widgets/ledgr_glass.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  try {
    await LiquidGlassWidgets.initialize();
  } catch (_) {}
  final controller = AppController();
  await controller.init();
  if (controller.localAiEnabled) {
    // Fire-and-forget warmup so first Speak/Share parse is near-instant.
    LocalAiService.warmup();
  }
  runApp(LedgrApp(ctrl: controller));
}

class LedgrApp extends StatefulWidget {
  const LedgrApp({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<LedgrApp> createState() => _LedgrAppState();
}

class _LedgrAppState extends State<LedgrApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    ReminderService.setQuickInputListener(() {
      widget.ctrl.processQuickInputQueue();
    });
    // Ensure persistent quick-parse notification matches saved toggle on app launch.
    ReminderService.syncQuickParseNotification(enabled: widget.ctrl.quickParseNotifEnabled);
    // Drain any entries submitted from the Quick Parse Box widget or notification while closed.
    widget.ctrl.processQuickInputQueue();
    _lifecycle = AppLifecycleListener(
      onResume: () async {
        // Reload if the Quick-Tap home-screen widget inserted a transaction while backgrounded.
        final widgetDirty = await ReminderService.consumeDbDirtyFromWidget();
        if (widgetDirty) {
          await widget.ctrl.reloadAll();
        }
        // Keep Settings toggle in sync if the user tapped "Hide" directly on the persistent notification.
        final nativeNotifEnabled = await ReminderService.isQuickParseNotificationEnabled();
        if (nativeNotifEnabled != null && nativeNotifEnabled != widget.ctrl.quickParseNotifEnabled) {
          await widget.ctrl.setQuickParseNotifEnabled(nativeNotifEnabled);
        }
        // Parse any entries submitted from the Quick Parse Box widget or notification straight into Bell Drafts.
        await widget.ctrl.processQuickInputQueue();
        // Never re-lock while a biometric/PIN dialog or system picker is active.
        if (BiometricService.instance.isAuthenticating) return;
        if (widget.ctrl.suppressNextAutoLock) {
          widget.ctrl.suppressNextAutoLock = false;
          await BiometricService.instance.consumeScreenWasLocked();
          return;
        }
        // Debounce right after a successful unlock (Android emits onResume after BiometricPrompt closes).
        final unlockedAt = BiometricService.instance.lastUnlockedAt;
        if (unlockedAt != null && DateTime.now().difference(unlockedAt) < const Duration(seconds: 3)) {
          await BiometricService.instance.consumeScreenWasLocked();
          return;
        }
        // ONLY re-lock if the phone screen actually turned off / locked.
        final wasLocked = await BiometricService.instance.consumeScreenWasLocked();
        if (wasLocked && widget.ctrl.biometricEnabled && !widget.ctrl.isLocked) {
          widget.ctrl.lockApp();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final choice = widget.ctrl.themeChoice;
        final mode = switch (choice) {
          AppThemeChoice.obsidian || AppThemeChoice.oled => ThemeMode.dark,
          AppThemeChoice.alabaster || AppThemeChoice.porcelain => ThemeMode.light,
          AppThemeChoice.system => ThemeMode.system,
        };
        final darkChoice = choice.isDarkChoice ? choice : widget.ctrl.defaultDarkTheme;
        final lightChoice = choice.isLightChoice ? choice : widget.ctrl.defaultLightTheme;
        final darkPalette = LedgrPalette.resolve(
          choice: darkChoice,
          style: widget.ctrl.designStyle,
          monoAccentHex: widget.ctrl.monoAccentHex,
          monoCorners: widget.ctrl.monoCorners,
          atelierMesh: widget.ctrl.atelierMeshIntensity,
        );
        final lightPalette = LedgrPalette.resolve(
          choice: lightChoice,
          style: widget.ctrl.designStyle,
          monoAccentHex: widget.ctrl.monoAccentHex,
          monoCorners: widget.ctrl.monoCorners,
          atelierMesh: widget.ctrl.atelierMeshIntensity,
        );
        final glassEnabled = widget.ctrl.liquidGlassEnabled;

        return MaterialApp(
          title: 'Ledgr',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: buildLedgrTheme(lightPalette),
          darkTheme: buildLedgrTheme(darkPalette),
          builder: (context, child) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final activePalette = isDark ? darkPalette : lightPalette;
            SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor: activePalette.bg,
              systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
            ));
            final innerChild = activePalette.meshColors.isEmpty
                ? (child ?? const SizedBox.shrink())
                : _LedgrMeshBackdrop(
                    palette: activePalette,
                    child: child ?? const SizedBox.shrink(),
                  );
            final content = LedgrGlassScope(
              enabled: glassEnabled,
              child: innerChild,
            );
            return LiquidGlassWidgets.wrap(
              theme: glassEnabled
                  ? const GlassThemeData.ios27()
                  : const GlassThemeData.minimal(),
              brightnessResolver: Theme.maybeBrightnessOf,
              child: content,
            );
          },
          home: widget.ctrl.isLocked
              ? BiometricLockScreen(onUnlocked: widget.ctrl.unlockApp)
              : HomeShell(ctrl: widget.ctrl),
        );
      },
    );
  }
}

/// Static, RepaintBoundary-isolated radial mesh wash rendered ONLY for Atelier & Mono.
/// Classic returns its child directly with zero extra paint cost.
class _LedgrMeshBackdrop extends StatelessWidget {
  const _LedgrMeshBackdrop({
    required this.palette,
    required this.child,
  });

  final LedgrPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = palette.meshColors;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(color: palette.bg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (c.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: palette.isMono
                            ? const Alignment(0.75, -0.88)
                            : const Alignment(-0.78, -0.86),
                        radius: 1.05,
                        colors: [c[0], c[0].withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            if (c.length > 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: palette.isMono
                            ? const Alignment(-0.8, 0.88)
                            : const Alignment(0.82, -0.80),
                        radius: 1.0,
                        colors: [c[1], c[1].withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            if (c.length > 2)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.55, 0.72),
                        radius: 1.1,
                        colors: [c[2], c[2].withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            child,
          ],
        ),
      ),
    );
  }
}
