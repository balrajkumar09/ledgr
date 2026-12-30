package com.localai.sdk

import android.content.Context
import android.graphics.Bitmap
import com.google.mlkit.genai.common.FeatureStatus
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.sync.Mutex
import java.io.Closeable
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * Plug-and-play SDK for on-device multimodal Gemini Nano inference via ML Kit GenAI Prompt API
 * and Android AICore.
 *
 * - Runs strictly on-device (no cloud fallback, no API keys, no network calls by the SDK).
 * - Exposes reactive [status], model download helpers, token counting, streaming & non-streaming
 *   generation, system prompt injection, multi-image preprocessing, and response format validation.
 */
class LocalAiSdk private constructor(
    private val context: Context?,
    initialConfig: SdkConfig,
    private val engine: PromptApiEngine,
    private val imageResolver: suspend (ImageInput, Int) -> Bitmap
) : Closeable {

    constructor(
        context: Context,
        config: SdkConfig = SdkConfig()
    ) : this(
        context = context.applicationContext,
        initialConfig = config,
        engine = MlKitPromptApiEngine(),
        imageResolver = { input, maxEdge ->
            ImageProcessor.resolve(context.applicationContext, input, maxEdge)
        }
    )

    internal constructor(
        config: SdkConfig,
        engine: PromptApiEngine,
        imageResolver: suspend (ImageInput, Int) -> Bitmap
    ) : this(
        context = null,
        initialConfig = config,
        engine = engine,
        imageResolver = imageResolver
    )

    private val _config = AtomicReference(initialConfig)
    val config: SdkConfig
        get() = _config.get()

    private val _status = MutableStateFlow<ModelAvailability>(ModelAvailability.Unknown)
    /** Live availability state observable by UI layers (Compose, Views, Flutter EventChannel). */
    val status: StateFlow<ModelAvailability> = _status.asStateFlow()

    private val inferenceMutex = Mutex()
    private val activeJob = AtomicReference<Job?>(null)
    private val closed = AtomicBoolean(false)

    @Volatile
    private var cachedCapabilities: ModelCapabilities = ModelCapabilities()

    fun updateConfig(config: SdkConfig) {
        _config.set(config)
        log("Config updated")
    }

    /**
     * Checks Gemini Nano availability through Android AICore and updates [status].
     */
    suspend fun checkStatus(): ModelAvailability {
        if (closed.get()) {
            return closedError().also { _status.value = ModelAvailability.Error(it) }
                .let { ModelAvailability.Error(it) }
        }

        _status.value = ModelAvailability.Checking
        return try {
            when (engine.checkStatus()) {
                FeatureStatus.AVAILABLE -> {
                    val caps = engine.loadCapabilities()
                    cachedCapabilities = caps
                    ModelAvailability.Ready(capabilities = caps, isWarmingUp = false)
                }

                FeatureStatus.DOWNLOADABLE -> ModelAvailability.Downloadable()

                FeatureStatus.DOWNLOADING -> ModelAvailability.Downloading()

                FeatureStatus.UNAVAILABLE -> ModelAvailability.Unavailable(
                    reason = "Gemini Nano is not currently available on this device.",
                    guidance = "Update Android AICore and Google Play system updates, ensure the bootloader is locked, stay online briefly so AICore can finish setup, and restart if needed."
                )

                else -> ModelAvailability.Error(
                    error = LocalAiError(
                        code = LocalAiErrorCode.UNKNOWN,
                        message = "Received an unexpected availability status from Android AICore."
                    )
                )
            }
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            ModelAvailability.Error(
                error = ErrorTranslator.translate(t, ErrorPhase.INIT),
                canRetryDownload = false
            )
        }.also { state ->
            _status.value = state
            log("Status checked: ${state::class.simpleName}")
        }
    }

    /**
     * Triggers the official AICore model download and streams progress updates.
     * Also updates [status] reactively.
     */
    fun downloadModel(): Flow<DownloadProgress> = flow {
        if (closed.get()) {
            emit(DownloadProgress.Failed(closedError()))
            return@flow
        }

        var totalBytes = 0L
        _status.value = ModelAvailability.Downloading(
            downloadedBytes = 0L,
            totalBytes = 0L,
            message = "Starting Gemini Nano download..."
        )

        try {
            engine.download().collect { event ->
                when (event) {
                    is EngineDownloadEvent.Started -> {
                        totalBytes = event.totalBytes
                        _status.value = ModelAvailability.Downloading(
                            downloadedBytes = 0L,
                            totalBytes = totalBytes,
                            message = "Downloading Gemini Nano for on-device use..."
                        )
                        emit(DownloadProgress.Started(totalBytes))
                    }

                    is EngineDownloadEvent.Progress -> {
                        _status.value = ModelAvailability.Downloading(
                            downloadedBytes = event.downloadedBytes,
                            totalBytes = totalBytes,
                            message = "Downloading Gemini Nano for on-device use..."
                        )
                        emit(DownloadProgress.Progress(event.downloadedBytes, totalBytes))
                    }

                    EngineDownloadEvent.Completed -> {
                        val caps = engine.loadCapabilities()
                        cachedCapabilities = caps
                        _status.value = ModelAvailability.Ready(capabilities = caps, isWarmingUp = false)
                        emit(DownloadProgress.Completed(caps))
                    }

                    is EngineDownloadEvent.Failed -> {
                        val err = ErrorTranslator.translate(event.error, ErrorPhase.DOWNLOAD)
                        _status.value = ModelAvailability.Error(error = err, canRetryDownload = true)
                        emit(DownloadProgress.Failed(err))
                    }
                }
            }
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            val err = ErrorTranslator.translate(t, ErrorPhase.DOWNLOAD)
            _status.value = ModelAvailability.Error(error = err, canRetryDownload = true)
            emit(DownloadProgress.Failed(err))
        }
    }

    /**
     * Ensures Gemini Nano is downloaded and ready for inference.
     * Automatically initiates download when [autoDownload] is true and waits if AICore is
     * currently downloading.
     */
    suspend fun ensureModelReady(
        autoDownload: Boolean = config.autoDownload,
        warmupAfterReady: Boolean = config.autoWarmup
    ): ModelAvailability {
        val current = checkStatus()
        val resolved = when (current) {
            is ModelAvailability.Ready -> current

            is ModelAvailability.Downloadable -> {
                if (!autoDownload) {
                    current
                } else {
                    var lastResult: ModelAvailability = current
                    downloadModel().collect { progress ->
                        when (progress) {
                            is DownloadProgress.Completed -> {
                                lastResult = ModelAvailability.Ready(progress.capabilities)
                            }
                            is DownloadProgress.Failed -> {
                                lastResult = ModelAvailability.Error(progress.error, canRetryDownload = true)
                            }
                            else -> Unit
                        }
                    }
                    lastResult
                }
            }

            is ModelAvailability.Downloading -> {
                if (!autoDownload) {
                    current
                } else {
                    pollUntilSettled()
                }
            }

            else -> current
        }

        if (resolved is ModelAvailability.Ready && warmupAfterReady) {
            _status.value = resolved.copy(isWarmingUp = true)
            runCatching { engine.warmup() }
            val ready = resolved.copy(isWarmingUp = false)
            _status.value = ready
            return ready
        }

        return resolved
    }

    /**
     * Returns the active device's model capabilities (token limit, supported features, model name).
     */
    suspend fun getCapabilities(): ModelCapabilities {
        val current = _status.value
        if (current is ModelAvailability.Ready) {
            return current.capabilities
        }
        val caps = runCatching { engine.loadCapabilities() }.getOrDefault(cachedCapabilities)
        cachedCapabilities = caps
        return caps
    }

    /**
     * Optional pre-warming call to reduce first-token latency.
     */
    suspend fun warmup(): Result<Unit> {
        if (closed.get()) return Result.failure(LocalAiException(closedError()))
        return try {
            val ready = _status.value as? ModelAvailability.Ready
            if (ready != null) {
                _status.value = ready.copy(isWarmingUp = true)
            }
            engine.warmup()
            if (ready != null) {
                _status.value = ready.copy(isWarmingUp = false)
            }
            Result.success(Unit)
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            val ready = _status.value as? ModelAvailability.Ready
            if (ready != null) {
                _status.value = ready.copy(isWarmingUp = false)
            }
            Result.failure(LocalAiException(ErrorTranslator.translate(t, ErrorPhase.INIT), t))
        }
    }

    /**
     * Counts input tokens for the prepared multimodal request.
     */
    suspend fun countTokens(request: LocalAiRequest): Result<Int> {
        if (closed.get()) return Result.failure(LocalAiException(closedError()))
        return try {
            val prepared = prepareRequest(request)
            val count = try {
                engine.countTokens(prepared.turns, prepared.systemInstruction, prepared.options)
            } catch (ce: CancellationException) {
                throw ce
            } catch (_: Throwable) {
                ConversationManager.estimateTokens(prepared.turns, prepared.systemInstruction)
            }
            Result.success(count)
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            Result.failure(LocalAiException(ErrorTranslator.translate(t, ErrorPhase.GENERATION), t))
        }
    }

    /**
     * Runs a non-streaming multimodal inference request and returns a formatted [LocalAiResponse].
     */
    suspend fun generate(request: LocalAiRequest): Result<LocalAiResponse> {
        var finalResponse: LocalAiResponse? = null
        var failureError: LocalAiError? = null

        try {
            generateStream(request).collect { event ->
                when (event) {
                    is LocalAiStreamEvent.Chunk -> Unit
                    is LocalAiStreamEvent.Completed -> finalResponse = event.response
                    is LocalAiStreamEvent.Error -> failureError = event.error
                }
            }
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            failureError = ErrorTranslator.translate(t, ErrorPhase.GENERATION)
        }

        finalResponse?.let { return Result.success(it) }
        val err = failureError ?: LocalAiError(
            code = LocalAiErrorCode.EMPTY_RESPONSE,
            message = "The local model did not return a response."
        )
        return Result.failure(LocalAiException(err))
    }

    /**
     * Runs a streaming multimodal inference request emitting incremental chunks, then a
     * formatted & validated [LocalAiStreamEvent.Completed] response (or [LocalAiStreamEvent.Error]).
     */
    fun generateStream(request: LocalAiRequest): Flow<LocalAiStreamEvent> = flow {
        if (closed.get()) {
            emit(LocalAiStreamEvent.Error(closedError()))
            return@flow
        }

        val currentConfig = config
        if (request.userPrompt.isBlank() && request.images.isEmpty() && request.textAttachments.isEmpty()) {
            emit(
                LocalAiStreamEvent.Error(
                    LocalAiError(
                        code = LocalAiErrorCode.EMPTY_INPUT,
                        message = "Provide a prompt or at least one attachment."
                    )
                )
            )
            return@flow
        }

        if (request.images.size > currentConfig.safeMaxImagesPerRequest) {
            emit(
                LocalAiStreamEvent.Error(
                    LocalAiError(
                        code = LocalAiErrorCode.INVALID_INPUT_IMAGE,
                        message = "Too many images attached. Maximum is ${currentConfig.safeMaxImagesPerRequest} per request."
                    )
                )
            )
            return@flow
        }

        val acquired = if (currentConfig.failIfBusy) {
            inferenceMutex.tryLock()
        } else {
            inferenceMutex.lock()
            true
        }
        if (!acquired) {
            emit(
                LocalAiStreamEvent.Error(
                    LocalAiError(
                        code = LocalAiErrorCode.BUSY,
                        message = "Another on-device inference request is already running. Wait or cancel it first."
                    )
                )
            )
            return@flow
        }

        val job = currentCoroutineContext()[Job]
        activeJob.set(job)

        try {
            val readiness = when (val st = _status.value) {
                is ModelAvailability.Ready -> st
                ModelAvailability.Unknown,
                is ModelAvailability.Downloadable,
                is ModelAvailability.Downloading -> ensureModelReady(
                    autoDownload = currentConfig.autoDownload,
                    warmupAfterReady = false
                )
                else -> st
            }

            if (readiness !is ModelAvailability.Ready) {
                val err = when (readiness) {
                    is ModelAvailability.Unavailable -> LocalAiError(
                        code = LocalAiErrorCode.MODEL_UNAVAILABLE,
                        message = "${readiness.reason} ${readiness.guidance}".trim()
                    )
                    is ModelAvailability.Error -> readiness.error
                    else -> LocalAiError(
                        code = LocalAiErrorCode.MODEL_NOT_READY,
                        message = "Gemini Nano is not ready yet. Download or initialize it before generating."
                    )
                }
                emit(LocalAiStreamEvent.Error(err))
                return@flow
            }

            val prepared = prepareRequest(request)
            val startMs = System.currentTimeMillis()
            val accumulated = StringBuilder()
            var finishReason = FinishReason.UNKNOWN
            var inputTokens: Int? = null
            var outputTokens: Int? = null
            var totalTokens: Int? = null

            log(
                "Generating (format=${prepared.responseFormat.formatId}, " +
                    "images=${request.images.size}, historyTurns=${prepared.turns.size - 1})"
            )

            engine.generateStream(
                turns = prepared.turns,
                systemInstruction = prepared.systemInstruction,
                options = prepared.options
            ).collect { chunk ->
                if (chunk.textDelta.isNotEmpty()) {
                    accumulated.append(chunk.textDelta)
                    emit(
                        LocalAiStreamEvent.Chunk(
                            textDelta = chunk.textDelta,
                            accumulatedText = accumulated.toString()
                        )
                    )
                }
                if (chunk.finishReason != FinishReason.UNKNOWN) {
                    finishReason = chunk.finishReason
                }
                if (chunk.inputTokens != null) inputTokens = chunk.inputTokens
                if (chunk.outputTokens != null) outputTokens = chunk.outputTokens
                if (chunk.totalTokens != null) totalTokens = chunk.totalTokens
            }

            val raw = accumulated.toString()
            if (raw.isBlank()) {
                emit(
                    LocalAiStreamEvent.Error(
                        LocalAiError(
                            code = LocalAiErrorCode.EMPTY_RESPONSE,
                            message = "The local model returned an empty response. Try rephrasing your prompt."
                        )
                    )
                )
                return@flow
            }

            val formatted = ResponseFormatter.formatOutput(raw, prepared.responseFormat)
            val latencyMs = (System.currentTimeMillis() - startMs).coerceAtLeast(0L)

            emit(
                LocalAiStreamEvent.Completed(
                    LocalAiResponse(
                        text = formatted.formattedText,
                        rawText = raw,
                        responseFormat = prepared.responseFormat,
                        isFormatValid = formatted.isValid,
                        finishReason = finishReason,
                        inputTokens = inputTokens,
                        outputTokens = outputTokens,
                        totalTokens = totalTokens,
                        latencyMs = latencyMs,
                        modelName = readiness.capabilities.modelName,
                        trimmedHistoryTurns = prepared.trimmedTurns,
                        formatWarning = formatted.warning
                    )
                )
            )
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            emit(LocalAiStreamEvent.Error(ErrorTranslator.translate(t, ErrorPhase.GENERATION)))
        } finally {
            activeJob.compareAndSet(job, null)
            inferenceMutex.unlock()
        }
    }

    /**
     * Cancels the currently running inference coroutine, if any.
     */
    fun cancelActiveRequests() {
        activeJob.getAndSet(null)?.cancel()
    }

    /**
     * Releases the underlying ML Kit / AICore client resources.
     * Safe to call multiple times.
     */
    override fun close() {
        if (closed.compareAndSet(false, true)) {
            cancelActiveRequests()
            engine.close()
        }
    }

    private data class PreparedRequest(
        val turns: List<ResolvedTurn>,
        val systemInstruction: String?,
        val responseFormat: ResponseFormat,
        val options: GenerationOptions,
        val trimmedTurns: Int
    )

    private suspend fun prepareRequest(request: LocalAiRequest): PreparedRequest {
        val currentConfig = config
        val caps = cachedCapabilities
        val effectiveFormat = request.responseFormat ?: currentConfig.defaultResponseFormat
        val effectiveOptions = request.generationOptions ?: currentConfig.defaultGenerationOptions
        val baseSystemPrompt = request.systemPrompt ?: currentConfig.defaultSystemPrompt
        val combinedSystem = ResponseFormatter.buildSystemInstruction(baseSystemPrompt, effectiveFormat)

        val useNativeSystemPrompt = caps.supportsSystemPrompt && !combinedSystem.isNullOrBlank()
        val nativeSystem = if (useNativeSystemPrompt) combinedSystem else null
        val fallbackSystem = if (!useNativeSystemPrompt && currentConfig.fallbackSystemPromptIntoUserTurn) {
            combinedSystem
        } else {
            null
        }

        val currentBitmaps = try {
            request.images.map { imageResolver(it, currentConfig.safeMaxImageDimensionPx) }
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            throw LocalAiException(ErrorTranslator.translate(t, ErrorPhase.IMAGE_DECODE), t)
        }

        // Resolve history images best-effort so one expired URI doesn't break the whole chat.
        val historyBitmapsCache = mutableMapOf<ImageInput, Bitmap?>()
        for (msg in request.history) {
            for (img in msg.images) {
                if (img !in historyBitmapsCache) {
                    historyBitmapsCache[img] = runCatching {
                        imageResolver(img, currentConfig.safeMaxImageDimensionPx)
                    }.getOrNull()
                }
            }
        }

        val rawTurns = ConversationManager.buildTurns(
            history = request.history,
            userPrompt = request.userPrompt,
            textAttachments = request.textAttachments,
            currentBitmaps = currentBitmaps,
            historyBitmapResolver = { historyBitmapsCache[it] },
            fallbackSystemPrompt = fallbackSystem
        )

        val (boundedTurns, strippedImages) = ConversationManager.limitHistoryImages(
            turns = rawTurns,
            maxHistoryImages = currentConfig.safeMaxHistoryImages
        )
        var trimmed = strippedImages
        var turns = boundedTurns
        val inputBudget = ConversationManager.computeInputBudget(caps.tokenLimit, currentConfig)

        while (true) {
            val count = try {
                engine.countTokens(turns, nativeSystem, effectiveOptions)
            } catch (ce: CancellationException) {
                throw ce
            } catch (_: Throwable) {
                ConversationManager.estimateTokens(turns, nativeSystem)
            }
            if (count <= inputBudget) {
                break
            }
            val dropped = ConversationManager.dropOldestPair(turns)
                ?: throw LocalAiException(
                    LocalAiError(
                        code = LocalAiErrorCode.REQUEST_TOO_LARGE,
                        message = "This prompt or attachments exceed the on-device context limit. Shorten the prompt or remove some images."
                    )
                )
            turns = dropped.first
            trimmed += dropped.second
        }

        return PreparedRequest(
            turns = turns,
            systemInstruction = nativeSystem,
            responseFormat = effectiveFormat,
            options = effectiveOptions,
            trimmedTurns = trimmed
        )
    }

    private suspend fun pollUntilSettled(): ModelAvailability {
        val interval = config.downloadPollIntervalMs.coerceAtLeast(1_000L)
        while (true) {
            delay(interval)
            val status = checkStatus()
            if (status !is ModelAvailability.Downloading) {
                return status
            }
        }
    }

    private fun closedError() = LocalAiError(
        code = LocalAiErrorCode.CLOSED,
        message = "LocalAiSdk instance has been closed."
    )

    private fun log(message: String) {
        runCatching { config.onDiagnosticLog?.invoke(message) }
    }
}
