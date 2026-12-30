package com.localai.sdk

import android.graphics.Bitmap

internal data class ResolvedTurn(
    val role: MessageRole,
    val text: String,
    val bitmaps: List<Bitmap> = emptyList()
)

internal object ConversationManager {

    private const val ESTIMATED_TOKENS_PER_IMAGE = 260

    fun buildTurns(
        history: List<ConversationMessage>,
        userPrompt: String,
        textAttachments: List<TextAttachment>,
        currentBitmaps: List<Bitmap>,
        historyBitmapResolver: (ImageInput) -> Bitmap?,
        fallbackSystemPrompt: String? = null
    ): List<ResolvedTurn> {
        val alternating = mutableListOf<ResolvedTurn>()

        for (msg in history) {
            val trimmed = msg.text.trim()
            val resolvedBitmaps = msg.images.mapNotNull(historyBitmapResolver)
            if (trimmed.isEmpty() && resolvedBitmaps.isEmpty()) continue

            val turn = ResolvedTurn(
                role = msg.role,
                text = trimmed,
                bitmaps = resolvedBitmaps
            )
            if (alternating.isEmpty()) {
                if (msg.role == MessageRole.USER) alternating.add(turn)
            } else if (alternating.last().role != msg.role) {
                alternating.add(turn)
            } else if (msg.role == MessageRole.USER) {
                alternating[alternating.lastIndex] = turn
            }
        }

        if (alternating.lastOrNull()?.role == MessageRole.USER) {
            alternating.removeAt(alternating.lastIndex)
        }

        val currentText = buildString {
            if (!fallbackSystemPrompt.isNullOrBlank()) {
                append("[System instructions]\n")
                append(fallbackSystemPrompt.trim())
                append("\n\n")
            }
            textAttachments.forEach { file ->
                append("[Attached file: ")
                append(file.name)
                if (file.truncated) append(" (truncated)")
                append("]\n")
                append(file.content.trim())
                append("\n\n")
            }
            if (userPrompt.isNotBlank()) {
                append(userPrompt.trim())
            }
        }.trim()

        alternating.add(
            ResolvedTurn(
                role = MessageRole.USER,
                text = currentText,
                bitmaps = currentBitmaps
            )
        )
        return alternating
    }

    /**
     * Bounds images retained across earlier history turns while keeping all images
     * attached to the latest user prompt.
     */
    fun limitHistoryImages(
        turns: List<ResolvedTurn>,
        maxHistoryImages: Int
    ): Pair<List<ResolvedTurn>, Int> {
        if (turns.size <= 1) return turns to 0
        var remaining = maxHistoryImages
        var strippedCount = 0
        val mutable = turns.toMutableList()

        for (index in (turns.lastIndex - 1) downTo 0) {
            val turn = mutable[index]
            if (turn.bitmaps.isEmpty()) continue
            when {
                remaining <= 0 -> {
                    strippedCount += turn.bitmaps.size
                    mutable[index] = turn.copy(
                        text = appendImagePlaceholder(turn.text, turn.bitmaps.size),
                        bitmaps = emptyList()
                    )
                }
                turn.bitmaps.size > remaining -> {
                    val drop = turn.bitmaps.size - remaining
                    strippedCount += drop
                    mutable[index] = turn.copy(
                        text = appendImagePlaceholder(turn.text, drop),
                        bitmaps = turn.bitmaps.takeLast(remaining)
                    )
                    remaining = 0
                }
                else -> remaining -= turn.bitmaps.size
            }
        }
        return mutable to strippedCount
    }

    fun dropOldestPair(turns: List<ResolvedTurn>): Pair<List<ResolvedTurn>, Int>? {
        if (turns.size <= 1) return null
        val dropCount = if (
            turns.size >= 3 &&
            turns[0].role == MessageRole.USER &&
            turns[1].role == MessageRole.MODEL
        ) {
            2
        } else {
            1
        }
        val remaining = turns.drop(dropCount).dropWhile { it.role != MessageRole.USER }
        if (remaining.isEmpty()) return null
        return remaining to (turns.size - remaining.size)
    }

    fun estimateTokens(turns: List<ResolvedTurn>, systemPrompt: String?): Int {
        val textChars = turns.sumOf { it.text.length + 12 } + (systemPrompt?.length ?: 0)
        val imageTokens = turns.sumOf { it.bitmaps.size * ESTIMATED_TOKENS_PER_IMAGE }
        return (textChars / 3.5).toInt() + imageTokens + 16
    }

    fun computeInputBudget(tokenLimit: Int, config: SdkConfig): Int {
        val reserve = (tokenLimit * config.safeOutputTokenReserveRatio)
            .toInt()
            .coerceIn(config.minOutputTokenReserve, config.maxOutputTokenReserve)
        return (tokenLimit - reserve).coerceAtLeast(256)
    }

    private fun appendImagePlaceholder(text: String, droppedCount: Int): String {
        val note = if (droppedCount == 1) "[Earlier attached image]" else "[$droppedCount earlier attached images]"
        return if (text.isBlank()) note else "$note\n$text"
    }
}
