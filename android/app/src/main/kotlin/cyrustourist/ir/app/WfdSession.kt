package cyrustourist.ir.app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.net.wifi.WifiManager
import android.net.wifi.WpsInfo
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pDevice
import android.net.wifi.p2p.WifiP2pInfo
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import java.io.ByteArrayOutputStream
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** وضعیت Miracast داخلی برنامه (برای نمایش در Dart). state: idle | p2p | rtsp | streaming | failed | ended */
object WfdState {
    @Volatile var state = "idle"
    @Volatile var detail = ""
    fun set(s: String, d: String) {
        state = s
        detail = d
    }
}

/** پیدا کردن تلویزیون‌های Miracast از راه Wi‑Fi Direct (مجوز سیستمی لازم ندارد). */
object WfdP2p {
    private const val TAG = "CyrusWfd"

    fun manager(ctx: Context): WifiP2pManager? =
        ctx.applicationContext.getSystemService(Context.WIFI_P2P_SERVICE) as? WifiP2pManager

    /** تلویزیون/نمایشگر = دستگاه با نوع اصلی «۷» (Displays) در Wi‑Fi Direct. */
    fun isDisplay(d: WifiP2pDevice): Boolean = (d.primaryDeviceType ?: "").startsWith("7-")

    /** اطلاعات «من فرستندهٔ Wi‑Fi Display هستم» را (اندروید ۱۳+ و در صورت اجازهٔ سیستم) به بستهٔ Wi‑Fi Direct اضافه می‌کند. */
    fun advertiseSource(mgr: WifiP2pManager, ch: WifiP2pManager.Channel) {
        if (Build.VERSION.SDK_INT < 33) return
        try {
            // IE فروشنده (۲۲۱) با OUI اتحادیهٔ Wi‑Fi (50‑6F‑9A) نوع 0x0A (WFD)؛ زیرعنصر ۰: نوع دستگاه=فرستنده، پورت ۷۲۳۶
            val payload = byteArrayOf(
                0x50, 0x6F, 0x9A.toByte(), 0x0A,
                0x00, 0x00, 0x06, 0x00, 0x10, 0x1C, 0x44, 0x00, 0x32
            )
            val ieCls = Class.forName("android.net.wifi.ScanResult\$InformationElement")
            val ctor = ieCls.getConstructor(Int::class.javaPrimitiveType, Int::class.javaPrimitiveType, ByteArray::class.java)
            val ie = ctor.newInstance(221, 0, payload)
            val list = java.util.ArrayList<Any>()
            list.add(ie)
            val m = WifiP2pManager::class.java.getMethod(
                "setVendorElements",
                WifiP2pManager.Channel::class.java,
                java.util.List::class.java,
                WifiP2pManager.ActionListener::class.java
            )
            m.invoke(mgr, ch, list, noop())
        } catch (e: Throwable) {
            Log.d(TAG, "vendor IE not set: $e")
        }
    }

    fun noop(): WifiP2pManager.ActionListener = object : WifiP2pManager.ActionListener {
        override fun onSuccess() {}
        override fun onFailure(reason: Int) {}
    }

    /** اکشن همگام: true یعنی موفق. */
    fun action(block: (WifiP2pManager.ActionListener) -> Unit, waitMs: Long = 8000): Boolean {
        val latch = CountDownLatch(1)
        var ok = false
        try {
            block(object : WifiP2pManager.ActionListener {
                override fun onSuccess() {
                    ok = true
                    latch.countDown()
                }

                override fun onFailure(reason: Int) {
                    latch.countDown()
                }
            })
        } catch (e: Throwable) {
            return false
        }
        latch.await(waitMs, TimeUnit.MILLISECONDS)
        return ok
    }

