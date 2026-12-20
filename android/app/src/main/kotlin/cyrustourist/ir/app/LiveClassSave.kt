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
import android.os.ParcelFileDescriptor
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
 *  - saveDirect: ضبط خام را بدون هیچ فشرده‌سازی و بدون انکود دوباره، با همترازی دقیق صدا و تصویر،
 *    مستقیم در گالری می‌نویسد (یک مرحله، داخل خود اندروید)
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
                "saveDirect" -> {
                    val input = call.argument<String>("input")
                    val name = call.argument<String>("name") ?: ("class_" + System.currentTimeMillis() + ".mp4")
                    val shiftMs = (call.argument<Number>("audioShiftMs") ?: 0).toLong()
                    if (input == null || !File(input).exists()) {
                        result.success(mapOf("ok" to false, "err" to "args"))
                        return@setMethodCallHandler
                    }
                    Thread {
                        val r: Map<String, Any?> = try {
                            saveDirect(File(input), name, shiftMs)
                        } catch (e: Throwable) {
                            mapOf("ok" to false, "err" to (e.message ?: e.javaClass.simpleName))
                        }
                        main.post { result.success(r) }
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

    /**
     * ضبط خام را مستقیم در Movies/Cyrustourist می‌نویسد؛ بدون فشرده‌سازی، با همان کیفیتی که کلاس گرفته شده.
     * همترازی: زمان صفر = اولین فریم تصویر؛ صدای قبل از آن حذف می‌شود و صدای بعد از پایان تصویر بریده می‌شود
     * تا صدا نه جلوتر از تصویر باشد نه عقب‌تر.
     */
    private fun saveDirect(src: File, name: String, shiftMs: Long = 0L): Map<String, Any?> {
        if (Build.VERSION.SDK_INT >= 29) {
            val resolver = ctx.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/Cyrustourist")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                ?: return mapOf("ok" to false, "err" to "gallery_insert")
            var pfd: ParcelFileDescriptor? = null
            try {
                pfd = resolver.openFileDescriptor(uri, "rw") ?: throw IllegalStateException("gallery_fd")
                val mx = MediaMuxer(pfd.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                val st = remuxSynced(src, mx, shiftMs).toMutableMap()
                val size = try { pfd.statSize } catch (_: Throwable) { 0L }
                pfd.close()
                pfd = null
                values.clear()
                values.put(MediaStore.Video.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                st["size"] = size
                return st
            } catch (t: Throwable) {
                try { pfd?.close() } catch (_: Throwable) {}
                pfd = null
                try { resolver.delete(uri, null, null) } catch (_: Throwable) {}
                throw t
            }
        }
        @Suppress("DEPRECATION")
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "Cyrustourist")
        if (!dir.exists() && !dir.mkdirs()) return mapOf("ok" to false, "err" to "gallery_dir")
        val f = File(dir, name)
        try {
            val mx = MediaMuxer(f.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val st = remuxSynced(src, mx, shiftMs).toMutableMap()
            st["size"] = f.length()
            MediaScannerConnection.scanFile(ctx, arrayOf(f.absolutePath), arrayOf("video/mp4"), null)
            return st
        } catch (t: Throwable) {
            try { f.delete() } catch (_: Throwable) {}
            throw t
        }
    }

    /** بسته‌بندی دوبارهٔ بدون انکود با همترازی صدا و تصویر؛ muxer را خودش می‌بندد. */
    private fun remuxSynced(src: File, mx: MediaMuxer, shiftMs: Long = 0L): Map<String, Any?> {
        // shiftMs > 0: صدا زودتر پخش شود (وقتی صدا دیرتر از تصویر شنیده می‌شود)؛ shiftMs < 0: صدا دیرتر
        val shiftUs = shiftMs * 1000L
        val ex = MediaExtractor()
        var started = false
        try {
            ex.setDataSource(src.absolutePath)
            var vIdx = -1
            var aIdx = -1
            for (i in 0 until ex.trackCount) {
                val mime = ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/") && vIdx < 0) vIdx = i
                else if (mime.startsWith("audio/") && aIdx < 0) aIdx = i
            }
            if (vIdx < 0) throw IllegalStateException("no_video")

            // مرحلهٔ ۱: اولین و آخرین زمان هر مسیر
            fun span(idx: Int): LongArray {
                ex.selectTrack(idx)
                ex.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                var first = -1L
                var last = -1L
                while (true) {
                    val t = ex.sampleTime
                    if (t < 0) break
                    if (first < 0) first = t
                    last = t
                    if (!ex.advance()) break
                }
                ex.unselectTrack(idx)
                return longArrayOf(first, last)
            }
            val vs = span(vIdx)
            val v0 = vs[0]
            val vEnd = vs[1]
            if (v0 < 0) throw IllegalStateException("empty_video")
            val asp = if (aIdx >= 0) span(aIdx) else longArrayOf(-1L, -1L)
            val a0 = asp[0]
            val aEnd = asp[1]

            val vf = ex.getTrackFormat(vIdx)
            val af = if (aIdx >= 0 && a0 >= 0) ex.getTrackFormat(aIdx) else null
            if (vf.containsKey(MediaFormat.KEY_ROTATION)) {
                try { mx.setOrientationHint(vf.getInteger(MediaFormat.KEY_ROTATION)) } catch (_: Throwable) {}
            }
            val vOut = mx.addTrack(vf)
            val aOut = if (af != null) mx.addTrack(af) else -1
            mx.start()
            started = true

            ex.selectTrack(vIdx)
            if (af != null) ex.selectTrack(aIdx)
            ex.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            var cap = 2 shl 20
            for (f in listOf(vf, af)) {
                if (f != null && f.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) cap = maxOf(cap, f.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
            }
            val buf = ByteBuffer.allocate(cap)
            val info = MediaCodec.BufferInfo()
            val audioTailUs = (vEnd - v0) + 150_000L // صدا بیشتر از ۰٫۱۵ ثانیه بعد از آخرین تصویر نمی‌ماند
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
                val isV = track == vIdx
                val ap = t - v0 - shiftUs // زمان صدا بعد از جابه‌جایی
                val keep = isV || (af != null && track == aIdx && ap >= 0 && ap <= audioTailUs)
                if (keep) {
                    var pts = if (isV) t - v0 else ap
                    if (isV) { if (pts <= lastV) pts = lastV + 1; lastV = pts } else { if (pts <= lastA) pts = lastA + 1; lastA = pts }
                    info.set(0, size, pts, if ((ex.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) MediaCodec.BUFFER_FLAG_SYNC_FRAME else 0)
                    mx.writeSampleData(if (isV) vOut else aOut, buf, info)
                    if (isV) vCount++ else aCount++
                }
                ex.advance()
            }
            mx.stop()
            started = false
            if (vCount <= 0) throw IllegalStateException("no_video_frames")
            val vDur = (vEnd - v0) / 1000
            val aDur = if (a0 >= 0) (aEnd - a0) / 1000 else 0L
            return mapOf(
                "ok" to true,
                "video" to vCount,
                "audio" to aCount,
                "hasAudio" to (af != null),
                "offsetMs" to (if (a0 >= 0) (a0 - v0) / 1000 else 0L),
                "shiftMs" to shiftMs,
                "videoMs" to vDur,
                "audioMs" to aDur,
                "driftMs" to (if (a0 >= 0) aDur - vDur else 0L)
            )
        } finally {
            if (started) { try { mx.stop() } catch (_: Throwable) {} }
            try { mx.release() } catch (_: Throwable) {}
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
