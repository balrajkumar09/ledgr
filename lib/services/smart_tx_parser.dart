import 'dart:convert';
import '../models/draft_models.dart';
import '../models/models.dart';
import 'local_ai_service.dart';
import 'local_ai_tx_parser.dart';
import 'receipt_ocr_parser.dart';
import 'share_ocr_service.dart';
import 'voice_transaction_parser.dart';

typedef SmartParseResult = ({
  List<VoiceTxDraft> drafts,
  DraftSource source,
  LocalAiParseTrace trace,
  String snippet,
});

/// Parses text (voice transcript or typed input) using either:
/// - **Local AI Mode (`localAiEnabled == true`)**: On-device Gemini Nano SDK with full
///   live account/category/subcategory context and structured JSON output. Automatically
///   falls back to the offline regex parser if the model isn't ready or returns invalid output,
///   recording the exact reason in `trace.fallbackReason`.
/// - **Classic Offline Mode (`localAiEnabled == false`)**: Existing deterministic regex parser.
Future<SmartParseResult> parseTextWithActiveMode({
  required String text,
  required bool localAiEnabled,
  required List<Account> accounts,
  required List<Category> categories,
  required List<Txn> history,
  required String primaryCurrency,
}) async {
  final cleanText = text.trim();
  if (!localAiEnabled) {
    final sw = Stopwatch()..start();
    final drafts = parseVoiceTransactions(
      transcript: cleanText,
      accounts: accounts,
      categories: categories,
      history: history,
    );
    sw.stop();
    return (
      drafts: drafts,
      source: DraftSource.voice,
      snippet: cleanText,
      trace: LocalAiParseTrace(
        engine: 'Offline Regex',
        userPrompt: cleanText,
        rawResponse: '${drafts.length} draft(s) parsed deterministically',
        latencyMs: sw.elapsedMilliseconds,
      ),
    );
  }

  final sysPrompt = buildLocalAiSystemPrompt(
    accounts: accounts,
    categories: categories,
    primaryCurrency: primaryCurrency,
  );
  final userPrompt = buildLocalAiUserPrompt(text: cleanText, isImage: false);

  final res = await LocalAiService.generate(
    systemPrompt: sysPrompt,
    userPrompt: userPrompt,
    schemaHint: kLocalAiSchemaHint,
    temperature: 0.1,
  );

  if (res.ok) {
    final parsed = parseLocalAiJsonResponse(
      rawJson: res.text.isNotEmpty ? res.text : res.rawText,
      accounts: accounts,
      categories: categories,
      rawSegmentFallback: cleanText,
    );
    if (parsed.drafts.isNotEmpty) {
      return (
        drafts: parsed.drafts,
        source: DraftSource.localAi,
        snippet: cleanText,
        trace: LocalAiParseTrace(
          engine: 'Local AI (Gemini Nano)',
          systemPrompt: sysPrompt,
          userPrompt: userPrompt,
          rawResponse: res.rawText.isNotEmpty ? res.rawText : res.text,
          cleanedJson: parsed.cleanedJson,
          isFormatValid: res.isFormatValid && parsed.parseError == null,
          formatWarning: res.formatWarning ?? parsed.parseError,
          latencyMs: res.latencyMs,
          inputTokens: res.inputTokens,
          outputTokens: res.outputTokens,
          totalTokens: res.totalTokens,
          modelName: res.modelName,
        ),
      );
    }
    // Invalid JSON or empty list -> fall back gracefully to regex
    final fb = parseVoiceTransactions(
      transcript: cleanText,
      accounts: accounts,
      categories: categories,
      history: history,
    );
    return (
      drafts: fb,
      source: DraftSource.voice,
      snippet: cleanText,
      trace: LocalAiParseTrace(
        engine: 'Offline Regex (Fallback)',
        systemPrompt: sysPrompt,
        userPrompt: userPrompt,
        rawResponse: res.rawText.isNotEmpty ? res.rawText : res.text,
        cleanedJson: parsed.cleanedJson,
        isFormatValid: false,
        formatWarning: parsed.parseError ?? res.formatWarning,
        latencyMs: res.latencyMs,
        inputTokens: res.inputTokens,
        outputTokens: res.outputTokens,
        totalTokens: res.totalTokens,
        modelName: res.modelName,
        fallbackReason: parsed.parseError ?? 'Model returned no usable transactions',
      ),
    );
  }

  // Model unavailable / error -> fall back gracefully to regex
  final fb = parseVoiceTransactions(
    transcript: cleanText,
    accounts: accounts,
    categories: categories,
    history: history,
  );
  return (
    drafts: fb,
    source: DraftSource.voice,
    snippet: cleanText,
    trace: LocalAiParseTrace(
      engine: 'Offline Regex (Fallback)',
      systemPrompt: sysPrompt,
      userPrompt: userPrompt,
      rawResponse: '',
      isFormatValid: true,
      fallbackReason: res.errorMessage ?? res.errorCode ?? 'Local AI unavailable',
    ),
  );
}

