package com.localai.sdk

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayInputStream
import java.io.File
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Decodes, EXIF-rotates, and downscales [ImageInput] values to software `ARGB_8888` bitmaps
 * safe for ML Kit GenAI Prompt API's `ImagePart` and Binder IPC limits.
 */
object ImageProcessor {

    suspend fun resolve(
        context: Context,
        input: ImageInput,
        maxEdgePx: Int
    ): Bitmap = withContext(Dispatchers.IO) {
        when (input) {
            is ImageInput.BitmapInput -> normalizeBitmap(input.bitmap, maxEdgePx)
            is ImageInput.UriInput -> decodeUri(context, input.uri, maxEdgePx)
            is ImageInput.BytesInput -> decodeBytes(input.bytes, maxEdgePx)
            is ImageInput.FilePathInput -> decodeFile(input.path, maxEdgePx)
        }
    }

    internal fun computeScaledSize(width: Int, height: Int, maxEdge: Int): Pair<Int, Int> {
        if (width <= 0 || height <= 0) return 1 to 1
        val largest = max(width, height)
        if (largest <= maxEdge) return width to height
        val scale = maxEdge.toFloat() / largest.toFloat()
        return (width * scale).roundToInt().coerceAtLeast(1) to
            (height * scale).roundToInt().coerceAtLeast(1)
    }

    private fun normalizeBitmap(source: Bitmap, maxEdgePx: Int): Bitmap {
        val (targetW, targetH) = computeScaledSize(source.width, source.height, maxEdgePx)
        val scaled = if (targetW != source.width || targetH != source.height) {
            Bitmap.createScaledBitmap(source, targetW, targetH, true)
        } else {
            source
        }
        return scaled.ensureSoftwareArgb8888()
    }

    private fun decodeUri(context: Context, uri: Uri, maxEdgePx: Int): Bitmap {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val source = ImageDecoder.createSource(context.contentResolver, uri)
            decodeWithImageDecoder(source, maxEdgePx)
        } else {
            val resolver = context.contentResolver
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            val sampleSize = computeSampleSize(bounds.outWidth, bounds.outHeight, maxEdgePx)
            val opts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val bitmap = resolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, opts)
            } ?: throw IllegalArgumentException("Unable to decode image URI.")
            val rotation = readExifRotation {
                resolver.openInputStream(uri)?.use { ExifInterface(it) }
            }
            rotateAndScale(bitmap, rotation, maxEdgePx)
        }
    }

    private fun decodeFile(path: String, maxEdgePx: Int): Bitmap {
        val file = File(path)
        if (!file.exists()) throw IllegalArgumentException("Image file not found: $path")
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            decodeWithImageDecoder(ImageDecoder.createSource(file), maxEdgePx)
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            val sampleSize = computeSampleSize(bounds.outWidth, bounds.outHeight, maxEdgePx)
            val opts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val bitmap = BitmapFactory.decodeFile(path, opts)
                ?: throw IllegalArgumentException("Unable to decode image file.")
            val rotation = readExifRotation { ExifInterface(path) }
            rotateAndScale(bitmap, rotation, maxEdgePx)
        }
    }

    private fun decodeBytes(bytes: ByteArray, maxEdgePx: Int): Bitmap {
        if (bytes.isEmpty()) throw IllegalArgumentException("Image byte array is empty.")
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            decodeWithImageDecoder(ImageDecoder.createSource(bytes), maxEdgePx)
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            val sampleSize = computeSampleSize(bounds.outWidth, bounds.outHeight, maxEdgePx)
            val opts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
                ?: throw IllegalArgumentException("Unable to decode image bytes.")
            val rotation = readExifRotation {
                ByteArrayInputStream(bytes).use { ExifInterface(it) }
            }
            rotateAndScale(bitmap, rotation, maxEdgePx)
        }
    }

    private fun decodeWithImageDecoder(source: ImageDecoder.Source, maxEdgePx: Int): Bitmap {
        return ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            val (targetW, targetH) = computeScaledSize(info.size.width, info.size.height, maxEdgePx)
            if (targetW != info.size.width || targetH != info.size.height) {
                decoder.setTargetSize(targetW, targetH)
            }
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.isMutableRequired = false
        }.ensureSoftwareArgb8888()
    }

    private fun computeSampleSize(rawW: Int, rawH: Int, maxEdgePx: Int): Int {
        var sample = 1
        if (rawW <= 0 || rawH <= 0) return sample
        while (max(rawW / sample, rawH / sample) > maxEdgePx * 2) {
            sample *= 2
        }
        return sample
    }

    private fun rotateAndScale(decoded: Bitmap, rotationDegrees: Float, maxEdgePx: Int): Bitmap {
        val rotated = if (rotationDegrees != 0f) {
            val matrix = Matrix().apply { postRotate(rotationDegrees) }
            Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true).also {
                if (it != decoded) decoded.recycle()
            }
        } else {
            decoded
        }
        val (targetW, targetH) = computeScaledSize(rotated.width, rotated.height, maxEdgePx)
        return if (targetW != rotated.width || targetH != rotated.height) {
            Bitmap.createScaledBitmap(rotated, targetW, targetH, true).also {
                if (it != rotated) rotated.recycle()
            }
        } else {
            rotated
        }.ensureSoftwareArgb8888()
    }

    private fun readExifRotation(exifProvider: () -> ExifInterface?): Float {
        return runCatching {
            val exif = exifProvider() ?: return 0f
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        }.getOrDefault(0f)
    }

    private fun Bitmap.ensureSoftwareArgb8888(): Bitmap {
        if (config == Bitmap.Config.ARGB_8888) return this
        return copy(Bitmap.Config.ARGB_8888, false) ?: this
    }
}
