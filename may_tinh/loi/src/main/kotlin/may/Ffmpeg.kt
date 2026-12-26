package may

import android.media.MediaFormat
import com.dichsongngu.dich_song_ngu.NguonYoutube
import java.io.File

/** ffmpeg đi kèm app: đọc tiếng, chụp khung, ghép tệp tải. Không qua cửa sổ dòng lệnh, tham số truyền rời (không ghép chuỗi lệnh). */
object Ffmpeg {
    val tep: String by lazy {
        val d = File(ThuMuc.kem, if (ThuMuc.laWin) "ffmpeg.exe" else "ffmpeg")
        if (d.isFile) d.path else "ffmpeg"
    }
    private fun nguon(u: String) = if (u.startsWith("http")) listOf("-user_agent", NguonYoutube.UA, "-i", u) else listOf("-i", u)
    private fun chay(ts: List<String>, giay: Long = 60): Pair<Int, String> {
        val p = ProcessBuilder(listOf(tep, "-hide_banner", "-nostdin") + ts).redirectErrorStream(true).start()
        val s = StringBuilder(); val t = Thread { p.inputStream.bufferedReader().forEachLine { if (s.length < 60_000) s.appendLine(it) } }.apply { isDaemon = true; start() }
        if (!p.waitFor(giay, java.util.concurrent.TimeUnit.SECONDS)) { p.destroyForcibly(); return -1 to "quá $giay giây" }
        t.join(500); return p.exitValue() to s.toString()
    }
    private fun moTa(u: String) = chay(nguon(u), 30).second
    fun docDai(s: String): Long? = Regex("Duration: (\\d+):(\\d+):(\\d+)\\.(\\d+)").find(s)?.destructured?.let { (h, m, g, p) -> (h.toLong() * 3600 + m.toLong() * 60 + g.toLong()) * 1000 + p.take(2).padEnd(2, '0').toLong() * 10 }
    fun docRay(s: String): List<Map<String, Any>> {
        val d = docDai(s)
        return Regex("Stream #0:\\d+.*?: (Video|Audio): ([a-z0-9_]+)(.*)").findAll(s).filter { !it.value.contains("attached pic") }.map { m ->
            val tieng = m.groupValues[1] == "Audio"
            val r = HashMap<String, Any>(); r[MediaFormat.KEY_MIME] = (if (tieng) "audio/" else "video/") + m.groupValues[2]
            if (d != null) r[MediaFormat.KEY_DURATION] = d * 1000
            if (tieng) { r[MediaFormat.KEY_SAMPLE_RATE] = 16000; r[MediaFormat.KEY_CHANNEL_COUNT] = 1 }
            r
        }.toList()
    }
    fun cacRay(u: String) = docRay(moTa(u))
    fun daiMs(u: String) = docDai(moTa(u))
    /** Tiếng 16 kHz một kênh từ [tuMs], ra thẳng ống. */
    fun tieng16k(u: String, tuMs: Long): Process = ProcessBuilder(listOf(tep, "-hide_banner", "-nostdin", "-loglevel", "error") + (if (tuMs > 0) listOf("-ss", "%.3f".format(java.util.Locale.US, tuMs / 1000.0)) else emptyList()) +
        nguon(u) + listOf("-vn", "-ac", "1", "-ar", "16000", "-f", "s16le", "pipe:1")).redirectError(ProcessBuilder.Redirect.DISCARD).start()
    fun khung(u: String, tuMs: Long): java.awt.image.BufferedImage? {
        val p = ProcessBuilder(listOf(tep, "-hide_banner", "-nostdin", "-loglevel", "error", "-ss", "%.3f".format(java.util.Locale.US, tuMs / 1000.0)) + nguon(u) +
            listOf("-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "pipe:1")).redirectError(ProcessBuilder.Redirect.DISCARD).start()
        val b = p.inputStream.readBytes(); p.waitFor(20, java.util.concurrent.TimeUnit.SECONDS)
        return if (b.isEmpty()) null else javax.imageio.ImageIO.read(b.inputStream())
    }
    fun ghep(vao: List<String>, ra: String) {
        val (ma, s) = chay(listOf("-y") + vao.flatMap { nguon(it) } + listOf("-map", "0:v:0", "-map", "1:a:0", "-c", "copy", "-movflags", "+faststart", ra), 1800)
        if (ma != 0) throw java.io.IOException("ghép hình và tiếng lỗi: " + s.lines().lastOrNull { it.isNotBlank() }?.take(150))
    }
    fun ts(hinh: String, tieng: String, tuMs: Long): java.io.InputStream {
        val g = "%.3f".format(java.util.Locale.US, tuMs / 1000.0)
        val p = ProcessBuilder(listOf(tep, "-hide_banner", "-nostdin", "-loglevel", "error", "-ss", g) + nguon(hinh) + listOf("-ss", g) + nguon(tieng) +
            listOf("-map", "0:v:0", "-map", "1:a:0", "-c", "copy", "-f", "mpegts", "pipe:1")).redirectError(ProcessBuilder.Redirect.DISCARD).start()
        return object : java.io.FilterInputStream(p.inputStream.buffered(1 shl 18)) { override fun close() { p.destroyForcibly(); super.close() } }
    }
}
