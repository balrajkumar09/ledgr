import 'dart:io';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Native biometric authentication helper tailored for Android & Samsung One UI.
///
/// Tracks [isAuthenticating] so lifecycle resume events triggered by the
/// BiometricPrompt / device PIN overlay never cause a re-lock loop.
class BiometricService {
  BiometricService._();
  static final BiometricService instance = BiometricService._();

  final LocalAuthentication _auth = LocalAuthentication();
  static const _platformChannel = MethodChannel('app.ledgr/widgets');

  /// True while a biometric / PIN dialog is actively displayed.
  bool isAuthenticating = false;

  /// Timestamp of the last successful unlock to debounce rapid onResume callbacks.
  DateTime? lastUnlockedAt;

  Future<bool> consumeScreenWasLocked() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _platformChannel.invokeMethod<bool>('consumeScreenWasLocked') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isSupported() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<List<BiometricType>> availableTypes() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  Future<String> capabilitySummary() async {
    final supported = await isSupported();
    if (!supported) return 'Biometric hardware unavailable on this device';
    final types = await availableTypes();
    final labels = <String>[];
    if (types.contains(BiometricType.face)) labels.add('Face Unlock');
    if (types.contains(BiometricType.fingerprint)) labels.add('Fingerprint');
    if (types.contains(BiometricType.iris)) labels.add('Iris');
    if (types.contains(BiometricType.weak) && !labels.contains('Face Unlock')) {
      labels.add('Face / Weak Biometric');
    }
    if (types.contains(BiometricType.strong) && !labels.contains('Fingerprint')) {
      labels.add('Strong Biometric');
    }
    if (labels.isEmpty) return 'Device screen lock ready (Face / Fingerprint / PIN)';
    return '${labels.join(' & ')} ready';
  }

  Future<({bool success, String? error})> authenticate({
    String reason = 'Unlock Ledgr with Face Unlock or Fingerprint',
  }) async {
    if (isAuthenticating) {
      return (success: false, error: null);
    }
    isAuthenticating = true;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );
      if (ok) {
        lastUnlockedAt = DateTime.now();
        // Clear any stale screen-off event that happened while PIN was shown.
        await consumeScreenWasLocked();
      }
      return (success: ok, error: ok ? null : 'Authentication cancelled');
    } catch (e) {
      return (success: false, error: e.toString());
    } finally {
      isAuthenticating = false;
    }
  }
}
