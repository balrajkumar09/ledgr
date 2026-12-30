package com.localai.sdk

import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Candidate
import com.google.mlkit.genai.prompt.Content
import com.google.mlkit.genai.prompt.Feature
import com.google.mlkit.genai.prompt.GenerateContentRequest
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.ImagePart
import com.google.mlkit.genai.prompt.SystemInstruction
import com.google.mlkit.genai.prompt.TextPart
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

internal sealed interface EngineDownloadEvent {
    data class Started(val totalBytes: Long) : EngineDownloadEvent
    data class Progress(val downloadedBytes: Long) : EngineDownloadEvent
    data object Completed : EngineDownloadEvent
    data class Failed(val error: Throwable) : EngineDownloadEvent
}

internal data class EngineStreamChunk(
    val textDelta: String,
    val finishReason: FinishReason,
    val inputTokens: Int? = null,
    val outputTokens: Int? = null,
    val totalTokens: Int? = null
)

/**
 * Abstraction over ML Kit GenAI Prompt API for clean unit testing.
 */
internal interface PromptApiEngine {
    suspend fun checkStatus(): @FeatureStatus Int
    fun download(): Flow<EngineDownloadEvent>
    suspend fun loadCapabilities(): ModelCapabilities
    suspend fun warmup()
    suspend fun countTokens(
        turns: List<ResolvedTurn>,
        systemInstruction: String?,
        options: GenerationOptions
    ): Int

    fun generateStream(
        turns: List<ResolvedTurn>,
        systemInstruction: String?,
        options: GenerationOptions
    ): Flow<EngineStreamChunk>

    fun close()
}

internal class MlKitPromptApiEngine : PromptApiEngine {

    private var model: GenerativeModel? = null

    private fun client(): GenerativeModel {
        val existing = model
        if (existing != null) return existing
        val created = Generation.getClient()
        model = created
        return created
    }

    override suspend fun checkStatus(): Int = client().checkStatus()

    override fun download(): Flow<EngineDownloadEvent> {
        return client().download().map { status ->
            when (status) {
                is DownloadStatus.DownloadStarted ->
                    EngineDownloadEvent.Started(totalBytes = status.bytesToDownload)
                is DownloadStatus.DownloadProgress ->
                    EngineDownloadEvent.Progress(downloadedBytes = status.totalBytesDownloaded)
                DownloadStatus.DownloadCompleted ->
                    EngineDownloadEvent.Completed
                is DownloadStatus.DownloadFailed ->
                    EngineDownloadEvent.Failed(status.e)
            }
        }
    }

    override suspend fun loadCapabilities(): ModelCapabilities {
        val gm = client()
        val name = runCatching { gm.getBaseModelName() }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }
        val limit = runCatching { gm.getTokenLimit() }
            .getOrNull()
            ?.takeIf { it > 0 }
            ?: SdkConfig.DEFAULT_TOKEN_LIMIT
        val features = runCatching { gm.getAvailableFeatures() }
            .getOrDefault(emptyList())

        return ModelCapabilities(
            modelName = name,
            tokenLimit = limit,
            supportsSystemPrompt = features.contains(Feature.SYSTEM_PROMPT),
            supportsThinkingMode = features.contains(Feature.THINKING_MODE),
            supportsPrefixCaching = features.contains(Feature.PREFIX_CACHING),
            supportsStructuredOutput = features.contains(Feature.STRUCTURED_OUTPUT),
            supportsFunctionCalling = features.contains(Feature.FUNCTION_CALLING),
            availableFeatureIds = features
        )
    }

    override suspend fun warmup() {
        client().warmup()
    }

    override suspend fun countTokens(
        turns: List<ResolvedTurn>,
        systemInstruction: String?,
        options: GenerationOptions
    ): Int {
        val req = buildRequest(turns, systemInstruction, options)
        return client().countTokens(req).totalTokens
    }

    override fun generateStream(
        turns: List<ResolvedTurn>,
        systemInstruction: String?,
        options: GenerationOptions
    ): Flow<EngineStreamChunk> {
        val req = buildRequest(turns, systemInstruction, options)
        return client().generateContentStream(req).map { response ->
            val candidate = response.candidates.firstOrNull()
            val usage = response.usageMetadata
            val reason = when (candidate?.finishReason) {
                Candidate.FinishReason.STOP -> FinishReason.STOP
                Candidate.FinishReason.MAX_TOKENS -> FinishReason.MAX_TOKENS
                Candidate.FinishReason.OTHER -> FinishReason.OTHER
                else -> FinishReason.UNKNOWN
            }
            EngineStreamChunk(
                textDelta = candidate?.text.orEmpty(),
                finishReason = reason,
                inputTokens = usage?.promptTokenCount,
                outputTokens = usage?.candidatesTokenCount,
                totalTokens = usage?.totalTokenCount
            )
        }
    }

    private fun buildRequest(
        turns: List<ResolvedTurn>,
        systemInstruction: String?,
        options: GenerationOptions
    ): GenerateContentRequest {
        val contents = turns.map { turn ->
            val role = when (turn.role) {
                MessageRole.USER -> Content.Role.USER
                MessageRole.MODEL -> Content.Role.MODEL
            }
            val builder = Content.Builder().role(role)
            turn.bitmaps.forEach { bitmap ->
                builder.addPart(ImagePart(bitmap))
            }
            if (turn.text.isNotEmpty() || turn.bitmaps.isEmpty()) {
                builder.addPart(TextPart(turn.text))
            }
            builder.build()
        }

        val builder = GenerateContentRequest.Builder(contents)
        if (!systemInstruction.isNullOrBlank()) {
            builder.systemInstruction = SystemInstruction(systemInstruction)
        }
        options.temperature?.let { builder.temperature = it.coerceIn(0f, 1f) }
        options.topK?.let { if (it >= 1) builder.topK = it }
        options.topP?.let { builder.topP = it.coerceIn(0f, 1f) }
        options.maxOutputTokens?.let { if (it > 0) builder.maxOutputTokens = it }
        options.seed?.let { if (it >= 0) builder.seed = it }
        builder.candidateCount = options.candidateCount.coerceIn(1, 8)
        builder.enableThinking = options.enableThinking
        return builder.build()
    }

    override fun close() {
        runCatching { model?.close() }
        model = null
    }
}
