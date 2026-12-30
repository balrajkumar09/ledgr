package com.localai.sdk

import org.json.JSONArray
import org.json.JSONObject

data class FormatResult(
    val formattedText: String,
    val isValid: Boolean,
    val warning: String? = null
)

/**
 * Builds effective system/format instructions for each [ResponseFormat] and
 * cleans + validates model output returned to the caller.
 */
object ResponseFormatter {

    fun buildSystemInstruction(
        baseSystemPrompt: String?,
        responseFormat: ResponseFormat
    ): String? {
        val parts = mutableListOf<String>()
        if (!baseSystemPrompt.isNullOrBlank()) {
            parts.add(baseSystemPrompt.trim())
        }
        formatInstruction(responseFormat)?.let { parts.add(it) }
        return parts.takeIf { it.isNotEmpty() }?.joinToString("\n\n")
    }

    fun formatInstruction(format: ResponseFormat): String? = when (format) {
        ResponseFormat.PlainText ->
            "Respond in plain text only without Markdown syntax, headings, bold markers, or code fences."

        ResponseFormat.Markdown ->
            "Format the response clearly using Markdown when helpful."

        is ResponseFormat.JsonObject -> buildString {
            append("Respond with strictly valid JSON only. Do not include commentary or Markdown code fences.")
            if (!format.schemaHint.isNullOrBlank()) {
                append("\nExpected JSON structure:\n")
                append(format.schemaHint.trim())
            }
        }

        is ResponseFormat.JsonSchema ->
            "Respond with strictly valid JSON matching this JSON Schema only. Do not include commentary or Markdown code fences:\n" +
                format.schemaJson.trim()

        is ResponseFormat.BulletList -> buildString {
            append("Respond strictly as a concise bulleted list using '- ' for each item.")
            if (format.maxItems != null && format.maxItems > 0) {
                append(" Return at most ${format.maxItems} items.")
            }
        }

        is ResponseFormat.KeyValue -> {
            val keys = format.keys.map { it.trim() }.filter { it.isNotEmpty() }
            if (keys.isEmpty()) {
                "Respond using one 'key: value' pair per line."
            } else {
                "Respond using strictly one 'key: value' pair per line for these keys:\n" +
                    keys.joinToString("\n") { "$it: <value>" }
            }
        }

        is ResponseFormat.Custom -> format.instruction.trim().takeIf { it.isNotEmpty() }
    }

    fun formatOutput(rawText: String, format: ResponseFormat): FormatResult {
        val trimmed = rawText.trim()
        return when (format) {
            ResponseFormat.PlainText -> FormatResult(
                formattedText = stripSimpleMarkdown(trimmed),
                isValid = true
            )

            ResponseFormat.Markdown -> FormatResult(
                formattedText = trimmed,
                isValid = true
            )

            is ResponseFormat.JsonObject -> {
                val extracted = extractJsonPayload(trimmed)
                val valid = isValidJson(extracted)
                FormatResult(
                    formattedText = extracted,
                    isValid = valid,
                    warning = if (valid) null else "Model output was not strictly valid JSON."
                )
            }

            is ResponseFormat.JsonSchema -> {
                val extracted = extractJsonPayload(trimmed)
                val warning = validateAgainstSchema(extracted, format.schemaJson)
                FormatResult(
                    formattedText = extracted,
                    isValid = warning == null,
                    warning = warning
                )
            }

            is ResponseFormat.BulletList -> {
                val bullets = trimmed.lines()
                    .map { it.trim() }
                    .filter { it.isNotEmpty() }
                    .map { line ->
                        when {
                            line.startsWith("- ") || line.startsWith("* ") || line.startsWith("• ") ->
                                "- " + line.drop(2).trim()
                            line.matches(Regex("^\\d+\\.\\s+.*")) ->
                                "- " + line.replaceFirst(Regex("^\\d+\\.\\s+"), "")
                            else -> "- $line"
                        }
                    }
                val limited = if (format.maxItems != null && format.maxItems > 0) {
                    bullets.take(format.maxItems)
                } else {
                    bullets
                }
                FormatResult(
                    formattedText = limited.joinToString("\n"),
                    isValid = limited.isNotEmpty(),
                    warning = if (limited.isEmpty()) "No list items were generated." else null
                )
            }

            is ResponseFormat.KeyValue -> {
                val expectedKeys = format.keys.map { it.trim() }.filter { it.isNotEmpty() }
                val lines = trimmed.lines().map { it.trim() }.filter { it.isNotEmpty() }
                val presentKeys = lines
                    .mapNotNull { line -> line.substringBefore(':', "").trim().takeIf { it.isNotEmpty() } }
                    .map { it.lowercase() }
                    .toSet()
                val missing = expectedKeys.filter { it.lowercase() !in presentKeys }
                FormatResult(
                    formattedText = lines.joinToString("\n"),
                    isValid = missing.isEmpty(),
                    warning = if (missing.isEmpty()) {
                        null
                    } else {
                        "Missing expected key(s): ${missing.joinToString(", ")}"
                    }
                )
            }

            is ResponseFormat.Custom -> FormatResult(
                formattedText = trimmed,
                isValid = true
            )
        }
    }

