package app.ledgr.ledgr

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import java.io.FileOutputStream

/**
 * On-device, 100% offline OCR helper for shared payment screenshots & receipts.
 * Copies the incoming content:// URI into Ledgr's private `receipts/` folder so it
 * can be auto-attached to the transaction, then runs Google ML Kit Latin Text Recognition.
 */
object ReceiptOcrHelper {

    fun copySharedImage(context: Context, uri: Uri): String? {
        return try {
            val dir = File(context.filesDir, "receipts")
            if (!dir.exists()) dir.mkdirs()
            val mime = context.contentResolver.getType(uri) ?: "image/jpeg"
            val ext = when {
                mime.contains("png", ignoreCase = true) -> "png"
                mime.contains("webp", ignoreCase = true) -> "webp"
                else -> "jpg"
            }
            val outFile = File(dir, "ocr_${System.currentTimeMillis()}.$ext")
            context.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            if (outFile.length() == 0L) {
                outFile.delete()
                null
            } else {
                outFile.absolutePath
            }
        } catch (_: Exception) {
            null
        }
    }

    fun recognizeText(
        context: Context,
        imagePath: String,
        onSuccess: (List<Map<String, Any>>) -> Unit,
        onError: (String) -> Unit,
    ) {
        val file = File(imagePath)
        if (!file.exists()) {
            onError("Shared image file could not be read.")
            return
        }
        val image = try {
            InputImage.fromFilePath(context, Uri.fromFile(file))
        } catch (e: Exception) {
            onError("Could not decode image: ${e.message}")
            return
        }

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(image)
            .addOnSuccessListener { visionText ->
                val blocks = mutableListOf<Map<String, Any>>()
                for (block in visionText.textBlocks) {
                    for (line in block.lines) {
                        val txt = line.text.trim()
                        if (txt.isEmpty()) continue
                        val box = line.boundingBox
                        blocks.add(
                            mapOf(
                                "text" to txt,
                                "height" to (box?.height()?.toDouble() ?: 0.0),
                                "top" to (box?.top?.toDouble() ?: 0.0),
                                "left" to (box?.left?.toDouble() ?: 0.0),
                            ),
                        )
                    }
                }
                recognizer.close()
                onSuccess(blocks)
            }
            .addOnFailureListener { e ->
                recognizer.close()
                onError(e.message ?: "Offline text recognition failed.")
            }
    }
}
