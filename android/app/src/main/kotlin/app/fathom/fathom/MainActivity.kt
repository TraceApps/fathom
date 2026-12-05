package app.fathom.fathom

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.IntentFilter
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.annotation.OptIn
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.AudioCapabilities
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Extends AudioServiceActivity (not FlutterActivity) so media-button intents and
// the audio_service media session route to the Flutter engine correctly.
//
// Also wires system Picture-in-Picture: while a video is playing (the Flutter
// side flags it via [pipActive]), pressing Home floats the video into a PiP
// window, and PiP-mode changes are reported back so the player can hide its
// controls.
class MainActivity : AudioServiceActivity() {
    // Fathom itself is opening another app (a browser, the share sheet, the
    // installer): that's not the user leaving to watch elsewhere, so don't float.
    private var launchingOut = false
    private var channel: MethodChannel? = null

    // The PiP window's own buttons (back, play/pause, forward). Without them
    // Android shows the app's media session controls instead, which belong to
    // the music player, so taps there never reached the video. Set by the
    // video screen; a tap comes back over [controls] as "action".
    private var controls: MethodChannel? = null
    private val pipReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val action = intent.getStringExtra(EXTRA_PIP_ACTION) ?: return
            android.util.Log.d("FathomPip", "button $action, channel=${controls != null}")
            controls?.invokeMethod("action", action)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ContextCompat.registerReceiver(
            this, pipReceiver, IntentFilter(ACTION_PIP_CONTROL),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    // Back from the app's first page sends it to the background instead of
    // closing it. Closing destroyed the Flutter engine while the process (and
    // the video engine's players in it) lived on, and the next launch then
    // crashed half the time: cleaning those players up called back into the
    // engine that was gone ("Callback invoked after it has been deleted").
    // It's also what a media app is expected to do: reopening is instant and
    // lands where you were.
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(pipReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    private var castBridge: CastBridge? = null
    private var wheelSfx: WheelSfx? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Native Media3 ExoPlayer video surface (the tunneled Android TV backend,
        // selectable alongside media_kit).
        flutterEngine.platformViewsController.registry.registerViewFactory(
            ExoVideoPlayerFactory.VIEW_TYPE,
            ExoVideoPlayerFactory(flutterEngine.dartExecutor.binaryMessenger),
        )
        // Native Google Cast bridge (Chromecast).
        castBridge = CastBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        // SoundPool for the wheel's peg ticks (see WheelSfx).
        wheelSfx = WheelSfx(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
            io.flutter.FlutterInjector.instance().flutterLoader(),
        )
        // Downloads: publish to shared storage, Open With, Share.
        SharedFiles(this, flutterEngine.dartExecutor.binaryMessenger)
        // Keeps YouTube downloads going while Fathom is off screen.
        DownloadKeepAlive(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        // Boost Dialogue's audio session for the mpv video players.
        BoostSession(this, flutterEngine.dartExecutor.binaryMessenger)
        // A recreated activity with a video still open: give it the PiP
        // settings (Android 12+ auto-enter) the video set on the old one.
        updatePipParams()
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.fathom.player/pip",
        )
        controls = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.fathom.player/pip_controls",
        )
        controls?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setButtons" -> {
                    pipButtons = call.arguments as? Map<*, *>
                    updatePipParams()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setActive" -> {
                    pipActive = call.arguments as? Boolean ?: false
                    // Android 12+ floats the video by itself on the way out
                    // (see pipParams), so it has to hear about the change.
                    updatePipParams()
                    result.success(null)
                }
                "enter" -> {
                    enterPip()
                    result.success(null)
                }
                "isTelevision" -> {
                    // UiModeManager.currentModeType is the "official" TV signal but
                    // it is unreliable on cold boot for some (cheap Amlogic) TV boxes
                    // — it can report NORMAL before the system settles, which made the
                    // app start up in phone/desktop mode (wrong sidebar, no D-pad
                    // handlers). FEATURE_LEANBACK is a STATIC device feature (Google's
                    // recommended Android-TV check) that is correct even during boot,
                    // so treat either signal as "this is a TV".
                    val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
                    val pm = packageManager
                    val isTv =
                        ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
                            pm.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
                            pm.hasSystemFeature("android.hardware.type.television")
                    result.success(isTv)
                }
                // Media commands as Android delivered them to the playback service
                // (third_party/audio_service), for the Diagnostics report.
                "mediaEvents" -> {
                    result.success(com.ryanheise.audioservice.AudioService.fathomEvents())
                }
                "hardwareVideoCodecs" -> {
                    result.success(hardwareVideoCodecs())
                }
                "playableAudioCodecs" -> {
                    result.success(playableAudioCodecs())
                }
                // In-app update: hand the downloaded APK to the system installer.
                // Done here rather than through a plugin because this handler is
                // re-registered with every new activity; the engine is cached by
                // AudioServiceActivity and outlives the activity, and open_filex
                // dropped its channel when the activity was recreated, so updates
                // failed after reopening the app while its media session lived on.
                "installApk" -> {
                    try {
                        val file = File(call.arguments as String)
                        val uri = FileProvider.getUriForFile(
                            this, "$packageName.files", file)
                        val intent = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("install", e.toString(), null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // The Jellyfin (ffmpeg) codec names for which this device has a HARDWARE
    // video decoder, plus "<codec>:10bit" where that decoder takes 10-bit. The Dart side uses this to advertise only these codecs as
    // direct-play, so anything without hardware support (notably AV1 on cheaper
    // TV sticks) transcodes to h264 server-side instead of grinding through a
    // software decoder and stuttering.
    private fun hardwareVideoCodecs(): List<String> {
        // MediaCodec MIME -> ffmpeg/Jellyfin codec name.
        val mimeToCodec = mapOf(
            "video/avc" to "h264",
            "video/hevc" to "hevc",
            "video/x-vnd.on2.vp8" to "vp8",
            "video/x-vnd.on2.vp9" to "vp9",
            "video/av01" to "av1",
            "video/mpeg2" to "mpeg2video",
            "video/mp4v-es" to "mpeg4",
        )
        // The 10-bit profiles per codec (MediaCodecInfo.CodecProfileLevel).
        val tenBitProfiles = mapOf(
            // 10-bit h264 (Hi10P, common in anime encodes) has hardware
            // support almost nowhere.
            "h264" to setOf(MediaCodecInfo.CodecProfileLevel.AVCProfileHigh10),
            "hevc" to setOf(
                MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10,
                MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10HDR10,
                MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10HDR10Plus,
            ),
            "vp9" to setOf(
                MediaCodecInfo.CodecProfileLevel.VP9Profile2,
                MediaCodecInfo.CodecProfileLevel.VP9Profile2HDR,
                MediaCodecInfo.CodecProfileLevel.VP9Profile2HDR10Plus,
            ),
            "av1" to setOf(
                MediaCodecInfo.CodecProfileLevel.AV1ProfileMain10,
                MediaCodecInfo.CodecProfileLevel.AV1ProfileMain10HDR10,
                MediaCodecInfo.CodecProfileLevel.AV1ProfileMain10HDR10Plus,
            ),
        )
        val supported = mutableSetOf<String>()
        try {
            val codecs = MediaCodecList(MediaCodecList.ALL_CODECS)
            for (info in codecs.codecInfos) {
                if (info.isEncoder) continue
                // API 29+ reports this directly; below that, treat known
                // software decoders (Google/"sw"/OMX.google) as non-hardware.
                val isHardware = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    info.isHardwareAccelerated
                } else {
                    val n = info.name.lowercase()
                    !n.contains("google") && !n.contains(".sw.") && !n.startsWith("omx.google")
                }
                if (!isHardware) continue
                for (type in info.supportedTypes) {
                    val codec = mimeToCodec[type.lowercase()] ?: continue
                    supported.add(codec)
                    // A hardware decoder may still be 8-bit only;
                    // ExoPlayer then refuses a 10-bit (HDR) file outright. Say
                    // which ones take 10-bit, so the rest get those transcoded.
                    val tenBit = tenBitProfiles[codec] ?: continue
                    val levels = try {
                        info.getCapabilitiesForType(type).profileLevels
                    } catch (_: Exception) {
                        null
                    } ?: continue
                    if (levels.any { it.profile in tenBit }) supported.add("$codec:10bit")
                }
            }
        } catch (_: Exception) {
        }
        return supported.toList()
    }

    // The Jellyfin (ffmpeg) audio codec names the TV player can play: those
    // with a decoder on the device (software counts: audio is light), PCM,
    // which the player handles itself, and the ones the TV or receiver takes
    // as they are (passthrough). The rest (DTS on most sticks without a
    // receiver) would play as silence, so the server converts them instead.
    @OptIn(UnstableApi::class)
    private fun playableAudioCodecs(): List<String> {
        val mimeToCodecs = mapOf(
            "audio/mp4a-latm" to listOf("aac"),
            "audio/mpeg" to listOf("mp3"),
            "audio/mpeg-l2" to listOf("mp2"),
            "audio/opus" to listOf("opus"),
            "audio/vorbis" to listOf("vorbis"),
            "audio/flac" to listOf("flac"),
            "audio/alac" to listOf("alac"),
            "audio/ac3" to listOf("ac3"),
            "audio/eac3" to listOf("eac3"),
            "audio/eac3-joc" to listOf("eac3"),
            "audio/vnd.dts" to listOf("dts", "dca"),
            "audio/vnd.dts.hd" to listOf("dts", "dca"),
            "audio/true-hd" to listOf("truehd"),
            "audio/3gpp" to listOf("amr_nb"),
            "audio/amr-wb" to listOf("amr_wb"),
        )
        val playable = mutableSetOf("pcm", "pcm_s16le", "pcm_s24le")
        try {
            for (info in MediaCodecList(MediaCodecList.ALL_CODECS).codecInfos) {
                if (info.isEncoder) continue
                for (type in info.supportedTypes) {
                    mimeToCodecs[type.lowercase()]?.let { playable.addAll(it) }
                }
            }
        } catch (_: Exception) {
        }
        try {
            val caps = AudioCapabilities.getCapabilities(this)
            if (caps.supportsEncoding(C.ENCODING_AC3)) playable.add("ac3")
            if (caps.supportsEncoding(C.ENCODING_E_AC3) ||
                caps.supportsEncoding(C.ENCODING_E_AC3_JOC)) playable.add("eac3")
            if (caps.supportsEncoding(C.ENCODING_DTS) ||
                caps.supportsEncoding(C.ENCODING_DTS_HD)) playable.addAll(listOf("dts", "dca"))
            if (caps.supportsEncoding(C.ENCODING_DOLBY_TRUEHD)) playable.add("truehd")
        } catch (_: Exception) {
        }
        return playable.toList()
    }

    private fun enterPip() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            enterPictureInPictureMode(pipParams())
        }
    }

    private fun pipParams(): PictureInPictureParams {
        val b = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9))
        // An empty list falls back to the system's default controls.
        b.setActions(pipActions())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+: float as the app is left, during the home swipe or a
            // switch from the taskbar or recents, rather than after it from
            // onUserLeaveHint (which gesture navigation and tablet taskbars
            // don't reliably give). Off whenever no video is open.
            b.setAutoEnterEnabled(pipActive && !launchingOut)
            // Video: resize by scaling the picture, not by re-laying out.
            b.setSeamlessResizeEnabled(false)
        }
        return b.build()
    }

    // Refresh the window's buttons (play turns to pause and back) while it's
    // open; outside PiP this just primes the next entry.
    private fun updatePipParams() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            setPictureInPictureParams(pipParams())
        } catch (_: Exception) {
        }
    }

    private fun pipActions(): List<RemoteAction> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return emptyList()
        val b = pipButtons ?: return emptyList()
        val playing = b["playing"] == true
        val list = mutableListOf<RemoteAction>()
        fun add(id: String, icon: Int, label: String?, code: Int) {
            val text = label ?: id
            val intent = Intent(ACTION_PIP_CONTROL)
                .setPackage(packageName)
                .putExtra(EXTRA_PIP_ACTION, id)
            val pending = PendingIntent.getBroadcast(
                this, code, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            list.add(RemoteAction(Icon.createWithResource(this, icon), text, text, pending))
        }
        add("back", android.R.drawable.ic_media_rew, b["backLabel"] as? String, 1)
        // Play and pause need their own label and request code: Android 12+
        // only redraws the window's buttons when a title, description or
        // intent changes (it never compares icons), so a shared one left the
        // pause icon up after pausing.
        if (playing) {
            add("pause", android.R.drawable.ic_media_pause, b["pauseLabel"] as? String, 2)
        } else {
            add("play", android.R.drawable.ic_media_play, b["playLabel"] as? String, 4)
        }
        add("forward", android.R.drawable.ic_media_ff, b["forwardLabel"] as? String, 3)
        // Some devices allow fewer than three buttons; keep play/pause.
        val max = maxPipActions()
        return if (list.size <= max) list else listOf(list[1])
    }

    private fun maxPipActions(): Int = try {
        maxNumPictureInPictureActions
    } catch (_: Exception) {
        3
    }

    // Fired when the user leaves the app (e.g. Home). Before Android 12, enter
    // PiP here if a video is active, so playback floats instead of pausing.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12+ enters by itself (setAutoEnterEnabled in pipParams).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) return
        if (pipActive && !launchingOut) enterPip()
    }

    // Every activity Fathom starts goes through here (url_launcher, share,
    // the installer). Android counts those as the user leaving too.
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (pipActive && !launchingOut) {
            launchingOut = true
            updatePipParams()
        }
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onResume() {
        super.onResume()
        if (launchingOut) {
            launchingOut = false
            updatePipParams()
        }
    }

    companion object {
        // Kept here, not on the activity, so a recreated activity still shows
        // the buttons the video set (the Flutter engine outlives it).
        private var pipButtons: Map<*, *>? = null
        // Whether a video screen is open (it floats when the app is left).
        // Kept here for the same reason as the buttons.
        private var pipActive = false
        private const val ACTION_PIP_CONTROL = "app.fathom.player.PIP_CONTROL"
        private const val EXTRA_PIP_ACTION = "action"
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pipModeChanged", isInPictureInPictureMode)
    }
}
