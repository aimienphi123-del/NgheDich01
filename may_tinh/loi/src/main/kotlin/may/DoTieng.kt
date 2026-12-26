package may

import com.optimaize.langdetect.LanguageDetector
import com.optimaize.langdetect.LanguageDetectorBuilder
import com.optimaize.langdetect.ngram.NgramExtractors
import com.optimaize.langdetect.profiles.LanguageProfileReader

/** Nhận biết tiếng của một câu, chạy trong máy (thay ML Kit). Chữ riêng của một tiếng thì nhìn bảng chữ, còn lại mới tính xác suất. */
object DoTieng {
    private val may: LanguageDetector by lazy {
        LanguageDetectorBuilder.create(NgramExtractors.standard()).withProfiles(LanguageProfileReader().readAllBuiltIn()).minimalConfidence(0.1).shortTextAlgorithm(60).build()
    }
    private val dauViet = Regex("[ăđơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ]", RegexOption.IGNORE_CASE)
    fun kha(s: String): List<Pair<String, Float>> {
        val chu = s.filter { it.isLetter() }
        if (chu.isEmpty()) return listOf("und" to 1f)
        fun ti(vararg k: Character.UnicodeScript) = chu.count { Character.UnicodeScript.of(it.code) in k } / chu.length.toFloat()
        val kana = ti(Character.UnicodeScript.HIRAGANA, Character.UnicodeScript.KATAKANA)
        if (kana > 0.1f) return listOf("ja" to 0.99f)
        if (ti(Character.UnicodeScript.HANGUL) > 0.3f) return listOf("ko" to 0.99f)
        if (ti(Character.UnicodeScript.HAN) > 0.5f) return listOf("zh" to 0.95f)
        if (ti(Character.UnicodeScript.THAI) > 0.5f) return listOf("th" to 0.99f)
        if (dauViet.findAll(s).count() >= maxOf(1, chu.length / 25)) return listOf("vi" to 0.97f)
        return try { may.getProbabilities(s).map { it.locale.language to it.probability.toFloat() }.ifEmpty { listOf("und" to 1f) } } catch (_: Throwable) { listOf("und" to 1f) }
    }
}
/** Bộ dịch không cần mạng của bản máy tính (nối ở DichTaiMayOnnx). */
object DichTaiMay {
    @Volatile var bo: Bo? = DichTaiMayOnnx
    interface Bo { fun dich(s: String, goc: String, dich: String): String?; fun tai(goc: String, dich: String) }
    fun dich(s: String, g: String, d: String) = bo?.dich(s, g, d)
    fun tai(g: String, d: String) { (bo ?: throw Exception("Bản máy tính chưa có bộ dịch không mạng cho cặp tiếng này")).tai(g, d) }
}
