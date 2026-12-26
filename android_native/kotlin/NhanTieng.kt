package com.dichsongngu.dich_song_ngu

import com.google.android.gms.tasks.Tasks
import com.google.mlkit.nl.languageid.LanguageIdentification
import com.google.mlkit.nl.languageid.LanguageIdentificationOptions
import java.util.concurrent.TimeUnit

object NhanTieng {
    const val TU_NHAN = "auto"
    const val GIU = "Giữ nguyên"              // boDich của câu đã sẵn tiếng đích
    private const val CHAC = 0.75f
    private const val CHAC_DICH = 0.9f

    /** Tên tiếng dùng trong lời dặn AI (một chỗ cho cả app). */
    val TEN = mapOf("vi" to "tiếng Việt", "en" to "tiếng Anh", "zh" to "tiếng Trung", "ja" to "tiếng Nhật", "ko" to "tiếng Hàn",
        "fr" to "tiếng Pháp", "de" to "tiếng Đức", "es" to "tiếng Tây Ban Nha", "ru" to "tiếng Nga", "it" to "tiếng Ý", "pt" to "tiếng Bồ Đào Nha",
        "hi" to "tiếng Hindi", "th" to "tiếng Thái", "id" to "tiếng Indonesia", "ms" to "tiếng Mã Lai", "tl" to "tiếng Philippines", "ar" to "tiếng Ả Rập",
        "tr" to "tiếng Thổ Nhĩ Kỳ", "nl" to "tiếng Hà Lan", "pl" to "tiếng Ba Lan", "uk" to "tiếng Ukraina",
        TU_NHAN to "tiếng của người nói (tự nhận biết, có thể nhiều thứ tiếng)")

    fun goc(ma: String) = when (val m = ma.substringBefore('-').substringBefore('_').lowercase()) { "iw" -> "he"; "in" -> "id"; "fil" -> "tl"; "cmn", "yue" -> "zh"; else -> m }

    private val DAU_VIET = Regex("[ăđơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ]", RegexOption.IGNORE_CASE)

    /** Đoán theo mặt chữ (không cần bộ dò). null = chữ La-tinh, không đoán được. */
    fun theoChu(s: String, chinh: String): String? {
        var tong = 0; var han = 0; var kana = 0; var hangul = 0; var thai = 0; var hindi = 0; var nga = 0; var arab = 0
        for (c in s) {
            if (!c.isLetter()) continue
            tong++
            when (c.code) {
                in 0x3040..0x30FF -> kana++
                in 0x4E00..0x9FFF, in 0x3400..0x4DBF -> han++
                in 0xAC00..0xD7AF, in 0x1100..0x11FF -> hangul++
                in 0x0E00..0x0E7F -> thai++
                in 0x0900..0x097F -> hindi++
                in 0x0400..0x04FF -> nga++
                in 0x0600..0x06FF -> arab++
            }
        }
        if (tong == 0) return null
        fun nhieu(n: Int) = n * 2 >= tong
        return when {
            nhieu(kana + han) && (kana >= 2 || kana == 1 && chinh != "zh") -> "ja"      // một chữ の lẻ trong câu tiếng Trung không phải tiếng Nhật
            nhieu(hangul) -> "ko"
            nhieu(han) -> if (chinh == "ja") "ja" else "zh"
            nhieu(thai) -> "th"
            nhieu(hindi) -> "hi"
            nhieu(nga) -> if (chinh == "uk") "uk" else "ru"
            nhieu(arab) -> "ar"
            else -> null
        }
    }

    /** Tiếng của một câu. ung: (mã, độ chắc) của bộ dò, cao trước; rỗng = bộ dò hỏng. */
    fun quyet(cau: String, ung: List<Pair<String, Float>>, chinh: String, dich: String): String {
        val c = goc(chinh)
        val chu = theoChu(cau, c)
        if (chu != null && chu !in setOf("ru", "uk", "hi", "ar")) return chu            // mặt chữ chỉ thuộc một tiếng
        val nhat = ung.firstOrNull { !it.first.contains("Latn", ignoreCase = true) && it.first != "und" }
        val ma = nhat?.first?.let { goc(it) }
        if (chu != null) return if (ma != null && nhat.second >= CHAC && theoChuKhop(chu, ma)) ma else if (theoChuKhop(chu, c)) c else chu
        if (ma == null || ma == c) return c
        if (ma in setOf("ja", "ko", "zh", "th", "hi", "ru", "ar", "uk")) return c   // câu chữ La-tinh không thể là các tiếng này
        val soTu = cau.split(Regex("\\s+")).count { w -> w.any { it.isLetter() } }
        if (ma == "vi" && !DAU_VIET.containsMatchIn(cau)) return c
        if (soTu < 3 && !(ma == "vi" && soTu >= 2)) return c
        val can = if (ma == goc(dich)) CHAC_DICH else CHAC
        return if (nhat.second >= can) ma else c
    }

