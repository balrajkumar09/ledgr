package com.localai.sdk

import com.google.mlkit.genai.common.GenAiException
import com.google.mlkit.genai.common.GenAiException.ErrorCode

enum class LocalAiErrorCode {
    MODEL_UNAVAILABLE,
    MODEL_NOT_READY,
    AICORE_INCOMPATIBLE,
    NEEDS_SYSTEM_UPDATE,
    FEATURE_NOT_FOUND,
    NOT_ENOUGH_STORAGE,
    QUOTA_EXCEEDED,
    BUSY,
    BACKGROUND_USE_BLOCKED,
    REQUEST_TOO_LARGE,
    REQUEST_TOO_SMALL,
    INVALID_INPUT_IMAGE,
    POLICY_BLOCKED,
    CANCELLED,
    NOT_SUPPORTED,
    EMPTY_INPUT,
    EMPTY_RESPONSE,
    CLOSED,
    UNKNOWN
}

data class LocalAiError(
    val code: LocalAiErrorCode,
    val message: String,
    val aiCoreErrorCode: Int = 0,
    val retryDelayMs: Long? = null
)

class LocalAiException(
    val error: LocalAiError,
    cause: Throwable? = null
) : Exception(error.message, cause)

enum class ErrorPhase {
    INIT,
    DOWNLOAD,
    GENERATION,
    IMAGE_DECODE
}

object ErrorTranslator {

    fun translate(throwable: Throwable, phase: ErrorPhase): LocalAiError {
        if (throwable is LocalAiException) {
            return throwable.error
        }

        if (throwable is GenAiException) {
            val retryDelayMs = runCatching { throwable.retryDelay?.toMillis() }.getOrNull()
            return fromGenAiCode(
                errorCode = throwable.errorCode,
                aiCoreErrorCode = throwable.aiCoreErrorCode,
                phase = phase,
                retryDelayMs = retryDelayMs
            )
        }

        val detail = throwable.message.orEmpty().lowercase()
        return when {
            phase == ErrorPhase.IMAGE_DECODE -> LocalAiError(
                code = LocalAiErrorCode.INVALID_INPUT_IMAGE,
                message = "One of the attached images couldn't be decoded. Try a different photo or smaller image."
            )
            "space" in detail || "storage" in detail -> LocalAiError(
                code = LocalAiErrorCode.NOT_ENOUGH_STORAGE,
                message = "Not enough free storage on your device for the local AI model."
            )
            "aicore" in detail || "bind" in detail -> LocalAiError(
                code = LocalAiErrorCode.AICORE_INCOMPATIBLE,
                message = "Could not connect to Android AICore. Update AICore and Google Play system updates, then try again."
            )
            "token" in detail || "too large" in detail || "too long" in detail -> LocalAiError(
                code = LocalAiErrorCode.REQUEST_TOO_LARGE,
                message = "The request is too large for the on-device model's context limit. Shorten the prompt or reduce attachments."
            )
            phase == ErrorPhase.INIT -> LocalAiError(
                code = LocalAiErrorCode.MODEL_NOT_READY,
                message = "Failed to initialize the on-device Gemini Nano model. Ensure Android AICore is up to date and retry."
            )
            phase == ErrorPhase.DOWNLOAD -> LocalAiError(
                code = LocalAiErrorCode.MODEL_UNAVAILABLE,
                message = "Could not download the local Gemini Nano model. Check connectivity, battery, and free storage, then retry."
            )
            else -> LocalAiError(
                code = LocalAiErrorCode.UNKNOWN,
                message = "Something went wrong while generating a local response. Please try again."
            )
        }
    }

