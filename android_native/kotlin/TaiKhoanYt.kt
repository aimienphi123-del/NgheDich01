package com.dichsongngu.dich_song_ngu

import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

object TaiKhoanYt {
    const val GOC = "https://www.youtube.com"

    @Volatile var layBanh: (() -> String?)? = null
    /** Chế độ "Luôn dùng". */
    @Volatile var luon = false
    /** Đang thử lại bằng tài khoản sau khi bị chặn (chế độ "Khi bị chặn"). */
    @Volatile var thu = false

    private val HOST = setOf("www.youtube.com", "m.youtube.com", "youtube.com", "music.youtube.com", "youtubei.googleapis.com")

    fun sapisid(banh: String?): String? {
        if (banh.isNullOrBlank()) return null
        val m = banh.split(';').map { it.trim() }.associate { it.substringBefore('=') to it.substringAfter('=', "") }
        return (m["SAPISID"] ?: m["__Secure-3PAPISID"])?.takeIf { it.isNotEmpty() }
    }

    fun coDangNhap(banh: String? = layBanh?.invoke()) = sapisid(banh) != null

    /** SAPISIDHASH <giây>_<sha1("giây SAPISID gốc")> */
    fun dauHash(sapisid: String, giay: Long = System.currentTimeMillis() / 1000, goc: String = GOC): String {
        val h = MessageDigest.getInstance("SHA-1").digest("$giay $sapisid $goc".toByteArray()).joinToString("") { "%02x".format(it) }
        return "SAPISIDHASH ${giay}_$h"
    }

    /** Header thêm vào request (rỗng = không gửi). url phải là https. */
    fun dauThem(url: String, banh: String? = layBanh?.invoke(), batBuoc: Boolean = false): Map<String, String> {
        if (!batBuoc && !(luon || thu)) return emptyMap()
        val host = try { java.net.URL(url).host.lowercase() } catch (_: Exception) { return emptyMap() }
        if (host !in HOST || !url.startsWith("https://")) return emptyMap()
        val sid = sapisid(banh) ?: return emptyMap()
        val ra = linkedMapOf("Cookie" to banh!!)
        if ("/youtubei/" in url) {
            ra["Authorization"] = dauHash(sid)
            ra["X-Origin"] = GOC
            ra["Origin"] = GOC
            ra["X-Goog-AuthUser"] = "0"
        }
        return ra
    }

    // ---------- đọc JSON (org.json có sẵn trong Android) ----------
    private fun chu(o: Any?): String = when (o) {
        is JSONObject -> o.optString("simpleText").ifEmpty {
            val r = o.optJSONArray("runs") ?: return@ifEmpty ""
            (0 until r.length()).joinToString("") { r.optJSONObject(it)?.optString("text") ?: "" }
        }
        else -> ""
    }

    private fun tim(o: Any?, k: String, f: (JSONObject) -> Unit) {
        when (o) {
            is JSONObject -> { o.optJSONObject(k)?.let(f); o.keys().forEach { tim(o.opt(it), k, f) } }
            is JSONArray -> for (i in 0 until o.length()) tim(o.opt(i), k, f)
        }
    }

    /** accounts_list → (tên, email hoặc tên kênh). */
    fun docTaiKhoan(json: String): Pair<String, String> = try {
        var ten = ""; var phu = ""
        tim(JSONObject(json), "accountItem") { a ->
            if (ten.isEmpty()) {
                ten = chu(a.opt("accountName"))
                phu = chu(a.opt("accountByline")).ifEmpty { chu(a.opt("channelHandle")) }
            }
        }
        ten to phu
    } catch (_: Exception) { "" to "" }

    data class Kenh(val id: String, val ten: String, val anh: String)

    /** browse FEchannels → danh sách kênh theo dõi. */
    fun docKenh(json: String): List<Kenh> = try {
        val ra = LinkedHashMap<String, Kenh>()
        val lay: (JSONObject) -> Unit = { c ->
            val id = c.optString("channelId")
            val ds = c.optJSONObject("thumbnail")?.optJSONArray("thumbnails")
            val anh = if (ds != null && ds.length() > 0) ds.optJSONObject(ds.length() - 1)?.optString("url") ?: "" else ""
            if (id.startsWith("UC") && id !in ra) ra[id] = Kenh(id, chu(c.opt("title")), if (anh.startsWith("//")) "https:$anh" else anh)
        }
        val goc = JSONObject(json)
        tim(goc, "channelRenderer", lay)
        tim(goc, "gridChannelRenderer", lay)
        ra.values.toList()
    } catch (_: Exception) { emptyList() }

    /** Thân JSON cho innertube WEB (accounts_list, browse). */
    fun than(them: String = ""): String =
        """{"context":{"client":{"clientName":"WEB","clientVersion":"2.20251201.01.00","hl":"vi","gl":"VN"}}${if (them.isNotEmpty()) ",$them" else ""}}"""
}
