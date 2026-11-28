package app.fathom.fathom

import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/// Boost Dialogue: the same chain the mpv player runs as its `af` filter
/// (lib/services/boost_dialogue.dart), so both players sound alike:
///
///  1. a gentle presence lift, +3 dB at 2.5 kHz (Q 1), where speech is
///     understood;
///  2. a compressor, a port of ffmpeg's acompressor (RMS detection, channels
///     linked by their loudest, soft knee): 3:1 above -30 dBFS, 10 ms attack,
///     200 ms release, +10 dB makeup;
///  3. a peak limiter at -1 dBFS, so the makeup can never clip.
///
/// Quiet speech comes up about 6 dB and loud scenes come down about 5 dB.
/// Pure Kotlin on interleaved float samples, so it is testable on its own.
class DialogueBoost(sampleRate: Int, private val channels: Int) {
    // Peaking EQ (RBJ cookbook), one state pair per channel.
    private val b0: Double
    private val b1: Double
    private val b2: Double
    private val a1: Double
    private val a2: Double
    private val z1 = DoubleArray(channels)
    private val z2 = DoubleArray(channels)

    private val attack = min(1.0, 1.0 / (ATTACK_MS * sampleRate / 4000.0))
    private val release = min(1.0, 1.0 / (RELEASE_MS * sampleRate / 4000.0))
    private val thres = ln(THRESHOLD)
    private val kneeStart = ln(THRESHOLD / sqrt(KNEE))
    private val kneeStop = ln(THRESHOLD * sqrt(KNEE))
    private val compressedKneeStop = (kneeStop - thres) / RATIO + thres
    // RMS detection runs on squared samples, so the knee's start is squared too.
    private val linKneeStart = (THRESHOLD / sqrt(KNEE)).pow(2)
    private var slope = 0.0

    private var limiterGain = 1.0
    private val limiterRelease = 1.0 - exp(-1.0 / (LIMITER_RELEASE_MS * sampleRate / 1000.0))

    private val frame = DoubleArray(channels)

    init {
        val a = 10.0.pow(EQ_GAIN_DB / 40.0)
        val w0 = 2.0 * Math.PI * EQ_FREQ / sampleRate
        val alpha = sin(w0) / (2.0 * EQ_Q)
        val c = cos(w0)
        val a0 = 1.0 + alpha / a
        b0 = (1.0 + alpha * a) / a0
        b1 = -2.0 * c / a0
        b2 = (1.0 - alpha * a) / a0
        a1 = -2.0 * c / a0
        a2 = (1.0 - alpha / a) / a0
    }

    /// Processes [count] interleaved samples of [buf] in place.
    fun process(buf: FloatArray, count: Int = buf.size) {
        var i = 0
        while (i + channels <= count) {
            var peak = 0.0
            for (ch in 0 until channels) {
                val x = buf[i + ch].toDouble()
                val y = b0 * x + z1[ch]
                z1[ch] = b1 * x - a1 * y + z2[ch]
                z2[ch] = b2 * x - a2 * y
                frame[ch] = y
                peak = max(peak, abs(y))
            }
            val sq = peak * peak
            slope += (sq - slope) * (if (sq > slope) attack else release)
            var gain = (if (slope > 0 && slope > linKneeStart) compressorGain(slope) else 1.0) * MAKEUP
            // Limiter: instant attack, smooth release.
            val out = peak * gain
            val need = if (out > LIMIT) LIMIT / out else 1.0
            limiterGain = if (need < limiterGain) need
            else min(need, limiterGain + (1.0 - limiterGain) * limiterRelease)
            gain *= limiterGain
            for (ch in 0 until channels) buf[i + ch] = (frame[ch] * gain).toFloat()
            i += channels
        }
    }

    fun reset() {
        z1.fill(0.0); z2.fill(0.0); slope = 0.0; limiterGain = 1.0
    }

    private fun compressorGain(linSlope: Double): Double {
        val s = ln(linSlope) * 0.5
        var g = (s - thres) / RATIO + thres
        if (KNEE > 1.0 && s < kneeStop) {
            g = hermite(s, kneeStart, kneeStop, kneeStart, compressedKneeStop, 1.0, 1.0 / RATIO)
        }
        return exp(g - s)
    }

