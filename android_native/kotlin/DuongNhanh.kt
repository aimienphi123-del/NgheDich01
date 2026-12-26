package com.dichsongngu.dich_song_ngu

// Trước đây mở một video phải hỏi YouTube 3–4 câu nối nhau (NewPipe), video trẻ em còn phải tạo mã chống bot + giải mã link rồi chỉ được 360p (6 giây).
//  DN1 video thường → VISIONOS (cùng loại link NewPipe đang dùng): đủ độ nét, link thẳng, không cần giải mã
//  DN4 trực tiếp, riêng tư, trả phí, lạ → trả null, NewPipe làm như cũ (báo đúng lý do)      DN5 mất mạng → ném lỗi mạng để phần chờ mạng xử lý
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

object DuongNhanh {
    class Khach(val ten: String, val ma: Int, val ban: String, val ua: String, val them: Map<String, Any>)
    private val VISIONOS = Khach("VISIONOS", 101, "1.02", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        mapOf("deviceMake" to "Apple", "deviceModel" to "RealityDevice17,1", "osName" to "visionOS", "osVersion" to "26.5.23O471"))
    private val KIDS = Khach("ANDROID_KIDS", 18, "10.40.0", "com.google.android.apps.youtube.kids/10.40.0 (Linux; U; Android 14)",
        mapOf("androidSdkVersion" to 34, "osName" to "Android", "osVersion" to "14"))

    /** Một định dạng (hình hoặc tiếng) YouTube trả về. */
    data class DangTep(val itag: Int, val url: String, val mime: String, val codec: String, val rong: Int, val cao: Int, val fps: Int, val bit: Int,
                       val mucLuc: String?, val dauTep: String?, val goc: Boolean, val tanSo: Int, val dai: Long = -1, val net: Int = cao) {
        val laHinh get() = cao > 0
        val mp4 get() = mime.endsWith("mp4")
    }
    /** Một mức của "Tự động": nhãn (1080) và cỡ thật. */
    data class Bac(val net: Int, val rong: Int, val cao: Int)
    data class Du(val id: String, val ten: String, val kenh: String, val kenhMa: String, val giay: Long, val xem: Long, val anh: String, val moTa: String,
                  val hinh: List<DangTep>, val tieng: List<DangTep>, val khach: String)

