package cyrustourist.ir.app

import android.Manifest
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import android.content.Context
import android.content.pm.PackageManager
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Build
import android.os.Environment
import android.content.ContentValues
import android.provider.MediaStore
import android.media.MediaScannerConnection
import java.io.File
import android.os.Bundle
import android.os.PowerManager
import android.net.wifi.WifiManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/**
 * کانال‌های بومی جعبه ابزار سایروس توریست:
 *  - cyrus/torch   : چراغ قوه (روشن/خاموش) — بدون نیاز به مجوز دوربین
 *  - cyrus/compass : قطب‌نما (زاویه‌ی جهت گوشی نسبت به شمال مغناطیسی)
 *  - cyrus/image   : فشرده‌ساز عکس استوری (JPEG، کاهش اندازه و کیفیت تا رسیدن به حجم هدف)
 */
class MainActivity : FlutterActivity() {

    private var sensorListener: SensorEventListener? = null
    private var callAudio: CallAudio? = null
    private var radios: RadiosBridge? = null

    // قفل وای‌فای (کم‌تأخیر) و CPU برای شبکه‌ی آفلاین: بدون آن، با خاموش‌شدن صفحه وای‌فای به حالت
    // صرفه‌جویی می‌رود و اتصال/سرعت Nearby افت می‌کند.
    private var wifiLock: WifiManager.WifiLock? = null
    private var mcastLock: WifiManager.MulticastLock? = null
    private var cpuLock: PowerManager.WakeLock? = null

