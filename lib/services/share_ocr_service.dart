import 'dart:io';
import 'package:flutter/services.dart';
import 'receipt_ocr_parser.dart';

/// Bridges Android `ACTION_SEND` (`image/*`) share intents and offline ML Kit OCR.
class ShareOcrService {
  ShareOcrService._();
  static const _channel = MethodChannel('app.ledgr/share_ocr');

  static void listenSharedImages(void Function(String path) onSharedImage) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedImage' && call.arguments is String) {
        final path = call.arguments as String;
        if (path.isNotEmpty) onSharedImage(path);
      }
    });
  }

  /// Consumes a shared image path received on cold launch (returns null if none).
  static Future<String?> consumePendingSharedImage() async {
    if (!Platform.isAndroid) return null;
    try {
      final path = await _channel.invokeMethod<String>('consumePendingSharedImage');
      return (path != null && path.isNotEmpty) ? path : null;
    } catch (_) {
      return null;
    }
  }

  /// Runs on-device ML Kit Text Recognition on [imagePath] and returns structured blocks
  /// with bounding-box heights for font-size amount scoring.
  static Future<List<OcrTextBlock>> recognizeTextBlocks(String imagePath) async {
    if (!Platform.isAndroid) return const [];
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'recognizeReceiptText',
      {'path': imagePath},
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((m) => OcrTextBlock.fromMap(m))
        .where((b) => b.text.trim().isNotEmpty)
        .toList();
  }
}