    private fun hermite(x: Double, x0: Double, x1: Double, p0: Double, p1: Double, m0In: Double, m1In: Double): Double {
        val w = x1 - x0
        val t = (x - x0) / w
        val m0 = m0In * w
        val m1 = m1In * w
        val t2 = t * t
        val t3 = t2 * t
        return (2 * p0 + m0 - 2 * p1 + m1) * t3 + (-3 * p0 - 2 * m0 + 3 * p1 - m1) * t2 + m0 * t + p0
    }

    companion object {
        const val EQ_FREQ = 2500.0
        const val EQ_Q = 1.0
        const val EQ_GAIN_DB = 3.0
        const val THRESHOLD = 0.0316 // -30 dBFS
        const val RATIO = 3.0
        const val ATTACK_MS = 10.0
        const val RELEASE_MS = 200.0
        const val MAKEUP = 3.16 // +10 dB
        const val KNEE = 2.82843
        const val LIMIT = 0.891 // -1 dBFS
        const val LIMITER_RELEASE_MS = 50.0
    }
}

/// Runs [DialogueBoost] inside ExoPlayer's audio sink, on decoded PCM (16-bit
/// or float). Encoded audio sent to a receiver as-is (passthrough) never
/// reaches an audio processor, so Boost Dialogue can't apply to it; the
/// player reports that case to Dart (see ExoVideoPlayer's "boostApplies").
///
/// Always active for PCM so turning it on or off mid-film is instant (no
/// sink reconfiguration, no gap): when off it copies the audio through.
///
/// Media3 1.4 runs app audio processors on 16-bit PCM (after its own
/// conversion), and skips them altogether when the sink's float output is
/// on: keep ExoVideoPlayer's sink on 16-bit, or Boost Dialogue silently stops.
/// The float branch below is there for a Media3 that hands float over.
@OptIn(UnstableApi::class)
class DialogueBoostProcessor : BaseAudioProcessor() {
    @Volatile var enabled = false
        set(value) {
            if (value && !field) pendingReset = true
            field = value
        }
    @Volatile private var pendingReset = false

    private var dsp: DialogueBoost? = null
    private var scratch = FloatArray(0)

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT &&
            inputAudioFormat.encoding != C.ENCODING_PCM_FLOAT
        ) {
            return AudioProcessor.AudioFormat.NOT_SET
        }
        return inputAudioFormat
    }

    override fun onFlush() {
        val f = inputAudioFormat
        dsp = if (f.sampleRate > 0 && f.channelCount > 0) DialogueBoost(f.sampleRate, f.channelCount) else null
    }

    override fun onReset() {
        dsp = null
        scratch = FloatArray(0)
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val size = inputBuffer.remaining()
        if (size == 0) return
        val out = replaceOutputBuffer(size)
        val d = dsp
        if (!enabled || d == null) {
            out.put(inputBuffer)
            out.flip()
            return
        }
        if (pendingReset) {
            d.reset()
            pendingReset = false
            // Once per switch-on, for Diagnostics / logcat.
            val f = inputAudioFormat
            try {
                Log.i("FathomBoost", "Boost Dialogue on: ${f.sampleRate} Hz, ${f.channelCount} ch, encoding ${f.encoding}")
            } catch (_: RuntimeException) {
                // JVM tests have no android.util.Log.
            }
        }
        val float = inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT
        val n = if (float) size / 4 else size / 2
        if (scratch.size < n) scratch = FloatArray(n)
        val src = inputBuffer.order(ByteOrder.nativeOrder())
        if (float) {
            for (k in 0 until n) scratch[k] = src.getFloat()
        } else {
            for (k in 0 until n) scratch[k] = src.getShort() / 32768f
        }
        d.process(scratch, n)
        out.order(ByteOrder.nativeOrder())
        if (float) {
            for (k in 0 until n) out.putFloat(scratch[k])
        } else {
            for (k in 0 until n) {
                val v = (scratch[k] * 32768f).toInt().coerceIn(-32768, 32767)
                out.putShort(v.toShort())
            }
        }
        out.flip()
    }
}