    private fun netLocks(on: Boolean) {
        try {
            if (on) {
                if (wifiLock == null) {
                    val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    @Suppress("DEPRECATION")
                    val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                    else WifiManager.WIFI_MODE_FULL_HIGH_PERF
                    wifiLock = wm.createWifiLock(mode, "cyrus:mesh").apply { setReferenceCounted(false) }
                }
                if (wifiLock?.isHeld == false) wifiLock?.acquire()
                if (cpuLock == null) {
                    val pm = applicationContext.getSystemService(Context.POWER_SERVICE) as PowerManager
                    cpuLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "cyrus:mesh").apply { setReferenceCounted(false) }
                }
                if (cpuLock?.isHeld == false) cpuLock?.acquire(4 * 60 * 60 * 1000L)
            } else {
                if (wifiLock?.isHeld == true) wifiLock?.release()
                if (cpuLock?.isHeld == true) cpuLock?.release()
            }
        } catch (_: Throwable) {
        }
    }

    // درخواست مجوز میکروفن/دوربین (برای تماس). نتیجه: granted | denied | blocked
    private var permResult: MethodChannel.Result? = null
    private var permAsked: List<String> = emptyList()
    private val permRequestCode = 7411

    private fun permName(key: String): String? = when (key) {
        "mic" -> Manifest.permission.RECORD_AUDIO
        "camera" -> Manifest.permission.CAMERA
        else -> null
    }

    private fun permGranted(p: String): Boolean =
        ContextCompat.checkSelfPermission(this, p) == PackageManager.PERMISSION_GRANTED

    private fun permSnapshot(keys: List<String>): Map<String, String> {
        val out = HashMap<String, String>()
        for (k in keys) {
            val p = permName(k) ?: continue
            out[k] = if (permGranted(p)) "granted" else if (!ActivityCompat.shouldShowRequestPermissionRationale(this, p)) "blocked" else "denied"
        }
        return out
    }

    /** اندروید ۱۴+: گزینهٔ «یک برنامه» را حذف می‌کند تا کل صفحه ضبط شود (برای بازتاب روی تلویزیون لازم است). */
    private fun captureIntent(mpm: android.media.projection.MediaProjectionManager): android.content.Intent {
        if (android.os.Build.VERSION.SDK_INT >= 34) {
            try {
                return mpm.createScreenCaptureIntent(android.media.projection.MediaProjectionConfig.createConfigForDefaultDisplay())
            } catch (_: Throwable) {
            }
        }
        return mpm.createScreenCaptureIntent()
    }

    private val mirrorRequestCode = 4821
    private var mirrorResult: MethodChannel.Result? = null
    private var mirrorAudio = false
    private var mirrorWfdAddr: String? = null

    private fun mirrorInfo(ok: Boolean, error: String): HashMap<String, Any> {
        val m = HashMap<String, Any>()
        m["ok"] = ok
        m["error"] = error
        m["running"] = MirrorService.running
        m["port"] = MirrorService.PORT
        m["token"] = MirrorService.token
        m["audio"] = MirrorService.audioOn
        m["clients"] = MirrorService.clients
        return m
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (radios?.handleResult(requestCode) == true) return
        if (requestCode != mirrorRequestCode) return
        val r = mirrorResult ?: return
        mirrorResult = null
        if (resultCode == RESULT_OK && data != null) {
            val wa = mirrorWfdAddr
            mirrorWfdAddr = null
            MirrorService.start(applicationContext, resultCode, data, mirrorAudio, wa)
            r.success(mirrorInfo(true, ""))
        } else {
            mirrorWfdAddr = null
            WfdState.set("failed", "denied")
            r.success(mirrorInfo(false, "denied"))
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != permRequestCode) return
        val res = permResult ?: return
        permResult = null
        res.success(permSnapshot(permAsked))
    }

    private fun audio(): CallAudio {
        var a = callAudio
        if (a == null) {
            a = CallAudio(applicationContext)
            callAudio = a
        }
        return a
    }

    // اگر اپ با اعلان «تماس ورودی» باز شد، صفحه‌ی تماس روی قفل گوشی دیده شود و صفحه روشن شود.
    // برای بقیهٔ اعلان‌ها این حالت خاموش می‌ماند (چیزی بدون باز کردن قفل دیده نمی‌شود).
    override fun onCreate(savedInstanceState: Bundle?) {
        applyCallLockFlags(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        applyCallLockFlags(intent)
        super.onNewIntent(intent)
    }

    /// پیدا کردن صفحه‌های Miracast / Wi‑Fi Display / Screen Share در تنظیمات گوشی (برای مدل‌هایی که نام ثابت ندارند)
    private fun findCastActivities(lgFirst: Boolean): List<Intent> {
        val out = ArrayList<Intent>()
        try {
            val pkgs = arrayListOf("com.android.settings", "com.lge.wfds", "com.lge.wifisettings", "com.lge.sizechangable.settings", "com.lge.settings.share")
            val rx = Regex("(wfd|wifidisplay|miracast|screenshar|screenmirror|wirelessdisplay)", RegexOption.IGNORE_CASE)
            for (pkg in pkgs) {
                try {
                    val pi = packageManager.getPackageInfo(pkg, PackageManager.GET_ACTIVITIES)
                    for (a in pi.activities ?: emptyArray()) {
                        if (a.exported && rx.containsMatchIn(a.name)) {
                            out.add(Intent().setClassName(pkg, a.name))
                        }
                    }
                } catch (e: Exception) {}
            }
        } catch (e: Throwable) {}
        return out
    }

    private fun applyCallLockFlags(i: Intent?) {
        val payload = i?.getStringExtra("payload") ?: ""
        val isCall = payload.contains("\"type\":\"call\"")
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(isCall)
            setTurnScreenOn(isCall)
        }
    }

    /** ذخیرهٔ JPEG در گالری (Pictures/Cyrustourist) بدون پکیج جانبی. */
    private fun saveJpegToGallery(bytes: ByteArray): Boolean {
        val name = "cyrus_" + System.currentTimeMillis() + ".jpg"
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Cyrustourist")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
            resolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return false
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return true
        }
        @Suppress("DEPRECATION")
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Cyrustourist")
        if (!dir.exists() && !dir.mkdirs()) return false
        val f = File(dir, name)
        f.outputStream().use { it.write(bytes) }
        MediaScannerConnection.scanFile(applicationContext, arrayOf(f.absolutePath), arrayOf("image/jpeg"), null)
        return true
    }

    /**
     * کپی فایل دریافتی (جابه‌جایی فایل بدون اینترنت) در پوشهٔ عمومی گوشی با جریان (stream)، بدون بارگذاری کل فایل در حافظه.
     * عکس → Pictures/Cyrustourist ، ویدیو → Movies/Cyrustourist ، بقیه → Download/Cyrustourist.
     * خروجی: "gallery" یا "downloads"؛ در شکست null.
     */
    private fun saveFileToPublic(path: String, rawName: String, mime: String): String? {
        val src = File(path)
        if (!src.exists()) return null
        val name = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim().ifEmpty { "file" }
        val isImg = mime.startsWith("image/")
        val isVid = mime.startsWith("video/")
        val kind = if (isImg || isVid) "gallery" else "downloads"
        if (Build.VERSION.SDK_INT >= 29) {
            val collection = when {
                isImg -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                isVid -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI
            }
            val folder = when {
                isImg -> Environment.DIRECTORY_PICTURES
                isVid -> Environment.DIRECTORY_MOVIES
                else -> Environment.DIRECTORY_DOWNLOADS
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, folder + "/Cyrustourist")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(collection, values) ?: return null
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { it.copyTo(out, 256 * 1024) }
                } ?: return null
            } catch (e: Throwable) {
                try { resolver.delete(uri, null, null) } catch (_: Throwable) {}
                return null
            }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return kind
        }
        @Suppress("DEPRECATION")
        val base = Environment.getExternalStoragePublicDirectory(
            when {
                isImg -> Environment.DIRECTORY_PICTURES
                isVid -> Environment.DIRECTORY_MOVIES
                else -> Environment.DIRECTORY_DOWNLOADS
            }
        )
        val dir = File(base, "Cyrustourist")
        if (!dir.exists() && !dir.mkdirs()) return null
        var dest = File(dir, name)
        var n = 1
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        while (dest.exists()) {
            dest = File(dir, stem + " (" + n + ")" + ext)
            n++
        }
        src.inputStream().use { input -> dest.outputStream().use { input.copyTo(it, 256 * 1024) } }
        MediaScannerConnection.scanFile(applicationContext, arrayOf(dest.absolutePath), arrayOf(mime), null)
        return kind
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // وای‌فای محلی بازی (QR برای آیفون)
        HotspotBridge(applicationContext).register(messenger)

        // کلاس آنلاین: ذخیرهٔ فیلم کلاس در گالری (مستقل)
        LiveClassSave(applicationContext).register(messenger)

        // دستهٔ تلویزیون روی «صفحهٔ دوم» (آینه/HDMI/Cast) — PadPresentation
        MethodChannel(messenger, "cyrus/pres").setMethodCallHandler { call, result ->
            when (call.method) {
                "displays" -> result.success(PadPresentation.displays(this))
                "start" -> result.success(PadPresentation.start(this))
                "hz" -> result.success(PadPresentation.hz(this).toDouble())
                "frame" -> {
                    val b = call.arguments as? ByteArray
                    if (b != null) PadPresentation.frame(b)
                    result.success(true)
                }
                "stop" -> {
                    PadPresentation.stop()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // روشن‌کردن بلوتوث و وای‌فای برای شبکهٔ آفلاین (پنجرهٔ سیستمی)
        radios = RadiosBridge(this).also { it.register(messenger) }

        // بازتاب واقعی صفحه (MediaProjection + سرور MJPEG داخلی)
        MethodChannel(messenger, "cyrus/mirror").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    mirrorAudio = call.argument<Boolean>("audio") ?: false
                    if (MirrorService.running) {
                        result.success(mirrorInfo(true, ""))
                    } else if (mirrorResult != null) {
                        result.success(mirrorInfo(false, "busy"))
                    } else {
                        try {
                            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as android.media.projection.MediaProjectionManager
                            mirrorResult = result
                            startActivityForResult(captureIntent(mpm), mirrorRequestCode)
                        } catch (e: Throwable) {
                            mirrorResult = null
                            result.success(mirrorInfo(false, "unsupported"))
                        }
                    }
                }
                "stop" -> {
                    MirrorService.stop(applicationContext)
                    result.success(true)
                }
                "status" -> result.success(mirrorInfo(MirrorService.running, ""))

                // Miracast داخلی از راه Wi‑Fi Direct (بدون نیاز به مجوز سیستمی)
                "wfdScan" -> {
                    val ms = (call.argument<Int>("ms") ?: 7000).toLong()
                    Thread {
                        val list = try { WfdP2p.scan(applicationContext, ms) } catch (e: Throwable) { ArrayList<HashMap<String, String>>() }
                        runOnUiThread { result.success(list) }
                    }.start()
                }
                "wfdStart" -> {
                    val addr = call.argument<String>("address") ?: ""
                    if (addr.isEmpty()) {
                        result.success(mirrorInfo(false, "no_address"))
                    } else if (mirrorResult != null) {
                        result.success(mirrorInfo(false, "busy"))
                    } else {
                        try {
                            if (MirrorService.running) MirrorService.stop(applicationContext)
                            mirrorAudio = false
                            mirrorWfdAddr = addr
                            WfdState.set("p2p", "")
                            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as android.media.projection.MediaProjectionManager
                            mirrorResult = result
                            startActivityForResult(captureIntent(mpm), mirrorRequestCode)
                        } catch (e: Throwable) {
                            mirrorResult = null
                            mirrorWfdAddr = null
                            result.success(mirrorInfo(false, "unsupported"))
                        }
                    }
                }
                "wfdStatus" -> {
                    val m = HashMap<String, Any>()
                    m["state"] = WfdState.state
                    m["detail"] = WfdState.detail
                    m["running"] = MirrorService.running
                    result.success(m)
                }
                "wfdStop" -> {
                    MirrorService.stop(applicationContext)
                    WfdState.set("idle", "")
                    result.success(true)
                }
                "external" -> {
                    MirrorService.setExternalMode(call.argument<Boolean>("on") ?: false)
                    result.success(true)
                }
                "frame" -> {
                    (call.arguments as? ByteArray)?.let { MirrorService.pushFrame(it) }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // فشرده‌ساز ویدیوی استوری (HEVC، روی خود گوشی)
        VideoCompressor(applicationContext).register(messenger)
        CompressorBridge(applicationContext).register(messenger)

        // قفل وای‌فای/CPU هنگام روشن‌بودن شبکه‌ی آفلاین
        MethodChannel(messenger, "cyrus/net").setMethodCallHandler { call, result ->
            when (call.method) {
                "lock" -> { netLocks(call.argument<Boolean>("on") ?: false); result.success(true) }
                else -> result.notImplemented()
            }
        }

        // تماس زنده آفلاین (آزمایشی): ضبط/پخش صدا؛ بسته‌ها از طریق Dart روی Nearby جابه‌جا می‌شوند
        val live = LiveCall(applicationContext)
        val cam = LiveCam(applicationContext)
        MethodChannel(messenger, "cyrus/livecall").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> result.success(live.start())
                "stop" -> {
                    live.stop()
                    result.success(true)
                }
                "play" -> {
                    val b = call.argument<ByteArray>("bytes")
                    if (b != null) live.play(b)
                    result.success(true)
                }
                "mute" -> {
                    live.setMuted(call.argument<Boolean>("on") ?: false)
                    result.success(true)
                }
                "speaker" -> {
                    live.setSpeaker(call.argument<Boolean>("on") ?: false)
                    result.success(true)
                }
                "camStart" -> {
                    val ok = cam.start(
                        call.argument<Boolean>("front") ?: true,
                        call.argument<Int>("w") ?: 640,
                        call.argument<Int>("h") ?: 480,
                        call.argument<Int>("fps") ?: 10,
                        call.argument<Int>("q") ?: 45
                    )
                    result.success(ok)
                }
                "camQ" -> {
                    cam.setQuality(call.argument<Int>("q") ?: 45)
                    result.success(true)
                }
                "camStop" -> {
                    cam.stop()
                    result.success(true)
                }
                "screen" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "cyrus/livecall/cam").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                cam.setSink(events)
            }

            override fun onCancel(arguments: Any?) {
                cam.setSink(null)
            }
        })
        EventChannel(messenger, "cyrus/livecall/mic").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                live.setSink(events)
            }

            override fun onCancel(arguments: Any?) {
                live.setSink(null)
            }
        })

        MethodChannel(messenger, "cyrus/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveFile" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: "file"
                    val mime = call.argument<String>("mime") ?: "application/octet-stream"
                    if (path == null) {
                        result.error("NO_PATH", "No file path", null)
                    } else {
                        Thread {
                            val kind = try { saveFileToPublic(path, name, mime) } catch (e: Throwable) { null }
                            runOnUiThread { result.success(kind) }
                        }.start()
                    }
                }

                "appApk" -> {
                    // یک کپی از APK همین برنامه برای ارسال به گوشی دیگر (بدون اینترنت)
                    Thread {
                        val out = HashMap<String, Any>()
                        try {
                            val ai = applicationInfo
                            val splits = ai.splitSourceDirs
                            if (splits != null && splits.isNotEmpty()) {
                                // نصب از بستهٔ چندبخشی (مثل Play): APK اصلی تنهایی نصب نمی‌شود
                                out["error"] = "split"
                            } else {
                                val ver = packageManager.getPackageInfo(packageName, 0).versionName ?: "app"
                                cacheDir.listFiles()?.forEach {
                                    if (it.name.startsWith("CyrusTourist-") && it.name.endsWith(".apk")) it.delete()
                                }
                                val dst = File(cacheDir, "CyrusTourist-" + ver + ".apk")
                                File(ai.sourceDir).inputStream().use { i ->
                                    dst.outputStream().use { o -> i.copyTo(o, 256 * 1024) }
                                }
                                out["path"] = dst.absolutePath
                                out["name"] = dst.name
                                out["size"] = dst.length()
                            }
                        } catch (e: Throwable) {
                            out["error"] = "fail"
                        }
                        runOnUiThread { result.success(out) }
                    }.start()
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "cyrus/image").setMethodCallHandler { call, result ->
            when (call.method) {
                "compress" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val maxSide = call.argument<Int>("maxSide") ?: 1080
                    val target = call.argument<Int>("targetBytes") ?: 180000
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("NO_DATA", "No image bytes", null)
                    } else {
                        Thread {
                            try {
                                val out = compressJpeg(bytes, maxSide, target)
                                runOnUiThread { result.success(out) }
                            } catch (e: Throwable) {
                                runOnUiThread { result.error("COMPRESS_ERROR", e.message, null) }
                            }
                        }.start()
                    }
                }

                "saveToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("NO_DATA", "No image bytes", null)
                    } else {
                        Thread {
                            val ok = try { saveJpegToGallery(bytes) } catch (e: Throwable) { false }
                            runOnUiThread { result.success(ok) }
                        }.start()
                    }
                }

                else -> result.notImplemented()
            }
        }

        // باز کردن تنظیمات «تایپ صوتی گوگل / زبان‌ها» برای دانلود زبان فارسی تشخیص گفتار
        MethodChannel(messenger, "cyrus/radio").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "play" -> {
                        RadioService.play(applicationContext, call.argument<String>("url")!!, call.argument<String>("name") ?: "")
                        result.success(null)
                    }
                    "stop" -> {
                        RadioService.stop(applicationContext)
                        result.success(null)
                    }
                    "status" -> result.success(mapOf("state" to RadioService.state, "url" to RadioService.url, "name" to RadioService.name))
                    "headset" -> {
                        // jack = ورودی قدیمی ۳٫۵ میلی‌متری، usb = هندزفری تایپ‌سی
                        val am = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                        val types = am.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
                        result.success(
                            when {
                                types.any { it == android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET || it == android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES } -> "jack"
                                Build.VERSION.SDK_INT >= 26 && types.contains(android.media.AudioDeviceInfo.TYPE_USB_HEADSET) -> "usb"
                                else -> "none"
                            }
                        )
                    }
                    "openFm" -> {
                        val intent = listOf(
                            "com.android.fmradio",
                            "com.sec.android.app.fm",
                            "com.miui.fm",
                            "com.mediatek.fmradio",
                            "com.caf.fmradio",
                            "com.huawei.android.FMRadio",
                            "com.motorola.fmplayer",
                            "com.transsion.fmradio",
                        ).firstNotNullOfOrNull { packageManager.getLaunchIntentForPackage(it) }
                        if (intent != null) startActivity(intent)
                        result.success(intent != null)
                    }
                    "usbDevices" -> {
                        val usb = getSystemService(Context.USB_SERVICE) as android.hardware.usb.UsbManager
                        result.success(usb.deviceList.values.map {
                            val id = String.format("%04x:%04x", it.vendorId, it.productId)
                            val kind = if (id == "0bda:2832" || id == "0bda:2838") "RTL-SDR" else (it.productName ?: "USB")
                            "$kind ($id)"
                        })
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("radio", e.message, null)
            }
        }

        MethodChannel(messenger, "cyrus/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "openVoiceSettings" -> {
                    val attempts = listOf(
                        Intent("android.settings.VOICE_INPUT_SETTINGS"),
                        Intent(Settings.ACTION_INPUT_METHOD_SETTINGS),
                        Intent(Settings.ACTION_LOCALE_SETTINGS),
                        Intent(Settings.ACTION_SETTINGS)
                    )
                    var opened = false
                    for (i in attempts) {
                        try {
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            opened = true
                            break
                        } catch (e: Exception) {
                            // سراغ گزینه‌ی بعدی می‌رویم
                        }
                    }
                    result.success(opened)
                }

                // باز کردن صفحهٔ Cast / Smart View / Screen Mirroring برای نمایش روی تلویزیون
                // تمام مسیرهای شناخته‌شدهٔ اندروید و برندها را به‌ترتیب امتحان می‌کند.
                "openCastSettings" -> {
                    val castAttempts = ArrayList<Intent>()
                    val isLg = (Build.MANUFACTURER ?: "").lowercase().contains("lg")
                    if (isLg) {
                        // ال‌جی: اینتنت CAST_SETTINGS پنجرهٔ «Connecting to last used device…» را باز می‌کند
                        // و به تلویزیونِ قبلی گیر می‌کند. به‌جایش صفحهٔ لیست Miracast / Screen Share را باز می‌کنیم.
                        castAttempts.add(Intent("android.settings.WIFI_DISPLAY_SETTINGS"))
                        castAttempts.add(Intent().setClassName("com.android.settings", "com.android.settings.Settings\$WifiDisplaySettingsActivity"))
                        castAttempts.add(Intent().setClassName("com.android.settings", "com.android.settings.wifi.display.WifiDisplaySettings"))
                        castAttempts.addAll(findCastActivities(true))
                    }
                    castAttempts.add(Intent("android.settings.CAST_SETTINGS"))
                    castAttempts.add(Intent().setClassName("com.android.settings", "com.android.settings.Settings\$WifiDisplaySettingsActivity"))
                    castAttempts.add(Intent().setClassName("com.android.settings", "com.android.settings.wifi.display.WifiDisplaySettings"))
                    castAttempts.add(Intent("android.settings.WIFI_DISPLAY_SETTINGS"))
                    // سامسونگ (Smart View)
                    castAttempts.add(Intent().setClassName("com.samsung.android.smartmirroring", "com.samsung.android.smartmirroring.SmartMirroringActivity"))
                    castAttempts.add(Intent().setClassName("com.samsung.android.app.smartmirroring", "com.samsung.android.app.smartmirroring.SmartMirroringActivity"))
                    // شیائومی / پوکو (Cast / Wireless display)
                    castAttempts.add(Intent().setClassName("com.milink.service", "com.miui.circulate.world.CirculateActivity"))
                    castAttempts.add(Intent().setClassName("com.android.settings", "com.android.settings.Settings\$CastSettingsActivity"))
                    // هواوی / آنر (Wireless Projection)
                    castAttempts.add(Intent("com.huawei.android.wfd.action.WIFI_DISPLAY"))
                    castAttempts.add(Intent().setClassName("com.huawei.android.projectionscreen", "com.huawei.android.projectionscreen.MainActivity"))
                    // اوپو / ریلمی / وان‌پلاس
                    castAttempts.add(Intent().setClassName("com.coloros.cast", "com.coloros.cast.CastActivity"))
                    castAttempts.add(Intent().setClassName("com.oplus.cast", "com.oplus.cast.CastActivity"))
                    var kind = "none"
                    for (i in castAttempts) {
                        try {
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            kind = "cast"
                            break
                        } catch (e: Exception) {
                            // سراغ گزینهٔ بعدی می‌رویم
                        }
                    }
                    if (kind == "none") {
                        try {
                            val i = Intent(Settings.ACTION_WIRELESS_SETTINGS)
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            kind = "settings"
                        } catch (e: Exception) {
                            // هیچ‌کدام باز نشد
                        }
                    }
                    result.success(kind)
                }

                // جستجوی تلویزیون‌های Miracast / Wireless Display از طریق MediaRouter سیستم
                "scanMiracast" -> {
                    val ms = (call.argument<Int>("ms") ?: 5000).toLong()
                    try {
                        val mr = getSystemService(Context.MEDIA_ROUTER_SERVICE) as android.media.MediaRouter
                        val cb = object : android.media.MediaRouter.SimpleCallback() {}
                        val type = android.media.MediaRouter.ROUTE_TYPE_LIVE_VIDEO
                        val flag = android.media.MediaRouter.CALLBACK_FLAG_PERFORM_ACTIVE_SCAN
                        mr.addCallback(type, cb, flag)
                        android.os.Handler(mainLooper).postDelayed({
                            val names = ArrayList<String>()
                            try {
                                val def = mr.getDefaultRoute()
                                for (n in 0 until mr.routeCount) {
                                    val r = mr.getRouteAt(n)
                                    if (r == def) continue
                                    if ((r.supportedTypes and type) == 0) continue
                                    val nm = r.getName(this@MainActivity)?.toString() ?: continue
                                    if (nm.isNotBlank() && !names.contains(nm)) names.add(nm)
                                }
                            } catch (e: Throwable) {}
                            try { mr.removeCallback(cb) } catch (e: Throwable) {}
                            result.success(names)
                        }, ms)
                    } catch (e: Throwable) {
                        result.success(ArrayList<String>())
                    }
                }

                // اتصال مستقیم به تلویزیون Miracast از طرف خود برنامه (MediaRouter سیستم).
                // بعضی گوشی‌ها اجازه نمی‌دهند (SecurityException)؛ آن‌وقت ok=false برمی‌گردد
                // و برنامه خودکار به بازتاب نرم‌افزاری (وای‌فای/هات‌اسپات) می‌رود.
                "connectMiracast" -> {
                    val want = (call.argument<String>("name") ?: "").trim()
                    val timeout = (call.argument<Int>("ms") ?: 20000).toLong()
                    val out = HashMap<String, Any>()
                    var replied = false
                    fun reply(ok: Boolean, err: String) {
                        if (replied) return
                        replied = true
                        out["ok"] = ok
                        out["error"] = err
                        result.success(out)
                    }
                    try {
                        val mr = getSystemService(Context.MEDIA_ROUTER_SERVICE) as android.media.MediaRouter
                        val type = android.media.MediaRouter.ROUTE_TYPE_LIVE_VIDEO
                        val cb = object : android.media.MediaRouter.SimpleCallback() {}
                        mr.addCallback(type, cb, android.media.MediaRouter.CALLBACK_FLAG_PERFORM_ACTIVE_SCAN)
                        val h = android.os.Handler(mainLooper)
                        val t0 = System.currentTimeMillis()
                        var selected = false
                        fun findRoute(): android.media.MediaRouter.RouteInfo? {
                            val def = mr.getDefaultRoute()
                            for (n in 0 until mr.routeCount) {
                                val r = mr.getRouteAt(n)
                                if (r == def || (r.supportedTypes and type) == 0) continue
                                val nm = r.getName(this@MainActivity)?.toString() ?: continue
                                if (nm == want) return r
                            }
                            return null
                        }
                        fun finish(ok: Boolean, err: String) {
                            try { mr.removeCallback(cb) } catch (e: Throwable) {}
                            reply(ok, err)
                        }
                        val tick = object : Runnable {
                            override fun run() {
                                try {
                                    val r = findRoute()
                                    if (r == null) {
                                        if (System.currentTimeMillis() - t0 > timeout) finish(false, "not_found") else h.postDelayed(this, 700)
                                        return
                                    }
                                    if (!selected) {
                                        selected = true
                                        try {
                                            mr.selectRoute(type, r)
                                        } catch (e: SecurityException) {
                                            finish(false, "permission"); return
                                        } catch (e: Throwable) {
                                            finish(false, "select_failed"); return
                                        }
                                    }
                                    val connected = (mr.getSelectedRoute(type) == r) && !r.isConnecting && r.presentationDisplay != null
                                    if (connected) { finish(true, ""); return }
                                    if (System.currentTimeMillis() - t0 > timeout) {
                                        finish(false, if (r.isConnecting) "timeout" else "not_connected")
                                    } else h.postDelayed(this, 700)
                                } catch (e: Throwable) {
                                    finish(false, "error")
                                }
                            }
                        }
                        h.post(tick)
                    } catch (e: Throwable) {
                        reply(false, "unsupported")
                    }
                }

                "disconnectMiracast" -> {
                    try {
                        val mr = getSystemService(Context.MEDIA_ROUTER_SERVICE) as android.media.MediaRouter
                        mr.selectRoute(android.media.MediaRouter.ROUTE_TYPE_LIVE_VIDEO, mr.getDefaultRoute())
                    } catch (e: Throwable) {}
                    result.success(true)
                }

                // وضعیت وای‌فای گوشی: وصل‌بودن و باند (۲٫۴ یا ۵ گیگاهرتز)
                // Miracast به Wi‑Fi Direct نیاز دارد؛ اگر گوشی آن را ندارد، میرکست ندارد.
                "wifiDirect" -> {
                    result.success(packageManager.hasSystemFeature("android.hardware.wifi.direct"))
                }

                "wifiInfo" -> {
                    val m = HashMap<String, Any>()
                    try {
                        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        val info = wm.connectionInfo
                        val on = wm.isWifiEnabled && info != null && info.networkId != -1
                        m["connected"] = on
                        m["freq"] = if (on) info.frequency else 0
                        m["speed"] = if (on) info.linkSpeed else 0
                    } catch (e: Throwable) {
                        m["connected"] = false
                        m["freq"] = 0
                    }
                    result.success(m)
                }

                // قفل چندپخشی (Multicast) برای کشف دستگاه‌ها با SSDP / mDNS
                "multicastLock" -> {
                    try {
                        val on = call.argument<Boolean>("on") ?: false
                        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        if (on) {
                            if (mcastLock == null) mcastLock = wm.createMulticastLock("cyrus_tv_discovery")
                            mcastLock?.setReferenceCounted(false)
                            mcastLock?.acquire()
                        } else {
                            if (mcastLock?.isHeld == true) mcastLock?.release()
                        }
                        result.success(true)
                    } catch (e: Throwable) {
                        result.success(false)
                    }
                }

                else -> result.notImplemented()
            }
        }

        // مجوز میکروفن/دوربین: وضعیت، درخواست، و باز کردن تنظیمات برنامه
        MethodChannel(messenger, "cyrus/perm").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    val keys = call.argument<List<String>>("perms") ?: emptyList()
                    val out = HashMap<String, String>()
                    for (k in keys) {
                        val p = permName(k) ?: continue
                        out[k] = if (permGranted(p)) "granted" else "denied"
                    }
                    result.success(out)
                }
                "request" -> {
                    val keys = call.argument<List<String>>("perms") ?: emptyList()
                    val missing = keys.mapNotNull { permName(it) }.filter { !permGranted(it) }
                    if (missing.isEmpty()) {
                        result.success(permSnapshot(keys))
                    } else if (permResult != null) {
                        result.error("BUSY", "permission request in progress", null)
                    } else {
                        permResult = result
                        permAsked = keys
                        ActivityCompat.requestPermissions(this, missing.toTypedArray(), permRequestCode)
                    }
                }
                "openAppSettings" -> {
                    try {
                        val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + packageName))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // صداهای تماس (بوق انتظار / بوق وصل شدن / زنگ) و مسیر صدا (گوشی / بلندگو)
        MethodChannel(messenger, "cyrus/callaudio").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "enterCall" -> {
                        audio().enterCall()
                        result.success(true)
                    }

                    "leaveCall" -> {
                        audio().leaveCall()
                        result.success(true)
                    }

                    "setSpeaker" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        result.success(audio().setSpeaker(on))
                    }

                    "tone" -> {
                        audio().playTone(call.argument<String>("kind") ?: "")
                        result.success(true)
                    }

                    "stopTone" -> {
                        audio().stopTone()
                        result.success(true)
                    }

                    "startRing" -> {
                        audio().startRing()
                        result.success(true)
                    }

                    "stopRing" -> {
                        audio().stopRing()
                        result.success(true)
                    }

                    "stopAll" -> {
                        audio().stopAll()
                        result.success(true)
                    }

                    "canFullScreen" -> result.success(audio().canFullScreen())

                    "openFullScreenSettings" -> {
                        var opened = false
                        if (Build.VERSION.SDK_INT >= 34) {
                            try {
                                val i = Intent(
                                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                    Uri.parse("package:" + packageName)
                                )
                                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(i)
                                opened = true
                            } catch (e: Exception) {
                                opened = false
                            }
                        }
                        result.success(opened)
                    }

                    else -> result.notImplemented()
                }
            } catch (e: Throwable) {
                result.error("CALL_AUDIO_ERROR", e.message, null)
            }
        }

        MethodChannel(messenger, "cyrus/torch").setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(findTorchCameraId() != null)

                "setTorch" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    try {
                        val cameraId = findTorchCameraId()
                        if (cameraId == null) {
                            result.error("NO_FLASH", "Flashlight not available", null)
                        } else {
                            val manager =
                                getSystemService(Context.CAMERA_SERVICE) as CameraManager
                            manager.setTorchMode(cameraId, on)
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("TORCH_ERROR", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "cyrus/compass").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sensorManager =
                        getSystemService(Context.SENSOR_SERVICE) as SensorManager
                    val sensor = sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)

                    if (sensor == null) {
                        events?.error("NO_SENSOR", "Compass sensor not available", null)
                        return
                    }

                    val rotation = FloatArray(9)
                    val remapped = FloatArray(9)
                    val orientation = FloatArray(3)

                    val listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            SensorManager.getRotationMatrixFromVector(rotation, event.values)
                            SensorManager.getOrientation(rotation, orientation)

                            // گوشی صاف (روی کف دست) یا عمودی (مثل هنگام راه رفتن)
                            if (Math.abs(orientation[1]) > 0.9f) {
                                SensorManager.remapCoordinateSystem(
                                    rotation,
                                    SensorManager.AXIS_X,
                                    SensorManager.AXIS_Z,
                                    remapped
                                )
                                SensorManager.getOrientation(remapped, orientation)
                            }

                            var degrees = Math.toDegrees(orientation[0].toDouble())
                            if (degrees < 0) degrees += 360.0
                            events?.success(degrees)
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }

                    sensorListener = listener
                    sensorManager.registerListener(
                        listener,
                        sensor,
                        SensorManager.SENSOR_DELAY_UI
                    )
                }

                override fun onCancel(arguments: Any?) {
                    stopCompass()
                }
            }
        )
    }

    override fun onDestroy() {
        // با خروج از برنامه (دکمهٔ برگشت)، بازتاب و Wi‑Fi Direct خاموش شود؛ چرخش صفحه (isFinishing=false) را قطع نمی‌کند
        if (isFinishing) {
            try { MirrorService.stop(applicationContext) } catch (_: Throwable) {}
            WfdState.set("idle", "")
        }
        netLocks(false)
        stopCompass()
        try {
            callAudio?.stopAll()
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }

    private fun stopCompass() {
        val listener = sensorListener ?: return
        val sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        sensorManager.unregisterListener(listener)
        sensorListener = null
    }

    /**
     * عکس را می‌خواند، جهت EXIF را اعمال می‌کند، ضلع بلند را به maxSide می‌رساند و
     * کیفیت JPEG را آن‌قدر پایین می‌آورد تا حجم از targetBytes کمتر شود
     * (اگر لازم بود ابعاد هم کوچک‌تر می‌شود، تا حداقل ۴۸۰ پیکسل).
     */
    private fun compressJpeg(src: ByteArray, maxSide: Int, targetBytes: Int): ByteArray {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(src, 0, src.size, bounds)
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        var sample = 1
        while (longest / (sample * 2) >= maxSide) sample *= 2

        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = BitmapFactory.decodeByteArray(src, 0, src.size, opts)
            ?: throw IllegalStateException("decode failed")

        var degrees = 0f
        if (Build.VERSION.SDK_INT >= 24) {
            try {
                val exif = ExifInterface(ByteArrayInputStream(src))
                degrees = when (exif.getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL
                )) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                    ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                    else -> 0f
                }
            } catch (e: Exception) {
                degrees = 0f
            }
        }

        var base = decoded
        if (degrees != 0f) {
            val m = Matrix()
            m.postRotate(degrees)
            base = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, m, true)
            if (base !== decoded) decoded.recycle()
        }

        var side = maxSide
        var quality = 82
        var best: ByteArray? = null
        while (true) {
            val cur = scaleToSide(base, side)
            val bos = ByteArrayOutputStream()
            cur.compress(Bitmap.CompressFormat.JPEG, quality, bos)
            if (cur !== base) cur.recycle()
            val data = bos.toByteArray()
            best = data
            if (data.size <= targetBytes) break
            quality -= 8
            if (quality < 45) {
                if (side <= 480) break
                side = (side * 0.85f).toInt().coerceAtLeast(480)
                quality = 75
            }
        }
        base.recycle()
        return best ?: src
    }

    private fun scaleToSide(bmp: Bitmap, maxSide: Int): Bitmap {
        val longest = maxOf(bmp.width, bmp.height)
        if (longest <= maxSide) return bmp
        val ratio = maxSide.toFloat() / longest.toFloat()
        val w = (bmp.width * ratio).toInt().coerceAtLeast(1)
        val h = (bmp.height * ratio).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bmp, w, h, true)
    }

    private fun findTorchCameraId(): String? {
        return try {
            val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            var fallback: String? = null

            for (id in manager.cameraIdList) {
                val characteristics = manager.getCameraCharacteristics(id)
                val hasFlash =
                    characteristics.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true

                if (!hasFlash) continue

                val facing = characteristics.get(CameraCharacteristics.LENS_FACING)
                if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                    return id
                }
                if (fallback == null) fallback = id
            }

            fallback
        } catch (e: Exception) {
            null
        }
    }
}