    fun fromGenAiCode(
        errorCode: Int,
        aiCoreErrorCode: Int = 0,
        phase: ErrorPhase,
        retryDelayMs: Long? = null
    ): LocalAiError = when (errorCode) {
        ErrorCode.NOT_ENOUGH_DISK_SPACE -> LocalAiError(
            code = LocalAiErrorCode.NOT_ENOUGH_STORAGE,
            message = "Not enough storage space to download or run Gemini Nano. Free up space and try again.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.NEEDS_SYSTEM_UPDATE -> LocalAiError(
            code = LocalAiErrorCode.NEEDS_SYSTEM_UPDATE,
            message = "Your device needs a system update before it can run Gemini Nano. Check Software update and Google Play system update.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.AICORE_INCOMPATIBLE -> LocalAiError(
            code = LocalAiErrorCode.AICORE_INCOMPATIBLE,
            message = "Android AICore is missing or outdated. Update Android AICore from the Play Store and try again.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.FEATURE_NOT_FOUND -> LocalAiError(
            code = LocalAiErrorCode.FEATURE_NOT_FOUND,
            message = "Gemini Nano isn't configured on this device yet. Keep the phone online briefly so AICore can finish setup, or restart the device.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.NOT_AVAILABLE -> LocalAiError(
            code = LocalAiErrorCode.MODEL_UNAVAILABLE,
            message = if (phase == ErrorPhase.DOWNLOAD) {
                "The local Gemini Nano model is not available for download right now. Please try again later."
            } else {
                "Gemini Nano is not currently available on this device. Make sure Android AICore and Google Play system updates are installed."
            },
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.NOT_SUPPORTED -> LocalAiError(
            code = LocalAiErrorCode.NOT_SUPPORTED,
            message = "This on-device AI feature isn't supported on your current device software.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.PER_APP_BATTERY_USE_QUOTA_EXCEEDED -> LocalAiError(
            code = LocalAiErrorCode.QUOTA_EXCEEDED,
            message = "Daily on-device AI battery quota reached for this app. Please try again later.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.BUSY -> LocalAiError(
            code = LocalAiErrorCode.BUSY,
            message = "The on-device AI service is temporarily busy or rate-limited. Wait a moment and try again.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.BACKGROUND_USE_BLOCKED -> LocalAiError(
            code = LocalAiErrorCode.BACKGROUND_USE_BLOCKED,
            message = "On-device AI pauses in the background. Keep the app in the foreground while generating.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.REQUEST_TOO_LARGE -> LocalAiError(
            code = LocalAiErrorCode.REQUEST_TOO_LARGE,
            message = "This prompt or conversation is too large for the on-device context window. Shorten it or reduce attachments.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.REQUEST_TOO_SMALL -> LocalAiError(
            code = LocalAiErrorCode.REQUEST_TOO_SMALL,
            message = "Please provide a slightly longer prompt.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.INVALID_INPUT_IMAGE -> LocalAiError(
            code = LocalAiErrorCode.INVALID_INPUT_IMAGE,
            message = "One of the attached images couldn't be processed. Try a different photo or smaller image.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.REQUEST_PROCESSING_ERROR,
        ErrorCode.RESPONSE_GENERATION_ERROR,
        ErrorCode.RESPONSE_PROCESSING_ERROR -> LocalAiError(
            code = LocalAiErrorCode.POLICY_BLOCKED,
            message = "The local model couldn't complete this request due to built-in safety or input checks. Try rephrasing.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        ErrorCode.CANCELLED -> LocalAiError(
            code = LocalAiErrorCode.CANCELLED,
            message = "Generation was cancelled.",
            aiCoreErrorCode = aiCoreErrorCode,
            retryDelayMs = retryDelayMs
        )

        else -> when (aiCoreErrorCode) {
            601 -> LocalAiError(
                code = LocalAiErrorCode.AICORE_INCOMPATIBLE,
                message = "Couldn't bind to Android AICore. Update the AICore app, then reopen or reinstall the app.",
                aiCoreErrorCode = aiCoreErrorCode,
                retryDelayMs = retryDelayMs
            )

            606 -> LocalAiError(
                code = LocalAiErrorCode.FEATURE_NOT_FOUND,
                message = "AICore hasn't finished downloading its model configuration yet. Stay connected briefly, restart if needed, and retry.",
                aiCoreErrorCode = aiCoreErrorCode,
                retryDelayMs = retryDelayMs
            )

            else -> LocalAiError(
                code = LocalAiErrorCode.UNKNOWN,
                message = when (phase) {
                    ErrorPhase.INIT -> "Couldn't initialize Gemini Nano through Android AICore. Try again shortly."
                    ErrorPhase.DOWNLOAD -> "Downloading Gemini Nano failed. Check connection, battery, and storage, then retry."
                    ErrorPhase.IMAGE_DECODE -> "Couldn't decode the attached image."
                    ErrorPhase.GENERATION -> "The local model encountered an error while generating a response."
                },
                aiCoreErrorCode = aiCoreErrorCode,
                retryDelayMs = retryDelayMs
            )
        }
    }
}
