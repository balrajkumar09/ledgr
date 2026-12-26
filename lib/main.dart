import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'models/models.dart';
import 'screens/home_shell.dart';
import 'services/biometric_service.dart';
import 'state/app_controller.dart';
import 'theme/ledgr_theme.dart';
import 'widgets/biometric_lock_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  final controller = AppController();
  await controller.init();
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
    _lifecycle = AppLifecycleListener(
      onResume: () async {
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
          AppThemeChoice.alabaster => ThemeMode.light,
          AppThemeChoice.system => ThemeMode.system,
        };
        final darkPalette = choice == AppThemeChoice.oled ? LedgrPalette.oled : LedgrPalette.obsidian;

        return MaterialApp(
          title: 'Ledgr',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: buildLedgrTheme(LedgrPalette.alabaster),
          darkTheme: buildLedgrTheme(darkPalette),
          builder: (context, child) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final navBg = isDark ? darkPalette.bg : LedgrPalette.alabaster.bg;
            SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor: navBg,
              systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
            ));
            return child ?? const SizedBox.shrink();
          },
          home: widget.ctrl.isLocked
              ? BiometricLockScreen(onUnlocked: widget.ctrl.unlockApp)
              : HomeShell(ctrl: widget.ctrl),
        );
      },
    );
  }
}
