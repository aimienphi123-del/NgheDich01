package com.dichsongngu.dich_song_ngu

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.math.ceil

/* Cách làm ghép theo VideoLingo (Apache-2.0, github.com/Huanshere/VideoLingo): gộp câu theo nghĩa, */
object DichCaBai {
    const val KY_TU_MOI_CUM = 2400            // ~30 câu mỗi lần gọi AI: đủ ngữ cảnh, không quá dài để AI bỏ sót
    const val SO_CAU_NGU_CANH = 3
    const val TIENG_MOI_GIAY = 4.5            // tiếng Việt đọc thường ~4–5 tiếng/giây
    const val LANG_NGAT_CO_DAU = 2000L
    const val LANG_NGAT_TU_DONG = 800L
    const val GOOGLE_MOI_LAN = 25             // số câu mỗi lần gọi Google Dịch

    data class Cau(val bd: Long, val kt: Long, val goc: String)
    const val LOP1 = "Google1"            // 1.6.7.2: bản Google dịch nhanh lớp 1, AI dịch lại sau

    // ---------- G: gộp đoạn thành câu ----------
    private val NHAN = Regex("""\[[^\]]{0,40}]|\((?:music|applause|laughter|laughs|laughing|cheering|inaudible|nhạc|vỗ tay|cười)[^)]{0,20}\)|[♪♫]+|>>""", RegexOption.IGNORE_CASE)
    private val VIET_TAT = setOf("mr", "mrs", "ms", "dr", "prof", "st", "vs", "etc", "e.g", "i.e", "u.s", "u.k", "jr", "sr", "no", "mt", "inc", "ltd", "co")

    fun lamSach(chu: String) = chu.replace(NHAN, " ").replace(Regex("\\s+"), " ").trim()

    /** Đoạn này kết thúc một câu? (G2, G3, G3b) */
    fun ketCau(chu: String): Boolean {
        val t = chu.trimEnd().trimEnd('"', '\'', '”', '’', ')', ']', '»')
        if (t.isEmpty()) return false
        if (t.endsWith("...") || t.endsWith("…")) return false
        if (t.last() in "。！？") return true
        if (t.last() !in ".!?") return false
        if (t.last() == '.') {
            val tu = t.substringAfterLast(' ').trimStart('"', '\'', '“', '‘', '(').dropLast(1).lowercase()
            if (tu in VIET_TAT) return false
        }
        return true
    }

    private fun soTu(s: String, kyTu: Boolean) = if (kyTu) s.replace(" ", "").length / 2 else s.split(' ').count { it.isNotBlank() }

    fun gopCau(doan: List<PhuDeYoutube.Doan>, kyTu: Boolean = false): List<Cau> {
        val sach = doan.map { it to lamSach(it.chu) }.filter { it.second.isNotEmpty() }
        if (sach.isEmpty()) return emptyList()
        val coDau = sach.count { ketCau(it.second) } * 10 >= sach.size                       // ≥ 10% đoạn có dấu hết câu
        val lang = if (coDau) LANG_NGAT_CO_DAU else LANG_NGAT_TU_DONG
        val maxMs = if (coDau) 15_000L else 8_000L
        val maxTu = if (coDau) 45 else 25
        val kq = ArrayList<Cau>()
        val sb = StringBuilder(); var bd = 0L; var kt = 0L
        fun xa() { if (sb.isNotBlank()) kq += Cau(bd, kt, sb.toString().trim()); sb.setLength(0) }
        for ((d, chu) in sach) {
            if (sb.isNotEmpty() && (d.bdMs - kt >= lang || d.ktMs - bd > maxMs || soTu(sb.toString(), kyTu) + soTu(chu, kyTu) > maxTu)) xa()
            if (sb.isEmpty()) bd = d.bdMs else if (!kyTu) sb.append(' ')
            sb.append(chu); kt = d.ktMs
            if (coDau && ketCau(chu)) xa()
        }
        xa()
        return kq
    }

    // ---------- N: độ dài ----------
    fun soTiengToiDa(ms: Long) = maxOf(3, ceil(ms / 1000.0 * TIENG_MOI_GIAY).toInt())
    fun demTieng(vi: String) = vi.split(Regex("\\s+")).count { w -> w.any { it.isLetterOrDigit() } }

