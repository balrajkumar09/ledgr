import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/biometric_service.dart';
import '../theme/ledgr_theme.dart';
import 'motion.dart';

/// Full-screen biometric lock screen tailored for Samsung One UI
/// (Face Unlock + Ultrasonic Fingerprint + Device Screen Lock fallback).
class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({
    super.key,
    required this.onUnlocked,
  });

  final VoidCallback onUnlocked;

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> with SingleTickerProviderStateMixin {
  bool _authenticating = false;
  String _statusText = 'Use Face Unlock or Fingerprint';
  String _capabilityHint = '';

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _initAndPrompt();
  }

  Future<void> _initAndPrompt() async {
    final summary = await BiometricService.instance.capabilitySummary();
    if (mounted) setState(() => _capabilityHint = summary);
    await Future.delayed(const Duration(milliseconds: 220));
    if (mounted) await _promptBiometric();
  }

  Future<void> _promptBiometric() async {
    if (_authenticating) return;
    setState(() {
      _authenticating = true;
      _statusText = 'Checking biometrics...';
    });
    final res = await BiometricService.instance.authenticate(
      reason: 'Unlock Ledgr with Face Unlock or Fingerprint',
    );
    if (!mounted) return;
    if (res.success) {
      HapticFeedback.mediumImpact();
      widget.onUnlocked();
    } else {
      setState(() {
        _authenticating = false;
        _statusText = 'Tap below to unlock';
      });
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          child: Column(
            children: [
              const Spacer(),
              // Animated glowing biometric emblem
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) {
                  final glow = 0.14 + _pulse.value * 0.16;
                  return Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.accent.withValues(alpha: glow),
                      border: Border.all(color: p.accent.withValues(alpha: 0.45), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: glow * 0.9),
                          blurRadius: 34,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
                child: Icon(Icons.fingerprint_rounded, color: p.accent, size: 54),
              ),
              const SizedBox(height: 28),
              Text(
                'Ledgr is Locked',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _statusText,
                style: TextStyle(color: p.textSecondary, fontSize: 14, fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
              ),
              if (_capabilityHint.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.face_retouching_natural_rounded, color: p.income, size: 15),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _capabilityHint,
                          style: TextStyle(color: p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: BouncyTap(
                  onTap: _promptBiometric,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: p.accent.withValues(alpha: 0.36),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_open_rounded, color: Colors.white, size: 19),
                        SizedBox(width: 8),
                        Text(
                          'UNLOCK WITH BIOMETRICS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Supports Samsung Face Unlock, Fingerprint & Device Lock',
                style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
