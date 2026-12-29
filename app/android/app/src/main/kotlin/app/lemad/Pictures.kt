package app.lemad

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.FileProvider
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.multi.qrcode.QRCodeMultiReader
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

/** Reads the text and the QR codes of a picture, on the phone. The picture is not kept. */
object Pictures {
    private const val MOST = 40L * 1024 * 1024

    private fun file(context: Context) = File(File(context.cacheDir, "picture").apply { mkdirs() }, "one.jpg")

    /** Copies a picture that another app has, as that may only be read for a moment. */
    fun keep(context: Context, from: Uri) {
        val to = file(context)
        try {
            (context.contentResolver.openInputStream(from) ?: throw IOException("no picture")).use { i ->
                to.outputStream().use { o ->
                    val part = ByteArray(65536)
                    var all = 0L
                    while (true) {
                        val n = i.read(part)
                        if (n < 0) break
                        all += n
                        if (all > MOST) throw IOException("too large")
                        o.write(part, 0, n)
                    }
                }
            }
        } catch (e: Exception) {
            to.delete()
            throw e
        }
    }

    fun choose(): Intent = if (Build.VERSION.SDK_INT >= 33) Intent(MediaStore.ACTION_PICK_IMAGES) else Intent(Intent.ACTION_GET_CONTENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE)

    /** The camera app takes the picture, so that Lemad needs no permission for the camera. */
    fun take(context: Context): Intent {
        file(context).delete()
        val to = FileProvider.getUriForFile(context, "${context.packageName}.files", file(context))
        return Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, to).apply {
            clipData = ClipData.newRawUri(null, to)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    /** Not to be called on the main thread. Null if there is no picture. */
    fun read(context: Context): Map<String, Any?>? {
        val f = file(context)
        if (f.length() == 0L) return null
        try {
            val codes = codes(f)
            val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            val text = try {
                Tasks.await(reader.process(InputImage.fromFilePath(context, Uri.fromFile(f))), 60, TimeUnit.SECONDS)
            } finally {
                reader.close()
            }
            // From top to bottom, as it is read out block by block otherwise.
            val lines = text.textBlocks.flatMap { it.lines }.sortedBy { it.boundingBox?.top ?: 0 }
            return mapOf("text" to lines.joinToString("\n") { it.text }, "codes" to codes)
        } finally {
            f.delete()
        }
    }

    private fun codes(f: File): List<String> = try {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(f.path, size)
        var by = 1
        while (maxOf(size.outWidth, size.outHeight) / by > 2000) by *= 2
        val b = BitmapFactory.decodeFile(f.path, BitmapFactory.Options().apply { inSampleSize = by; inPreferredConfig = Bitmap.Config.ARGB_8888 })
        if (b == null) emptyList() else {
            val dots = IntArray(b.width * b.height)
            b.getPixels(dots, 0, b.width, 0, 0, b.width, b.height)
            val image = BinaryBitmap(HybridBinarizer(RGBLuminanceSource(b.width, b.height, dots)))
            b.recycle()
            val hints = mapOf(DecodeHintType.TRY_HARDER to true, DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE))
            QRCodeMultiReader().decodeMultiple(image, hints).mapNotNull { it.text }
        }
    } catch (_: Exception) {
        // There is none, which is how most pictures are.
        emptyList()
    }
}