    /** جستجوی تلویزیون‌ها؛ روی نخ پس‌زمینه صدا بزنید. خروجی: فهرست {name, address}. */
    fun scan(ctx: Context, ms: Long): ArrayList<HashMap<String, String>> {
        val out = ArrayList<HashMap<String, String>>()
        val mgr = manager(ctx) ?: return out
        val ch = mgr.initialize(ctx.applicationContext, Looper.getMainLooper(), null) ?: return out
        val found = LinkedHashMap<String, WifiP2pDevice>()
        try {
            action({ l -> mgr.discoverPeers(ch, l) })
            val end = System.currentTimeMillis() + ms
            while (System.currentTimeMillis() < end) {
                Thread.sleep(900)
                val latch = CountDownLatch(1)
                try {
                    mgr.requestPeers(ch) { list ->
                        for (d in list.deviceList) found[d.deviceAddress] = d
                        latch.countDown()
                    }
                } catch (e: Throwable) {
                    latch.countDown()
                }
                latch.await(1, TimeUnit.SECONDS)
            }
            try { mgr.stopPeerDiscovery(ch, noop()) } catch (_: Throwable) {}
        } catch (e: Throwable) {
            Log.d(TAG, "scan: $e")
        }
        for (d in found.values) {
            if (!isDisplay(d)) continue
            val m = HashMap<String, String>()
            m["name"] = d.deviceName ?: ""
            m["address"] = d.deviceAddress ?: ""
            out.add(m)
        }
        return out
    }
}

/**
 * یک نشست Miracast: اتصال Wi‑Fi Direct ← RTSP روی پورت ۷۲۳۶ ← رمزگذار H.264 ← MPEG‑TS روی RTP/UDP.
 * همهٔ مراحل در همین کلاس و روی نخ‌های پس‌زمینه انجام می‌شود؛ وضعیت در [WfdState].
 */
