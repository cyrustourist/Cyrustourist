package cyrustourist.ir.app

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.Socket
import java.net.SocketTimeoutException

/**
 * پروتکل Wi‑Fi Display (Miracast) سمت «فرستنده» — بدون هیچ وابستگی به اندروید (فقط java.net / java.io)،
 * تا بتوان آن را روی کامپیوتر هم آزمایش کرد.
 *
 *  - [WfdRtsp]: گفت‌وگوی RTSP (پیام‌های M1 تا M7) روی اتصال TCP پورت ۷۲۳۶
 *  - [TsMuxer]: بسته‌بندی H.264 در MPEG‑TS (PAT/PMT/PES/PCR)
 *  - [RtpSender]: ارسال MPEG‑TS داخل RTP/UDP (هفت بستهٔ TS در هر RTP)
 */

internal object WfdFmt {
    const val VID_PID = 0x1011
    const val PMT_PID = 0x100
}

/** CRC32 نوع MPEG‑2 برای جدول‌های PAT/PMT. */
internal fun mpegCrc(b: ByteArray, off: Int, len: Int): Int {
    var crc = -1
    for (i in off until off + len) {
        crc = crc xor ((b[i].toInt() and 0xFF) shl 24)
        for (k in 0 until 8) {
            crc = if (crc < 0) (crc shl 1) xor 0x04C11DB7 else (crc shl 1)
        }
    }
    return crc
}

internal class TsMuxer {
    private var ccPat = 0
    private var ccPmt = 0
    private var ccVid = 0

    /** PAT و PMT (دو بستهٔ TS). */
    fun psi(): ByteArray {
        val out = ByteArrayOutputStream()
        // PAT
        val pat = byteArrayOf(
            0x00, 0xB0.toByte(), 0x0D, 0x00, 0x01, 0xC1.toByte(), 0x00, 0x00,
            0x00, 0x01, (0xE0 or (WfdFmt.PMT_PID shr 8)).toByte(), (WfdFmt.PMT_PID and 0xFF).toByte(),
            0, 0, 0, 0
        )
        putCrc(pat)
        out.write(section(0, pat, ccPat))
        ccPat = (ccPat + 1) and 0x0F
        // PMT: یک جریان تصویر H.264 (نوع 0x1B)
        val pmt = byteArrayOf(
            0x02, 0xB0.toByte(), 0x12, 0x00, 0x01, 0xC1.toByte(), 0x00, 0x00,
            (0xE0 or (WfdFmt.VID_PID shr 8)).toByte(), (WfdFmt.VID_PID and 0xFF).toByte(),
            0xF0.toByte(), 0x00,
            0x1B, (0xE0 or (WfdFmt.VID_PID shr 8)).toByte(), (WfdFmt.VID_PID and 0xFF).toByte(), 0xF0.toByte(), 0x00,
            0, 0, 0, 0
        )
        putCrc(pmt)
        out.write(section(WfdFmt.PMT_PID, pmt, ccPmt))
        ccPmt = (ccPmt + 1) and 0x0F
        return out.toByteArray()
    }

    private fun putCrc(b: ByteArray) {
        val c = mpegCrc(b, 0, b.size - 4)
        b[b.size - 4] = (c ushr 24).toByte()
        b[b.size - 3] = (c ushr 16).toByte()
        b[b.size - 2] = (c ushr 8).toByte()
        b[b.size - 1] = c.toByte()
    }

    private fun section(pid: Int, sec: ByteArray, cc: Int): ByteArray {
        val p = ByteArray(188) { 0xFF.toByte() }
        p[0] = 0x47
        p[1] = (0x40 or (pid shr 8)).toByte()
        p[2] = (pid and 0xFF).toByte()
        p[3] = (0x10 or cc).toByte()
        p[4] = 0x00 // pointer_field
        System.arraycopy(sec, 0, p, 5, sec.size)
        return p
    }

    private fun ptsBytes(prefix: Int, t: Long, dst: ByteArray, o: Int) {
        dst[o] = (prefix or (((t shr 30) and 7L).toInt() shl 1) or 1).toByte()
        dst[o + 1] = ((t shr 22) and 0xFF).toInt().toByte()
        dst[o + 2] = ((((t shr 15) and 0x7F).toInt() shl 1) or 1).toByte()
        dst[o + 3] = ((t shr 7) and 0xFF).toInt().toByte()
        dst[o + 4] = (((t and 0x7F).toInt() shl 1) or 1).toByte()
    }

