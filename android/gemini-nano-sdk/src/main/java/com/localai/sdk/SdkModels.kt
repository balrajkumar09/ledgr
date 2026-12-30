package com.localai.sdk

import android.graphics.Bitmap
import android.net.Uri

/**
 * Configuration applied across requests sent through [LocalAiSdk].
 */
data class SdkConfig(
    /** Default system prompt attached to every request unless overridden per request. */
    val defaultSystemPrompt: String? = null,
    /** Default output formatting strategy applied when a request omits [LocalAiRequest.responseFormat]. */
    val defaultResponseFormat: ResponseFormat = ResponseFormat.Markdown,
    /** Default sampling/generation parameters. */
    val defaultGenerationOptions: GenerationOptions = GenerationOptions(),
    /** Maximum images allowed per single request (Gemini Nano supports up to 10). */
    val maxImagesPerRequest: Int = DEFAULT_MAX_IMAGES_PER_REQUEST,
    /** Maximum width/height edge in pixels when downscaling input images. */
    val maxImageDimensionPx: Int = DEFAULT_MAX_IMAGE_DIMENSION_PX,
    /** Maximum images kept from earlier conversation turns inside one request. */
    val maxHistoryImages: Int = DEFAULT_MAX_HISTORY_IMAGES,
    /** Fraction of the device token limit reserved for model output tokens. */
    val outputTokenReserveRatio: Float = 0.2f,
    /** Minimum output token headroom reserved when trimming conversation history. */
    val minOutputTokenReserve: Int = 512,
    /** Maximum output token headroom reserved when trimming conversation history. */
    val maxOutputTokenReserve: Int = 1024,
    /** Automatically trigger model download inside [LocalAiSdk.ensureModelReady] when downloadable. */
    val autoDownload: Boolean = true,
    /** Automatically warm up Gemini Nano after becoming ready. */
    val autoWarmup: Boolean = true,
    /** Polling interval while AICore reports [ModelAvailability.Downloading]. */
    val downloadPollIntervalMs: Long = DEFAULT_DOWNLOAD_POLL_INTERVAL_MS,
    /** Fail immediately with [LocalAiErrorCode.BUSY] if another request is active; otherwise wait. */
    val failIfBusy: Boolean = true,
    /** If the device doesn't report SYSTEM_PROMPT support, prepend system instructions into the user prompt. */
    val fallbackSystemPromptIntoUserTurn: Boolean = true,
    /** Optional privacy-safe diagnostic callback (never includes prompt text or image content). */
    val onDiagnosticLog: ((String) -> Unit)? = null
) {
    val safeMaxImagesPerRequest: Int
        get() = maxImagesPerRequest.coerceIn(1, 10)

    val safeMaxImageDimensionPx: Int
        get() = maxImageDimensionPx.coerceIn(256, 2048)

    val safeMaxHistoryImages: Int
        get() = maxHistoryImages.coerceIn(0, safeMaxImagesPerRequest)

    val safeOutputTokenReserveRatio: Float
        get() = outputTokenReserveRatio.coerceIn(0.1f, 0.5f)

    companion object {
        const val DEFAULT_MAX_IMAGES_PER_REQUEST = 10
        const val DEFAULT_MAX_IMAGE_DIMENSION_PX = 1024
        const val DEFAULT_MAX_HISTORY_IMAGES = 4
        const val DEFAULT_DOWNLOAD_POLL_INTERVAL_MS = 3_000L
        const val DEFAULT_TOKEN_LIMIT = 4_000
    }
}

/**
 * Optional sampling and generation overrides for a request.
 */
data class GenerationOptions(
    val temperature: Float? = 0.4f,
    val topK: Int? = null,
    val topP: Float? = null,
    val maxOutputTokens: Int? = null,
    val seed: Int? = null,
    val candidateCount: Int = 1,
    val enableThinking: Boolean = false
)

/**
 * Desired response format. The SDK injects matching formatting instructions into the
 * request, cleans up common wrappers (like Markdown fences around JSON), and reports
 * structural validity via [LocalAiResponse.isFormatValid].
 */
sealed interface ResponseFormat {
    /** Plain prose without Markdown formatting. */
    data object PlainText : ResponseFormat

    /** Clean Markdown formatting (headings, bullets, code blocks). */
    data object Markdown : ResponseFormat

    /** Strict valid JSON object/array string, optionally guided by a schema or example hint. */
    data class JsonObject(val schemaHint: String? = null) : ResponseFormat

    /**
     * Strict JSON validated against top-level `required` fields and basic `properties`
     * types parsed from [schemaJson] (works without compile-time KSP annotations).
     */
    data class JsonSchema(val schemaJson: String) : ResponseFormat

    /** Concise bulleted list (`- item`), optionally capped at [maxItems]. */
    data class BulletList(val maxItems: Int? = null) : ResponseFormat

    /** One `key: value` pair per line for each requested key. */
    data class KeyValue(val keys: List<String>) : ResponseFormat

    /** Caller-provided formatting instruction appended to system instructions. */
    data class Custom(val instruction: String) : ResponseFormat

    val formatId: String
        get() = when (this) {
            PlainText -> "plain_text"
            Markdown -> "markdown"
            is JsonObject -> "json_object"
            is JsonSchema -> "json_schema"
            is BulletList -> "bullet_list"
            is KeyValue -> "key_value"
            is Custom -> "custom"
        }
}

/**
 * Multimodal image input accepted by [LocalAiSdk].
 * All inputs are decoded locally, EXIF-rotated, and downscaled to `ARGB_8888` software bitmaps.
 */
sealed interface ImageInput {
    val label: String?

