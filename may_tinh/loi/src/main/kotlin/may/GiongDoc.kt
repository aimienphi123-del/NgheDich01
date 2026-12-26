package may

import android.speech.tts.Voice
import com.dichsongngu.dich_song_ngu.NhatKy
import java.io.File
import java.net.URLEncoder
import java.util.Locale

/** Giọng đọc của máy tính: giọng có sẵn trong Windows trước, rồi tới giọng Google Dịch (miễn phí, cần mạng).
 *  GD1 máy không có giọng Windows của tiếng đang dịch (Windows thường không cài sẵn tiếng Việt) → vẫn luôn có giọng Google Dịch
 *  GD2 PowerShell chết / treo → mở lại một lần, vẫn hỏng thì dùng giọng Google Dịch    GD3 câu dài > 190 chữ → cắt theo dấu câu rồi ghép */
object GiongDoc {
    const val GOOGLE = "x-zgoogle"
    @Volatile private var win: List<Voice> = emptyList()
    @Volatile private var xong = false
    private val TIENG = listOf("vi", "en", "ja", "ko", "zh", "fr", "de", "es", "pt", "it", "ru", "th", "id", "hi", "ar", "tr", "pl", "nl", "fil", "ms", "uk", "sv", "cs", "el", "ro", "hu", "da", "fi", "no", "bn", "ta")
    @Synchronized fun khoi() {
        if (xong) return
        win = if (ThuMuc.laWin) GiongWin.ds() else emptyList()
        xong = true
        NhatKy.tt("Giọng Windows: ${win.joinToString { it.name }.ifEmpty { "không có" }}")
    }
    fun lamMoi() { xong = false; khoi() }
    fun ds(): List<Voice> { khoi(); return win + TIENG.map { Voice("$it-$GOOGLE", Locale(it), false) } }

    fun wav(cau: String, ten: String?, tieng: String, toc: Float): ByteArray? {
        val v = ten?.let { t -> ds().firstOrNull { it.name == t } } ?: ds().firstOrNull { it.locale.language == tieng } ?: return null
        if (!v.name.endsWith(GOOGLE)) { GiongWin.doc(cau, v.name, toc)?.let { return it }; NhatKy.loi("Giọng Windows không đọc được → dùng giọng Google Dịch") }
        return google(cau, tieng, toc)
    }

    fun catCau(s: String, toiDa: Int = 190): List<String> {
        val ra = ArrayList<String>(); var c = s.trim().replace(Regex("\\s+"), " ")
        while (c.length > toiDa) {
            val d = c.substring(0, toiDa)
            val i = d.lastIndexOfAny(charArrayOf('.', '!', '?', ';', ',', '…')).takeIf { it > toiDa / 3 }?.plus(1) ?: d.lastIndexOf(' ').takeIf { it > 0 } ?: toiDa
            ra += c.substring(0, i).trim(); c = c.substring(i).trim()
        }
        if (c.isNotEmpty()) ra += c
        return ra
    }

    private fun google(cau: String, tieng: String, toc: Float): ByteArray? {
        val tl = when (tieng) { "zh" -> "zh-CN"; "fil" -> "tl"; else -> tieng }
        var hz = 24000; val gop = ArrayList<ShortArray>()
        for (p in catCau(cau)) {
            val u = "https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=$tl&q=" + URLEncoder.encode(p, "UTF-8")
            val c = java.net.URI(u).toURL().openConnection() as java.net.HttpURLConnection
            c.connectTimeout = 6000; c.readTimeout = 8000
            c.setRequestProperty("User-Agent", com.dichsongngu.dich_song_ngu.NguonYoutube.UA); c.setRequestProperty("Referer", "https://translate.google.com/")
            val b = try { if (c.responseCode != 200) throw Exception("giọng Google Dịch trả mã ${c.responseCode}"); c.inputStream.use { it.readBytes() } } finally { c.disconnect() }
            val (pcm, h) = com.dichsongngu.dich_song_ngu.AmThanhLt.docWav(AmThanh.mp3Wav(b) ?: return null) ?: return null
            hz = h; gop += com.dichsongngu.dich_song_ngu.AmThanhLt.catLang(pcm, h)
        }
        val tat = ShortArray(gop.sumOf { it.size }); var o = 0; gop.forEach { it.copyInto(tat, o); o += it.size }
        return AmThanh.wav(com.dichsongngu.dich_song_ngu.AmThanhLt.coGian(tat, hz, toc), hz)
    }
}

/** Giọng có sẵn của Windows (OneCore), gọi qua một tiến trình PowerShell giữ mở. */
object GiongWin {
    private var p: Process? = null; private var vao: java.io.BufferedWriter? = null; private var ra: java.io.BufferedReader? = null
    private val tenThat = HashMap<String, String>()
    private fun mo() {
        if (p?.isAlive == true) return
        val q = ProcessBuilder(File(ThuMuc.kem, "maytieng.exe").path, "giong", "0").redirectError(ProcessBuilder.Redirect.DISCARD).start()
        p = q; vao = q.outputStream.bufferedWriter(); ra = q.inputStream.bufferedReader(Charsets.UTF_8)
    }
    private fun hoi(d: String): String? {
        val kq = java.util.concurrent.CompletableFuture.supplyAsync { vao!!.write(d + "\n"); vao!!.flush(); ra!!.readLine() }
        return try { kq.get(20, java.util.concurrent.TimeUnit.SECONDS) } catch (e: Throwable) { p?.destroyForcibly(); p = null; null }
    }
    @Synchronized fun ds(): List<Voice> = try {
        mo(); val ra1 = ArrayList<Voice>(); var d = hoi("ds")
        while (d != null && d != "xong") {
            val m = d.split('|')
            if (m.size == 3) { val ma = m[2].lowercase(); val ten = "$ma-x-a" + m[1].lowercase().replace(Regex("[^a-z0-9]+"), "-"); tenThat[ten] = m[1]; ra1 += Voice(ten, Locale.forLanguageTag(m[2]), false) }
            d = ra!!.readLine()
        }
        ra1
    } catch (e: Throwable) { NhatKy.loi("Giọng Windows", e); emptyList() }
    @Synchronized fun doc(cau: String, ten: String, toc: Float): ByteArray? {
        val b = java.util.Base64.getEncoder(); val t = tenThat[ten] ?: return null
        for (lan in 0..1) try {
            mo()
            val k = hoi(b.encodeToString(t.toByteArray()) + "|" + b.encodeToString(cau.toByteArray()) + "|" + "%.2f".format(Locale.US, toc.coerceIn(0.5f, 3f))) ?: continue
            if (k.startsWith("w|")) return java.util.Base64.getDecoder().decode(k.substring(2))
            NhatKy.loi("Giọng Windows: ${k.take(160)}"); return null
        } catch (e: Throwable) { p?.destroyForcibly(); p = null; NhatKy.loi("Giọng Windows", e) }
        return null
    }
}