    // ---------- hỏi YouTube ----------
    @Volatile internal var gui: (String, String, Map<String, String>) -> Pair<Int, String> = ::guiThat
    private fun guiThat(u: String, than: String, dau: Map<String, String>): Pair<Int, String> {
        val c = URL(u).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 10_000; c.readTimeout = 12_000; c.requestMethod = "POST"; c.doOutput = true
            dau.forEach { (k, v) -> c.setRequestProperty(k, v) }
            c.outputStream.use { it.write(than.toByteArray()) }
            val ma = c.responseCode
            return ma to ((if (ma >= 400) c.errorStream else c.inputStream)?.bufferedReader()?.use { it.readText() } ?: "")
        } catch (e: Throwable) { c.disconnect(); throw e }                                   // thành công thì giữ đường nối cho câu sau
    }

    @Volatile private var visitor = ""; @Volatile private var visitorLuc = 0L
    @Synchronized private fun layVisitor(): String {
        if (visitor.isNotEmpty() && System.currentTimeMillis() - visitorLuc < 3 * 3600_000L) return visitor
        val (ma, s) = gui("https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false",
            JSONObject().put("context", JSONObject().put("client", JSONObject().put("clientName", "WEB").put("clientVersion", "2.20261215.01.00").put("hl", "vi").put("gl", "VN"))).toString(),
            mapOf("Content-Type" to "application/json", "User-Agent" to NguonYoutube.UA))
        val v = if (ma == 200) JSONObject(s).optJSONObject("responseContext")?.optString("visitorData") ?: "" else ""
        visitor = v; visitorLuc = System.currentTimeMillis()
        return v
    }
    fun boVisitor() { visitor = "" }

    private fun hoi(k: Khach, id: String, vis: String): JSONObject {
        val cl = JSONObject().put("clientName", k.ten).put("clientVersion", k.ban).put("hl", "vi").put("gl", "VN").put("userAgent", k.ua)
        k.them.forEach { (a, b) -> cl.put(a, b) }
        if (vis.isNotEmpty()) cl.put("visitorData", vis)
        val dau = mutableMapOf("Content-Type" to "application/json", "User-Agent" to k.ua, "X-YouTube-Client-Name" to k.ma.toString(), "X-YouTube-Client-Version" to k.ban, "Origin" to "https://www.youtube.com")
        if (vis.isNotEmpty()) dau["X-Goog-Visitor-Id"] = vis
        val (ma, s) = gui("https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            JSONObject().put("context", JSONObject().put("client", cl)).put("videoId", id).put("contentCheckOk", true).put("racyCheckOk", true).toString(), dau)
        if (ma != 200) throw IllegalStateException("mã $ma")
        return JSONObject(s)
    }

    private val kids = ConcurrentHashMap.newKeySet<String>()
    /** Video đã biết là cho trẻ em (lần sau khỏi hỏi VISIONOS, khỏi hỏi thông tin bằng đường cũ). */
    fun laKids(id: String) = id in kids

    /** DN11: đang có người hỏi video này (vd đang lấy sẵn mà người dùng bấm mở) → chờ chung kết quả, không hỏi hai lần. */
    private val dangHoi = ConcurrentHashMap<String, java.util.concurrent.FutureTask<Du?>>()
    fun lay(id: String): Du? {
        val moi = java.util.concurrent.FutureTask { layThat(id) }; val v = dangHoi.putIfAbsent(id, moi) ?: moi
        if (v === moi) try { moi.run() } finally { dangHoi.remove(id) }
        return try { v.get() } catch (e: java.util.concurrent.ExecutionException) { throw e.cause ?: e }
    }

    /** DN1–DN5. null = để đường cũ làm. */
    private fun layThat(id: String): Du? {
        val t0 = System.currentTimeMillis()
        fun xong(d: Du?): Du? { if (d != null) NhatKy.tt("Đường nhanh: $id ${d.khach} ${dsCao(d).firstOrNull() ?: 0}p sau ${System.currentTimeMillis() - t0}ms"); return d }
        try {
            if (laKids(id)) doc(id, hoi(KIDS, id, ""), KIDS.ten)?.let { return xong(it) }
            for (lan in 0..1) {
                val j = hoi(VISIONOS, id, layVisitor())
                doc(id, j, VISIONOS.ten)?.let { return xong(it) }
                val st = j.optJSONObject("playabilityStatus")
                when (st?.optString("status")) {
                    "UNPLAYABLE", "ERROR" -> {
                        val d = doc(id, hoi(KIDS, id, ""), KIDS.ten)
                        if (d != null) { if (kids.size > 500) kids.clear(); kids.add(id) }
                        return xong(d)
                    }
                    "LOGIN_REQUIRED" -> boVisitor()                                          // DN3: thử lại bằng mã khách khác
                    else -> return null
                }
            }
        } catch (e: java.io.IOException) { throw e }
        catch (e: Exception) { boVisitor(); NhatKy.tt("Đường nhanh $id: ${e.javaClass.simpleName} ${e.message?.take(60)} → đường cũ") }
        return null
    }

    // ---------- đọc trả lời ----------
    internal fun doc(id: String, j: JSONObject, khach: String): Du? {
        if (j.optJSONObject("playabilityStatus")?.optString("status") != "OK") return null
        val v = j.optJSONObject("videoDetails") ?: return null
        if (v.optString("videoId") != id || v.optBoolean("isLive") || v.optBoolean("isUpcoming")) return null   // DN4 (YouTube có lúc trả video khác)
        val a = j.optJSONObject("streamingData")?.optJSONArray("adaptiveFormats") ?: return null
        val ds = (0 until a.length()).mapNotNull { i -> dangTep(a.getJSONObject(i)) }
        val hinh = ds.filter { it.laHinh }; val tieng = ds.filter { !it.laHinh }
        if (hinh.isEmpty() || tieng.isEmpty()) return null
        val anh = v.optJSONObject("thumbnail")?.optJSONArray("thumbnails")?.let { x -> if (x.length() > 0) x.getJSONObject(x.length() - 1).optString("url") else "" } ?: ""
        return Du(id, v.optString("title"), v.optString("author"), v.optString("channelId"), v.optString("lengthSeconds").toLongOrNull() ?: 0L,
            v.optString("viewCount").toLongOrNull() ?: -1L, anh, v.optString("shortDescription"), hinh, tieng, khach)
    }

    private fun khoang(o: JSONObject?): String? = o?.let { val a = it.optString("start"); val b = it.optString("end"); if (a.isEmpty() || b.isEmpty()) null else "$a-$b" }
    private fun dangTep(f: JSONObject): DangTep? {
        val u = f.optString("url"); if (u.isEmpty() || f.optBoolean("isDrc")) return null
        val m = f.optString("mimeType"); val mime = m.substringBefore(';').trim(); val codec = Regex("codecs=\"([^\"]+)\"").find(m)?.groupValues?.get(1) ?: ""
        val r = f.optJSONObject("audioTrack")
        val goc = "acont%3Doriginal" in u || (r == null || (r.optString("id").endsWith(".4")) || ("acont%3D" !in u && r.optBoolean("audioIsDefault")))
        return DangTep(f.optInt("itag"), u, mime, codec, f.optInt("width"), if (mime.startsWith("video")) f.optInt("height") else 0, f.optInt("fps"),
            f.optInt("averageBitrate", f.optInt("bitrate")), khoang(f.optJSONObject("indexRange")), khoang(f.optJSONObject("initRange")), goc, f.optString("audioSampleRate").toIntOrNull() ?: 0, f.optString("contentLength").toLongOrNull() ?: -1,
            Regex("^(\\d+)p").find(f.optString("qualityLabel"))?.groupValues?.get(1)?.toIntOrNull() ?: minOf(f.optInt("width"), f.optInt("height")))
    }

    // ---------- chọn ----------
    fun hinhTai(d: Du) = d.hinh.filter { it.mp4 && it.codec.startsWith("avc") && it.net <= NguonYoutube.CAO_TOI_DA }.maxByOrNull { it.net * 100_000_000L + it.bit }
    fun tiengTai(d: Du) = d.tieng.filter { it.mp4 && it.goc }.ifEmpty { d.tieng.filter { it.mp4 } }.maxByOrNull { it.bit }
    fun dsCao(d: Du) = d.hinh.map { it.net }.distinct().sortedDescending()
    fun chonTieng(d: Du): DangTep {
        val g = d.tieng.filter { it.goc }.ifEmpty { d.tieng }
        return g.sortedWith(compareByDescending<DangTep> { it.mp4 }.thenByDescending { it.bit }).first()
    }
    fun chonHinh(d: Du, caoToiDa: Int, hdr: Boolean): DangTep =
        (d.hinh.filter { it.net <= caoToiDa && (hdr || !NguonYoutube.laHdr(it.itag)) }.ifEmpty { listOf(d.hinh.filter { !NguonYoutube.laHdr(it.itag) }.ifEmpty { d.hinh }.minByOrNull { it.net }!!) })
            .sortedWith(compareByDescending<DangTep> { it.net }.thenByDescending { hdr && NguonYoutube.laHdr(it.itag) }.thenByDescending { it.bit }.thenByDescending { it.mp4 }).first()

    /** DN7: các mức cho "Tự động": một họ mã hoá duy nhất (trình phát chỉ đổi mức mượt trong cùng họ), không HDR, có mục lục, ≤ 1080p. */
    fun bacTuDong(d: Du, vp9: Boolean): List<DangTep> {
        val ok = d.hinh.filter { it.net in 1..NguonYoutube.CAO_TU_DONG && it.mucLuc != null && it.dauTep != null && !NguonYoutube.laHdr(it.itag) }
        fun ho(t: String) = ok.filter { it.codec.startsWith(t) }.groupBy { it.net }.map { (_, x) -> x.maxByOrNull { it.bit }!! }.sortedBy { it.net }
        val avc = ho("avc"); val v9 = ho("vp")
        val (a, b) = if (vp9) v9 to avc else avc to v9
        return if ((b.lastOrNull()?.net ?: 0) > (a.lastOrNull()?.net ?: 0)) b else a
    }

    private fun xml(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace("\"", "&quot;")
    fun banKe(giay: Long, nhom: List<List<DangTep>>): String = buildString {
        append("<?xml version=\"1.0\"?><MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\" profiles=\"urn:mpeg:dash:profile:isoff-on-demand:2011\" minBufferTime=\"PT1.5S\" mediaPresentationDuration=\"PT${giay}S\"><Period>")
        nhom.forEachIndexed { i, ds ->
            append("<AdaptationSet id=\"$i\" contentType=\"${if (ds[0].laHinh) "video" else "audio"}\" mimeType=\"${ds[0].mime}\" subsegmentAlignment=\"true\">")
            for (f in ds) {
                append("<Representation id=\"${f.itag}\" codecs=\"${xml(f.codec)}\" bandwidth=\"${f.bit.coerceAtLeast(1)}\"")
                if (f.laHinh) append(" width=\"${f.rong}\" height=\"${f.cao}\"" + (if (f.fps > 0) " frameRate=\"${f.fps}\"" else "")) else if (f.tanSo > 0) append(" audioSamplingRate=\"${f.tanSo}\"")
                append("><BaseURL>${xml(f.url)}</BaseURL><SegmentBase indexRange=\"${f.mucLuc}\"><Initialization range=\"${f.dauTep}\"/></SegmentBase></Representation>")
            }
            append("</AdaptationSet>")
        }
        append("</Period></MPD>")
    }

    /** Thành gói phát của app. [vp9]: máy có bộ giải VP9 bằng phần cứng (nhẹ mạng hơn). */
    fun thanhPhat(d: Du, caoChon: Int, hdr: Boolean, vp9: Boolean): NguonYoutube.Phat {
        val h = chonHinh(d, if (caoChon > 0) caoChon else NguonYoutube.CAO_TU_DONG, hdr); val t = chonTieng(d)
        fun luong(f: DangTep, moTa: String) = NguonYoutube.Luong(f.url, if (f.mucLuc != null && f.dauTep != null) banKe(d.giay, listOf(listOf(f))) else null, moTa)
        val bac = bacTuDong(d, vp9)
        val tuDong = if (bac.isNotEmpty() && t.mucLuc != null && t.dauTep != null && !NguonYoutube.laHdr(h.itag) && (caoChon == 0 || bac.any { it.net == caoChon })) banKe(d.giay, listOf(bac, listOf(t))) else null
        val avc = hinhTai(d); val aac = tiengTai(d)
        return NguonYoutube.Phat(d.id, d.ten, d.kenh, d.giay, d.anh, luong(h, "${h.net}p ${h.mime.substringAfter('/')} ${h.codec}"), luong(t, "${t.bit / 1000}kbps ${t.mime.substringAfter('/')}"), null,
            dsCao(d), h.net, hinhAvc = avc?.let { NguonYoutube.Luong(it.url, null, "${it.net}p avc") }, tiengAac = aac?.let { NguonYoutube.Luong(it.url, null, "aac") },
            banKeTuDong = tuDong, bacTuDong = if (tuDong != null) bac.map { Bac(it.net, it.rong, it.cao) } else emptyList())
    }

    // ---------- DN10: hình trước ----------
    private val khoaHinh = Object()
    @Volatile private var hinhTu = 0L
    fun choHinh() { hinhTu = System.currentTimeMillis() }
    fun coHinh() { if (hinhTu == 0L) return; synchronized(khoaHinh) { hinhTu = 0L; khoaHinh.notifyAll() } }
    fun nhuongHinh() { synchronized(khoaHinh) { while (true) { val con = hinhTu.let { if (it == 0L) 0L else it + CHO_HINH - System.currentTimeMillis() }; if (con <= 0) return; khoaHinh.wait(con) } } }
    private const val CHO_HINH = 2_500L

    // ---------- lấy sẵn (dùng một lần) ----------
    private const val SAN_MS = 20 * 60_000L
    private val san = ConcurrentHashMap<String, Pair<Long, Du>>()
    fun coSan(id: String) = san[id]?.let { System.currentTimeMillis() - it.first < SAN_MS } == true
    fun xemSan(id: String): Du? = if (coSan(id)) san[id]?.second else null
    fun laySan(id: String): Boolean { if (coSan(id)) return true; val d = lay(id) ?: return false; if (san.size > 24) san.clear(); san[id] = System.currentTimeMillis() to d; return true }
    fun layRa(id: String): Du? = san.remove(id)?.takeIf { System.currentTimeMillis() - it.first < SAN_MS }?.second

    /** Link mới của mọi định dạng (đổi link khi đang phát bị 403) — luôn bằng mã khách mới. */
    fun dsLink(id: String): List<String>? { boVisitor(); return lay(id)?.let { d -> (d.hinh + d.tieng).map { it.url } } }
    fun khoiDong() { try { layVisitor() } catch (_: Throwable) {} }
}
