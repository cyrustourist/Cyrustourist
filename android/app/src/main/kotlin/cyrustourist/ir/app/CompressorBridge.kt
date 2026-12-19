package cyrustourist.ir.app

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.MediaCodecList
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * فشرده‌ساز فایل (کانال cyrus/compressor) — کاملاً آفلاین، بدون هیچ کتابخانه‌ی اضافه.
 *  - env       : نسخه‌ی اندروید، فضای خالی، وجود انکودر HEVC
 *  - videoInfo : مشخصات ویدیو (ابعاد، مدت، بیت‌ریت، نرخ فریم، فرمت)
 *  - imageInfo : مشخصات عکس
 *  - image     : فشرده‌سازی/تغییر ابعاد/تبدیل فرمت عکس (JPEG، PNG، WebP) از روی مسیر فایل (بدون کپی در حافظه)
 *  - cancel    : لغو عملیات عکس
 *  - save      : ذخیره‌ی خروجی در گالری یا Downloads (با پوشه‌ی دلخواه)
 * فشرده‌سازی ویدیو با همان VideoCompressor (کانال cyrus/video) انجام می‌شود.
 */
class CompressorBridge(private val ctx: Context) {

    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var cancelled = false

    private class CancelledException : RuntimeException()

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cyrus/compressor").setMethodCallHandler { call, result ->
            when (call.method) {
                "env" -> env(result)
                "videoInfo" -> videoInfo(call, result)
                "imageInfo" -> imageInfo(call, result)
                "image" -> image(call, result)
                "save" -> save(call, result)
                "cancel" -> {
                    cancelled = true
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ------------------------------------------------------------------ env

    private fun hasHevcEncoder(): Boolean {
        return try {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { ci ->
                ci.isEncoder && ci.supportedTypes.any { it.equals("video/hevc", ignoreCase = true) }
            }
        } catch (_: Throwable) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun publicFree(): Long {
        return try {
            StatFs(Environment.getExternalStorageDirectory().absolutePath).availableBytes
        } catch (_: Throwable) {
            -1L
        }
    }

    private fun env(result: MethodChannel.Result) {
        val m = HashMap<String, Any>()
        m["sdk"] = Build.VERSION.SDK_INT
        m["cacheFree"] = try {
            StatFs(ctx.cacheDir.absolutePath).availableBytes
        } catch (_: Throwable) {
            -1L
        }
        m["publicFree"] = publicFree()
        m["hevc"] = hasHevcEncoder()
        result.success(m)
    }

    // ------------------------------------------------------------------ info

    private fun videoInfo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: return result.error("args", "path", null)
        Thread {
            val out = HashMap<String, Any>()
            val r = MediaMetadataRetriever()
            try {
                r.setDataSource(path)
                var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
                var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
                val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
                if (rot == 90 || rot == 270) {
                    val t = w
                    w = h
                    h = t
                }
                val dur = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                var fps = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toFloatOrNull() ?: 0f
                if (fps <= 0f && Build.VERSION.SDK_INT >= 28) {
                    val fc = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toLongOrNull() ?: 0L
                    if (fc > 0L && dur > 0L) fps = fc * 1000f / dur
                }
                out["width"] = w
                out["height"] = h
                out["durationMs"] = dur
                out["bitrate"] = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toLongOrNull() ?: 0L
                out["mime"] = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_MIMETYPE) ?: ""
                out["hasAudio"] = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"
                out["fps"] = fps.toDouble()
                out["ok"] = w > 0 && h > 0
            } catch (_: Throwable) {
                out["ok"] = false
            } finally {
                try {
                    r.release()
                } catch (_: Throwable) {
                }
            }
            main.post { result.success(out) }
        }.start()
    }

    private fun readOrientation(path: String): Int {
        return try {
            ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (_: Throwable) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun imageInfo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: return result.error("args", "path", null)
        Thread {
            val out = HashMap<String, Any>()
            try {
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, o)
                var w = o.outWidth
                var h = o.outHeight
                val ori = readOrientation(path)
                if (ori == ExifInterface.ORIENTATION_ROTATE_90 || ori == ExifInterface.ORIENTATION_ROTATE_270 ||
                    ori == ExifInterface.ORIENTATION_TRANSPOSE || ori == ExifInterface.ORIENTATION_TRANSVERSE
                ) {
                    val t = w
                    w = h
                    h = t
                }
                out["width"] = w
                out["height"] = h
                out["mime"] = o.outMimeType ?: ""
                out["ok"] = w > 0 && h > 0
            } catch (_: Throwable) {
                out["ok"] = false
            }
            main.post { result.success(out) }
        }.start()
    }

    // ------------------------------------------------------------------ image

    private fun image(call: MethodCall, result: MethodChannel.Result) {
        val input = call.argument<String>("input") ?: return result.error("args", "input", null)
        val output = call.argument<String>("output") ?: return result.error("args", "output", null)
        val format = call.argument<String>("format") ?: "jpeg"
        val quality = (call.argument<Number>("quality") ?: 80).toInt().coerceIn(1, 100)
        val reqW = (call.argument<Number>("width") ?: 0).toInt()
        val reqH = (call.argument<Number>("height") ?: 0).toInt()
        val target = (call.argument<Number>("targetBytes") ?: 0).toLong()
        val keepExif = call.argument<Boolean>("keepExif") ?: false

        cancelled = false
        Thread {
            try {
                val res = doImage(input, output, format, quality, reqW, reqH, target, keepExif)
                main.post { result.success(res) }
            } catch (_: CancelledException) {
                try {
                    File(output).delete()
                } catch (_: Throwable) {
                }
                main.post { result.error("cancelled", "cancelled", null) }
            } catch (e: OutOfMemoryError) {
                main.post { result.error("oom", "out of memory", null) }
            } catch (e: Throwable) {
                try {
                    File(output).delete()
                } catch (_: Throwable) {
                }
                val msg = e.message ?: e.javaClass.simpleName
                main.post { result.error("image_failed", msg, null) }
            }
        }.start()
    }

    private fun checkCancel() {
        if (cancelled) throw CancelledException()
    }

    @Suppress("DEPRECATION")
    private fun doImage(
        input: String,
        output: String,
        format: String,
        quality: Int,
        reqW: Int,
        reqH: Int,
        targetBytes: Long,
        keepExif: Boolean
    ): Map<String, Any> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(input, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IllegalStateException("decode failed")

        val ori = readOrientation(input)
        val degrees = when (ori) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        val swap = degrees == 90f || degrees == 270f
        val srcW = if (swap) bounds.outHeight else bounds.outWidth
        val srcH = if (swap) bounds.outWidth else bounds.outHeight

        // ابعاد نهایی (هیچ‌وقت بزرگ‌تر از اصل نمی‌شود)
        val tw = (if (reqW > 0) min(reqW, srcW) else srcW).coerceAtLeast(1)
        val th = (if (reqH > 0) min(reqH, srcH) else srcH).coerceAtLeast(1)
        // ابعاد هدف در جهت ذخیره‌شده‌ی فایل (پیش از چرخش)
        val fw = if (swap) th else tw
        val fh = if (swap) tw else th

        var sample = 1
        while (bounds.outWidth / (sample * 2) >= fw && bounds.outHeight / (sample * 2) >= fh) sample *= 2

        checkCancel()
        var decoded: Bitmap? = null
        while (decoded == null) {
            try {
                val opts = BitmapFactory.Options().apply {
                    inSampleSize = sample
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                }
                decoded = BitmapFactory.decodeFile(input, opts) ?: throw IllegalStateException("decode failed")
            } catch (e: OutOfMemoryError) {
                sample *= 2
                if (sample > 64) throw e
            }
        }

        var cur: Bitmap = decoded!!
        if (cur.width != fw || cur.height != fh) {
            val scaled = Bitmap.createScaledBitmap(cur, fw, fh, true)
            if (scaled !== cur) cur.recycle()
            cur = scaled
        }
        if (degrees != 0f) {
            val m = Matrix()
            m.postRotate(degrees)
            val rot = Bitmap.createBitmap(cur, 0, 0, cur.width, cur.height, m, true)
            if (rot !== cur) cur.recycle()
            cur = rot
        }
        if (format == "jpeg" && cur.hasAlpha()) {
            val flat = Bitmap.createBitmap(cur.width, cur.height, Bitmap.Config.ARGB_8888)
            val c = Canvas(flat)
            c.drawColor(Color.WHITE)
            c.drawBitmap(cur, 0f, 0f, null)
            cur.recycle()
            cur = flat
        }

        val fmt: Bitmap.CompressFormat = when (format) {
            "png" -> Bitmap.CompressFormat.PNG
            "webp" -> if (Build.VERSION.SDK_INT >= 30) Bitmap.CompressFormat.WEBP_LOSSY else Bitmap.CompressFormat.WEBP
            else -> Bitmap.CompressFormat.JPEG
        }

        fun enc(b: Bitmap, q: Int): ByteArray {
            val bos = ByteArrayOutputStream()
            b.compress(fmt, q, bos)
            return bos.toByteArray()
        }

        var data: ByteArray = ByteArray(0)
        if (targetBytes <= 0L) {
            data = enc(cur, if (format == "png") 100 else quality)
        } else {
            var rounds = 0
            while (true) {
                checkCancel()
                if (format == "png") {
                    data = enc(cur, 100)
                } else {
                    var lo = 8
                    var hi = 95
                    var best: ByteArray? = null
                    while (lo <= hi) {
                        val mid = (lo + hi) / 2
                        val d = enc(cur, mid)
                        if (d.size <= targetBytes) {
                            best = d
                            lo = mid + 1
                        } else {
                            hi = mid - 1
                        }
                    }
                    data = best ?: enc(cur, 8)
                }
                if (data.size <= targetBytes || rounds >= 10 || min(cur.width, cur.height) < 64) break
                val nw = max(32, (cur.width * 0.85f).roundToInt())
                val nh = max(32, (cur.height * 0.85f).roundToInt())
                val smaller = Bitmap.createScaledBitmap(cur, nw, nh, true)
                if (smaller !== cur) cur.recycle()
                cur = smaller
                rounds++
            }
        }
        checkCancel()

        val fw2 = cur.width
        val fh2 = cur.height
        cur.recycle()

        File(output).outputStream().use { it.write(data) }
        if (keepExif && format == "jpeg") copyExif(input, output)

        val res = HashMap<String, Any>()
        res["path"] = output
        res["size"] = File(output).length()
        res["width"] = fw2
        res["height"] = fh2
        return res
    }

    @Suppress("DEPRECATION")
    private fun copyExif(inputPath: String, outputPath: String) {
        try {
            val src = ExifInterface(inputPath)
            val dst = ExifInterface(outputPath)
            val tags = arrayOf(
                ExifInterface.TAG_DATETIME,
                ExifInterface.TAG_DATETIME_ORIGINAL,
                ExifInterface.TAG_DATETIME_DIGITIZED,
                ExifInterface.TAG_MAKE,
                ExifInterface.TAG_MODEL,
                ExifInterface.TAG_SOFTWARE,
                ExifInterface.TAG_EXPOSURE_TIME,
                ExifInterface.TAG_F_NUMBER,
                ExifInterface.TAG_ISO_SPEED_RATINGS,
                ExifInterface.TAG_FLASH,
                ExifInterface.TAG_FOCAL_LENGTH,
                ExifInterface.TAG_WHITE_BALANCE,
                ExifInterface.TAG_GPS_LATITUDE,
                ExifInterface.TAG_GPS_LATITUDE_REF,
                ExifInterface.TAG_GPS_LONGITUDE,
                ExifInterface.TAG_GPS_LONGITUDE_REF,
                ExifInterface.TAG_GPS_ALTITUDE,
                ExifInterface.TAG_GPS_ALTITUDE_REF,
                ExifInterface.TAG_GPS_TIMESTAMP,
                ExifInterface.TAG_GPS_DATESTAMP,
                ExifInterface.TAG_GPS_PROCESSING_METHOD
            )
            for (t in tags) {
                val v = src.getAttribute(t)
                if (v != null) dst.setAttribute(t, v)
            }
            // پیکسل‌ها هنگام فشرده‌سازی چرخانده شده‌اند
            dst.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
            dst.saveAttributes()
        } catch (_: Throwable) {
        }
    }

    // ------------------------------------------------------------------ save

    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: return result.error("args", "path", null)
        val rawName = call.argument<String>("name") ?: "file"
        val mime = call.argument<String>("mime") ?: "application/octet-stream"
        val location = call.argument<String>("location") ?: "gallery"
        val rawSub = call.argument<String>("subfolder") ?: ""
        Thread {
            var where: String? = null
            var err = ""
            try {
                where = saveToPublic(path, rawName, mime, location, rawSub)
            } catch (e: Throwable) {
                err = e.message ?: e.javaClass.simpleName
            }
            val w = where
            val er = err
            main.post {
                val m = HashMap<String, Any>()
                m["ok"] = w != null
                if (w != null) m["where"] = w
                if (er.isNotEmpty()) m["error"] = er
                result.success(m)
            }
        }.start()
    }

