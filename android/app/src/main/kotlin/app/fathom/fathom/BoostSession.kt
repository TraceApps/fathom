package app.fathom.fathom

import android.content.Context
import android.media.AudioManager
import android.media.audiofx.DynamicsProcessing
import android.os.Build
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/// Boost Dialogue for the mpv (media_kit) video players on Android.
///
/// The libmpv media_kit ships for Android has no compressor or limiter in its
/// ffmpeg, so the `af` chain the desktop runs (lib/services/boost_dialogue.dart)
/// can't run there. Instead every mpv video player plays through one audio
/// session (mpv's documented `--audiotrack-session-id`, made for audio
/// effects), and Android's own DynamicsProcessing on that session does the
/// same job with DialogueBoost.kt's numbers: a +3 dB lift over the speech
/// presence band (1.8 to 3.5 kHz, a band rather than a peak), a 3:1
/// compressor above -30 dBFS with +10 dB makeup, and a -1 dBFS limiter.
/// Android's compressor works on each channel by itself, where the ExoPlayer
/// and desktop chains follow the loudest. Android 9 and later.
///
/// The session and its effect belong to the process, not to this object: the
/// Flutter engine (and the players on the session) outlive a recreated
/// activity, which makes a new BoostSession. A second session there would
/// leave the players on the first, whose effect nothing switched any more.
class BoostSession(context: Context, messenger: BinaryMessenger) {
    private val audio =
        context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    init {
        MethodChannel(messenger, "app.fathom.player/boost_session").setMethodCallHandler { call, result ->
            when (call.method) {
                "session" -> result.success(ensure())
                "setEnabled" -> {
                    val on = call.argument<Boolean>("enabled") ?: false
                    ensure()
                    try {
                        effect?.enabled = on
                    } catch (e: RuntimeException) {
                        Log.w(TAG, "Boost Dialogue: couldn't switch the effect", e)
                    }
                    result.success(effect?.enabled ?: false)
                }
                else -> result.notImplemented()
            }
        }
    }

    /// The shared session for mpv's video players, with its effect attached.
    /// Null below Android 9 or if the effect can't be made on this device.
    private fun ensure(): Int? {
        synchronized(BoostSession) {
            sessionId?.let { return it }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return null
            return try {
                val id = audio.generateAudioSessionId()
                if (id == AudioManager.ERROR) return null
                effect = DynamicsProcessing(0, id, config()).apply { enabled = false }
                sessionId = id
                Log.i(TAG, "Boost Dialogue session $id ready")
                id
            } catch (e: RuntimeException) {
                Log.w(TAG, "Boost Dialogue: DynamicsProcessing unavailable", e)
                null
            }
        }
    }

    private fun config(): DynamicsProcessing.Config {
        val b = DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
            CHANNELS,
            true, 3, // pre-EQ: below, at and above the speech presence band
            true, 1, // one full-range compressor band
            false, 0,
            true, // limiter
        )
        val c = b.build()
        val eq = DynamicsProcessing.Eq(true, true, 3)
        eq.setBand(0, DynamicsProcessing.EqBand(true, 1800f, 0f))
        eq.setBand(1, DynamicsProcessing.EqBand(true, 3500f, DialogueBoost.EQ_GAIN_DB.toFloat()))
        eq.setBand(2, DynamicsProcessing.EqBand(true, 20000f, 0f))
        c.setPreEqAllChannelsTo(eq)
        val band = DynamicsProcessing.MbcBand(
            true,
            20000f,
            DialogueBoost.ATTACK_MS.toFloat(),
            DialogueBoost.RELEASE_MS.toFloat(),
            DialogueBoost.RATIO.toFloat(),
            -30f, // DialogueBoost.THRESHOLD in dBFS
            9f, // DialogueBoost.KNEE (2.83x) spans 9 dB
            -90f, // no noise gate
            1f,
            0f,
            10f, // DialogueBoost.MAKEUP in dB
        )
        val mbc = DynamicsProcessing.Mbc(true, true, 1)
        mbc.setBand(0, band)
        c.setMbcAllChannelsTo(mbc)
        c.setLimiterAllChannelsTo(
            DynamicsProcessing.Limiter(
                true, true, 0,
                1f, // attack ms
                DialogueBoost.LIMITER_RELEASE_MS.toFloat(),
                10f, // ratio
                -1f, // DialogueBoost.LIMIT in dBFS
                0f,
            ),
        )
        return c
    }

    companion object {
        private var sessionId: Int? = null
        private var effect: DynamicsProcessing? = null
        private const val TAG = "FathomBoost"
        // Up to 7.1: Android processes the session at the track's channel
        // count, and every channel gets the same settings.
        private const val CHANNELS = 8
    }
}
