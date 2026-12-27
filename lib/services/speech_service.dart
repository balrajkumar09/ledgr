import 'package:flutter/services.dart';

enum SpeechPermissionState { granted, denied, permanentlyDenied }

/// Lightweight Dart bridge to Android's built-in `android.speech.SpeechRecognizer`.
/// Zero cloud APIs, zero third-party speech SDKs; defaults to `en-IN` with automatic
/// fallback to the device locale if `en-IN` isn't installed.
class SpeechService {
  SpeechService._();
  static final SpeechService instance = SpeechService._();

  static const _channel = MethodChannel('app.ledgr/speech');

  void Function(String locale)? _onReady;
  void Function(double rms)? _onRms;
  void Function(String text)? _onPartial;
  void Function(String text)? _onResult;
  void Function(int code, String message)? _onError;
  void Function()? _onEndOfSpeech;
  bool _handlerBound = false;

  void _ensureBound() {
    if (_handlerBound) return;
    _handlerBound = true;
    _channel.setMethodCallHandler((call) async {
      final args = (call.arguments is Map) ? call.arguments as Map : const {};
      switch (call.method) {
        case 'onReady':
          _onReady?.call((args['locale'] as String?) ?? 'en-IN');
        case 'onRmsChanged':
          _onRms?.call((args['rms'] as num?)?.toDouble() ?? 0);
        case 'onPartialResult':
          _onPartial?.call((args['text'] as String?) ?? '');
        case 'onResult':
          _onResult?.call((args['text'] as String?) ?? '');
        case 'onError':
          _onError?.call(
            (args['code'] as num?)?.toInt() ?? -1,
            (args['message'] as String?) ?? 'Voice recognition failed.',
          );
        case 'onEndOfSpeech':
          _onEndOfSpeech?.call();
      }
    });
  }

  void bindCallbacks({
    void Function(String locale)? onReady,
    void Function(double rms)? onRms,
    void Function(String text)? onPartial,
    void Function(String text)? onResult,
    void Function(int code, String message)? onError,
    void Function()? onEndOfSpeech,
  }) {
    _ensureBound();
    _onReady = onReady;
    _onRms = onRms;
    _onPartial = onPartial;
    _onResult = onResult;
    _onError = onError;
    _onEndOfSpeech = onEndOfSpeech;
  }

  void clearCallbacks() {
    _onReady = null;
    _onRms = null;
    _onPartial = null;
    _onResult = null;
    _onError = null;
    _onEndOfSpeech = null;
  }

  Future<bool> isAvailable() async {
    try {
      return (await _channel.invokeMethod<bool>('isAvailable')) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> hasPermission() async {
    try {
      return (await _channel.invokeMethod<bool>('hasPermission')) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<SpeechPermissionState> requestPermission() async {
    try {
      final res = await _channel.invokeMethod<String>('requestPermission');
      return switch (res) {
        'granted' => SpeechPermissionState.granted,
        'permanently_denied' => SpeechPermissionState.permanentlyDenied,
        _ => SpeechPermissionState.denied,
      };
    } on MissingPluginException {
      return SpeechPermissionState.denied;
    } on PlatformException {
      return SpeechPermissionState.denied;
    }
  }

  Future<String?> startListening({String locale = 'en-IN'}) async {
    _ensureBound();
    try {
      return await _channel.invokeMethod<String>('startListening', {'locale': locale});
    } on MissingPluginException {
      throw StateError('Native speech recognition is not supported on this platform.');
    } on PlatformException catch (e) {
      throw StateError(e.message ?? 'Could not start speech recognition.');
    }
  }

  Future<void> stopListening() async {
    try {
      await _channel.invokeMethod<bool>('stopListening');
    } catch (_) {}
  }

  Future<void> cancelListening() async {
    try {
      await _channel.invokeMethod<bool>('cancelListening');
    } catch (_) {}
  }
}
