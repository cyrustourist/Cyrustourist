package cyrustourist.ir.app

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

/**
 * کلاس آنلاین: ذخیرهٔ فیلم کلاس در گالری گوشی معلم (Movies/Cyrustourist).
 * کانال مستقل «cyrus/liveclass»؛ به هیچ بخش دیگری دست نمی‌زند.
 *  - align: ضبط خام WebRTC را بدون فشرده‌سازی دوباره بسته‌بندی می‌کند تا صدا و تصویر از یک لحظه شروع شوند
 *    (رفع «عکس ثابت در ابتدای فیلم»)
 *  - saveVideo: فایل را در گالری ذخیره می‌کند
 */
class LiveClassSave(private val ctx: Context) {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cyrus/liveclass").setMethodCallHandler { call, result ->
            val main = Handler(Looper.getMainLooper())
            when (call.method) {
                "saveVideo" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: ("class_" + System.currentTimeMillis() + ".mp4")
                    if (path == null || !File(path).exists()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val ok = try { saveVideo(File(path), name) } catch (_: Throwable) { false }
                        main.post { result.success(ok) }
                    }.start()
                }
                "align" -> {
                    val input = call.argument<String>("input")
                    val output = call.argument<String>("output")
                    if (input == null || output == null || !File(input).exists()) {
                        result.success(mapOf("ok" to false, "err" to "args"))
                        return@setMethodCallHandler
                    }
                    Thread {
                        val r: Map<String, Any?> = try {
                            align(File(input), File(output))
                        } catch (e: Throwable) {
                            mapOf("ok" to false, "err" to (e.message ?: e.javaClass.simpleName))
                        }
                        main.post { result.success(r) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    /** صدا و تصویر را از لحظهٔ اولین فریم تصویر هم‌شروع می‌کند (بدون انکود دوباره). */
    private fun align(src: File, dst: File): Map<String, Any?> {
        val ex = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            ex.setDataSource(src.absolutePath)
            var vIdx = -1
            var aIdx = -1
            for (i in 0 until ex.trackCount) {
                val mime = ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/") && vIdx < 0) vIdx = i
                else if (mime.startsWith("audio/") && aIdx < 0) aIdx = i
            }
            if (vIdx < 0) return mapOf("ok" to false, "err" to "no_video")

            fun firstTime(idx: Int): Long {
                ex.selectTrack(idx)
                ex.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                val t = ex.sampleTime
                ex.unselectTrack(idx)
                return t
            }
            val v0 = firstTime(vIdx)
            val a0 = if (aIdx >= 0) firstTime(aIdx) else -1L
            if (v0 < 0) return mapOf("ok" to false, "err" to "empty_video")

            val vf = ex.getTrackFormat(vIdx)
            val af = if (aIdx >= 0) ex.getTrackFormat(aIdx) else null
            if (dst.exists()) dst.delete()
            val mx = MediaMuxer(dst.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mx
            if (vf.containsKey(MediaFormat.KEY_ROTATION)) {
                try { mx.setOrientationHint(vf.getInteger(MediaFormat.KEY_ROTATION)) } catch (_: Throwable) {}
            }
            val vOut = mx.addTrack(vf)
            val aOut = if (af != null) mx.addTrack(af) else -1
            mx.start()

            ex.selectTrack(vIdx)
            if (aIdx >= 0) ex.selectTrack(aIdx)
            ex.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            var cap = 2 shl 20
            for (f in listOf(vf, af)) {
                if (f != null && f.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) cap = maxOf(cap, f.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
            }
            val buf = ByteBuffer.allocate(cap)
            val info = MediaCodec.BufferInfo()
            var lastV = -1L
            var lastA = -1L
            var vCount = 0
            var aCount = 0
            while (true) {
                val track = ex.sampleTrackIndex
                if (track < 0) break
                val t = ex.sampleTime
                buf.clear()
                val size = ex.readSampleData(buf, 0)
                if (size < 0) break
                val keep = (track == vIdx) || (track == aIdx && t >= v0)
                if (keep) {
                    var pts = t - v0
                    if (track == vIdx) { if (pts <= lastV) pts = lastV + 1; lastV = pts } else { if (pts <= lastA) pts = lastA + 1; lastA = pts }
                    info.set(0, size, pts, if ((ex.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) MediaCodec.BUFFER_FLAG_SYNC_FRAME else 0)
                    mx.writeSampleData(if (track == vIdx) vOut else aOut, buf, info)
                    if (track == vIdx) vCount++ else aCount++
                }
                ex.advance()
            }
            mx.stop()
            mx.release()
            muxer = null
            return mapOf("ok" to (vCount > 0), "v0" to v0, "a0" to a0, "video" to vCount, "audio" to aCount, "size" to dst.length())
        } finally {
            try { muxer?.release() } catch (_: Throwable) {}
            try { ex.release() } catch (_: Throwable) {}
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
