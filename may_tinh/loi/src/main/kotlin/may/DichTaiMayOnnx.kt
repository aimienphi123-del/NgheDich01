package may

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import com.dichsongngu.dich_song_ngu.NhatKy
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.nio.LongBuffer

/**
 * Dịch không cần mạng của bản máy tính (điện thoại dùng ML Kit của Google, máy tính không có).
 * Mô hình mở OPUS-MT (Helsinki-NLP), bản nén khoảng 100 MB mỗi chiều, tải một lần từ Hugging Face rồi chạy bằng ONNX Runtime trên CPU.
 *  OM1 không có cặp thẳng → đi qua tiếng Anh (như ML Kit)     OM2 tải dở → ghi file .tam, xong mới đổi tên
 *  OM3 câu lặp vô tận → chặn theo độ dài câu gốc              OM4 chỉ giữ 2 mô hình trong bộ nhớ
 */
object DichTaiMayOnnx : DichTaiMay.Bo {
    private const val KHO = "https://huggingface.co/Xenova/"
    private val TEP = listOf("tokenizer.json" to "tokenizer.json", "onnx/encoder_model_quantized.onnx" to "mahoa.onnx", "onnx/decoder_model_quantized.onnx" to "giaima.onnx")
    private val VE_ANH = setOf("ja", "zh", "ko", "th", "ru", "fr", "de", "es", "id", "hi", "ar", "it", "nl", "pl", "tr", "uk", "vi")
    private val TU_ANH = mapOf("vi" to "en-vi", "zh" to "en-zh", "ja" to "en-jap", "ru" to "en-ru", "fr" to "en-fr", "de" to "en-de", "es" to "en-es", "id" to "en-id", "hi" to "en-hi", "ar" to "en-ar")
    /** Nhãn tiếng đích cho mô hình nhiều tiếng. */
    private val NHAN = mapOf("vi" to ">>vie<<", "zh" to ">>cmn_Hans<<", "id" to ">>ind<<", "hi" to ">>hin<<", "ar" to ">>ara<<", "pt" to ">>pt<<", "it" to ">>it<<", "ko" to ">>kor<<", "th" to ">>tha<<", "tr" to ">>tur<<", "pl" to ">>pol<<", "nl" to ">>nld<<", "uk" to ">>ukr<<")
    private val kho get() = File(ThuMuc.goc, "mo_hinh/dich")
    private val mt by lazy { OrtEnvironment.getEnvironment() }

    private fun duong(g: String, d: String): List<Pair<String, String>> {   // (mô hình, tiếng đích)
        val a = g.take(2).lowercase(); val b = d.take(2).lowercase()
        if (a == b) return emptyList()
        val kq = ArrayList<Pair<String, String>>()
        if (a != "en") kq.add((if (a in VE_ANH) "$a-en" else "mul-en") to "en")
        if (b != "en") kq.add((TU_ANH[b] ?: if (b == "pt" || b == "it") "en-ROMANCE" else "en-mul") to b)
        return kq
    }

    override fun tai(goc: String, dich: String) { for ((m, _) in duong(goc, dich)) taiMot(m) }
    fun daCo(g: String, d: String) = duong(g, d).all { (m, _) -> TEP.all { File(File(kho, m), it.second).length() > 0 } }

    @Synchronized private fun taiMot(m: String) {
        val tm = File(kho, m).apply { mkdirs() }
        for ((xa, gan) in TEP) {
            val f = File(tm, gan); if (f.length() > 0) continue
            val t0 = System.currentTimeMillis(); val tam = File(tm, "$gan.tam")
            val c = (URI("${KHO}opus-mt-$m/resolve/main/$xa").toURL().openConnection() as HttpURLConnection).apply { connectTimeout = 15000; readTimeout = 30000 }
            if (c.responseCode != 200) throw Exception("tải bộ dịch: mã ${c.responseCode}")
            val dai = c.contentLengthLong
            c.inputStream.use { i -> tam.outputStream().use { i.copyTo(it, 1 shl 16) } }
            if (dai > 0 && tam.length() != dai) { tam.delete(); throw Exception("tải bộ dịch bị đứt giữa chừng") }
            if (!tam.renameTo(f)) throw Exception("không ghi được bộ dịch")
            NhatKy.tt("Bộ dịch không mạng $m: $gan ${f.length() / 1024} KB sau ${System.currentTimeMillis() - t0}ms")
        }
    }

    override fun dich(s: String, goc: String, dich: String): String? {
        var c = s
        for ((m, b) in duong(goc, dich)) c = lay(m)?.dich(c, NHAN[b]) ?: return null
        return c
    }