    internal fun extractJsonPayload(text: String): String {
        val fencedRegex = Regex("```(?:json|JSON)?\\s*([\\s\\S]*?)\\s*```")
        val fenced = fencedRegex.find(text)?.groupValues?.getOrNull(1)?.trim()
        val candidate = if (!fenced.isNullOrEmpty()) fenced else text.trim()

        val firstObj = candidate.indexOf('{')
        val firstArr = candidate.indexOf('[')
        val start = when {
            firstObj == -1 -> firstArr
            firstArr == -1 -> firstObj
            else -> minOf(firstObj, firstArr)
        }
        if (start == -1) return candidate

        val openChar = candidate[start]
        val closeChar = if (openChar == '{') '}' else ']'
        var depth = 0
        var inString = false
        var escaped = false

        for (i in start until candidate.length) {
            val ch = candidate[i]
            if (escaped) {
                escaped = false
                continue
            }
            if (ch == '\\' && inString) {
                escaped = true
                continue
            }
            if (ch == '"') {
                inString = !inString
                continue
            }
            if (!inString) {
                if (ch == openChar) depth++
                else if (ch == closeChar) {
                    depth--
                    if (depth == 0) {
                        return candidate.substring(start, i + 1).trim()
                    }
                }
            }
        }
        return candidate.substring(start).trim()
    }

    private fun isValidJson(text: String): Boolean {
        val trimmed = text.trim()
        return runCatching {
            when {
                trimmed.startsWith("{") -> {
                    JSONObject(trimmed)
                    true
                }
                trimmed.startsWith("[") -> {
                    JSONArray(trimmed)
                    true
                }
                else -> false
            }
        }.getOrDefault(false)
    }

    private fun validateAgainstSchema(output: String, schemaJson: String): String? {
        val trimmed = output.trim()
        val schema = runCatching { JSONObject(schemaJson) }.getOrNull()
            ?: return if (isValidJson(trimmed)) null else "Model output was not valid JSON (and schema JSON could not be parsed)."

        val expectedType = schema.optString("type", "")
        if (expectedType == "array") {
            return runCatching { JSONArray(trimmed) }.fold(
                onSuccess = { null },
                onFailure = { "Expected a JSON array matching the schema." }
            )
        }

        val obj = runCatching { JSONObject(trimmed) }.getOrNull()
            ?: return "Expected a JSON object matching the schema."

        val required = schema.optJSONArray("required")
        if (required != null) {
            val missing = mutableListOf<String>()
            for (i in 0 until required.length()) {
                val key = required.optString(i)
                if (key.isNotEmpty() && !obj.has(key)) {
                    missing.add(key)
                }
            }
            if (missing.isNotEmpty()) {
                return "JSON is missing required field(s): ${missing.joinToString(", ")}"
            }
        }

        val properties = schema.optJSONObject("properties")
        if (properties != null) {
            val keys = properties.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                if (!obj.has(key) || obj.isNull(key)) continue
                val propSchema = properties.optJSONObject(key) ?: continue
                val propType = propSchema.optString("type", "")
                val value = obj.get(key)
                val matches = when (propType) {
                    "string" -> value is String
                    "boolean" -> value is Boolean
                    "integer" -> value is Int || value is Long
                    "number" -> value is Number
                    "object" -> value is JSONObject
                    "array" -> value is JSONArray
                    else -> true
                }
                if (!matches) {
                    return "Field '$key' did not match expected JSON type '$propType'."
                }
            }
        }

        return null
    }

    private fun stripSimpleMarkdown(text: String): String {
        return text
            .replace(Regex("```[A-Za-z0-9_+#.-]*\\n?"), "")
            .replace("```", "")
            .replace(Regex("(?m)^#{1,6}\\s+"), "")
            .replace(Regex("\\*\\*(.*?)\\*\\*"), "$1")
            .replace(Regex("__(.*?)__"), "$1")
            .replace(Regex("`([^`]+)`"), "$1")
            .trim()
    }
}
