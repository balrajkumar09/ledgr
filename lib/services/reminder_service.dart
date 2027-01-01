import 'dart:io';
import 'package:flutter/services.dart';

/// Bridges Android native daily reminder AlarmManager scheduling & notification permissions.
class ReminderService {
  ReminderService._();
  static const _channel = MethodChannel('app.ledgr/reminders');

  /// Requests Android 13+ POST_NOTIFICATIONS permission if needed.
  /// Returns `true` when granted (or below Android 13).
  static Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await _channel.invokeMethod<bool>('requestNotificationPermission')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> syncSchedule({
    required bool enabled,
    required int hour,
    required int minute,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setDailyReminder', {
        'enabled': enabled,
        'hour': hour,
        'minute': minute,
      });
    } catch (_) {}
  }

  static Future<bool> consumeDbDirtyFromWidget() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('consumeDbDirtyFromWidget')) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Drains raw text entries submitted from the Quick Parse Box home-screen widget.
  static Future<List<String>> drainQuickInputQueue() async {
    if (!Platform.isAndroid) return const [];
    try {
      final list = await _channel.invokeListMethod<String>('drainQuickInputQueue');
      return list ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// Registers a live listener so submissions from the Quick Parse Box widget parse
  /// immediately into drafts whenever the app process is already alive.
  static void setQuickInputListener(VoidCallback onQueued) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onQuickInputQueued') {
        onQueued();
      }
    });
  }

  /// Shows or hides the persistent silent notification with an inline RemoteInput text box.
  static Future<void> syncQuickParseNotification({required bool enabled}) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setQuickParseNotification', {'enabled': enabled});
    } catch (_) {}
  }

  /// Reads the native persistent notification toggle state (so tapping "Hide" in the shade
  /// stays reflected in Settings when the user next returns to Ledgr).
  static Future<bool?> isQuickParseNotificationEnabled() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<bool>('isQuickParseNotificationEnabled');
    } catch (_) {
      return null;
    }
  }
}
