package cyrustourist.ir.app

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * کلاس آنلاین: ذخیرهٔ فیلم فشردهٔ کلاس در گالری گوشی معلم (Movies/Cyrustourist).
 * کانال مستقل «cyrus/liveclass»؛ به هیچ بخش دیگری دست نمی‌زند.
 */
class LiveClassSave(private val ctx: Context) {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cyrus/liveclass").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveVideo" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: ("class_" + System.currentTimeMillis() + ".mp4")
                    if (path == null || !File(path).exists()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val ok = try { saveVideo(File(path), name) } catch (_: Throwable) { false }
                        main.post { result.success(ok) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun saveVideo(src: File, name: String): Boolean {
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/Cyrustourist")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val resolver = ctx.contentResolver
            val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) ?: return false
            resolver.openOutputStream(uri)?.use { out -> src.inputStream().use { it.copyTo(out) } } ?: return false
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return true
        }
        @Suppress("DEPRECATION")
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "Cyrustourist")
        if (!dir.exists() && !dir.mkdirs()) return false
        val f = File(dir, name)
        src.inputStream().use { i -> f.outputStream().use { o -> i.copyTo(o) } }
        MediaScannerConnection.scanFile(ctx, arrayOf(f.absolutePath), arrayOf("video/mp4"), null)
        return true
    }
}
