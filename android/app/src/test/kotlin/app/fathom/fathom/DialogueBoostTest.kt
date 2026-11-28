package app.fathom.fathom

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.random.Random
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DialogueBoostTest {
    private val sr = 48000

    /// 4 s of quiet, syllable-paced "speech" near -30 dBFS RMS, then 2 s of a
    /// loud rumble peaking near 0 dBFS: a film's quiet talk and its explosion.
    private fun clip(): FloatArray {
        val out = ArrayList<Float>()
        val rnd = Random(1)
        repeat(3) {
            for (i in 0 until 4 * sr) {
                val t = i.toDouble() / sr
                val env = 0.5 + 0.5 * sin(2 * PI * 4 * t)
                var s = 0.0
                for (k in intArrayOf(1, 2, 3, 5, 8, 13)) s += sin(2 * PI * 150 * k * t) / k
                val v = (0.105 * env * s / 1.8).toFloat()
                out.add(v); out.add(v)
            }
            var lp = 0.0
            val boom = DoubleArray(2 * sr)
            for (i in boom.indices) { lp = lp * 0.97 + (rnd.nextDouble() * 2 - 1) * 0.03; boom[i] = lp }
            val g = 0.98 / boom.maxOf { abs(it) }
            for (v in boom) { out.add((v * g).toFloat()); out.add((v * g).toFloat()) }
        }
        return out.toFloatArray()
    }

    private fun rmsDb(x: FloatArray, fromSec: Double, lenSec: Double): Double {
        val a = (fromSec * sr).toInt() * 2
        val n = (lenSec * sr).toInt() * 2
        var sum = 0.0
        for (i in a until a + n) sum += x[i].toDouble() * x[i]
        return 20 * log10(sqrt(sum / n))
    }

    @Test
    fun liftsSpeechTamesLoudAndNeverClips() {
        val input = clip()
        val out = input.copyOf()
        // Odd-sized blocks, as the sink hands them over.
        val d = DialogueBoost(sr, 2)
        var i = 0
        while (i < out.size) {
            val n = minOf(1234 * 2, out.size - i)
            val block = out.copyOfRange(i, i + n)
            d.process(block)
            block.copyInto(out, i)
            i += n
        }
        System.getenv("BOOST_OUT")?.let { writeWav(File(it), out) }
        System.getenv("BOOST_IN")?.let { writeWav(File(it), input) }

        val speechGain = rmsDb(out, 6.5, 1.5) - rmsDb(input, 6.5, 1.5)
        val loudGain = rmsDb(out, 10.2, 1.5) - rmsDb(input, 10.2, 1.5)
        println("speech %+.2f dB, loud %+.2f dB, peak %.3f".format(speechGain, loudGain, out.maxOf { abs(it) }))
        assertTrue("speech lifted: $speechGain", speechGain in 5.0..8.0)
        assertTrue("loud lowered: $loudGain", loudGain in -7.0..-3.0)
        assertTrue("peak under -1 dBFS", out.all { abs(it) <= DialogueBoost.LIMIT.toFloat() + 1e-6f })
    }

    @Test
    fun limiterHoldsEvenOnFullScaleInput() {
        val x = FloatArray(sr * 2) { if (it % 2 == 0) 1f else -1f }
        DialogueBoost(sr, 2).process(x)
        assertTrue(x.all { abs(it) <= DialogueBoost.LIMIT.toFloat() + 1e-6f })
    }

    private fun processor(enabled: Boolean, encoding: Int): DialogueBoostProcessor {
        val p = DialogueBoostProcessor()
        p.enabled = enabled
        p.configure(AudioProcessor.AudioFormat(sr, 2, encoding))
        p.flush()
        return p
    }

    private fun run16(p: DialogueBoostProcessor, samples: ShortArray): ShortArray {
        val inBuf = ByteBuffer.allocateDirect(samples.size * 2).order(ByteOrder.nativeOrder())
        for (s in samples) inBuf.putShort(s)
        inBuf.flip()
        p.queueInput(inBuf)
        val o = p.output
        val res = ShortArray(o.remaining() / 2)
        for (k in res.indices) res[k] = o.getShort()
        return res
    }

    @Test
    fun offCopiesAudioThroughUnchanged() {
        val s = ShortArray(4800) { ((it * 37) % 2000 - 1000).toShort() }
        assertArrayEquals(s, run16(processor(false, C.ENCODING_PCM_16BIT), s))
    }

    @Test
    fun onChangesPcm16AndFloat() {
        val s = ShortArray(9600) { (sin(it / 20.0) * 600).toInt().toShort() }
        val boosted = run16(processor(true, C.ENCODING_PCM_16BIT), s)
        assertTrue(boosted.size == s.size)
        // Quiet input (-35 dBFS) comes out louder.
        assertTrue(boosted.drop(4800).maxOf { abs(it.toInt()) } > 900)

        val p = processor(true, C.ENCODING_PCM_FLOAT)
        val f = ByteBuffer.allocateDirect(9600 * 4).order(ByteOrder.nativeOrder())
        for (k in 0 until 9600) f.putFloat((sin(k / 20.0) * 0.018).toFloat())
        f.flip()
        p.queueInput(f)
        val o = p.output
        var peak = 0f
        while (o.hasRemaining()) peak = maxOf(peak, abs(o.getFloat()))
        assertTrue("float boosted: $peak", peak > 0.027f)
    }

    @Test
    fun encodedAudioIsNotProcessed() {
        val p = DialogueBoostProcessor()
        p.configure(AudioProcessor.AudioFormat(sr, 2, C.ENCODING_AC3))
        assertTrue(!p.isActive)
    }

    private fun writeWav(f: File, x: FloatArray) {
        val data = ByteBuffer.allocate(x.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (v in x) data.putShort((v * 32767).toInt().coerceIn(-32768, 32767).toShort())
        val h = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        h.put("RIFF".toByteArray()).putInt(36 + data.capacity()).put("WAVE".toByteArray())
            .put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(2).putInt(sr)
            .putInt(sr * 4).putShort(4).putShort(16).put("data".toByteArray()).putInt(data.capacity())
        f.writeBytes(h.array() + data.array())
    }
}
