package com.dichsongngu.dich_song_ngu

// Đường chính (NewPipe, VISIONOS) không dùng mã chống bot → mạng bị YouTube chặn thì link phát trả 403.
import android.content.Context
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder

object MwebPhan {
    const val UA = "Mozilla/5.0 (iPad; CPU OS 16_7_10 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1,gzip(gfe)"
    const val BAN = "2.20260708.05.00"

    fun thanYeuCau(id: String, visitor: String, potPhat: String?, sts: Int): String =
        JSONObject().put("context", JSONObject().put("client", JSONObject().put("clientName", "MWEB").put("clientVersion", BAN)
            .put("hl", "vi").put("gl", "VN").apply { if (visitor.isNotEmpty()) put("visitorData", visitor) }))
            .put("videoId", id).put("contentCheckOk", true).put("racyCheckOk", true)
            .put("playbackContext", JSONObject().put("contentPlaybackContext", JSONObject().put("signatureTimestamp", sts)))
            .apply { if (!potPhat.isNullOrEmpty()) put("serviceIntegrityDimensions", JSONObject().put("poToken", potPhat)) }.toString()

    fun nenThu(l: String): Boolean { val t = l.lowercase()
        return "not a bot" in t || "confirm you" in t || "confirm that you" in t || "sign in to confirm" in t ||
            (t.startsWith("contentnotavailableexception") && "unplayable" in t && ("video is not available" in t || "video isn't available" in t || "không có video này" in t || "video unavailable" in t)) }

    fun timPlayer(trang: String): String? = Regex("\"jsUrl\":\"([^\"]+)\"").find(trang)?.groupValues?.get(1)?.let { banChuan(if (it.startsWith("http")) it else "https://www.youtube.com$it") }
    fun banChuan(u: String): String = u.replace(Regex("(/s/player/[\\w-]+/).+$"), "$1player_ias.vflset/en_US/base.js")
    fun timSts(js: String): Int? = Regex("(?:signatureTimestamp|sts):(\\d{5})").find(js)?.groupValues?.get(1)?.toInt()

    private fun q(s: String) = s.split("&").filter { "=" in it }.associate { it.substringBefore('=') to URLDecoder.decode(it.substringAfter('='), "UTF-8") }

    data class Chon(val urlGoc: String, val sig: String?, val sp: String, val n: String?, val cao: Int, val itag: Int)

    /** Đọc trả lời /player: kiểm trạng thái (DP2), chọn luồng gộp cao nhất (DP3), tách phần cần giải mã. */
    fun chon(json: String): Pair<JSONObject, Chon> {
        val j = JSONObject(json)
        val st = j.optJSONObject("playabilityStatus")
        if (st?.optString("status") != "OK") throw Exception("Đường dự phòng: ${st?.optString("status")} ${st?.optString("reason")?.take(120)}")
        val fa = j.optJSONObject("streamingData")?.optJSONArray("formats") ?: throw Exception("Đường dự phòng: không có luồng gộp")
        val f = (0 until fa.length()).map { fa.getJSONObject(it) }.maxByOrNull { it.optInt("height") } ?: throw Exception("Đường dự phòng: không có luồng gộp")
        var url: String; var sig: String? = null; var sp = "signature"
        if (f.has("url")) url = f.getString("url") else {
            val c = q(f.optString("signatureCipher").ifEmpty { f.optString("cipher") })
            url = c["url"] ?: throw Exception("Đường dự phòng: link thiếu"); sig = c["s"]; sp = c["sp"] ?: "signature"
        }
        val n = q(url.substringAfter('?', ""))["n"]
        return j to Chon(url, sig, sp, n, f.optInt("height"), f.optInt("itag"))
    }

    /** Ghép link cuối: thay n đã giải, gắn chữ ký đã giải, gắn mã chống bot luồng. */
    fun ghep(c: Chon, sigGiai: String?, nGiai: String?, potLuong: String?): String {
        var u = c.urlGoc
        if (c.n != null && nGiai != null) u = u.replace(Regex("([?&])n=[^&]*")) { m -> m.groupValues[1] + "n=" + URLEncoder.encode(nGiai, "UTF-8") }
        if (c.sig != null) u += "&" + c.sp + "=" + URLEncoder.encode(sigGiai ?: throw Exception("Đường dự phòng: chưa giải được chữ ký"), "UTF-8")
        return if (potLuong.isNullOrEmpty()) u else u + "&pot=" + URLEncoder.encode(potLuong, "UTF-8")
    }
}

object DuPhongMweb {
    private var playerUrl = ""; private var playerJs = ""; private var sts = 0; private var luc = 0L

    private fun tai(u: String, them: Map<String, String> = emptyMap(), gui: String? = null): String {
        val c = URL(u).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 15_000; c.readTimeout = 20_000
            c.setRequestProperty("User-Agent", MwebPhan.UA)
            them.forEach { (k, v) -> c.setRequestProperty(k, v) }   // DP5: không ghi ra đâu
            if (gui != null) { c.requestMethod = "POST"; c.doOutput = true; c.outputStream.use { it.write(gui.toByteArray()) } }
            val ma = c.responseCode
            val s = (if (ma in 200..299) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
            if (ma !in 200..299 && gui == null) throw Exception("Đường dự phòng: tải $ma")
            return s
        } finally { c.disconnect() }
    }

