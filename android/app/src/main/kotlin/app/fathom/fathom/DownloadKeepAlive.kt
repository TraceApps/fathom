package app.fathom.fathom

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/// Keeps YouTube downloads going while Fathom isn't on screen.
///
/// Jellyfin downloads run in background_downloader's own foreground service.
/// YouTube downloads can't: they're fetched in ranged chunks (YouTube
/// throttles a plain download to a crawl) and the video and audio are merged
/// with ffmpeg afterwards, all in Fathom itself. Without help, Android
/// freezes that the moment Fathom leaves the screen. This foreground service
/// runs while any YouTube download is under way: its notification shows the
/// progress, it holds the CPU awake and Wi-Fi up with the screen off, and it
/// stops when the last download ends. Dart drives it ("update" / "stop") and
/// posts the finished or failed notification ("finished").
class DownloadKeepAlive(private val context: Context, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "app.fathom.player/download_keepalive").setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    call.argument<String>("channel")?.let { channelName = it }
                    val title = call.argument<String>("title") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val progress = (call.argument<Number>("progress"))?.toInt() ?: -1
                    update(title, text, progress)
                    result.success(null)
                }
                "stop" -> {
                    context.stopService(Intent(context, DownloadKeepAliveService::class.java))
                    result.success(null)
                }
                "finished" -> {
                    call.argument<String>("channel")?.let { channelName = it }
                    val title = call.argument<String>("title") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val id = call.argument<String>("id") ?: text
                    finished(title, text, id)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun update(title: String, text: String, progress: Int) {
        DownloadKeepAliveService.title = title
        DownloadKeepAliveService.text = text
        DownloadKeepAliveService.progress = progress
        val running = DownloadKeepAliveService.instance
        if (running != null) {
            running.refresh()
            return
        }
        // Started while Fathom is on screen (a download is begun from it), so
        // Android allows the foreground start.
        try {
            androidx.core.content.ContextCompat.startForegroundService(
                context, Intent(context, DownloadKeepAliveService::class.java),
            )
        } catch (e: RuntimeException) {
            android.util.Log.w(TAG, "couldn't start the download service", e)
        }
    }

    private fun finished(title: String, text: String, id: String) {
        ensureChannel(context)
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fathom)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(openApp(context))
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .build()
        try {
            context.getSystemService(NotificationManager::class.java)
                .notify(id.hashCode() and 0x3fffffff, n)
        } catch (e: SecurityException) {
            // Notifications not allowed: the Downloads tab still says it.
        }
    }

    companion object {
        const val TAG = "FathomDownloads"
        const val CHANNEL = "youtube_downloads"
        const val ONGOING_ID = 0x46_44_4c // "FDL"

        /// The channel's name in Android's settings, in Fathom's language.
        @Volatile var channelName: String = "YouTube Downloads"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            // Creating it again only updates the name (a language change).
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, channelName, NotificationManager.IMPORTANCE_LOW),
            )
        }

        fun openApp(context: Context): PendingIntent {
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)
            launch.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            return PendingIntent.getActivity(
                context, 0, launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}

class DownloadKeepAliveService : Service() {
    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        DownloadKeepAlive.ensureChannel(this)
        ServiceCompat.startForeground(
            this, DownloadKeepAlive.ONGOING_ID, build(),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0,
        )
        if (wake == null) {
            wake = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Fathom:youtube-downloads")
                .apply { setReferenceCounted(false); acquire(6 * 60 * 60 * 1000L) }
        }
        if (wifi == null) {
            @Suppress("DEPRECATION")
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF
            wifi = (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager)
                .createWifiLock(mode, "Fathom:youtube-downloads")
                .apply { setReferenceCounted(false); acquire() }
        }
        // Not restarted on its own after Android ends the process: the
        // downloads went with it, and Fathom picks them up when it opens.
        return START_NOT_STICKY
    }

    fun refresh() {
        try {
            getSystemService(NotificationManager::class.java)
                .notify(DownloadKeepAlive.ONGOING_ID, build())
        } catch (_: SecurityException) {}
    }

    private fun build(): Notification {
        val b = NotificationCompat.Builder(this, DownloadKeepAlive.CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fathom)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(DownloadKeepAlive.openApp(this))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        if (progress in 0..100) b.setProgress(100, progress, false) else b.setProgress(0, 0, true)
        return b.build()
    }

    override fun onDestroy() {
        instance = null
        try { wake?.release() } catch (_: RuntimeException) {}
        try { wifi?.release() } catch (_: RuntimeException) {}
        wake = null
        wifi = null
        super.onDestroy()
    }

    companion object {
        @Volatile var instance: DownloadKeepAliveService? = null
        @Volatile var title: String = ""
        @Volatile var text: String = ""
        @Volatile var progress: Int = -1
    }
}