/// Immediately parses a shared payment screenshot / receipt using either:
/// - **Local AI Mode (`localAiEnabled == true`)**: Multimodal Gemini Nano SDK with full
///   live account/category context and the image directly attached. Gracefully falls back
///   to offline ML Kit OCR if unavailable or invalid.
/// - **Classic Offline Mode (`localAiEnabled == false`)**: Existing ML Kit OCR + parser.
Future<SmartParseResult> parseImageWithActiveMode({
  required String imagePath,
  required bool localAiEnabled,
  required List<Account> accounts,
  required List<Category> categories,
  required List<Txn> history,
  required String primaryCurrency,
}) async {
  if (!localAiEnabled) {
    final sw = Stopwatch()..start();
    final blocks = await ShareOcrService.recognizeTextBlocks(imagePath);
    final draft = parseReceiptOcr(
      blocks: blocks,
      accounts: accounts,
      categories: categories,
      history: history,
      receiptPath: imagePath,
    );
    sw.stop();
    final fullText = blocks.map((b) => b.text.trim()).where((t) => t.isNotEmpty).join('\n');
    final snippet = blocks.take(4).map((b) => b.text.trim()).where((t) => t.isNotEmpty).join(' · ');
    return (
      drafts: [draft],
      source: DraftSource.ocr,
      snippet: snippet.isEmpty ? 'Shared payment screenshot' : snippet,
      trace: LocalAiParseTrace(
        engine: 'Offline ML Kit OCR',
        userPrompt: 'On-device screenshot text recognition',
        rawResponse: fullText,
        cleanedJson: jsonEncode({
          'amount': draft.amount,
          'type': draft.type.name,
          'accountId': draft.accountId,
          'toAccountId': draft.toAccountId,
          'categoryId': draft.categoryId,
          'note': draft.note,
          'date': draft.date.toIso8601String().substring(0, 10),
        }),
        latencyMs: sw.elapsedMilliseconds,
      ),
    );
  }

  final sysPrompt = buildLocalAiSystemPrompt(
    accounts: accounts,
    categories: categories,
    primaryCurrency: primaryCurrency,
  );
  final userPrompt = buildLocalAiUserPrompt(isImage: true);

  final res = await LocalAiService.generate(
    systemPrompt: sysPrompt,
    userPrompt: userPrompt,
    schemaHint: kLocalAiSchemaHint,
    imagePath: imagePath,
    temperature: 0.1,
  );

  if (res.ok) {
    final parsed = parseLocalAiJsonResponse(
      rawJson: res.text.isNotEmpty ? res.text : res.rawText,
      accounts: accounts,
      categories: categories,
      receiptPath: imagePath,
      rawSegmentFallback: 'Shared payment screenshot',
    );
    if (parsed.drafts.isNotEmpty) {
      return (
        drafts: parsed.drafts,
        source: DraftSource.localAi,
        snippet: 'Shared payment screenshot (Gemini Nano)',
        trace: LocalAiParseTrace(
          engine: 'Local AI (Gemini Nano)',
          systemPrompt: sysPrompt,
          userPrompt: userPrompt,
          rawResponse: res.rawText.isNotEmpty ? res.rawText : res.text,
          cleanedJson: parsed.cleanedJson,
          isFormatValid: res.isFormatValid && parsed.parseError == null,
          formatWarning: res.formatWarning ?? parsed.parseError,
          latencyMs: res.latencyMs,
          inputTokens: res.inputTokens,
          outputTokens: res.outputTokens,
          totalTokens: res.totalTokens,
          modelName: res.modelName,
        ),
      );
    }
    // Invalid JSON -> fall back to ML Kit OCR
    final blocks = await ShareOcrService.recognizeTextBlocks(imagePath);
    final draft = parseReceiptOcr(
      blocks: blocks,
      accounts: accounts,
      categories: categories,
      history: history,
      receiptPath: imagePath,
    );
    final snippet = blocks.take(4).map((b) => b.text.trim()).where((t) => t.isNotEmpty).join(' · ');
    return (
      drafts: [draft],
      source: DraftSource.ocr,
      snippet: snippet.isEmpty ? 'Shared payment screenshot' : snippet,
      trace: LocalAiParseTrace(
        engine: 'Offline ML Kit OCR (Fallback)',
        systemPrompt: sysPrompt,
        userPrompt: userPrompt,
        rawResponse: res.rawText.isNotEmpty ? res.rawText : res.text,
        cleanedJson: parsed.cleanedJson,
        isFormatValid: false,
        formatWarning: parsed.parseError ?? res.formatWarning,
        latencyMs: res.latencyMs,
        inputTokens: res.inputTokens,
        outputTokens: res.outputTokens,
        totalTokens: res.totalTokens,
        modelName: res.modelName,
        fallbackReason: parsed.parseError ?? 'Model returned no usable transactions',
      ),
    );
  }

  // Unavailable/error -> fall back to ML Kit OCR
  final blocks = await ShareOcrService.recognizeTextBlocks(imagePath);
  final draft = parseReceiptOcr(
    blocks: blocks,
    accounts: accounts,
    categories: categories,
    history: history,
    receiptPath: imagePath,
  );
  final fullText = blocks.map((b) => b.text.trim()).where((t) => t.isNotEmpty).join('\n');
  final snippet = blocks.take(4).map((b) => b.text.trim()).where((t) => t.isNotEmpty).join(' · ');
  return (
    drafts: [draft],
    source: DraftSource.ocr,
    snippet: snippet.isEmpty ? 'Shared payment screenshot' : snippet,
    trace: LocalAiParseTrace(
      engine: 'Offline ML Kit OCR (Fallback)',
      systemPrompt: sysPrompt,
      userPrompt: userPrompt,
      rawResponse: fullText,
      isFormatValid: true,
      fallbackReason: res.errorMessage ?? res.errorCode ?? 'Local AI unavailable',
    ),
  );
}
