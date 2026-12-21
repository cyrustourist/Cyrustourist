package cyrustourist.ir.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Display
import androidx.core.content.ContextCompat
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * بازتاب واقعی صفحهٔ گوشی روی هر تلویزیونی که مرورگر دارد.
 * صفحه با MediaProjection (API رسمی اندروید) گرفته می‌شود، به JPEG تبدیل می‌شود و با یک سرور HTTP
 * داخل خود برنامه (پورت 8766) به‌صورت MJPEG زنده پخش می‌شود؛ صدای سیستم هم (اندروید ۱۰+) به‌صورت WAV زنده.
 */
class MirrorService : Service() {
    companion object {
        const val PORT = 8766
        private const val CHANNEL = "cyrus_mirror"
        private const val NOTIF_ID = 7720
        private const val ACTION_STOP = "cyrus.mirror.STOP"

        @Volatile var running = false
        @Volatile var audioOn = false
        @Volatile var streams = 0
        @Volatile var lastPull = 0L
        /** تلویزیون‌های متصل: استریم MJPEG یا صفحه‌ای که همین الان فریم‌به‌فریم می‌گیرد. */
        val clients: Int get() = streams + (if (lastPull > 0L && SystemClock.uptimeMillis() - lastPull < 3000) 1 else 0)
        @Volatile var token = ""

        /** true = تصویر از بازی می‌آید (pushFrame) و ضبط صفحه فریم نمی‌سازد */
        @Volatile var external = false
        @Volatile private var inst: MirrorService? = null

        fun setExternalMode(on: Boolean) { external = on }
        fun pushFrame(b: ByteArray) { if (external) inst?.setFrame(b) }

        fun start(ctx: Context, code: Int, data: Intent, audio: Boolean, wfdAddr: String? = null) {
            val i = Intent(ctx, MirrorService::class.java)
                .putExtra("code", code)
                .putExtra("data", data)
                .putExtra("audio", audio)
            if (wfdAddr != null) i.putExtra("wfdAddr", wfdAddr)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, MirrorService::class.java))
        }
    }

    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var server: ServerSocket? = null
    private var wfd: WfdSession? = null
    private val pool = Executors.newCachedThreadPool()
    private val seen = java.util.concurrent.ConcurrentHashMap<String, Long>() // آخرین فریمی که هر تلویزیون گرفته

    private val lock = Object()
    @Volatile private var latest: ByteArray? = null
    @Volatile private var seq = 0L
    @Volatile private var lastEnc = 0L
    @Volatile private var lastSnapReq = 0L
    private var curW = 0
    private var curH = 0
    private var curDpi = 0
    private var encBmp: Bitmap? = null

    /** با چرخیدن گوشی (عمودی/افقی) بلافاصله اندازهٔ تصویر عوض می‌شود. */
    private val rotationListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) {}
        override fun onDisplayRemoved(displayId: Int) {}
        override fun onDisplayChanged(displayId: Int) {
            if (displayId == Display.DEFAULT_DISPLAY && display != null) checkSize()
        }
    }

    private var record: AudioRecord? = null
    private val audioQueues = CopyOnWriteArrayList<LinkedBlockingQueue<ByteArray>>()

    override fun onBind(intent: Intent?): IBinder? = null

    /** با بستن برنامه از لیست اخیر، بازتاب و Wi‑Fi Direct هم کامل بسته شود (آیکون Cast بالای صفحه نماند). */
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        inst = this
        if (running) return START_NOT_STICKY
        val code = intent.getIntExtra("code", 0)
        val data: Intent? = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra("data", Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra("data")
        }
        val wantAudio = intent.getBooleanExtra("audio", false)
        if (data == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        val n = buildNotification()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIF_ID, n)
        }

        try {
            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val mp: MediaProjection = mpm.getMediaProjection(code, data) ?: run {
                stopSelf()
                return START_NOT_STICKY
            }
            projection = mp
            thread = HandlerThread("cyrus-mirror").also { it.start() }
            handler = Handler(thread!!.looper)
            mp.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    stopSelf()
                }
            }, handler)

            // حالت Miracast داخلی (Wi‑Fi Direct): به‌جای سرور MJPEG، خود نشست Miracast تصویر را می‌فرستد
            val wfdAddr = intent.getStringExtra("wfdAddr")
            if (!wfdAddr.isNullOrEmpty()) {
                val s = WfdSession(applicationContext, mp, wfdAddr, handler!!) { stopSelf() }
                wfd = s
                running = true
                s.start()
                return START_NOT_STICKY
            }

            token = (100000 + java.security.SecureRandom().nextInt(900000)).toString()
            startCapture(mp)
            audioOn = wantAudio && startAudio(mp)
            startServer()
            running = true
        } catch (e: Throwable) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    // ------------------------------------------------------------------ گرفتن تصویر

    private fun measure() {
        val dm = DisplayMetrics()
        val d = (getSystemService(Context.DISPLAY_SERVICE) as DisplayManager).getDisplay(Display.DEFAULT_DISPLAY)
        @Suppress("DEPRECATION")
        d.getRealMetrics(dm)
        var w = dm.widthPixels
        var h = dm.heightPixels
        val maxSide = 854
        val s = maxSide.toFloat() / Math.max(w, h)
        if (s < 1f) {
            w = (w * s).toInt()
            h = (h * s).toInt()
        }
        curW = Math.max(2, w)
        curH = Math.max(2, h)
        curDpi = dm.densityDpi
    }

    private fun startCapture(mp: MediaProjection) {
        measure()
        val r = ImageReader.newInstance(curW, curH, PixelFormat.RGBA_8888, 2)
        reader = r
        display = mp.createVirtualDisplay(
            "cyrus_mirror", curW, curH, curDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, r.surface, null, handler
        )
        r.setOnImageAvailableListener({ rd -> onFrame(rd) }, handler)
        (getSystemService(Context.DISPLAY_SERVICE) as DisplayManager).registerDisplayListener(rotationListener, handler)
    }

    /** اگر جهت صفحه عوض شد، اندازهٔ ضبط هم عوض می‌شود. */
    private fun checkSize() {
        val oldW = curW
        val oldH = curH
        measure()
        if (oldW == curW && oldH == curH) return
        try {
            val old = reader
            val r = ImageReader.newInstance(curW, curH, PixelFormat.RGBA_8888, 2)
            reader = r
            display?.resize(curW, curH, curDpi)
            display?.surface = r.surface
            r.setOnImageAvailableListener({ rd -> onFrame(rd) }, handler)
            old?.close()
        } catch (_: Throwable) {
        }
    }

    private fun setFrame(b: ByteArray) {
        synchronized(lock) {
            latest = b
            seq++
            lock.notifyAll()
        }
    }

    private fun onFrame(rd: ImageReader) {
        val img = try { rd.acquireLatestImage() } catch (_: Throwable) { null } ?: return
        try {
            if (external) return
            val now = SystemClock.uptimeMillis()
            val want = clients > 0 || latest == null || now - lastSnapReq < 5000
            if (!want || now - lastEnc < 33) return // تا ~۳۰ فریم بر ثانیه
            lastEnc = now
            val p = img.planes[0]
            val bw = p.rowStride / p.pixelStride
            // بیت‌مپ یک بار ساخته و دوباره استفاده می‌شود (ساختن ۱۵ بار در ثانیه، حافظه و پردازنده را می‌خورد)
            var full = encBmp
            if (full == null || full.width != bw || full.height != img.height) {
                full?.recycle()
                full = Bitmap.createBitmap(bw, img.height, Bitmap.Config.ARGB_8888)
                encBmp = full
            }
            full.copyPixelsFromBuffer(p.buffer)
            val out = ByteArrayOutputStream(96 * 1024)
            if (bw == img.width) {
                full.compress(Bitmap.CompressFormat.JPEG, 42, out)
            } else {
                val bmp = Bitmap.createBitmap(full, 0, 0, img.width, img.height)
                bmp.compress(Bitmap.CompressFormat.JPEG, 42, out)
                bmp.recycle()
            }
            synchronized(lock) {
                latest = out.toByteArray()
                seq++
                lock.notifyAll()
            }
        } catch (_: Throwable) {
        } finally {
            img.close()
        }
    }

    // ------------------------------------------------------------------ صدا (اندروید ۱۰ به بالا)

    private fun startAudio(mp: MediaProjection): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) return false
        return try {
            val cfg = AudioPlaybackCaptureConfiguration.Builder(mp)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build()
            val fmt = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(44100)
                .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
                .build()
            val rec = AudioRecord.Builder().setAudioFormat(fmt).setAudioPlaybackCaptureConfig(cfg).build()
            rec.startRecording()
            record = rec
            pool.execute {
                val buf = ByteArray(2048) // حدود ۱۲ میلی‌ثانیه صدا
                while (running || record != null) {
                    val rd = try { rec.read(buf, 0, buf.size) } catch (_: Throwable) { -1 }
                    if (rd <= 0) break
                    if (audioQueues.isEmpty()) continue
                    val chunk = buf.copyOf(rd)
                    for (q in audioQueues) {
                        while (q.size >= 12) q.poll() // صف حداکثر حدود ۱۴۰ میلی‌ثانیه؛ قدیمی‌ترین تکه دور ریخته می‌شود
                        q.offer(chunk)
                    }
                }
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    // ------------------------------------------------------------------ سرور HTTP

    private fun startServer() {
        val ss = ServerSocket()
        ss.reuseAddress = true
        ss.bind(InetSocketAddress(PORT))
        server = ss
        pool.execute {
            while (!ss.isClosed) {
                val s = try { ss.accept() } catch (_: Throwable) { break }
                pool.execute { handle(s) }
            }
        }
    }

    private fun handle(sock: Socket) {
        try {
            sock.tcpNoDelay = true
            sock.sendBufferSize = 64 * 1024 // بافر کوچک تا فریم‌های کهنه در صف نمانند
            val br = sock.getInputStream().bufferedReader()
            val line = br.readLine() ?: return
            while (true) {
                val h = br.readLine() ?: break
                if (h.isEmpty()) break
            }
            val parts = line.split(" ")
            val target = if (parts.size >= 2) parts[1] else "/"
            val path = target.substringBefore('?')
            val query = target.substringAfter('?', "")
            val ok = query.split('&').any { it == "k=$token" }
            val os = BufferedOutputStream(sock.getOutputStream(), 64 * 1024)
            if (!ok) {
                if (path == "/" || path == "/mirror") {
                    respond(os, 200, "text/html; charset=utf-8", pinPage().toByteArray(Charsets.UTF_8))
                } else {
                    respond(os, 403, "text/plain", "Forbidden".toByteArray())
                }
                sock.close()
                return
            }
            when (path) {
                "/", "/mirror" -> {
                    respond(os, 200, "text/html; charset=utf-8", page().toByteArray(Charsets.UTF_8))
                    sock.close()
                }
                "/snap.jpg" -> {
                    lastSnapReq = SystemClock.uptimeMillis()
                    val f = latest
                    if (f == null) respond(os, 503, "text/plain", "No frame".toByteArray()) else respond(os, 200, "image/jpeg", f)
                    sock.close()
                }
                "/next.jpg" -> {
                    // تلویزیون فقط بعد از نمایش فریم قبلی، فریم تازه می‌خواهد؛ پس صفی ساخته نمی‌شود
                    val now = SystemClock.uptimeMillis()
                    lastPull = now
                    lastSnapReq = now
                    val c = query.split('&').firstOrNull { it.startsWith("c=") } ?: "c="
                    var f: ByteArray?
                    synchronized(lock) {
                        if (seen[c] == seq) lock.wait(500)
                        f = latest
                        seen[c] = seq
                    }
                    val frame = f
                    if (frame == null) respond(os, 503, "text/plain", "No frame".toByteArray()) else respond(os, 200, "image/jpeg", frame)
                    sock.close()
                }
                "/status" -> {
                    respond(os, 200, "application/json", "{\"audio\":$audioOn,\"clients\":$clients}".toByteArray())
                    sock.close()
                }
                "/stream.mjpg" -> streamVideo(sock, os)
                "/audio.wav" -> streamAudio(sock, os)
                else -> {
                    respond(os, 404, "text/plain", "Not found".toByteArray())
                    sock.close()
                }
            }
        } catch (_: Throwable) {
            try { sock.close() } catch (_: Throwable) {}
        }
    }

    private fun respond(os: BufferedOutputStream, code: Int, type: String, body: ByteArray) {
        val head = "HTTP/1.1 $code ${if (code == 200) "OK" else "Error"}\r\nContent-Type: $type\r\n" +
            "Content-Length: ${body.size}\r\nCache-Control: no-cache, no-store\r\nConnection: close\r\n\r\n"
        os.write(head.toByteArray())
        os.write(body)
        os.flush()
    }

    private fun streamVideo(sock: Socket, os: BufferedOutputStream) {
        streams++
        try {
            os.write(
                ("HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=cyrusframe\r\n" +
                    "Cache-Control: no-cache, no-store\r\nPragma: no-cache\r\nConnection: close\r\n\r\n").toByteArray()
            )
            var last = -1L
            while (running && !sock.isClosed) {
                var f: ByteArray?
                synchronized(lock) {
                    if (seq == last) lock.wait(1500)
                    f = latest
                    last = seq
                }
                val frame = f ?: continue
                os.write("--cyrusframe\r\nContent-Type: image/jpeg\r\nContent-Length: ${frame.size}\r\n\r\n".toByteArray())
                os.write(frame)
                os.write("\r\n".toByteArray())
                os.flush()
            }
        } catch (_: Throwable) {
        } finally {
            streams--
            try { sock.close() } catch (_: Throwable) {}
        }
    }

    private fun streamAudio(sock: Socket, os: BufferedOutputStream) {
        if (!audioOn) {
            respond(os, 404, "text/plain", "No audio".toByteArray())
            sock.close()
            return
        }
        val q = LinkedBlockingQueue<ByteArray>()
        audioQueues.add(q)
        try {
            sock.sendBufferSize = 8 * 1024 // صدای کهنه در بافر شبکه نماند
            os.write("HTTP/1.1 200 OK\r\nContent-Type: audio/wav\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n".toByteArray())
            os.write(wavHeader())
            os.flush()
            while (running && !sock.isClosed) {
                val c = q.poll(1, TimeUnit.SECONDS) ?: continue
                os.write(c)
                os.flush()
            }
        } catch (_: Throwable) {
        } finally {
            audioQueues.remove(q)
            try { sock.close() } catch (_: Throwable) {}
        }
    }

    /** سرآیند WAV با اندازهٔ نامحدود: ۴۴٫۱ کیلوهرتز، استریو، ۱۶ بیت. */
    private fun wavHeader(): ByteArray {
        val rate = 44100
        val ch = 2
        val bits = 16
        val byteRate = rate * ch * bits / 8
        val b = java.nio.ByteBuffer.allocate(44).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()); b.putInt(0x7FFFFFFF); b.put("WAVE".toByteArray())
        b.put("fmt ".toByteArray()); b.putInt(16); b.putShort(1); b.putShort(ch.toShort())
        b.putInt(rate); b.putInt(byteRate); b.putShort((ch * bits / 8).toShort()); b.putShort(bits.toShort())
        b.put("data".toByteArray()); b.putInt(0x7FFFFFFF)
        return b.array()
    }

    /** صفحهٔ ورود کد: برای تلویزیون‌هایی که خودکار باز نمی‌شوند؛ فقط آدرس کوتاه + کد ۶ رقمی لازم است. */
    private fun pinPage(): String = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>CYRUS TOURIST</title>
<style>body{margin:0;background:#06131c;color:#ffd36a;font-family:sans-serif;text-align:center;padding-top:12%}
h1{font-size:40px;margin:0 0 10px}p{color:#fff;font-size:22px}
input{font-size:38px;width:260px;text-align:center;letter-spacing:8px;padding:10px;border-radius:12px;border:2px solid #ffd36a;background:#0b2636;color:#fff}
button{font-size:28px;margin-top:22px;padding:12px 40px;border-radius:12px;border:0;background:#ffd36a;color:#000;font-weight:700}</style></head>
<body><h1>CYRUS TOURIST</h1><p>کد ۶ رقمیِ نمایش‌داده‌شده روی گوشی را وارد کنید</p>
<input id="c" type="number" maxlength="6" autofocus><br><button onclick="go()">اتصال</button>
<script>function go(){var v=document.getElementById('c').value;if(v){location.href='/mirror?k='+v;}}
document.getElementById('c').onkeydown=function(e){if(e.keyCode===13){go();}};</script></body></html>"""

    private fun page(): String = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>CYRUS TOURIST</title>
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
img{position:absolute;visibility:hidden}
#m{position:absolute;left:0;right:0;top:42%;text-align:center;color:#ffd36a;font:700 30px sans-serif}</style></head>
<body><img id="v0" alt=""><img id="v1" alt=""><div id="m">CYRUS TOURIST<br><span style="font-size:20px;color:#fff">در حال اتصال…</span></div><audio id="a" autoplay></audio>
<script>
var K='$token',C=Math.floor(Math.random()*1000000),m=document.getElementById('m'),a=document.getElementById('a'),
im=[document.getElementById('v0'),document.getElementById('v1')],cur=0,n=0,timer=0;
// اندازه را خودمان حساب می‌کنیم تا گوشی عمودی، عمودی بماند و کشیده نشود
function fit(e){ var W=window.innerWidth||document.documentElement.clientWidth,H=window.innerHeight||document.documentElement.clientHeight,
w=e.naturalWidth||e.width,h=e.naturalHeight||e.height; if(!w||!h){return;} var s=Math.min(W/w,H/h),x=Math.round(w*s),y=Math.round(h*s);
e.style.width=x+'px'; e.style.height=y+'px'; e.style.left=Math.round((W-x)/2)+'px'; e.style.top=Math.round((H-y)/2)+'px'; }
function next(){ clearTimeout(timer); var e=im[1-cur];
e.onload=function(){ clearTimeout(timer); fit(e); e.style.visibility='visible'; im[cur].style.visibility='hidden'; cur=1-cur; m.style.display='none'; setTimeout(next,0); };
e.onerror=function(){ clearTimeout(timer); timer=setTimeout(next,300); };
timer=setTimeout(next,3000);
e.src='/next.jpg?k='+K+'&c='+C+'&n='+(++n); }
window.onresize=function(){ fit(im[cur]); };
// اگر مرورگر تلویزیون صدا را انباشته کرد، به لبهٔ زنده بپر
setInterval(function(){ try{ var b=a.buffered; if(b.length){ var end=b.end(b.length-1); if(end-a.currentTime>0.6){ a.currentTime=end-0.2; } } }catch(e){} },1000);
try{ var x=new XMLHttpRequest(); x.open('GET','/status?k='+K); x.onload=function(){ try{ if(JSON.parse(x.responseText).audio){ a.src='/audio.wav?k='+K; a.play(); } }catch(e){} }; x.send(); }catch(e){}
next();
</script></body></html>"""

    // ------------------------------------------------------------------ اعلان

    private fun buildNotification(): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Screen mirroring", NotificationManager.IMPORTANCE_LOW))
        }
        val stop = PendingIntent.getService(
            this, 1, Intent(this, MirrorService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        return b.setSmallIcon(R.drawable.ic_stat_notify)
            .setContentTitle("CYRUS TOURIST")
            .setContentText("صفحهٔ گوشی روی تلویزیون نمایش داده می‌شود")
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "Stop", stop)
            .build()
    }

    override fun onDestroy() {
        try { wfd?.stop() } catch (_: Throwable) {}
        wfd = null
        external = false
        inst = null
        running = false
        audioOn = false
        streams = 0
        lastPull = 0L
        synchronized(lock) { lock.notifyAll() }
        try { server?.close() } catch (_: Throwable) {}
        try { (getSystemService(Context.DISPLAY_SERVICE) as DisplayManager).unregisterDisplayListener(rotationListener) } catch (_: Throwable) {}
        try { record?.stop() } catch (_: Throwable) {}
        try { record?.release() } catch (_: Throwable) {}
        record = null
        try { display?.release() } catch (_: Throwable) {}
        try { reader?.close() } catch (_: Throwable) {}
        try { projection?.stop() } catch (_: Throwable) {}
        try { thread?.quitSafely() } catch (_: Throwable) {}
        try { encBmp?.recycle() } catch (_: Throwable) {}
        encBmp = null
        pool.shutdownNow()
        super.onDestroy()
    }
}