    private fun theoChuKhop(chu: String, ma: String) = when (chu) {
        "ru", "uk" -> ma in setOf("ru", "uk", "bg", "be", "mk"); "hi" -> ma in setOf("hi", "mr"); "ar" -> ma in setOf("ar", "fa", "ur"); else -> chu == ma
    }

    fun ds(cau: List<String>, chinh: String, dich: String, do_: (String) -> List<Pair<String, Float>>): List<String> {
        var hong = 0
        return cau.map { s ->
            val u = if (hong >= 3) emptyList() else try { do_(s) } catch (e: Throwable) { hong++; if (hong == 1) NhatKy.loi("Dò tiếng", e); emptyList() }
            quyet(s, u, chinh, dich)
        }
    }

    /** Dò bằng ML Kit (thư viện kèm trong app, không cần mạng). Gọi ở luồng phụ. */
    fun dsMay(cau: List<String>, chinh: String, dich: String): List<String> {
        val t0 = System.currentTimeMillis()
        val b = try { LanguageIdentification.getClient(LanguageIdentificationOptions.Builder().setConfidenceThreshold(0.1f).build()) } catch (e: Throwable) { NhatKy.loi("Mở bộ dò tiếng", e); null }
        try {
            val kq = ds(cau, chinh, dich) { s -> if (b == null) emptyList() else Tasks.await(b.identifyPossibleLanguages(s), 5, TimeUnit.SECONDS).map { it.languageTag to it.confidence } }
            NhatKy.tt("Dò tiếng: ${cau.size} câu, chính $chinh → ${tomTat(kq)}, ${System.currentTimeMillis() - t0}ms")
            return kq
        } finally { try { b?.close() } catch (_: Throwable) {} }
    }

    fun dem(ds: List<String>): List<Pair<String, Int>> = ds.groupingBy { it }.eachCount().toList().sortedByDescending { it.second }
    fun tomTat(ds: List<String>) = dem(ds).joinToString(", ") { "${it.first} ${it.second}" }

    /** Tên tiếng gốc ghi trong lời dặn AI: một tiếng, hoặc liệt kê khi video có nhiều tiếng. */
    fun tenGoc(ds: List<String>, chinh: String): String {
        val m = dem(ds).map { it.first }
        if (m.size <= 1) return TEN[m.firstOrNull() ?: goc(chinh)] ?: (m.firstOrNull() ?: chinh)
        return "nhiều thứ tiếng (${m.joinToString(", ") { TEN[it] ?: it }}; mỗi câu tự xem là tiếng nào)"
    }

    /** Gom câu theo tiếng rồi dịch từng nhóm; trả về đúng thứ tự cũ. dichNhom(null) = nhóm đó hỏng. */
    fun theoNhom(ds: List<String>, tieng: (String) -> String, dichNhom: (String, List<String>) -> List<String>?): List<String>? {
        val kq = arrayOfNulls<String>(ds.size)
        for ((t, chiSo) in ds.indices.groupBy { tieng(ds[it]) }) {
            val v = dichNhom(t, chiSo.map { ds[it] }) ?: continue
            chiSo.forEachIndexed { k, i -> kq[i] = v.getOrNull(k) }
        }
        return if (kq.all { it.isNullOrBlank() }) null else kq.map { it ?: "" }
    }

    /** Lời dặn AI viết cho người dịch ra tiếng Việt; tiếng đích khác thì đổi cho đúng. */
    fun loiDanTheoDich(s: String, dich: String): String {
        if (goc(dich) == "vi") return s
        val t = TEN[goc(dich)] ?: dich
        return s.replace("người Việt", "người bản xứ nói $t").replace("ở Việt Nam", "trong $t").replace("tiếng Việt", t) +
            "\n\n# Bắt buộc\nCác ví dụ ở trên viết bằng tiếng Việt chỉ để minh hoạ định dạng. Mọi câu dịch của bạn phải viết bằng $t, xưng hô tự nhiên theo $t."
    }
}
