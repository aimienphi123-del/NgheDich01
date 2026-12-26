package may

import android.media.AudioTrack
import com.dichsongngu.dich_song_ngu.AmThanhLt

object AmThanh {
    fun wav(pcm: ShortArray, hz: Int): ByteArray {
        val b = java.nio.ByteBuffer.allocate(44 + pcm.size * 2).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()).putInt(36 + pcm.size * 2).put("WAVEfmt ".toByteArray()).putInt(16).putShort(1).putShort(1).putInt(hz).putInt(hz * 2).putShort(2).putShort(16)
            .put("data".toByteArray()).putInt(pcm.size * 2)
        pcm.forEach { b.putShort(it) }
        return b.array()
    }
    /** MP3 → WAV 1 kênh. */
    fun mp3Wav(mp3: ByteArray): ByteArray? {
        val bs = javazoom.jl.decoder.Bitstream(mp3.inputStream()); val g = javazoom.jl.decoder.Decoder()
        var o = ShortArray(1 shl 16); var n = 0; var hz = 24000
        try {
            while (true) {
                val h = bs.readFrame() ?: break
                val s = g.decodeFrame(h, bs) as javazoom.jl.decoder.SampleBuffer; hz = s.sampleFrequency; val k = s.channelCount
                val m = s.bufferLength / k; while (n + m > o.size) o = o.copyOf(o.size * 2)
                for (i in 0 until m) { var t = 0; for (c in 0 until k) t += s.buffer[i * k + c]; o[n++] = (t / k).toShort() }
                bs.closeFrame()
            }
        } finally { try { bs.close() } catch (_: Throwable) {} }
        return if (n == 0) null else wav(o.copyOf(n), hz)
    }
    fun phatWav(w: ByteArray, am: Float): AudioTrack? {
        val (pcm, hz) = AmThanhLt.docWav(w) ?: return null
        val t = AudioTrack.Builder().setAudioFormat(android.media.AudioFormat.Builder().setSampleRate(hz).build()).build()
        t.write(pcm, 0, pcm.size); t.setVolume(am); t.play()
        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({ t.release() }, pcm.size * 1000L / hz + 500)
        return t
    }
}
