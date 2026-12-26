package may

import com.dichsongngu.dich_song_ngu.CauNoi
import com.dichsongngu.dich_song_ngu.Chot
import com.dichsongngu.dich_song_ngu.MethodCall
import com.dichsongngu.dich_song_ngu.NhatKy
import com.dichsongngu.dich_song_ngu.Tra
import org.json.JSONArray
import org.json.JSONObject

/** Lời nhắn giữa giao diện và lõi: mỗi dòng một JSON. Số thực luôn có dấu chấm (giao diện phân biệt số nguyên / số thực). */
object Tin {
    private fun chuoi(s: String, o: StringBuilder) {
        o.append('"')
        for (c in s) when { c == '"' -> o.append("\\\""); c == '\\' -> o.append("\\\\"); c == '\n' -> o.append("\\n"); c == '\r' -> o.append("\\r"); c == '\t' -> o.append("\\t"); c < ' ' || c == '\u2028' || c == '\u2029' -> o.append("\\u%04x".format(c.code)); else -> o.append(c) }
        o.append('"')
    }
    fun ghi(v: Any?, o: StringBuilder = StringBuilder()): StringBuilder {
        when (v) {
            null -> o.append("null"); is String -> chuoi(v, o); is Boolean -> o.append(v)
            is Double, is Float -> { val d = (v as Number).toDouble(); if (d.isNaN() || d.isInfinite()) o.append("null") else o.append(java.math.BigDecimal(d.toString()).toPlainString().let { if ('.' in it) it else "$it.0" }) }
            is Number -> o.append(v.toString())
            is ByteArray -> { o.append("{\"\$b\":\""); o.append(java.util.Base64.getEncoder().encodeToString(v)); o.append("\"}") }
            is Map<*, *> -> { o.append('{'); var d = true; for ((k, x) in v) { if (!d) o.append(','); d = false; chuoi(k.toString(), o); o.append(':'); ghi(x, o) }; o.append('}') }
            is Array<*> -> ghi(v.asList(), o); is LongArray -> ghi(v.asList(), o); is IntArray -> ghi(v.asList(), o)
            is Iterable<*> -> { o.append('['); var d = true; for (x in v) { if (!d) o.append(','); d = false; ghi(x, o) }; o.append(']') }
            else -> chuoi(v.toString(), o)
        }
        return o
    }
    fun doc(v: Any?): Any? = when (v) {
        null, JSONObject.NULL -> null
        is JSONObject -> if (v.length() == 1 && v.has("\$b")) java.util.Base64.getDecoder().decode(v.getString("\$b")) else v.keySet().associateWith { doc(v.get(it)) }
        is JSONArray -> (0 until v.length()).map { doc(v.get(it)) }
        is java.math.BigDecimal -> v.toDouble(); is Float -> v.toDouble(); is java.math.BigInteger -> v.toLong()
        else -> v
    }
}

fun main() {
    val ra = java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.out).buffered(1 shl 16), false, "UTF-8")
    System.setOut(System.err)                                                   // thư viện in linh tinh không lẫn vào đường nhắn
    May.ctx = android.content.Context(ThuMuc.goc)
    fun gui(m: Map<String, Any?>) { val s = Tin.ghi(m).append('\n').toString(); synchronized(ra) { ra.print(s); ra.flush() } }
    May.gui = { t, a -> gui(mapOf("e" to t, "a" to a)) }
    CauNoi.khoi()
    gui(mapOf("e" to "san", "a" to null))
    val chinh = android.os.Handler(android.os.Looper.getMainLooper())
    System.`in`.bufferedReader(Charsets.UTF_8).forEachLine { d ->
        if (d.isBlank()) return@forEachLine
        try {
            val j = JSONObject(d); val i = j.getInt("i"); val m = j.getString("m")
            @Suppress("UNCHECKED_CAST") val ts = Tin.doc(j.opt("a")) as? Map<String, Any?> ?: emptyMap()
            val t = Tra { k -> gui(mapOf("i" to i, "k" to k)) }
            if (m == "song") { chinh.post { t.success(true) }; return@forEachLine }
            chinh.post { try { CauNoi.xu(MethodCall(m, ts), t) } catch (e: Throwable) { NhatKy.loi("Lệnh $m", e); t.success(null) } }
        } catch (e: Throwable) { NhatKy.loi("Đọc lời nhắn", e) }
    }
    Chot.tat()                                                                  // giao diện đã đóng
}
