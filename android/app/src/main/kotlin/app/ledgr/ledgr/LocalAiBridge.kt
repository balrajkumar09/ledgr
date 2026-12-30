package app.ledgr.ledgr

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.localai.sdk.DownloadProgress
import com.localai.sdk.GenerationOptions
import com.localai.sdk.ImageInput
import com.localai.sdk.LocalAiRequest
import com.localai.sdk.LocalAiSdk
import com.localai.sdk.ModelAvailability
import com.localai.sdk.ResponseFormat
import com.localai.sdk.SdkConfig
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch

/**
 * Native bridge wrapping `com.localai.sdk.LocalAiSdk` (on-device Gemini Nano via AICore)
 * for Ledgr's optional Local AI parsing mode over MethodChannel `app.ledgr/local_ai`.
 *
 * Strictly on-device: zero cloud APIs, zero network fallback.
 */
class LocalAiBridge(context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mainHandler = Handler(Looper.getMainLooper())

    private val sdk: LocalAiSdk = LocalAiSdk(
        context = appContext,
        config = SdkConfig(
            defaultResponseFormat = ResponseFormat.JsonObject(),
            defaultGenerationOptions = GenerationOptions(
                temperature = 0.0f,
                candidateCount = 1,
                enableThinking = false,
            ),
            maxImageDimensionPx = 896,
            autoDownload = false,
            autoWarmup = true,
            failIfBusy = true,
            fallbackSystemPromptIntoUserTurn = true,
        ),
    )

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "warmup" -> scope.launch {
                try {
                    val res = sdk.warmup()
                    result.success(res.isSuccess)
                } catch (_: Exception) {
                    result.success(false)
                }
            }

            "checkStatus" -> scope.launch {
                try {
                    val status = sdk.checkStatus()
                    result.success(availabilityToMap(status))
                } catch (e: Exception) {
                    result.success(
                        mapOf(
                            "type" to "error",
                            "message" to (e.message ?: "Failed to check Gemini Nano availability."),
                        ),
                    )
                }
            }

            "ensureModelReady" -> scope.launch {
                try {
                    val autoDownload = call.argument<Boolean>("autoDownload") ?: true
                    val warmup = call.argument<Boolean>("warmupAfterReady") ?: true
                    val status = sdk.ensureModelReady(
                        autoDownload = autoDownload,
                        warmupAfterReady = warmup,
                    )
                    result.success(availabilityToMap(status))
                } catch (e: Exception) {
                    result.success(
                        mapOf(
                            "type" to "error",
                            "message" to (e.message ?: "Could not prepare Gemini Nano."),
                        ),
                    )
                }
            }

            "downloadModel" -> scope.launch {
                var lastMsg = "Downloading model..."
                try {
                    var failedMsg: String? = null
                    sdk.downloadModel().collect { evt ->
                        when (evt) {
                            is DownloadProgress.Started -> lastMsg = "Download started"
                            is DownloadProgress.Progress -> {
                                val pct = evt.progressFraction?.let { (it * 100f).toInt() } ?: -1
                                lastMsg = if (pct >= 0) "Downloading ($pct%)" else "Downloading..."
                            }
                            is DownloadProgress.Completed -> lastMsg = "Ready"
                            is DownloadProgress.Failed -> failedMsg = evt.error.message
                        }
                    }
                    val finalStatus = sdk.checkStatus()
                    val map = availabilityToMap(finalStatus).toMutableMap()
                    if (failedMsg != null) {
                        map["downloadError"] = failedMsg
                    }
                    map["lastMessage"] = lastMsg
                    result.success(map)
                } catch (e: Exception) {
                    result.success(
                        mapOf(
                            "type" to "error",
                            "message" to (e.message ?: "Model download failed."),
                        ),
                    )
                }
            }

            "generate" -> scope.launch {
                val userPrompt = call.argument<String>("userPrompt") ?: ""
                val systemPrompt = call.argument<String>("systemPrompt")
                val schemaHint = call.argument<String>("schemaHint")?.takeIf { it.isNotBlank() }
                val imagePath = call.argument<String>("imagePath")
                val temperature = (call.argument<Double>("temperature") ?: 0.0).toFloat()
                val maxOutputTokens = call.argument<Int>("maxOutputTokens")

                val images = if (!imagePath.isNullOrBlank()) {
                    listOf(ImageInput.FilePathInput(imagePath, label = "receipt"))
                } else {
                    emptyList()
                }

                val request = LocalAiRequest(
                    userPrompt = userPrompt,
                    systemPrompt = systemPrompt,
                    images = images,
                    responseFormat = ResponseFormat.JsonObject(schemaHint = schemaHint),
                    generationOptions = GenerationOptions(
                        temperature = temperature,
                        candidateCount = 1,
                        enableThinking = false,
                        maxOutputTokens = maxOutputTokens,
                    ),
                )

                val res = sdk.generate(request)
                res.onSuccess { r ->
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "ok" to true,
                                "text" to r.text,
                                "rawText" to r.rawText,
                                "isFormatValid" to r.isFormatValid,
                                "formatWarning" to r.formatWarning,
                                "finishReason" to r.finishReason.name,
                                "inputTokens" to r.inputTokens,
                                "outputTokens" to r.outputTokens,
                                "totalTokens" to r.totalTokens,
                                "latencyMs" to r.latencyMs,
                                "modelName" to r.modelName,
                            ),
                        )
                    }
                }.onFailure { err ->
                    val aiErr = (err as? com.localai.sdk.LocalAiException)?.error
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "ok" to false,
                                "errorCode" to (aiErr?.code?.name ?: "UNKNOWN"),
                                "errorMessage" to (aiErr?.message ?: err.message ?: "Local AI inference failed."),
                            ),
                        )
                    }
                }
            }

            "cancelActiveRequests" -> {
                sdk.cancelActiveRequests()
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun availabilityToMap(status: ModelAvailability): Map<String, Any?> = when (status) {
        is ModelAvailability.Unknown -> mapOf("type" to "unknown")
        is ModelAvailability.Checking -> mapOf("type" to "checking")
        is ModelAvailability.Ready -> mapOf(
            "type" to "ready",
            "modelName" to status.capabilities.modelName,
            "tokenLimit" to status.capabilities.tokenLimit,
            "supportsSystemPrompt" to status.capabilities.supportsSystemPrompt,
            "supportsStructuredOutput" to status.capabilities.supportsStructuredOutput,
            "supportsImageInput" to true,
            "isWarmingUp" to status.isWarmingUp,
        )
        is ModelAvailability.Downloadable -> mapOf(
            "type" to "downloadable",
            "reason" to "Gemini Nano is supported and ready to download via AICore.",
        )
        is ModelAvailability.Downloading -> mapOf(
            "type" to "downloading",
            "reason" to "Gemini Nano is downloading via Android AICore...",
        )
        is ModelAvailability.Unavailable -> mapOf(
            "type" to "unavailable",
            "reason" to status.reason,
            "guidance" to status.guidance,
        )
        is ModelAvailability.Error -> mapOf(
            "type" to "error",
            "code" to status.error.code.name,
            "message" to status.error.message,
        )
    }

    fun close() {
        try {
            sdk.close()
        } catch (_: Exception) {
        }
        scope.cancel()
    }
}
