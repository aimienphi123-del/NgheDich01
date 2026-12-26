// Co giãn giữ cao độ, thay SonicAudioProcessor của media3 (cùng cách gọi). Thuật toán: chồng–cộng theo chu kỳ giọng (AMDF), viết lại từ mô tả của Sonic.
@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package androidx.media3.common.audio

import java.nio.ByteBuffer
import java.nio.ByteOrder

interface AudioProcessor { class AudioFormat(val hz: Int, val kenh: Int, val ma: Int); class StreamMetadata { companion object { val DEFAULT = StreamMetadata() } } }
class SonicAudioProcessor {
    private var toc = 1f; private var hz = 24000
    private val vao = java.io.ByteArrayOutputStream(); private var ra: ByteArray? = null; private var het = false
    fun setSpeed(f: Float): Float { toc = f; return f }
    fun setPitch(f: Float) = f
    fun configure(a: AudioProcessor.AudioFormat) = a.also { hz = it.hz }
    fun flush(m: AudioProcessor.StreamMetadata) {}
    fun queueInput(b: ByteBuffer) { val a = ByteArray(b.remaining()); b.get(a); vao.write(a) }
    fun queueEndOfStream() { val b = vao.toByteArray(); val s = ShortArray(b.size / 2); ByteBuffer.wrap(b).order(ByteOrder.nativeOrder()).asShortBuffer().get(s)
        val k = gian(s, hz, toc); ra = ByteArray(k.size * 2).also { ByteBuffer.wrap(it).order(ByteOrder.nativeOrder()).asShortBuffer().put(k) } }
    val output: ByteBuffer get() { val r = ra ?: return ByteBuffer.allocate(0); if (het) return ByteBuffer.allocate(0); het = true; return ByteBuffer.wrap(r) }
    val isEnded get() = het
    fun reset() {}
    companion object {
        fun gian(x: ShortArray, hz: Int, toc: Float): ShortArray {
            val nho = hz / 400; val lon = hz / 65
            if (x.size < lon * 3 || toc <= 0f) return x
            val ra = ShortArray((x.size / toc).toInt() + lon * 4); var o = 0; var p = 0
            fun ghi(v: Int) { if (o < ra.size) ra[o++] = v.toShort() }
            fun chuKy(i: Int): Int {                                                      // AMDF: thưa trước, kỹ sau
                val b = maxOf(1, hz / 4000); var tot = nho; var it = Double.MAX_VALUE
                var t = nho; while (t <= lon) { var d = 0L; var j = 0; while (j < t) { d += kotlin.math.abs(x[i + j] - x[i + j + t]); j += b }; val v = d.toDouble() * b / t; if (v < it) { it = v; tot = t }; t += b }
                val a = maxOf(nho, tot - b); val z = minOf(lon, tot + b); it = Double.MAX_VALUE
                for (u in a..z) { var d = 0L; for (j in 0 until u) d += kotlin.math.abs(x[i + j] - x[i + j + u]); val v = d.toDouble() / u; if (v < it) { it = v; tot = u } }
                return tot
            }
            var du = 0.0
            while (p + 2 * lon < x.size) {
                if (du >= 1) { val n = minOf(du.toInt(), x.size - 2 * lon - p); for (k in 0 until n) ghi(x[p + k].toInt()); p += n; du -= n; if (n == 0) break; continue }
                val t = chuKy(p)
                if (toc > 1f) {                                                            // bỏ một chu kỳ
                    val n = if (toc >= 2f) (t / (toc - 1f)).toInt().coerceAtLeast(1) else t
                    for (k in 0 until n) ghi((x[p + k] * (n - k) + x[p + t + k] * k) / n)
                    p += t + n; if (toc < 2f) du += t * (2.0 - toc) / (toc - 1.0)
                } else {                                                                   // thêm một chu kỳ
                    val n = if (toc <= 0.5f) (t * toc / (1f - toc)).toInt().coerceAtLeast(1) else t
                    for (k in 0 until t) ghi(x[p + k].toInt())
                    for (k in 0 until n) ghi((x[p + t + k] * (n - k) + x[p + k] * k) / n)
                    p += n; if (toc > 0.5f) du += t * (2.0 * toc - 1.0) / (1.0 - toc)
                }
            }
            while (p < x.size) ghi(x[p++].toInt())
            return ra.copyOf(o)
        }
    }
}