    /**
     * یک فریم H.264 (فرمت Annex‑B) را به بسته‌های TS تبدیل می‌کند.
     * [pts90] و [pcr90] با نرخ ۹۰ کیلوهرتز.
     */
    fun video(pts90: Long, pcr90: Long, es: ByteArray, key: Boolean): ByteArray {
        // AUD + دادهٔ فریم
        val aud = byteArrayOf(0, 0, 0, 1, 0x09, 0xF0.toByte())
        val pes = ByteArray(9 + 5 + aud.size + es.size)
        pes[0] = 0; pes[1] = 0; pes[2] = 1; pes[3] = 0xE0.toByte()
        pes[4] = 0; pes[5] = 0 // طول نامحدود
        pes[6] = 0x84.toByte()
        pes[7] = 0x80.toByte() // فقط PTS
        pes[8] = 5
        ptsBytes(0x20, pts90, pes, 9)
        System.arraycopy(aud, 0, pes, 14, aud.size)
        System.arraycopy(es, 0, pes, 14 + aud.size, es.size)

        val out = ByteArrayOutputStream(pes.size + pes.size / 40 + 400)
        var pos = 0
        var first = true
        while (pos < pes.size) {
            val pkt = ByteArray(188) { 0xFF.toByte() }
            val remaining = pes.size - pos
            pkt[0] = 0x47
            pkt[1] = ((if (first) 0x40 else 0) or (WfdFmt.VID_PID shr 8)).toByte()
            pkt[2] = (WfdFmt.VID_PID and 0xFF).toByte()
            var afTotal = if (first) 8 else 0
            val payloadLen = minOf(remaining, 184 - afTotal)
            val stuff = 184 - afTotal - payloadLen
            if (afTotal == 0 && stuff > 0) afTotal = stuff
            else if (afTotal > 0) afTotal += stuff
            pkt[3] = ((if (afTotal > 0) 0x30 else 0x10) or ccVid).toByte()
            ccVid = (ccVid + 1) and 0x0F
            if (afTotal > 0) {
                pkt[4] = (afTotal - 1).toByte()
                if (afTotal > 1) {
                    pkt[5] = (if (first) (0x10 or (if (key) 0x40 else 0)) else 0).toByte()
                    if (first) {
                        pkt[6] = ((pcr90 shr 25) and 0xFF).toInt().toByte()
                        pkt[7] = ((pcr90 shr 17) and 0xFF).toInt().toByte()
                        pkt[8] = ((pcr90 shr 9) and 0xFF).toInt().toByte()
                        pkt[9] = ((pcr90 shr 1) and 0xFF).toInt().toByte()
                        pkt[10] = (((pcr90 and 1L).toInt() shl 7) or 0x7E).toByte()
                        pkt[11] = 0
                    }
                }
            }
            System.arraycopy(pes, pos, pkt, 4 + afTotal, payloadLen)
            pos += payloadLen
            out.write(pkt)
            first = false
        }
        return out.toByteArray()
    }
}

internal class RtpSender(private val sock: DatagramSocket, private val addr: InetAddress, private val port: Int) {
    private var seq = (System.nanoTime() and 0x7FFF).toInt()
    private val ssrc = 0x43595255 // «CYRU»

    /** بسته‌های TS (مضرب ۱۸۸ بایت) را هفت‌تا هفت‌تا داخل RTP می‌فرستد. */
    fun send(ts: ByteArray, ts90: Long) {
        var o = 0
        while (o < ts.size) {
            val n = minOf(7 * 188, ts.size - o)
            val b = ByteArray(12 + n)
            b[0] = 0x80.toByte()
            b[1] = 33 // MP2T
            b[2] = (seq shr 8).toByte()
            b[3] = seq.toByte()
            seq = (seq + 1) and 0xFFFF
            val t = ts90 and 0xFFFFFFFFL
            b[4] = (t shr 24).toByte()
            b[5] = (t shr 16).toByte()
            b[6] = (t shr 8).toByte()
            b[7] = t.toByte()
            b[8] = (ssrc shr 24).toByte()
            b[9] = (ssrc shr 16).toByte()
            b[10] = (ssrc shr 8).toByte()
            b[11] = ssrc.toByte()
            System.arraycopy(ts, o, b, 12, n)
            try {
                sock.send(DatagramPacket(b, b.size, addr, port))
            } catch (_: Throwable) {
            }
            o += n
        }
    }
}

/** نتیجهٔ مذاکره: اندازهٔ تصویر و نرخ فریمی که باید رمزگذار تولید کند. */
internal class WfdPlan(val width: Int, val height: Int, val fps: Int)