    // ---------- T: ứng viên tên riêng, thuật ngữ ----------
    private val THUONG = setOf("i", "i'm", "i've", "i'll", "i'd", "ok", "okay", "yeah", "yes", "no", "oh", "so", "the", "a", "an", "and", "but", "or",
        "today", "well", "now", "this", "that", "these", "those", "what", "when", "where", "why", "how", "who", "if", "in", "on", "at", "for", "my",
        "our", "we", "you", "he", "she", "it", "they", "there", "here", "hi", "hello", "also", "then", "just", "because", "after", "before", "as",
        "let's", "it's", "that's", "there's", "we're", "you're", "they're", "don't", "can't", "do", "is", "are", "was", "right", "thank", "thanks", "mr", "mrs", "dr")

    fun ungVienTen(cau: List<Cau>, toiDa: Int = 40): List<String> {
        val dem = LinkedHashMap<String, Int>()
        for (c in cau) {
            val tu = c.goc.split(Regex("\\s+")).map { it.trim('"', '\'', '“', '”', '‘', '’', '(', ')', '[', ']', ',', '.', '!', '?', ';', ':', '-') }
            var i = 0
            while (i < tu.size) {
                if (tu[i].firstOrNull()?.isUpperCase() != true) { i++; continue }
                var j = i
                while (j < tu.size && tu[j].firstOrNull()?.isUpperCase() == true) j++
                val cum = tu.subList(i, j).dropWhile { it.lowercase() in THUONG }        // bỏ chữ đầu câu thông thường
                if (cum.isNotEmpty() && !(cum.size == 1 && cum[0].length < 2)) dem.merge(cum.joinToString(" "), 1, Int::plus)
                i = j
            }
        }
        return dem.filter { (k, n) -> k.contains(' ') || n >= 2 }.entries.sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenByDescending { it.key.length })
            .map { it.key }.take(toiDa)
    }

    /** Thuật ngữ của cả bài (đọc lướt + AI chốt thêm trong lúc dịch). */
    class ThuatNguBai(private val toiDa: Int = 80) {
        private val m = LinkedHashMap<String, String>()
        @Synchronized fun them(moi: Map<String, String>) {
            moi.forEach { (k, v) -> val kk = k.trim(); val vv = v.trim(); if (kk.isNotEmpty() && vv.isNotEmpty() && kk.length < 60) { m.remove(kk); m[kk] = vv } }
            while (m.size > toiDa) m.remove(m.keys.first())
        }
        @Synchronized fun ds(): Map<String, String> = LinkedHashMap(m)
    }

    /** Bản dịch của một video (song song với danh sách câu). */
    class BanDich(val cau: List<Cau>) {
        val dich = Array(cau.size) { "" }
        val boDich = Array(cau.size) { "" }
        val thuatNgu = ThuatNguBai()
        var xungHo = ""; var theLoai = ""
        val soDaDich get() = dich.count { it.isNotBlank() }
        /** 1.6.7.2 (dịch 2 lớp): câu chỉ mới có bản Google lớp 1 → AI vẫn phải dịch lại. */
        fun canDich(i: Int) = dich[i].isBlank() || boDich[i] == LOP1
        val soAiDich get() = cau.indices.count { !canDich(it) }
        /** 1.6.7.3: xoá các câu lớp 1 Google (bản 1.6.7.2) để AI dịch lại có ngữ cảnh; trả số câu đã xoá. */
        fun boLop1(): Int { var n = 0; for (i in cau.indices) if (boDich[i] == LOP1) { dich[i] = ""; boDich[i] = ""; n++ }; return n }
        fun chuaDich() = cau.indices.filter { canDich(it) }
    }

    // ---------- C: chia cụm + nội dung gửi AI ----------
    fun chiaCum(cau: List<Cau>, idx: List<Int>, kyTuToiDa: Int = KY_TU_MOI_CUM, kyTuCumDau: Int = kyTuToiDa): List<List<Int>> {
        val kq = ArrayList<List<Int>>(); var cur = ArrayList<Int>(); var dai = 0
        for (i in idx) {
            val n = cau[i].goc.length
            val gioiHan = if (kq.isEmpty()) kyTuCumDau else kyTuToiDa
            if (cur.isNotEmpty() && (i != cur.last() + 1 || dai + n > gioiHan)) { kq += cur; cur = ArrayList(); dai = 0 }
            cur += i; dai += n
        }
        if (cur.isNotEmpty()) kq += cur
        return kq
    }

    /** nguCanh: câu ngay trước (gốc → đã dịch; chưa dịch thì để ""). sau: câu gốc ngay sau, chỉ để hiểu mạch (1.6.4: miếng dịch song song). */
    fun noiDungCum(cau: List<Cau>, idx: List<Int>, nguCanh: List<Pair<String, String>>, thuatNgu: Map<String, String>, tuDien: String,
                   sau: List<String> = emptyList()): String {
        val van = idx.joinToString(" ") { cau[it].goc }.lowercase()
        val sb = StringBuilder()
        val tn = thuatNgu.filterKeys { van.contains(it.lowercase()) }
        if (tn.isNotEmpty()) sb.append("Thuật ngữ (bắt buộc dùng đúng):\n").append(tn.entries.joinToString("\n") { "${it.key} = ${it.value}" }).append("\n\n")
        val td = tuDien.lines().map { it.trim() }.filter { it.contains("=") }
        if (td.isNotEmpty()) sb.append("Từ điển riêng (bắt buộc):\n").append(td.joinToString("\n")).append("\n\n")
        if (nguCanh.isNotEmpty()) sb.append("Ngữ cảnh (các câu ngay trước):\n").append(nguCanh.joinToString("\n") { if (it.second.isBlank()) "\"${it.first}\"" else "\"${it.first}\" → \"${it.second}\"" }).append("\n\n")
        sb.append("Câu cần dịch:\n")
        idx.forEachIndexed { k, i -> sb.append("${k + 1}. [≤${soTiengToiDa(cau[i].kt - cau[i].bd)}] ${cau[i].goc}\n") }
        if (sau.isNotEmpty()) sb.append("\nCâu kế tiếp (chỉ để hiểu mạch, KHÔNG dịch):\n").append(sau.joinToString("\n") { "\"$it\"" }).append('\n')
        return sb.toString().trimEnd()
    }

    private fun nguCanhTruoc(bd: BanDich, dau: Int): List<Pair<String, String>> {
        val kq = ArrayList<Pair<String, String>>(); var i = dau - 1
        while (i >= 0 && kq.size < SO_CAU_NGU_CANH) { if (bd.dich[i].isNotBlank()) kq.add(0, bd.cau[i].goc to bd.dich[i]); i-- }
        return kq
    }

    // ---------- Y: đọc câu trả lời ----------
    data class KetQuaCum(val dich: Map<Int, String>, val thuatNgu: Map<String, String>)

    internal fun catJson(tho: String): String? {
        val t = tho.replace(Regex("(?s)<think>.*?</think>"), "").replace("```json", "").replace("```", "").trim()
        val a = t.indexOf('{'); val b = t.lastIndexOf('}')
        return if (a >= 0 && b > a) t.substring(a, b + 1) else null
    }

    internal fun thanhMap(o: JSONObject?): Map<String, String> {
        val m = LinkedHashMap<String, String>()
        o?.keys()?.forEach { k -> val v = o.optString(k); if (k.isNotBlank() && v.isNotBlank()) m[k] = v }
        return m
    }

    fun docCum(tho: String, soCau: Int): KetQuaCum? {
        val o = try { JSONObject(catJson(tho) ?: return null) } catch (_: Throwable) { return null }
        val m = LinkedHashMap<Int, String>()
        val dsMang = o.optJSONArray("dich")
        if (dsMang != null) for (k in 0 until dsMang.length()) dsMang.optString(k).trim().takeIf { it.isNotEmpty() && k < soCau }?.let { m[k + 1] = it }
        else {
            val nguon = o.optJSONObject("dich") ?: o
            nguon.keys().forEach { k -> val so = k.trim().toIntOrNull(); val v = nguon.optString(k).trim(); if (so != null && so in 1..soCau && v.isNotEmpty()) m[so] = v }
        }
        if (m.isEmpty()) return null
        return KetQuaCum(m, thanhMap(o.optJSONObject("thuat_ngu")))
    }

    // ---------- A: điều phối nhiều AI ----------
    /** ma: mã HTTP (0 = chưa gửi được, thử lại được; -1 = đã gửi nhưng chờ trả lời quá giờ). than: chữ AI trả lời (khi 200) hoặc thân lỗi. choMs: máy chủ bảo chờ bao lâu. */
    /** tok = tổng token thật máy chủ đếm (0 = không rõ); conTok/hoiTokMs = hạn mức máy chủ báo trong phần đầu (-1/0 = không rõ). */
    data class TraLoi(val ma: Int, val than: String, val choMs: Long = 0, val tok: Int = 0, val conTok: Int = -1, val hoiTokMs: Long = 0)
    /** K19: tổng token thật của một lượt (OpenAI/Groq/Mistral: usage.total_tokens; Gemini gốc: usageMetadata.totalTokenCount). 0 = không rõ. */
    fun tokenThat(s: String): Int = try {
        val o = JSONObject(s)
        o.optJSONObject("usage")?.let { u -> u.optInt("total_tokens", 0).takeIf { it > 0 } ?: (u.optInt("prompt_tokens", u.optInt("input_tokens")) + u.optInt("completion_tokens", u.optInt("output_tokens"))) }
            ?: o.optJSONObject("usageMetadata")?.optInt("totalTokenCount", 0) ?: 0
    } catch (_: Throwable) { 0 }

    data class KetQuaLuot(val theLoai: String, val xungHo: String, val soThuatNgu: Int)

    // Điều phối nhiều AI: xem ChiaViec.kt (1.6.4 thay DieuPhoi 1.6.2–1.6.3 bằng khu nhiều làn + băm nhỏ).

    /** goc: mã tiếng gốc; tenGoc: tên ghi sẵn (video nhiều tiếng, 1.9.17 NT-B). */
    fun dienSkill(skill: String, goc: String, dich: String, theLoai: String, xungHo: String, tenGoc: String = NhanTieng.TEN[NhanTieng.goc(goc)] ?: goc): String =
        NhanTieng.loiDanTheoDich(skill, dich).replace(Regex("(?s)^---.*?---\\s*"), "")
            .replace("{GOC}", tenGoc).replace("{DICH}", NhanTieng.TEN[dich] ?: dich)
            .replace("{THE_LOAI}", theLoai.ifBlank { "chưa rõ" })
            .replace("{XUNG_HO}", xungHo.ifBlank { "tự chọn theo quan hệ người nói; chưa rõ thì tôi/bạn" })

    // ---------- L: lưu bản dịch ----------
    fun tenTep(id: String, goc: String, dich: String) = "${id.replace(Regex("[^A-Za-z0-9_-]"), "")}_${goc.substringBefore('-')}_$dich.json"

    fun ghi(f: File, bd: BanDich) {
        try {
            val ds = JSONArray()
            bd.cau.forEachIndexed { i, c -> ds.put(JSONArray().put(c.bd).put(c.kt).put(c.goc).put(bd.dich[i]).put(bd.boDich[i])) }
            val tn = JSONObject(); bd.thuatNgu.ds().forEach { (k, v) -> tn.put(k, v) }
            f.parentFile?.mkdirs()
            val tam = File(f.path + ".tam")                                                         // ghi tệp tạm rồi đổi tên: tắt app giữa chừng không hỏng tệp
            tam.writeText(JSONObject().put("cau", ds).put("thuatNgu", tn).put("xungHo", bd.xungHo).put("theLoai", bd.theLoai).toString())
            if (!tam.renameTo(f)) { f.delete(); tam.renameTo(f) }
        } catch (e: Throwable) { NhatKy.loi("Lưu bản dịch", e) }
    }

    fun doc(f: File, cau: List<Cau>): BanDich? {
        if (!f.exists()) return null
        return try {
            val o = JSONObject(f.readText()); val ds = o.getJSONArray("cau")
            if (ds.length() != cau.size) return null
            for (i in cau.indices) if (ds.getJSONArray(i).getString(2) != cau[i].goc) return null
            val bd = BanDich(cau)
            for (i in cau.indices) { val a = ds.getJSONArray(i); bd.dich[i] = a.optString(3); bd.boDich[i] = a.optString(4) }
            bd.thuatNgu.them(thanhMap(o.optJSONObject("thuatNgu"))); bd.xungHo = o.optString("xungHo"); bd.theLoai = o.optString("theLoai")
            bd
        } catch (e: Throwable) { NhatKy.loi("Bản dịch đã lưu hỏng, dịch lại", e); f.delete(); null }
    }

    /** Đọc bản đã lưu để HIỆN (lấy luôn danh sách câu trong tệp, không so với phụ đề). */
    fun docTho(f: File): BanDich? {
        if (!f.exists()) return null
        return try {
            val ds = JSONObject(f.readText()).getJSONArray("cau")
            val cau = (0 until ds.length()).map { val a = ds.getJSONArray(it); Cau(a.getLong(0), a.getLong(1), a.getString(2)) }
            if (cau.isEmpty()) null else doc(f, cau)
        } catch (e: Throwable) { NhatKy.loi("Đọc bản dịch đã lưu", e); null }
    }
}
