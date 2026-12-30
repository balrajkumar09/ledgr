import 'dart:io';
import 'package:flutter/services.dart';

class LocalAiStatus {
  const LocalAiStatus({
    required this.type,
    this.modelName,
    this.tokenLimit,
    this.supportsSystemPrompt = true,
    this.supportsImageInput = true,
    this.reason,
    this.guidance,
    this.code,
    this.message,
  });

  final String type; // unknown, checking, ready, downloadable, downloading, unavailable, error
  final String? modelName;
  final int? tokenLimit;
  final bool supportsSystemPrompt;
  final bool supportsImageInput;
  final String? reason;
  final String? guidance;
  final String? code;
  final String? message;

  bool get isReady => type == 'ready';
  bool get isDownloadable => type == 'downloadable';
  bool get isDownloading => type == 'downloading';

  String get displayLabel => switch (type) {
        'ready' => modelName != null && modelName!.isNotEmpty
            ? 'Ready · $modelName'
            : 'Ready (Gemini Nano on-device)',
        'downloadable' => 'Downloadable via Android AICore',
        'downloading' => 'Downloading via AICore...',
        'checking' => 'Checking device support...',
        'unavailable' => reason ?? 'Not available on this device',
        'error' => message ?? reason ?? 'Error checking status',
        _ => 'Not checked yet',
      };

  factory LocalAiStatus.fromMap(Map<dynamic, dynamic> m) => LocalAiStatus(
        type: (m['type'] as String?) ?? 'unknown',
        modelName: m['modelName'] as String?,
        tokenLimit: (m['tokenLimit'] as num?)?.toInt(),
        supportsSystemPrompt: (m['supportsSystemPrompt'] as bool?) ?? true,
        supportsImageInput: (m['supportsImageInput'] as bool?) ?? true,
        reason: m['reason'] as String?,
        guidance: m['guidance'] as String?,
        code: m['code'] as String?,
        message: (m['message'] as String?) ?? (m['downloadError'] as String?),
      );
}

class LocalAiRawResult {
  const LocalAiRawResult({
    required this.ok,
    this.text = '',
    this.rawText = '',
    this.isFormatValid = false,
    this.formatWarning,
    this.finishReason,
    this.inputTokens,
    this.outputTokens,
    this.totalTokens,
    this.latencyMs = 0,
    this.modelName,
    this.errorCode,
    this.errorMessage,
  });

  final bool ok;
  final String text;
  final String rawText;
  final bool isFormatValid;
  final String? formatWarning;
  final String? finishReason;
  final int? inputTokens;
  final int? outputTokens;
  final int? totalTokens;
  final int latencyMs;
  final String? modelName;
  final String? errorCode;
  final String? errorMessage;

  factory LocalAiRawResult.fromMap(Map<dynamic, dynamic> m) => LocalAiRawResult(
        ok: m['ok'] == true,
        text: (m['text'] as String?) ?? '',
        rawText: (m['rawText'] as String?) ?? '',
        isFormatValid: m['isFormatValid'] == true,
        formatWarning: m['formatWarning'] as String?,
        finishReason: m['finishReason'] as String?,
        inputTokens: (m['inputTokens'] as num?)?.toInt(),
        outputTokens: (m['outputTokens'] as num?)?.toInt(),
        totalTokens: (m['totalTokens'] as num?)?.toInt(),
        latencyMs: (m['latencyMs'] as num?)?.toInt() ?? 0,
        modelName: m['modelName'] as String?,
        errorCode: m['errorCode'] as String?,
        errorMessage: m['errorMessage'] as String?,
      );
}

/// Dart MethodChannel wrapper for Ledgr's embedded `local-ai-gemini-nano-sdk`.
/// 100% on-device inference via Android AICore — zero cloud APIs.
class LocalAiService {
  LocalAiService._();
  static const _channel = MethodChannel('app.ledgr/local_ai');

  static Future<LocalAiStatus> checkStatus() async {
    if (!Platform.isAndroid) {
      return const LocalAiStatus(
        type: 'unavailable',
        reason: 'Local AI (Gemini Nano) is Android-only.',
      );
    }
    try {
      final m = await _channel.invokeMapMethod<dynamic, dynamic>('checkStatus');
      return LocalAiStatus.fromMap(m ?? const {'type': 'unknown'});
    } catch (e) {
      return LocalAiStatus(type: 'error', message: e.toString());
    }
  }

  static Future<LocalAiStatus> ensureModelReady({
    bool autoDownload = true,
    bool warmupAfterReady = true,
  }) async {
    if (!Platform.isAndroid) {
      return const LocalAiStatus(
        type: 'unavailable',
        reason: 'Local AI (Gemini Nano) is Android-only.',
      );
    }
    try {
      final m = await _channel.invokeMapMethod<dynamic, dynamic>(
        'ensureModelReady',
        {'autoDownload': autoDownload, 'warmupAfterReady': warmupAfterReady},
      );
      return LocalAiStatus.fromMap(m ?? const {'type': 'unknown'});
    } catch (e) {
      return LocalAiStatus(type: 'error', message: e.toString());
    }
  }

  static Future<LocalAiStatus> downloadModel() async {
    if (!Platform.isAndroid) {
      return const LocalAiStatus(
        type: 'unavailable',
        reason: 'Local AI (Gemini Nano) is Android-only.',
      );
    }
    try {
      final m = await _channel.invokeMapMethod<dynamic, dynamic>('downloadModel');
      return LocalAiStatus.fromMap(m ?? const {'type': 'unknown'});
    } catch (e) {
      return LocalAiStatus(type: 'error', message: e.toString());
    }
  }

  static Future<void> warmup() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('warmup');
    } catch (_) {}
  }

  static Future<LocalAiRawResult> generate({
    required String systemPrompt,
    required String userPrompt,
    String? schemaHint,
    String? imagePath,
    double temperature = 0.0,
    int? maxOutputTokens,
  }) async {
    if (!Platform.isAndroid) {
      return const LocalAiRawResult(
        ok: false,
        errorCode: 'UNAVAILABLE',
        errorMessage: 'Local AI is only supported on Android devices with AICore.',
      );
    }
    try {
      final m = await _channel.invokeMapMethod<dynamic, dynamic>('generate', {
        'systemPrompt': systemPrompt,
        'userPrompt': userPrompt,
        'schemaHint': ?schemaHint,
        if (imagePath != null && imagePath.isNotEmpty) 'imagePath': imagePath,
        'temperature': temperature,
        'maxOutputTokens': ?maxOutputTokens,
      });
      return LocalAiRawResult.fromMap(m ?? const {'ok': false});
    } catch (e) {
      return LocalAiRawResult(
        ok: false,
        errorCode: 'CHANNEL_ERROR',
        errorMessage: e.toString(),
      );
    }
  }

  static Future<void> cancelActiveRequests() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelActiveRequests');
    } catch (_) {}
  }
}