/**
 * RTSP سمت فرستنده روی یک اتصال TCP که تلویزیون (یا ما) برقرار کرده.
 * ترتیب: M1 (ما) / M2 (تلویزیون) ← M3 دریافت قابلیت‌ها ← M4 تنظیم ← M5 «SETUP را شروع کن» ← M6 SETUP ← M7 PLAY.
 */
internal class WfdRtsp(
    private val sock: Socket,
    private val myIp: String,
    private val serverRtpPort: Int,
    private val log: (String) -> Unit,
    private val onPlay: (sinkIp: String, sinkRtpPort: Int, plan: WfdPlan) -> Unit,
    private val onIdr: () -> Unit,
    private val onEnd: (String) -> Unit
) {
    private val inp: InputStream = sock.getInputStream()
    private val out: OutputStream = sock.getOutputStream()
    private var cseq = 0
    private val pending = HashMap<Int, String>()
    private var m1ok = false
    private var m2ok = false
    private var m3sent = false
    private var sinkRtp = 19000
    private var plan = WfdPlan(640, 480, 30)
    private val session = "6b8b4567"
    @Volatile private var ended = false

    fun close() {
        ended = true
        try { sock.close() } catch (_: Throwable) {}
    }

    /** حلقهٔ خواندن؛ روی یک نخ جدا اجرا شود. */
    fun run() {
        try {
            sock.tcpNoDelay = true
            sock.soTimeout = 1500
            sendRequest("OPTIONS", "*", "Require: org.wfa.wfd1.0\r\n", null, "M1")
            var idle = 0
            while (!ended) {
                val head: Pair<String, HashMap<String, String>>? = try {
                    readHead()
                } catch (_: SocketTimeoutException) {
                    idle++
                    if (m1ok && !m3sent && idle >= 1) sendM3()
                    if (idle > 80) { onEnd("timeout"); return }
                    continue
                }
                if (head == null) { onEnd("closed"); return }
                idle = 0
                val (line, hdr) = head
                val len = (hdr["content-length"] ?: "0").trim().toIntOrNull() ?: 0
                val body = if (len > 0) readBody(len) else ""
                handle(line, hdr, body)
            }
        } catch (e: Throwable) {
            if (!ended) onEnd("error:" + (e.message ?: e.javaClass.simpleName))
        }
    }

    // ---- خواندن

    private fun readLine(): String? {
        val sb = StringBuilder()
        while (true) {
            val c = inp.read()
            if (c < 0) return if (sb.isEmpty()) null else sb.toString()
            if (c == '\n'.code) break
            if (c != '\r'.code) sb.append(c.toChar())
        }
        return sb.toString()
    }

    private fun readHead(): Pair<String, HashMap<String, String>>? {
        var line = readLine() ?: return null
        while (line.isEmpty()) line = readLine() ?: return null
        val h = HashMap<String, String>()
        while (true) {
            val l = readLine() ?: return null
            if (l.isEmpty()) break
            val i = l.indexOf(':')
            if (i > 0) h[l.substring(0, i).trim().lowercase()] = l.substring(i + 1).trim()
        }
        return Pair(line, h)
    }

    private fun readBody(len: Int): String {
        val b = ByteArray(len)
        var n = 0
        while (n < len) {
            val k = inp.read(b, n, len - n)
            if (k < 0) break
            n += k
        }
        return String(b, 0, n, Charsets.UTF_8)
    }

    // ---- نوشتن

    @Synchronized
    private fun write(s: String) {
        out.write(s.toByteArray(Charsets.UTF_8))
        out.flush()
    }

    private fun sendRequest(method: String, uri: String, extra: String, body: String?, kind: String) {
        cseq++
        pending[cseq] = kind
        val sb = StringBuilder()
        sb.append(method).append(' ').append(uri).append(" RTSP/1.0\r\nCSeq: ").append(cseq).append("\r\n").append(extra)
        if (body != null) {
            sb.append("Content-Type: text/parameters\r\nContent-Length: ").append(body.toByteArray(Charsets.UTF_8).size).append("\r\n")
        }
        sb.append("\r\n")
        if (body != null) sb.append(body)
        log("-> $method $kind")
        write(sb.toString())
    }

    private fun reply(cs: String, extra: String, body: String? = null) {
        val sb = StringBuilder("RTSP/1.0 200 OK\r\nCSeq: ").append(cs).append("\r\n").append(extra)
        if (body != null) sb.append("Content-Type: text/parameters\r\nContent-Length: ").append(body.toByteArray(Charsets.UTF_8).size).append("\r\n")
        sb.append("\r\n")
        if (body != null) sb.append(body)
        write(sb.toString())
    }

    private fun sendM3() {
        if (m3sent) return
        m3sent = true
        sendRequest(
            "GET_PARAMETER", "rtsp://localhost/wfd1.0", "",
            "wfd_video_formats\r\nwfd_audio_codecs\r\nwfd_client_rtp_ports\r\n", "M3"
        )
    }

    // ---- پردازش

    private fun handle(line: String, hdr: HashMap<String, String>, body: String) {
        val cs = (hdr["cseq"] ?: "0").trim()
        if (line.startsWith("RTSP/")) {
            val kind = pending.remove(cs.toIntOrNull() ?: -1) ?: return
            log("<- $kind ${line.substringAfter(' ').take(20)}")
            if (!line.contains(" 200")) {
                if (kind == "M1" || kind == "M3" || kind == "M4") onEnd("rejected:$kind")
                return
            }
            when (kind) {
                "M1" -> { m1ok = true; if (m2ok) sendM3() }
                "M3" -> { parseM3(body); sendM4() }
                "M4" -> sendRequest("SET_PARAMETER", "rtsp://localhost/wfd1.0", "", "wfd_trigger_method: SETUP\r\n", "M5")
            }
            return
        }
        val method = line.substringBefore(' ')
        log("<- $method")
        when (method) {
            "OPTIONS" -> {
                reply(cs, "Public: org.wfa.wfd1.0, GET_PARAMETER, SET_PARAMETER, SETUP, PLAY, PAUSE, TEARDOWN\r\n")
                m2ok = true
                if (m1ok) sendM3()
            }
            "SETUP" -> {
                val tr = hdr["transport"] ?: ""
                val m = Regex("client_port=(\\d+)").find(tr)
                if (m != null) sinkRtp = m.groupValues[1].toInt()
                reply(cs, "Session: $session;timeout=30\r\nTransport: RTP/AVP/UDP;unicast;client_port=$sinkRtp;server_port=$serverRtpPort\r\n")
            }
            "PLAY" -> {
                reply(cs, "Session: $session\r\n")
                onPlay(sock.inetAddress.hostAddress ?: "", sinkRtp, plan)
            }
            "GET_PARAMETER" -> reply(cs, "Session: $session\r\n")
            "SET_PARAMETER" -> {
                if (body.contains("wfd_idr_request")) onIdr()
                reply(cs, "")
            }
            "PAUSE" -> reply(cs, "Session: $session\r\n")
            "TEARDOWN" -> {
                reply(cs, "")
                onEnd("teardown")
            }
            else -> write("RTSP/1.0 501 Not Implemented\r\nCSeq: $cs\r\n\r\n")
        }
    }

    /** قابلیت‌های تلویزیون را می‌خواند و اندازهٔ تصویر را از میان فرمت‌های رایج انتخاب می‌کند. */
    private fun parseM3(body: String) {
        var cea = 0L
        for (raw in body.split('\n')) {
            val l = raw.trim()
            if (l.startsWith("wfd_video_formats:")) {
                val t = l.substringAfter(':').trim().split(Regex("[ ,]+"))
                if (t.size > 4) cea = t[4].toLongOrNull(16) ?: 0L
            } else if (l.startsWith("wfd_client_rtp_ports:")) {
                val t = l.substringAfter(':').trim().split(' ')
                if (t.size > 1) sinkRtp = t[1].toIntOrNull() ?: sinkRtp
            }
        }
        plan = when {
            (cea and 0x20L) != 0L -> WfdPlan(1280, 720, 30) // 720p30
            (cea and 0x02L) != 0L -> WfdPlan(720, 480, 30) // 480p60 (۳۰ فریم)
            else -> WfdPlan(640, 480, 30) // 640x480p60 (همیشه پشتیبانی می‌شود)
        }
        log("plan ${plan.width}x${plan.height} cea=0x${java.lang.Long.toHexString(cea)} port=$sinkRtp")
    }

    private fun sendM4() {
        val bit = when (plan.width) {
            1280 -> "00000020"
            720 -> "00000002"
            else -> "00000001"
        }
        val body = "wfd_video_formats: 00 00 01 01 $bit 00000000 00000000 00 0000 0000 00 none none\r\n" +
            "wfd_presentation_URL: rtsp://$myIp/wfd1.0/streamid=0 none\r\n" +
            "wfd_client_rtp_ports: RTP/AVP/UDP;unicast $sinkRtp 0 mode=play\r\n"
        sendRequest("SET_PARAMETER", "rtsp://localhost/wfd1.0", "", body, "M4")
    }
}
