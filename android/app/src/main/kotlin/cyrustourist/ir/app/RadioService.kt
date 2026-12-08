package cyrustourist.ir.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/** پخش رادیوی اینترنتی در پس‌زمینه (سرویس پیش‌زمینه از نوع mediaPlayback). */
class RadioService : Service() {
    companion object {
        /** وضعیت فعلی: stopped | loading | playing | error */
        @Volatile var state = "stopped"
        @Volatile var url = ""
        @Volatile var name = ""
        private const val STOP = "cyrus.radio.STOP"
        private const val CHANNEL = "cyrus_radio"
        private const val ID = 7710

        fun play(context: Context, streamUrl: String, title: String) {
            val i = Intent(context, RadioService::class.java).putExtra("url", streamUrl).putExtra("name", title)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, RadioService::class.java))
        }
    }

    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> stopSelf()
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> player?.setVolume(0f, 0f)
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> player?.setVolume(0.2f, 0.2f)
            AudioManager.AUDIOFOCUS_GAIN -> player?.setVolume(1f, 1f)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val next = intent?.getStringExtra("url")
        if (intent?.action == STOP || next == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        url = next
        name = intent.getStringExtra("name") ?: ""
        state = "loading"
        showNotification()
        requestFocus()
        start(next)
        return START_NOT_STICKY
    }

    private fun attributes() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    private fun start(streamUrl: String) {
        player?.release()
        val p = MediaPlayer()
        player = p
        try {
            p.setAudioAttributes(attributes())
            p.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            p.setDataSource(streamUrl)
            p.setOnPreparedListener { it.start(); state = "playing" }
            p.setOnErrorListener { _, _, _ -> state = "error"; true }
            p.setOnCompletionListener { state = "error" }
            p.prepareAsync()
        } catch (_: Exception) {
            state = "error"
        }
    }

    @Suppress("DEPRECATION")
    private fun requestFocus() {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= 26) {
            val r = focus ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attributes())
                .setOnAudioFocusChangeListener(focusListener)
                .build()
            focus = r
            am.requestAudioFocus(r)
        } else {
            am.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        }
    }

    @Suppress("DEPRECATION")
    private fun showNotification() {
        if (Build.VERSION.SDK_INT >= 26) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                .createNotificationChannel(NotificationChannel(CHANNEL, "Radio", NotificationManager.IMPORTANCE_LOW))
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val stopIntent = PendingIntent.getService(this, 1, Intent(this, RadioService::class.java).setAction(STOP), flags)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            builder.setContentIntent(PendingIntent.getActivity(this, 0, it, flags))
        }
        val n = builder
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setContentTitle(name)
            .setContentText("Cyrus Radio")
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "■ Stop", stopIntent)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(ID, n)
        }
    }

    @Suppress("DEPRECATION")
    override fun onDestroy() {
        player?.release()
        player = null
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= 26) focus?.let { am.abandonAudioFocusRequest(it) }
        else am.abandonAudioFocus(focusListener)
        state = "stopped"
        url = ""
        name = ""
        super.onDestroy()
    }
}