    /** base.js + sts, nhớ 1 giờ (DP4). */
    @Synchronized private fun napPlayer(id: String) {
        if (playerJs.isNotEmpty() && System.currentTimeMillis() - luc < 3_600_000) return
        val u = MwebPhan.timPlayer(tai("https://www.youtube.com/embed/$id")) ?: throw Exception("Đường dự phòng: không thấy mã phát video")
        val js = if (u == playerUrl && playerJs.isNotEmpty()) playerJs else tai(u)
        sts = MwebPhan.timSts(js) ?: throw Exception("Đường dự phòng: không đọc được sts")
        playerUrl = u; playerJs = js; luc = System.currentTimeMillis()
    }

    @Volatile var laySanBat = false
    private val san = java.util.concurrent.ConcurrentHashMap<String, java.util.concurrent.FutureTask<Pair<Long, NguonYoutube.Phat>?>>()
    private val tho = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "lay-san-dp").apply { isDaemon = true; priority = Thread.MIN_PRIORITY } }
    fun laySan(ctx: Context, id: String) {
        if (!laySanBat || san.containsKey(id)) return
        if (san.size >= 6) san.clear()
        val v = java.util.concurrent.FutureTask { try { System.currentTimeMillis() to layMoi(ctx, id) } catch (e: Exception) { NhatKy.tt("Đường dự phòng: lấy sẵn $id chưa được: ${e.message?.take(80)}"); null } }
        san[id] = v; tho.execute(v)
    }

    /** Gọi ở luồng nền. Trả luồng gộp đã giải mã, hoặc ném lỗi. */
    fun lay(ctx: Context, id: String): NguonYoutube.Phat {
        val v = san.remove(id)
        if (v != null) {
            val s = try { v.get(20, java.util.concurrent.TimeUnit.SECONDS) } catch (_: Exception) { null }
            if (s != null && System.currentTimeMillis() - s.first < 10 * 60_000) { NhatKy.tt("Đường dự phòng: dùng luồng $id lấy sẵn"); return s.second }
        }
        return layMoi(ctx, id)
    }
    private fun layMoi(ctx: Context, id: String): NguonYoutube.Phat {
        val viec = java.util.concurrent.FutureTask { try { layMa(id) } catch (e: Throwable) { NhatKy.tt("Đường dự phòng: chưa có mã chống bot (${e.javaClass.simpleName}) → thử không có mã"); null } }
        Thread(viec, "ma-chong-bot").apply { isDaemon = true }.start()
        val dau = try { viec.get(choMa, java.util.concurrent.TimeUnit.MILLISECONDS) } catch (_: java.util.concurrent.TimeoutException) { NhatKy.tt("Đường dự phòng: mã chống bot chậm → thử không có mã trước"); null }
        try { return layMot(ctx, id, dau) } catch (e: Exception) {
            if (e is java.io.IOException) throw e
            val sau = if (dau != null) null else try { viec.get(25, java.util.concurrent.TimeUnit.SECONDS) } catch (_: java.util.concurrent.TimeoutException) { null }
            if (dau == null && sau == null) throw e
            NhatKy.tt("Đường dự phòng: ${e.message?.take(90)} → thử lại ${if (sau != null) "kèm" else "không có"} mã chống bot")
            return layMot(ctx, id, sau)
        }
    }
    internal var choMa = 4_000L
    internal var layMa: (String) -> org.schabi.newpipe.extractor.services.youtube.PoTokenResult? = { ChongChan.getWebClientPoToken(it) }
    internal var layMot: (Context, String, org.schabi.newpipe.extractor.services.youtube.PoTokenResult?) -> NguonYoutube.Phat = ::layMotLan

    private fun layMotLan(ctx: Context, id: String, pot: org.schabi.newpipe.extractor.services.youtube.PoTokenResult?): NguonYoutube.Phat {
        val t0 = System.currentTimeMillis()
        val visitor = pot?.visitorData ?: ""; val potPhat = pot?.playerRequestPoToken; val potLuong = pot?.streamingDataPoToken
        napPlayer(id)
        val json = tai("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", listOfNotNull(
            "Content-Type" to "application/json", if (visitor.isEmpty()) null else "X-Goog-Visitor-Id" to visitor,
            "X-YouTube-Client-Name" to "2", "X-YouTube-Client-Version" to MwebPhan.BAN, "Origin" to "https://m.youtube.com").toMap(),
            MwebPhan.thanYeuCau(id, visitor, potPhat, sts))
        val (j, c) = MwebPhan.chon(json)
        val g = GiaiMaLink.giai(ctx, playerJs, listOfNotNull(c.sig), listOfNotNull(c.n))
        val url = MwebPhan.ghep(c, c.sig?.let { g.sig[it] }, c.n?.let { g.n[it] }, potLuong)
        val vd = j.optJSONObject("videoDetails")
        val anh = vd?.optJSONObject("thumbnail")?.optJSONArray("thumbnails")?.let { a -> if (a.length() > 0) a.getJSONObject(a.length() - 1).optString("url") else "" } ?: ""
        NhatKy.tt("Đường dự phòng: lấy luồng $id ${c.cao}p (itag ${c.itag}) sau ${System.currentTimeMillis() - t0}ms")
        return NguonYoutube.Phat(id, vd?.optString("title") ?: "", vd?.optString("author") ?: "", vd?.optString("lengthSeconds")?.toLongOrNull() ?: 0L,
            anh, null, null, NguonYoutube.Luong(url, null, "${c.cao}p dự phòng"), listOf(c.cao), c.cao)
    }
}