    private val giu = object : LinkedHashMap<String, MoHinh>(4, .75f, true) {
        override fun removeEldestEntry(e: Map.Entry<String, MoHinh>): Boolean { if (size > 2) { e.value.dong(); return true }; return false }
    }
    @Synchronized private fun lay(m: String): MoHinh? {
        giu[m]?.let { return it }
        val tm = File(kho, m); if (!TEP.all { File(tm, it.second).length() > 0 }) return null
        val t0 = System.currentTimeMillis()
        return MoHinh(tm).also { giu[m] = it; NhatKy.tt("Nạp bộ dịch không mạng $m sau ${System.currentTimeMillis() - t0}ms") }
    }

    /** Tách chữ kiểu Unigram (đường đi có tổng điểm cao nhất). */
    class TachChu(j: JSONObject) {
        private val ma = HashMap<String, Int>(); private val diem: FloatArray; private val chu: Array<String>; private var daiNhat = 1
        val la: Int; val dem: Int
        init {
            val v = j.getJSONObject("model").getJSONArray("vocab"); la = 1; chu = Array(v.length()) { "" }; diem = FloatArray(v.length())
            for (i in 0 until v.length()) { val x = v.getJSONArray(i); chu[i] = x.getString(0); diem[i] = x.getDouble(1).toFloat(); ma[chu[i]] = i; if (diem[i] > -99f) daiNhat = maxOf(daiNhat, chu[i].length) }
            dem = ma["<pad>"] ?: (v.length() - 1)
        }
        fun co(s: String) = ma[s]
        fun tach(s: String): List<Int> = java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFKC).trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.flatMap { mot("▁$it") }
        private fun mot(t: String): List<Int> {
            val n = t.length; val d = FloatArray(n + 1) { Float.NEGATIVE_INFINITY }; val tu = IntArray(n + 1); val id = IntArray(n + 1); d[0] = 0f
            for (i in 0 until n) {
                if (d[i] == Float.NEGATIVE_INFINITY) continue
                for (e in i + 1..minOf(n, i + daiNhat)) { val k = ma[t.substring(i, e)] ?: continue; if (diem[k] <= -99f) continue; val x = d[i] + diem[k]; if (x > d[e]) { d[e] = x; tu[e] = i; id[e] = k } }
                val b = i + Character.charCount(t.codePointAt(i)); if (d[i] - 30f > d[b]) { d[b] = d[i] - 30f; tu[b] = i; id[b] = la }
            }
            val kq = ArrayList<Int>(); var p = n; while (p > 0) { kq.add(id[p]); p = tu[p] }
            return kq.asReversed()
        }
        fun ghep(ds: List<Int>) = ds.filter { it > 1 && it != dem }.joinToString("") { chu[it] }.replace('▁', ' ').replace(Regex(">>\\w+<<"), "").trim()
    }

    class MoHinh(tm: File) {
        private val tk = TachChu(JSONObject(File(tm, "tokenizer.json").readText()))
        private val cd = OrtSession.SessionOptions().apply { setIntraOpNumThreads(maxOf(1, Runtime.getRuntime().availableProcessors() / 2)) }
        private val mh = mt.createSession(File(tm, "mahoa.onnx").path, cd); private val gm = mt.createSession(File(tm, "giaima.onnx").path, cd)
        private fun so(ds: LongArray) = OnnxTensor.createTensor(mt, LongBuffer.wrap(ds), longArrayOf(1, ds.size.toLong()))
        @Synchronized fun dich(s: String, nhan: String?): String {
            if (s.isBlank()) return s
            val v = (listOfNotNull(nhan?.let { tk.co(it) }) + tk.tach(s).take(400) + 0).map { it.toLong() }.toLongArray()
            so(v).use { a -> so(LongArray(v.size) { 1 }).use { m ->
                mh.run(mapOf("input_ids" to a, "attention_mask" to m)).use { r ->
                    val an = r.get(0) as OnnxTensor; val ra = arrayListOf(tk.dem.toLong()); val toiDa = v.size * 3 + 12
                    while (ra.size < toiDa) {
                        val k = so(ra.toLongArray()).use { x -> gm.run(mapOf("input_ids" to x, "encoder_attention_mask" to m, "encoder_hidden_states" to an)).use { o ->
                            val t = o.get(0) as OnnxTensor; val w = t.info.shape[2].toInt(); val b = t.floatBuffer; val dau = (ra.size - 1) * w
                            var tot = 0; var d = Float.NEGATIVE_INFINITY
                            for (i in 0 until w) { if (i == tk.dem || i == tk.la) continue; val y = b.get(dau + i); if (y > d) { d = y; tot = i } }
                            tot } }
                        if (k == 0) break
                        ra.add(k.toLong())
                        if (ra.size > 9 && ra.takeLast(4) == ra.dropLast(4).takeLast(4)) { repeat(4) { ra.removeAt(ra.size - 1) }; break }
                    }
                    return tk.ghep(ra.drop(1).map { it.toInt() })
                } } }
        }
        fun dong() { try { mh.close(); gm.close() } catch (_: Throwable) {} }
    }
}