    private fun cleanName(s: String): String =
        s.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim().ifEmpty { "file" }

    private fun cleanFolder(s: String): String {
        val c = s.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim().trim('.', ' ')
        return if (c.length > 40) c.substring(0, 40) else c
    }

    private fun saveToPublic(path: String, rawName: String, mime: String, location: String, rawSub: String): String? {
        val src = File(path)
        if (!src.exists()) return null
        val name = cleanName(rawName)
        val sub = cleanFolder(rawSub)
        val isImg = mime.startsWith("image/")
        val isVid = mime.startsWith("video/")
        val gallery = location != "downloads" && (isImg || isVid)
        val baseDir = when {
            gallery && isImg -> Environment.DIRECTORY_PICTURES
            gallery && isVid -> Environment.DIRECTORY_MOVIES
            else -> Environment.DIRECTORY_DOWNLOADS
        }
        val rel = if (sub.isEmpty()) baseDir else "$baseDir/$sub"

        if (Build.VERSION.SDK_INT >= 29) {
            val collection = when {
                gallery && isImg -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                gallery && isVid -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, rel)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val resolver = ctx.contentResolver
            val uri = resolver.insert(collection, values) ?: return null
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { it.copyTo(out, 256 * 1024) }
                } ?: return null
            } catch (e: Throwable) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Throwable) {
                }
                throw e
            }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return rel
        }

        @Suppress("DEPRECATION")
        val root = Environment.getExternalStoragePublicDirectory(baseDir)
        val dir = if (sub.isEmpty()) root else File(root, sub)
        if (!dir.exists() && !dir.mkdirs()) return null
        var dest = File(dir, name)
        var n = 1
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        while (dest.exists()) {
            dest = File(dir, "$stem ($n)$ext")
            n++
        }
        src.inputStream().use { input -> dest.outputStream().use { input.copyTo(it, 256 * 1024) } }
        MediaScannerConnection.scanFile(ctx, arrayOf(dest.absolutePath), arrayOf(mime), null)
        return rel
    }
}