    data class BitmapInput(
        val bitmap: Bitmap,
        override val label: String? = null
    ) : ImageInput

    data class UriInput(
        val uri: Uri,
        override val label: String? = null
    ) : ImageInput

    data class BytesInput(
        val bytes: ByteArray,
        override val label: String? = null
    ) : ImageInput {
        override fun equals(other: Any?): Boolean {
            if (this === other) return true
            if (other !is BytesInput) return false
            return bytes.contentEquals(other.bytes) && label == other.label
        }

        override fun hashCode(): Int = 31 * bytes.contentHashCode() + (label?.hashCode() ?: 0)
    }

    data class FilePathInput(
        val path: String,
        override val label: String? = null
    ) : ImageInput
}

enum class MessageRole {
    USER,
    MODEL
}

/**
 * Optional conversation history turn passed by the host app.
 */
data class ConversationMessage(
    val role: MessageRole,
    val text: String,
    val images: List<ImageInput> = emptyList()
)

/**
 * A single multimodal inference request passed to [LocalAiSdk.generate] or [LocalAiSdk.generateStream].
 */
data class LocalAiRequest(
    val userPrompt: String,
    /** Overrides [SdkConfig.defaultSystemPrompt] for this request when non-null. */
    val systemPrompt: String? = null,
    /** Optional images attached to the current user prompt (up to [SdkConfig.maxImagesPerRequest]). */
    val images: List<ImageInput> = emptyList(),
    /** Optional prior alternating USER/MODEL turns owned by the caller. */
    val history: List<ConversationMessage> = emptyList(),
    /** Overrides [SdkConfig.defaultResponseFormat] for this request when non-null. */
    val responseFormat: ResponseFormat? = null,
    /** Overrides [SdkConfig.defaultGenerationOptions] for this request when non-null. */
    val generationOptions: GenerationOptions? = null,
    /** Optional extra context blocks (e.g., plain text files) prepended to the user prompt. */
    val textAttachments: List<TextAttachment> = emptyList()
)

/**
 * Optional text/code attachment bundled locally with a prompt.
 */
data class TextAttachment(
    val name: String,
    val content: String,
    val truncated: Boolean = false
)

enum class FinishReason {
    STOP,
    MAX_TOKENS,
    OTHER,
    UNKNOWN
}

data class LocalAiResponse(
    /** Formatted output (e.g., Markdown fences stripped for JSON formats, bullet limit applied). */
    val text: String,
    /** Unmodified output emitted by Gemini Nano. */
    val rawText: String,
    /** The effective [ResponseFormat] applied to this request. */
    val responseFormat: ResponseFormat,
    /** Whether [text] passed structural validation for [responseFormat]. */
    val isFormatValid: Boolean,
    val finishReason: FinishReason = FinishReason.UNKNOWN,
    val inputTokens: Int? = null,
    val outputTokens: Int? = null,
    val totalTokens: Int? = null,
    val latencyMs: Long = 0L,
    val modelName: String? = null,
    /** Number of older history messages dropped (or stripped of images) to fit token limits. */
    val trimmedHistoryTurns: Int = 0,
    /** Optional human-readable format validation hint when [isFormatValid] is false. */
    val formatWarning: String? = null
)

sealed interface LocalAiStreamEvent {
    data class Chunk(
        val textDelta: String,
        val accumulatedText: String
    ) : LocalAiStreamEvent

    data class Completed(
        val response: LocalAiResponse
    ) : LocalAiStreamEvent

    data class Error(
        val error: LocalAiError
    ) : LocalAiStreamEvent
}

data class ModelCapabilities(
    val modelName: String? = null,
    val tokenLimit: Int = SdkConfig.DEFAULT_TOKEN_LIMIT,
    val supportsSystemPrompt: Boolean = false,
    val supportsThinkingMode: Boolean = false,
    val supportsPrefixCaching: Boolean = false,
    val supportsStructuredOutput: Boolean = false,
    val supportsFunctionCalling: Boolean = false,
    val availableFeatureIds: List<Int> = emptyList()
)

sealed interface ModelAvailability {
    data object Unknown : ModelAvailability
    data object Checking : ModelAvailability

    data class Ready(
        val capabilities: ModelCapabilities,
        val isWarmingUp: Boolean = false
    ) : ModelAvailability

    data class Downloadable(
        val message: String = "Gemini Nano is supported on this device and ready to download."
    ) : ModelAvailability

    data class Downloading(
        val downloadedBytes: Long = 0L,
        val totalBytes: Long = 0L,
        val message: String = "Downloading Gemini Nano for on-device use..."
    ) : ModelAvailability {
        val progressFraction: Float?
            get() = if (totalBytes > 0L) {
                (downloadedBytes.toFloat() / totalBytes.toFloat()).coerceIn(0f, 1f)
            } else {
                null
            }
    }

    data class Unavailable(
        val reason: String,
        val guidance: String
    ) : ModelAvailability

    data class Error(
        val error: LocalAiError,
        val canRetryDownload: Boolean = false
    ) : ModelAvailability
}

sealed interface DownloadProgress {
    data class Started(val totalBytes: Long) : DownloadProgress
    data class Progress(val downloadedBytes: Long, val totalBytes: Long) : DownloadProgress {
        val progressFraction: Float?
            get() = if (totalBytes > 0L) {
                (downloadedBytes.toFloat() / totalBytes.toFloat()).coerceIn(0f, 1f)
            } else {
                null
            }
    }

    data class Completed(val capabilities: ModelCapabilities) : DownloadProgress
    data class Failed(val error: LocalAiError) : DownloadProgress
}
