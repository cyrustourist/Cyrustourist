package cyrustourist.ir.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.SonicAudioProcessor
import androidx.media3.transformer.EncoderSelector
import com.google.common.collect.ImmutableList
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.AudioEncoderSettings
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * فشرده‌ساز ویدیوی استوری (کانال cyrus/video):
 *  - compress : برش تا حداکثر زمان، کوچک‌کردن ابعاد، HEVC با بیت‌ریت پایین (اگر گوشی انکودر HEVC نداشت: H.264)
 *  - poster   : ساخت تصویر ثابت (JPEG سبک) برای نسخه‌های قدیمی اپ، همراه آیکون ▶ و متن راهنما
 *  - cancel   : لغو فشرده‌سازی در حال انجام
 * همه‌چیز روی خود گوشی انجام می‌شود؛ سرور فقط فایل نهایی کم‌حجم را می‌گیرد.
 */
@androidx.annotation.OptIn(UnstableApi::class)
class VideoCompressor(private val ctx: Context) {

    private val main = Handler(Looper.getMainLooper())
    private var current: Transformer? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cyrus/video").setMethodCallHandler { call, result ->
            when (call.method) {
                "compress" -> compress(call, result)
                "poster" -> poster(call, result)
                "probe" -> probeCall(call, result)
                "thumbs" -> thumbs(call, result)
                "cancel" -> {
                    try { current?.cancel() } catch (_: Throwable) {}
                    result.success(true)
                }
                "progress" -> {
                    // درصد پیشرفت فشرده‌سازی در حال انجام (۰ تا ۱۰۰)؛ -1 = نامشخص
                    val t = current
                    if (t == null) {
                        result.success(-1)
                    } else {
                        val h = ProgressHolder()
                        val st = try { t.getProgress(h) } catch (_: Throwable) { Transformer.PROGRESS_STATE_UNAVAILABLE }
                        result.success(if (st == Transformer.PROGRESS_STATE_AVAILABLE) h.progress else -1)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private data class Meta(val durMs: Long, val w: Int, val h: Int)

    /** ابعاد و مدت ویدیو (با درنظرگرفتن چرخش) */
    private fun probe(path: String): Meta? {
        val r = MediaMetadataRetriever()
        return try {
            r.setDataSource(path)
            val dur = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            if (rot == 90 || rot == 270) { val t = w; w = h; h = t }
            if (w <= 0 || h <= 0) null else Meta(dur, w, h)
        } catch (_: Throwable) {
            null
        } finally {
            try { r.release() } catch (_: Throwable) {}
        }
    }

    private fun hasHevcEncoder(): Boolean {
        return try {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { ci ->
                ci.isEncoder && ci.supportedTypes.any { it.equals(MimeTypes.VIDEO_H265, ignoreCase = true) }
            }
        } catch (_: Throwable) {
            false
        }
    }

    /** اطلاعات ویدیو برای صفحهٔ برش */
    private fun probeCall(call: MethodCall, result: MethodChannel.Result) {
        val input = call.argument<String>("input") ?: return result.error("args", "input", null)
        val m = probe(input) ?: return result.error("probe", "cannot read video", null)
        result.success(mapOf("durationMs" to m.durMs, "width" to m.w, "height" to m.h, "hevc" to hasHevcEncoder()))
    }

    /** فریم‌های کوچک برای نوار فیلم (برش ویدیو) */
    private fun thumbs(call: MethodCall, result: MethodChannel.Result) {
        val input = call.argument<String>("input") ?: return result.error("args", "input", null)
        val count = (call.argument<Number>("count") ?: 8).toInt().coerceIn(1, 20)
        val width = (call.argument<Number>("width") ?: 160).toInt()
        Thread {
            val out = ArrayList<ByteArray>()
            val r = MediaMetadataRetriever()
            try {
                r.setDataSource(input)
                val dur = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                for (i in 0 until count) {
                    val tMs = dur * i / count + dur / (count * 2)
                    var bytes = ByteArray(0)
                    try {
                        val fr = r.getFrameAtTime(tMs * 1000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                        if (fr != null) {
                            val tw = min(width, fr.width)
                            val th = max(1, (tw * fr.height.toFloat() / fr.width.toFloat()).roundToInt())
                            val sc = Bitmap.createScaledBitmap(fr, tw, th, true)
                            val bos = ByteArrayOutputStream()
                            sc.compress(Bitmap.CompressFormat.JPEG, 60, bos)
                            bytes = bos.toByteArray()
                            if (sc !== fr) fr.recycle()
                            sc.recycle()
                        }
                    } catch (_: Throwable) {}
                    out.add(bytes)
                }
            } catch (_: Throwable) {
            } finally {
                try { r.release() } catch (_: Throwable) {}
            }
            main.post { result.success(out) }
        }.start()
    }

    private fun even(v: Double): Int = max(2, (v / 2.0).roundToInt() * 2)

    private fun compress(call: MethodCall, result: MethodChannel.Result) {
        val input = call.argument<String>("input")
        val output = call.argument<String>("output")
        if (input == null || output == null) return result.error("args", "input/output", null)
        val maxMs = (call.argument<Number>("maxMs") ?: 15000).toLong()
        val shortSide = (call.argument<Number>("shortSide") ?: 540).toInt()
        val baseBitrate = (call.argument<Number>("bitrate") ?: 380000).toInt()
        val fps = (call.argument<Number>("fps") ?: 24).toFloat()
        val mute = call.argument<Boolean>("mute") ?: false
        val startMs = (call.argument<Number>("startMs") ?: 0).toLong().coerceAtLeast(0L)
        val endArg = call.argument<Number>("endMs")?.toLong()
        val exact = call.argument<Boolean>("exact") ?: false   // true = بیت‌ریت همان مقدار داده‌شده (بدون ضریب H.264)
        val cbr = call.argument<Boolean>("cbr") ?: true        // CBR: انکودر سخت‌افزاری بیت‌ریت را بهتر رعایت می‌کند
        val audioBitrate = (call.argument<Number>("audioBitrate") ?: 48000).toInt()
        // نرخ نمونه‌برداری صدا: 0 = بدون تغییر (صدای اصلی دست‌نخورده می‌ماند)
        val audioHz = (call.argument<Number>("audioHz") ?: 24000).toInt()
        // GIF: صدای اصلی حذف و یک صدای سبک پیش‌فرض (حلقه‌ای) زیر ویدیو گذاشته می‌شود
        val soundPath = call.argument<String>("soundPath")?.takeIf { it.isNotBlank() && File(it).exists() }

        val meta = probe(input) ?: return result.error("probe", "cannot read video", null)
        val soft = call.argument<Boolean>("soft") ?: false      // انکودر نرم‌افزاری (بیت‌ریت را دقیق رعایت می‌کند)
        val codec = call.argument<String>("codec") ?: "auto"    // auto | avc
        val hevc = hasHevcEncoder() && codec != "avc"
        // H.264 برای همان کیفیت حدود ۴۰–۵۰٪ بیت‌ریت بیشتری می‌خواهد
        val bitrate = if (exact || hevc) baseBitrate else (baseBitrate * 1.5).toInt()

        try { File(output).delete() } catch (_: Throwable) {}

        val effects = ArrayList<Effect>()
        if (fps > 0f) effects.add(FrameDropEffect.createDefaultFrameDropEffect(fps))
        val scale = min(1.0, shortSide.toDouble() / min(meta.w, meta.h).toDouble())
        if (scale < 1.0) {
            effects.add(Presentation.createForWidthAndHeight(even(meta.w * scale), even(meta.h * scale), Presentation.LAYOUT_SCALE_TO_FIT))
        }

        val mediaBuilder = MediaItem.Builder().setUri(Uri.fromFile(File(input)))
        // برش: از startMs تا endMs (حداکثر maxMs)
        val endMs = min(if (meta.durMs > 0) meta.durMs else Long.MAX_VALUE, min(endArg ?: (startMs + maxMs), startMs + maxMs))
        if (meta.durMs > 0 && (startMs > 0 || endMs < meta.durMs)) {
            mediaBuilder.setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setStartPositionMs(startMs).setEndPositionMs(endMs).build()
            )
        }
        // بدون این، صدای AAC اصلی گوشی (۱۲۸ تا ۲۵۶ کیلوبیت) بدون فشرده‌سازی مجدد کپی می‌شود و حجم را بالا می‌برد.
        // تغییر نرخ نمونه‌برداری، انکودر AAC را مجبور به فشرده‌سازی دوباره با audioBitrate می‌کند.
        val audioProcs = ArrayList<AudioProcessor>()
        if (!mute && soundPath == null && audioHz > 0) {
            audioProcs.add(SonicAudioProcessor().apply { setOutputSampleRateHz(audioHz) })
        }
        val edited = EditedMediaItem.Builder(mediaBuilder.build())
            .setRemoveAudio(mute || soundPath != null)
            .setEffects(Effects(audioProcs, effects))
            .build()

        // انکودرهای نرم‌افزاری (c2.android / OMX.google) اول می‌آیند
        val softFirst = object : EncoderSelector {
            override fun selectEncoderInfos(mimeType: String): ImmutableList<MediaCodecInfo> {
                val all = EncoderSelector.DEFAULT.selectEncoderInfos(mimeType)
                val sw = all.filter { it.name.startsWith("c2.android.") || it.name.startsWith("OMX.google.") }
                return ImmutableList.copyOf(sw + all.filter { !sw.contains(it) })
            }
        }
        val encoderFactoryBuilder = DefaultEncoderFactory.Builder(ctx)
        if (soft) encoderFactoryBuilder.setVideoEncoderSelector(softFirst)
        val encoderFactory = encoderFactoryBuilder
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder()
                    .setBitrate(bitrate)
                    .setBitrateMode(if (cbr) MediaCodecInfo.EncoderCapabilities.BITRATE_MODE_CBR else MediaCodecInfo.EncoderCapabilities.BITRATE_MODE_VBR)
                    .setiFrameIntervalSeconds(2f)
                    .build()
            )
            .setRequestedAudioEncoderSettings(AudioEncoderSettings.Builder().setBitrate(audioBitrate).build())
            .setEnableFallback(true)
            .build()

        var answered = false
        fun answer(block: () -> Unit) {
            if (answered) return
            answered = true
            current = null
            block()
        }

        main.post {
            try {
                val transformer = Transformer.Builder(ctx)
                    .setVideoMimeType(if (hevc) MimeTypes.VIDEO_H265 else MimeTypes.VIDEO_H264)
                    .setAudioMimeType(MimeTypes.AUDIO_AAC)
                    .setEncoderFactory(encoderFactory)
                    .addListener(object : Transformer.Listener {
                        override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                            answer {
                                val f = File(output)
                                val om = probe(output)
                                result.success(
                                    mapOf(
                                        "path" to output,
                                        "size" to f.length(),
                                        "durationMs" to (om?.durMs ?: (endMs - startMs).coerceAtLeast(0L)),
                                        "width" to (om?.w ?: 0),
                                        "height" to (om?.h ?: 0),
                                        "codec" to (if (hevc) "hevc" else "avc")
                                    )
                                )
                            }
                        }

                        override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                            answer { result.error("compress_failed", exportException.message ?: "export error", null) }
                        }
                    })
                    .build()
                current = transformer
                if (soundPath != null) {
                    val audioItem = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(File(soundPath)))).build()
                    val videoSeq = EditedMediaItemSequence.Builder(edited).build()
                    val audioSeq = EditedMediaItemSequence.Builder(audioItem).setIsLooping(true).build()
                    transformer.start(Composition.Builder(listOf(videoSeq, audioSeq)).build(), output)
                } else {
                    transformer.start(edited, output)
                }
            } catch (t: Throwable) {
                answer { result.error("compress_failed", t.message ?: t.javaClass.simpleName, null) }
            }
        }
    }

    /** پوستر سبک (≤ حدود ۶۰ کیلوبایت) برای اپ‌های قدیمی: فریم ویدیو + ▶ + متن راهنما */
    private fun poster(call: MethodCall, result: MethodChannel.Result) {
        val video = call.argument<String>("video")
        val output = call.argument<String>("output")
        if (video == null || output == null) return result.error("args", "video/output", null)
        val width = (call.argument<Number>("width") ?: 480).toInt()
        val text1 = call.argument<String>("text1") ?: ""
        val text2 = call.argument<String>("text2") ?: ""
        val maxBytes = (call.argument<Number>("maxBytes") ?: 60000).toInt()

        Thread {
            var ok = false
            var size = 0L
            var err = ""
            try {
                val r = MediaMetadataRetriever()
                var frame: Bitmap? = null
                try {
                    r.setDataSource(video)
                    val dur = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                    val at = min(500L, dur / 2) * 1000L
                    frame = r.getFrameAtTime(at, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                        ?: r.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                } finally {
                    try { r.release() } catch (_: Throwable) {}
                }
                if (frame == null) throw IllegalStateException("no frame")
                val ratio = frame.height.toFloat() / frame.width.toFloat()
                val tw = min(width, frame.width)
                val th = min((tw * ratio).roundToInt(), 960)
                val bmp = Bitmap.createScaledBitmap(frame, tw, th, true).copy(Bitmap.Config.ARGB_8888, true)
                if (frame !== bmp) frame.recycle()
                drawOverlay(bmp, text1, text2)

                var q = 62
                var bytes: ByteArray
                while (true) {
                    val bos = ByteArrayOutputStream()
                    bmp.compress(Bitmap.CompressFormat.JPEG, q, bos)
                    bytes = bos.toByteArray()
                    if (bytes.size <= maxBytes || q <= 25) break
                    q -= 8
                }
                File(output).writeBytes(bytes)
                size = bytes.size.toLong()
                ok = true
            } catch (t: Throwable) {
                err = t.message ?: t.javaClass.simpleName
            }
            main.post {
                if (ok) result.success(mapOf("path" to output, "size" to size))
                else result.error("poster_failed", err, null)
            }
        }.start()
    }

    private fun drawOverlay(bmp: Bitmap, text1: String, text2: String) {
        val c = Canvas(bmp)
        val w = bmp.width.toFloat()
        val h = bmp.height.toFloat()
        // پرده‌ی تیره‌ی ملایم تا دکمه و متن خوانا باشد
        c.drawRect(0f, 0f, w, h, Paint().apply { color = Color.argb(70, 0, 0, 0) })

        val cx = w / 2f
        val cy = h / 2f - h * 0.04f
        val r = w * 0.13f
        c.drawCircle(cx, cy, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(190, 0, 0, 0) })
        val tri = Path().apply {
            moveTo(cx - r * 0.28f, cy - r * 0.45f)
            lineTo(cx - r * 0.28f, cy + r * 0.45f)
            lineTo(cx + r * 0.5f, cy)
            close()
        }
        c.drawPath(tri, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })

        val lines = listOf(text1, text2).filter { it.isNotBlank() }
        if (lines.isNotEmpty()) {
            val barH = h * 0.08f * lines.size + h * 0.03f
            c.drawRect(0f, h - barH, w, h, Paint().apply { color = Color.argb(170, 0, 0, 0) })
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                textAlign = Paint.Align.CENTER
                isFakeBoldText = true
            }
            var y = h - barH + h * 0.065f
            for (line in lines) {
                p.textSize = w * 0.05f
                while (p.measureText(line) > w * 0.92f && p.textSize > 10f) p.textSize -= 1f
                c.drawText(line, cx, y, p)
                y += h * 0.08f
            }
        }
    }
}