class WfdSession(
    private val ctx: Context,
    private val projection: MediaProjection,
    private val address: String,
    private val handler: Handler,
    private val onFinished: () -> Unit
) {
    private val tag = "CyrusWfd"
    @Volatile private var stopped = false
    @Volatile private var streaming = false
    private val rtspStarted = AtomicBoolean(false)
    private var mgr: WifiP2pManager? = null
    private var ch: WifiP2pManager.Channel? = null
    private var listen: ServerSocket? = null
    private var rtsp: WfdRtsp? = null
    private var udp: DatagramSocket? = null
    private var enc: MediaCodec? = null
    private var vd: VirtualDisplay? = null
    private var inputSurface: android.view.Surface? = null
    private var muxer = TsMuxer(false)
    private val finishing = AtomicBoolean(false)

    // ----- هم‌زمانی تصویر و صدا: هر دو روی یک ساعت (MONOTONIC) و یک قفل ارسال -----
    private val sendLock = Any()
    private var t0Us = 0L
    private var lastPsi = 0L
    private var lastVidPts = 0L
    private var aRec: AudioRecord? = null
    private var aEnc: MediaCodec? = null
    private var wifiLock: WifiManager.WifiLock? = null

    private companion object {
        /** تأخیر ثابت نمایش (۱۰۰ میلی‌ثانیه) که به PTS صدا و تصویر یکسان اضافه می‌شود. */
        const val DELAY90 = 9000L
        /** PTS هر فریم دست‌کم این‌قدر جلوتر از ساعت ارسال باشد تا تلویزیون آن را «دیررس» حساب نکند. */
        const val AHEAD90 = 3600L
    }

    private fun nowUs(): Long = System.nanoTime() / 1000L
    private fun rel90(us: Long): Long = (us - t0Us) * 9L / 100L

    fun start() {
        val t = Thread({ runMain() }, "wfd-main")
        t.isDaemon = true
        t.start()
    }

    fun stop() {
        finish("stopped", true)
    }

    private fun runMain() {
        try {
            WfdState.set("p2p", "")
            // وای‌فای در حالت «کم‌تأخیر»؛ بدون آن اندروید برای صرفه‌جویی بسته‌ها را دسته‌ای می‌فرستد و تصویر کند می‌شود
            try {
                val wm = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF
                val wl = wm.createWifiLock(mode, "cyrus_wfd")
                wl.setReferenceCounted(false)
                wl.acquire()
                wifiLock = wl
            } catch (_: Throwable) {
            }
            val m = WfdP2p.manager(ctx)
            if (m == null) {
                finish("no_wifi_direct", false)
                return
            }
            mgr = m
            val c = m.initialize(ctx.applicationContext, Looper.getMainLooper(), null)
            if (c == null) {
                finish("no_wifi_direct", false)
                return
            }
            ch = c

            // ۱) اول گوش می‌دهیم تا اگر تلویزیون بلافاصله وصل شد، جا نماند
            val ss = ServerSocket()
            ss.reuseAddress = true
            ss.bind(InetSocketAddress(7236))
            listen = ss
            val acc = Thread({
                try {
                    while (!stopped) {
                        val s = ss.accept()
                        startRtsp(s)
                    }
                } catch (_: Throwable) {
                }
            }, "wfd-accept")
            acc.isDaemon = true
            acc.start()

            // ۲) اتصال Wi‑Fi Direct
            WfdP2p.advertiseSource(m, c)
            // اگر کاربر خودش از قبل (از تنظیمات گوشی) به تلویزیون وصل شده، همان گروه را نگه می‌داریم:
            // قطع و وصل دوباره هم وقت می‌گیرد، هم دوباره روی تلویزیون «قبول» می‌خواهد.
            val pre = peekGroup(m, c)
            var found: WifiP2pInfo? = if (pre != null && pre.groupFormed && !pre.isGroupOwner) pre else null
            if (found != null) {
                WfdState.set("p2p", "reuse")
            } else {
                WfdP2p.action({ l -> m.removeGroup(c, l) }, 3000)
                val cfg = WifiP2pConfig()
                cfg.deviceAddress = address
                cfg.wps.setup = WpsInfo.PBC
                try { cfg.groupOwnerIntent = 0 } catch (_: Throwable) {}
                // تلویزیون باید در فهرست همتاهای فعلی باشد وگرنه connect فوراً شکست می‌خورد؛ پس دوباره پیدایش می‌کنیم و تا ۳ بار تلاش می‌کنیم
                var lastReason = -1
                var connected = false
                for (attempt in 0 until 3) {
                    if (stopped) return
                    WfdState.set("p2p", "try$attempt")
                    waitPeer(m, c, 9000)
                    lastReason = tryConnect(m, c, cfg)
                    Log.d(tag, "connect attempt $attempt -> $lastReason")
                    if (lastReason == 100) { connected = true; break }
                    // مشغول/خطا: پاکسازی کامل و کمی صبر
                    try { WfdP2p.action({ l -> m.cancelConnect(c, l) }, 1500) } catch (_: Throwable) {}
                    try { WfdP2p.action({ l -> m.stopPeerDiscovery(c, l) }, 1500) } catch (_: Throwable) {}
                    try { WfdP2p.action({ l -> m.removeGroup(c, l) }, 2000) } catch (_: Throwable) {}
                    Thread.sleep(1500)
                }
                if (!connected) {
                    finish("p2p_refused:$lastReason", false)
                    return
                }
                found = waitGroup(m, c, 50000)
                if (found == null) {
                    finish("p2p_timeout", false)
                    return
                }
            }
            val info: WifiP2pInfo = found ?: return
            WfdState.set("rtsp", "")

            // ۳) تلویزیون معمولاً خودش وصل می‌شود؛ اگر نشد، ما به پورت ۷۲۳۶ او وصل می‌شویم
            val t0 = System.currentTimeMillis()
            while (!stopped && !rtspStarted.get() && System.currentTimeMillis() - t0 < 6000) Thread.sleep(200)
            if (!rtspStarted.get() && !stopped) {
                val go = info.groupOwnerAddress?.hostAddress
                if (!info.isGroupOwner && go != null) {
                    try {
                        val s = Socket()
                        s.connect(InetSocketAddress(go, 7236), 5000)
                        startRtsp(s)
                    } catch (e: Throwable) {
                        Log.d(tag, "outbound rtsp failed: $e")
                    }
                }
            }
            val t1 = System.currentTimeMillis()
            while (!stopped && !streaming && System.currentTimeMillis() - t1 < 30000) Thread.sleep(200)
            if (!stopped && !streaming) finish(if (rtspStarted.get()) "rtsp_timeout" else "no_sink_connection", false)
        } catch (e: SecurityException) {
            finish("permission", false)
        } catch (e: Throwable) {
            finish("error:" + (e.message ?: e.javaClass.simpleName), false)
        }
    }

    /** یک بار connect؛ 100 = موفق، وگرنه کد WifiP2pManager (0 خطا، 1 پشتیبانی نمی‌شود، 2 مشغول) یا -1 بدون پاسخ، -3 استثنا. */
    private fun tryConnect(m: WifiP2pManager, c: WifiP2pManager.Channel, cfg: WifiP2pConfig): Int {
        val latch = CountDownLatch(1)
        val res = IntArray(1) { -1 }
        try {
            m.connect(c, cfg, object : WifiP2pManager.ActionListener {
                override fun onSuccess() { res[0] = 100; latch.countDown() }
                override fun onFailure(reason: Int) { res[0] = reason; latch.countDown() }
            })
        } catch (e: SecurityException) {
            throw e
        } catch (e: Throwable) {
            return -3
        }
        latch.await(10, TimeUnit.SECONDS)
        return res[0]
    }

    /** discoverPeers و صبر تا تلویزیون هدف در فهرست دیده شود (حداکثر ms). */
    private fun waitPeer(m: WifiP2pManager, c: WifiP2pManager.Channel, ms: Long): Boolean {
        WfdP2p.action({ l -> m.discoverPeers(c, l) }, 3000)
        val end = System.currentTimeMillis() + ms
        while (!stopped && System.currentTimeMillis() < end) {
            val latch = CountDownLatch(1)
            var seen = false
            try {
                m.requestPeers(c) { list ->
                    for (d in list.deviceList) if (d.deviceAddress.equals(address, true)) seen = true
                    latch.countDown()
                }
            } catch (e: SecurityException) {
                throw e
            } catch (e: Throwable) {
                latch.countDown()
            }
            latch.await(1, TimeUnit.SECONDS)
            if (seen) return true
            Thread.sleep(700)
        }
        return false
    }

    /** وضعیت فعلی گروه Wi‑Fi Direct (بدون انتظار)؛ null اگر پاسخی نیامد. */
    private fun peekGroup(m: WifiP2pManager, c: WifiP2pManager.Channel): WifiP2pInfo? {
        val latch = CountDownLatch(1)
        var res: WifiP2pInfo? = null
        try {
            m.requestConnectionInfo(c) { i ->
                res = i
                latch.countDown()
            }
        } catch (e: SecurityException) {
            throw e
        } catch (e: Throwable) {
            latch.countDown()
        }
        latch.await(1500, TimeUnit.MILLISECONDS)
        return res
    }

    private fun waitGroup(m: WifiP2pManager, c: WifiP2pManager.Channel, ms: Long): WifiP2pInfo? {
        val end = System.currentTimeMillis() + ms
        while (!stopped && System.currentTimeMillis() < end) {
            val latch = CountDownLatch(1)
            var res: WifiP2pInfo? = null
            try {
                m.requestConnectionInfo(c) { i ->
                    res = i
                    latch.countDown()
                }
            } catch (e: Throwable) {
                latch.countDown()
            }
            latch.await(1, TimeUnit.SECONDS)
            val r = res
            if (r != null && r.groupFormed) return r
            Thread.sleep(600)
        }
        return null
    }

    private fun startRtsp(s: Socket) {
        if (!rtspStarted.compareAndSet(false, true)) {
            try { s.close() } catch (_: Throwable) {}
            return
        }
        try {
            val du = DatagramSocket()
            udp = du
            val myIp = s.localAddress.hostAddress ?: "192.168.49.1"
            val r = WfdRtsp(
                s, myIp, du.localPort,
                { msg -> Log.d(tag, msg) },
                { ip, port, plan -> startStreaming(ip, port, plan) },
                { requestKeyFrame() },
                { why -> finish(if (streaming) "ended:$why" else "rtsp:$why", false) }
            )
            rtsp = r
            val t = Thread({ r.run() }, "wfd-rtsp")
            t.isDaemon = true
            t.start()
        } catch (e: Throwable) {
            finish("error:" + (e.message ?: e.javaClass.simpleName), false)
        }
    }

    private fun requestKeyFrame() {
        try {
            val b = Bundle()
            b.putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0)
            enc?.setParameters(b)
        } catch (_: Throwable) {
        }
    }

    private fun startStreaming(sinkIp: String, sinkPort: Int, plan: WfdPlan) {
        if (streaming || stopped) return
        try {
            t0Us = nowUs()
            // صدا فقط وقتی که تلویزیون AAC را قبول کرده و مجوز میکروفون/ضبط صدا هست؛ وگرنه فقط تصویر
            val withAudio = plan.aac && openAudio()
            muxer = TsMuxer(withAudio)

            val fmt = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, plan.width, plan.height)
            fmt.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            fmt.setInteger(MediaFormat.KEY_BIT_RATE, plan.bitrate)
            fmt.setInteger(MediaFormat.KEY_FRAME_RATE, plan.fps)
            fmt.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            // بیت‌ریت ثابت و رمزگذاری با اولویت «زمان واقعی» برای کمترین تأخیر
            fmt.setInteger(MediaFormat.KEY_BITRATE_MODE, MediaCodecInfo.EncoderCapabilities.BITRATE_MODE_CBR)
            try { fmt.setInteger(MediaFormat.KEY_PRIORITY, 0) } catch (_: Throwable) {}
            if (Build.VERSION.SDK_INT >= 30) {
                try { fmt.setInteger(MediaFormat.KEY_LATENCY, 1) } catch (_: Throwable) {}
            }
            // صفحهٔ ۹۰/۱۲۰ هرتزی را به نرخ مذاکره‌شده (مثلاً ۶۰) محدود می‌کند؛ کلید ناشناخته نادیده گرفته می‌شود
            try { fmt.setInteger("max-fps-to-encoder", plan.fps) } catch (_: Throwable) {}
            try { fmt.setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.AVCProfileBaseline) } catch (_: Throwable) {}
            fmt.setInteger("prepend-sps-pps-to-idr-frames", 1)
            fmt.setLong("repeat-previous-frame-after", 200000L) // صفحهٔ ثابت هم هر ۰٫۲ ثانیه فریم بفرستد
            val e = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            e.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val surf = e.createInputSurface()
            e.start()
            enc = e
            inputSurface = surf
            val dpi = ctx.resources.displayMetrics.densityDpi
            vd = projection.createVirtualDisplay(
                "cyrus_wfd", plan.width, plan.height, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surf, null, handler
            )
            val du = udp ?: DatagramSocket().also { udp = it }
            val rtp = RtpSender(du, InetAddress.getByName(sinkIp), sinkPort)
            streaming = true
            WfdState.set("streaming", "${plan.width}x${plan.height}@${plan.fps}" + if (withAudio) "+audio" else "")
            val th = Thread({ pump(e, rtp) }, "wfd-pump")
            th.isDaemon = true
            th.priority = Thread.MAX_PRIORITY
            th.start()
            val ar = aRec
            val ae = aEnc
            if (withAudio && ar != null && ae != null) {
                val at = Thread({ audioLoop(ar, ae, rtp) }, "wfd-audio")
                at.isDaemon = true
                at.priority = Thread.MAX_PRIORITY
                at.start()
            }
        } catch (e: Throwable) {
            Log.d(tag, "startStreaming: $e")
            finish("encoder:" + (e.message ?: e.javaClass.simpleName), false)
        }
    }

    /** ضبط صدای داخلی گوشی (اندروید ۱۰+) و رمزگذار AAC‑LC استریو ۴۸ کیلوهرتز. false یعنی بدون صدا ادامه بده. */
    private fun openAudio(): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) return false
        var r: AudioRecord? = null
        var e: MediaCodec? = null
        return try {
            val cfg = AudioPlaybackCaptureConfiguration.Builder(projection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build()
            val af = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(48000)
                .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
                .build()
            val minBuf = AudioRecord.getMinBufferSize(48000, AudioFormat.CHANNEL_IN_STEREO, AudioFormat.ENCODING_PCM_16BIT)
            r = AudioRecord.Builder()
                .setAudioFormat(af)
                .setAudioPlaybackCaptureConfig(cfg)
                .setBufferSizeInBytes(maxOf(minBuf, 16384))
                .build()
            val mf = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, 48000, 2)
            mf.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            mf.setInteger(MediaFormat.KEY_BIT_RATE, 128000)
            mf.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            e = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            e.configure(mf, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            e.start()
            r.startRecording()
            aRec = r
            aEnc = e
            true
        } catch (t: Throwable) {
            Log.d(tag, "audio off: $t")
            try { r?.release() } catch (_: Throwable) {}
            try { e?.release() } catch (_: Throwable) {}
            aRec = null
            aEnc = null
            false
        }
    }

    private fun hasSps(d: ByteArray): Boolean {
        if (d.size < 5) return false
        val o = if (d[2].toInt() == 1) 3 else 4
        return o < d.size && (d[o].toInt() and 0x1F) == 7
    }

    /** جدول PAT/PMT هر ۱۰۰ میلی‌ثانیه و پیش از هر فریم کلیدی (باید زیر [sendLock] صدا زده شود). */
    private fun psiIfDue(out: ByteArrayOutputStream, force: Boolean) {
        val now = System.currentTimeMillis()
        if (force || now - lastPsi > 100) {
            out.write(muxer.psi())
            lastPsi = now
        }
    }

    private fun pump(e: MediaCodec, rtp: RtpSender) {
        val info = MediaCodec.BufferInfo()
        var csd: ByteArray? = null
        while (!stopped) {
            val i = try { e.dequeueOutputBuffer(info, 20000) } catch (_: Throwable) { break }
            if (i < 0) continue
            try {
                val buf = e.getOutputBuffer(i)
                if (buf != null && info.size > 0) {
                    val data = ByteArray(info.size)
                    buf.position(info.offset)
                    buf.limit(info.offset + info.size)
                    buf.get(data)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                        csd = data
                    } else {
                        val key = (info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) != 0
                        val c = csd
                        val es = if (key && c != null && !hasSps(data)) c + data else data
                        // زمان واقعی گرفتن فریم از صفحه (همان ساعتی که صدا هم با آن مهر می‌خورد)
                        val nowU = nowUs()
                        var d = nowU - info.presentationTimeUs
                        if (d < 0L || d > 1_000_000L) d = 0L // ساعت دیگری بود؛ «همین الان» حساب کن
                        val cap90 = rel90(nowU - d)
                        synchronized(sendLock) {
                            val now90 = rel90(nowUs())
                            var pts = maxOf(cap90 + DELAY90, now90 + AHEAD90)
                            if (pts <= lastVidPts) pts = lastVidPts + 1
                            lastVidPts = pts
                            val out = ByteArrayOutputStream(es.size + es.size / 40 + 1200)
                            psiIfDue(out, key)
                            out.write(muxer.video(pts, now90, es, key))
                            rtp.send(out.toByteArray(), now90)
                        }
                    }
                }
            } catch (_: Throwable) {
            } finally {
                try { e.releaseOutputBuffer(i, false) } catch (_: Throwable) {}
            }
        }
    }

    /** سرآیند ADTS (۷ بایت) برای یک فریم AAC‑LC، ۴۸ کیلوهرتز، استریو. [total] = اندازهٔ داده + ۷. */
    private fun adtsHeader(b: ByteArray, total: Int) {
        b[0] = 0xFF.toByte()
        b[1] = 0xF1.toByte()
        b[2] = 0x4C.toByte() // LC، بسامد ۴۸k، بیت بالای کانال
        b[3] = (0x80 or (total shr 11)).toByte() // کانال ۲
        b[4] = ((total shr 3) and 0xFF).toByte()
        b[5] = (((total and 7) shl 5) or 0x1F).toByte()
        b[6] = 0xFC.toByte()
    }

    /** صدا: ضبط ← AAC ← TS ← RTP، با همان ساعت و همان قفل ارسالِ تصویر؛ هر ۴۰۹۶ بایت = یک فریم AAC (۲۱٫۳ میلی‌ثانیه). */
    private fun audioLoop(r: AudioRecord, e: MediaCodec, rtp: RtpSender) {
        val pcm = ByteArray(4096)
        val info = MediaCodec.BufferInfo()
        var samples = 0L
        var baseUs = -1L
        try {
            while (!stopped) {
                val n = r.read(pcm, 0, pcm.size)
                if (n < 0) break
                if (n == 0) continue
                if (baseUs < 0L) baseUs = nowUs() - (n / 4) * 1_000_000L / 48000L
                val idx = e.dequeueInputBuffer(10000)
                if (idx >= 0) {
                    val ib = e.getInputBuffer(idx)
                    if (ib != null) {
                        ib.clear()
                        ib.put(pcm, 0, n)
                        e.queueInputBuffer(idx, 0, n, baseUs + samples * 1_000_000L / 48000L, 0)
                        samples += (n / 4).toLong()
                    }
                }
                while (!stopped) {
                    val oi = e.dequeueOutputBuffer(info, 0)
                    if (oi < 0) break
                    try {
                        if (info.size > 0 && (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                            val ob = e.getOutputBuffer(oi)
                            if (ob != null) {
                                ob.position(info.offset)
                                ob.limit(info.offset + info.size)
                                val adts = ByteArray(7 + info.size)
                                adtsHeader(adts, info.size + 7)
                                ob.get(adts, 7, info.size)
                                val pts90 = rel90(info.presentationTimeUs) + DELAY90
                                synchronized(sendLock) {
                                    val out = ByteArrayOutputStream(adts.size + 900)
                                    psiIfDue(out, false)
                                    out.write(muxer.audio(pts90, adts))
                                    rtp.send(out.toByteArray(), rel90(nowUs()))
                                }
                            }
                        }
                    } finally {
                        try { e.releaseOutputBuffer(oi, false) } catch (_: Throwable) {}
                    }
                }
            }
        } catch (_: Throwable) {
        }
    }

    private fun closeChannel(c: WifiP2pManager.Channel) {
        if (Build.VERSION.SDK_INT >= 27) {
            try { c.close() } catch (_: Throwable) {}
        }
    }

    private fun finish(reason: String, silent: Boolean) {
        if (!finishing.compareAndSet(false, true)) return
        val wasStreaming = streaming
        stopped = true
        streaming = false
        try { rtsp?.close() } catch (_: Throwable) {}
        try { listen?.close() } catch (_: Throwable) {}
        try { vd?.release() } catch (_: Throwable) {}
        try { enc?.stop() } catch (_: Throwable) {}
        try { enc?.release() } catch (_: Throwable) {}
        try { inputSurface?.release() } catch (_: Throwable) {}
        try { aRec?.stop() } catch (_: Throwable) {}
        try { aRec?.release() } catch (_: Throwable) {}
        try { aEnc?.stop() } catch (_: Throwable) {}
        try { aEnc?.release() } catch (_: Throwable) {}
        aRec = null
        aEnc = null
        try { wifiLock?.release() } catch (_: Throwable) {}
        wifiLock = null
        try { udp?.close() } catch (_: Throwable) {}
        val m = mgr
        val c = ch
        if (m != null && c != null) {
            // گروه Wi‑Fi Direct کامل بسته شود تا آیکون بالای صفحه و اتصال تلویزیون بماند؛ کانال بعد از پایان کار بسته می‌شود
            val done = object : WifiP2pManager.ActionListener {
                override fun onSuccess() { closeChannel(c) }
                override fun onFailure(reason: Int) { closeChannel(c) }
            }
            try { m.cancelConnect(c, WfdP2p.noop()) } catch (_: Throwable) {}
            try { m.stopPeerDiscovery(c, WfdP2p.noop()) } catch (_: Throwable) {}
            try { m.removeGroup(c, done) } catch (_: Throwable) { closeChannel(c) }
        }
        if (silent) {
            WfdState.set("idle", "")
        } else if (wasStreaming) {
            WfdState.set("ended", reason)
        } else {
            WfdState.set("failed", reason)
        }
        try { onFinished() } catch (_: Throwable) {}
    }
}
