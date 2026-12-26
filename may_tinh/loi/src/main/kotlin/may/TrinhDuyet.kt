package may

import com.dichsongngu.dich_song_ngu.NhatKy
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.URI
import java.net.http.HttpClient
import java.net.http.WebSocket
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

object TrinhDuyet {
    class The(private val kn: KetNoi, val phien: String, private val ma: String, private val cau: (String, String, List<String>) -> Unit) {
        var loiTrang: (String) -> Unit = {}
        internal fun su(m: String, p: JSONObject) {
            if (m == "Runtime.bindingCalled") { val a = JSONArray(p.getString("payload")); cau(a.getString(0), a.getString(1), a.getJSONArray(2).map { it.toString() }) }
            if (m == "Runtime.exceptionThrown") loiTrang(p.optJSONObject("exceptionDetails")?.let { it.optJSONObject("exception")?.optString("description")?.ifEmpty { null } ?: it.optString("text") } ?: "lỗi")
        }
        fun lenh(m: String, p: JSONObject = JSONObject()) = kn.lenh(m, p, phien)
        /** Mở trang có địa chỉ gốc [goc] nhưng nội dung là [html] (không vào mạng). [dau] chạy trước mọi mã của trang. */
        fun nap(goc: String, html: String, dau: String) {
            lenh("Runtime.enable"); lenh("Page.enable"); lenh("Runtime.addBinding", JSONObject().put("name", "__cau"))
            lenh("Page.addScriptToEvaluateOnNewDocument", JSONObject().put("source", dau))
            lenh("Fetch.enable", JSONObject().put("patterns", JSONArray().put(JSONObject().put("urlPattern", "*"))))
            kn.tra[phien] = html
            val xong = CompletableFuture<Unit>(); kn.napXong[phien] = xong
            lenh("Page.navigate", JSONObject().put("url", goc))
            val het = System.currentTimeMillis() + 45_000; try { xong.get(1500, TimeUnit.MILLISECONDS) } catch (_: java.util.concurrent.TimeoutException) {}
            while (chay("location.href!='about:blank'&&document.readyState=='complete'") != "true") { if (System.currentTimeMillis() > het) throw Exception("trang ẩn không nạp được"); Thread.sleep(30) }
        }
        fun chay(js: String): String {
            val r = lenh("Runtime.evaluate", JSONObject().put("expression", js).put("awaitPromise", false).put("returnByValue", false))
            r.optJSONObject("exceptionDetails")?.let { throw Exception(it.optJSONObject("exception")?.optString("description") ?: it.optString("text")) }
            val o = r.optJSONObject("result") ?: return "null"
            return if (o.has("value")) JSONObject.valueToString(o.get("value")) else "null"
        }
        fun dong() { try { kn.lenh("Target.closeTarget", JSONObject().put("targetId", ma)) } catch (_: Throwable) {}; kn.the.remove(phien) }
    }

    class KetNoi(val p: Process, private val ws0: () -> WebSocket) {
        private val ws by lazy { ws0() }
        private val so = AtomicInteger(); private val cho = ConcurrentHashMap<Int, CompletableFuture<JSONObject>>()
        val the = ConcurrentHashMap<String, The>(); val tra = ConcurrentHashMap<String, String>(); val napXong = ConcurrentHashMap<String, CompletableFuture<Unit>>()
        @Volatile var hong = false
        fun lenh(m: String, ts: JSONObject = JSONObject(), phien: String? = null, giay: Long = 45): JSONObject { val f = gui(m, ts, phien); return f.get(giay, TimeUnit.SECONDS) }
        fun gui(m: String, ts: JSONObject, phien: String?): CompletableFuture<JSONObject> {
            val i = so.incrementAndGet(); val f = CompletableFuture<JSONObject>(); cho[i] = f
            val o = JSONObject().put("id", i).put("method", m).put("params", ts); if (phien != null) o.put("sessionId", phien)
            synchronized(this) { ws.sendText(o.toString(), true).get(10, TimeUnit.SECONDS) }
            return f
        }
        fun nhan(s: String) {
            val o = JSONObject(s)
            if (o.has("id")) { val f = cho.remove(o.getInt("id")) ?: return; o.optJSONObject("error")?.let { f.completeExceptionally(Exception(it.optString("message"))); return }; f.complete(o.optJSONObject("result") ?: JSONObject()); return }
            val ph = o.optString("sessionId"); val m = o.optString("method"); val ts = o.optJSONObject("params") ?: JSONObject()
            when (m) {
                "Fetch.requestPaused" -> {
                    val r = JSONObject().put("requestId", ts.getString("requestId")); val h = tra.remove(ph)
                    if (h != null) gui("Fetch.fulfillRequest", r.put("responseCode", 200).put("responseHeaders", JSONArray().put(JSONObject().put("name", "Content-Type").put("value", "text/html; charset=utf-8")))
                        .put("body", java.util.Base64.getEncoder().encodeToString(h.toByteArray())), ph)
                    else gui("Fetch.failRequest", r.put("errorReason", "BlockedByClient"), ph)                    // trang ẩn không được vào mạng
                }
                "Page.loadEventFired" -> napXong.remove(ph)?.complete(Unit)
                else -> the[ph]?.su(m, ts)
            }
        }
        /** Đường nối còn trả lời không (TD4). */
        fun song(): Boolean = !hong && try { lenh("Browser.getVersion", giay = 4); true } catch (_: Throwable) { chet(); false }
        fun chet() { hong = true; cho.values.forEach { it.completeExceptionally(Exception("trình duyệt đã đóng")) }; cho.clear() }
    }

    fun tim(): String? {
        System.getenv("NGHEDICH_TRINH_DUYET")?.let { return it }
        if (!ThuMuc.laWin) return listOfNotNull(System.getenv("NGHEDICH_TRINH_DUYET"), "/usr/bin/chromium", "/usr/bin/google-chrome").firstOrNull { File(it).isFile }
        val g = listOfNotNull(System.getenv("ProgramFiles(x86)"), System.getenv("ProgramFiles"), System.getenv("LOCALAPPDATA"))
        return g.map { "$it\\Microsoft\\Edge\\Application\\msedge.exe" }.plus(g.map { "$it\\Google\\Chrome\\Application\\chrome.exe" }).firstOrNull { File(it).isFile }
    }

    @Volatile private var an: KetNoi? = null
    private const val CONG = "DevToolsActivePort"
    private fun docCong(d: File): Pair<String, String>? = try { File(d, CONG).readText().lines().let { if (it.size >= 2) it[0] to it[1] else null } } catch (_: Exception) { null }
    internal fun dongSot(d: File) {
        val (c, duong) = docCong(d) ?: return
        try {
            HttpClient.newBuilder().proxy(HttpClient.Builder.NO_PROXY).connectTimeout(java.time.Duration.ofSeconds(1)).build().newWebSocketBuilder()
                .buildAsync(URI("ws://127.0.0.1:$c$duong"), object : WebSocket.Listener {}).get(2, TimeUnit.SECONDS)
                .sendText("{\"id\":1,\"method\":\"Browser.close\"}", true).get(2, TimeUnit.SECONDS)
            NhatKy.tt("Trình duyệt ẩn: đóng cái còn sót"); Thread.sleep(700)
        } catch (_: Throwable) {}
    }
    fun mo(hoSo: String, anDi: Boolean, them: List<String> = emptyList()): KetNoi {
        val goc = File(ThuMuc.goc, "trinh_duyet")
        if (!anDi) return moMot(File(goc, hoSo), false, them, 25_000)
        return try { moMot(File(goc, hoSo), true, them, 12_000) }
        catch (e: Exception) {
            NhatKy.tt("Trình duyệt ẩn: ${e.message} → thử hồ sơ mới")
            goc.listFiles { f -> f.name.startsWith("$hoSo-") }?.forEach { it.deleteRecursively() }
            moMot(File(goc, "$hoSo-${System.currentTimeMillis()}"), true, them, 25_000)
        }
    }
    private fun moMot(d: File, anDi: Boolean, them: List<String>, cho: Long): KetNoi {
        val t = tim() ?: throw Exception("máy không có Edge hoặc Chrome")
        d.mkdirs(); dongSot(d)
        val cong = File(d, CONG).apply { delete() }
        val ts = mutableListOf(t, "--user-data-dir=${d.path}", "--remote-debugging-port=0", "--remote-debugging-address=127.0.0.1", "--no-first-run", "--no-default-browser-check", "--disable-sync", "--disable-features=msEdgeFirstRunExperience,Translate")
        if (anDi) ts += listOf("--headless=new", "--disable-gpu", "--mute-audio")
        if (!ThuMuc.laWin) ts += "--no-sandbox"
        val bd = System.currentTimeMillis()
        val p = ProcessBuilder(ts + them).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start()
        while (docCong(d) == null) {
            if (System.currentTimeMillis() - bd > cho) {
                val thoat = if (p.isAlive) "còn chạy" else "đã thoát mã ${p.exitValue()}"
                p.descendants().forEach { it.destroyForcibly() }; p.destroyForcibly()
                throw Exception("trình duyệt không mở được sau ${cho / 1000} giây ($thoat, ${File(t).name}, cổng ${if (cong.exists()) "có" else "không"})")
            }
            Thread.sleep(60)
        }
        val (c, duong) = docCong(d)!!
        NhatKy.tt("Trình duyệt ${if (anDi) "ẩn" else "đăng nhập"}: ${File(t).name} mở ${System.currentTimeMillis() - bd}ms")
        lateinit var kn: KetNoi
        kn = KetNoi(p) {
            HttpClient.newBuilder().proxy(HttpClient.Builder.NO_PROXY).build().newWebSocketBuilder().buildAsync(URI("ws://127.0.0.1:$c$duong"), object : WebSocket.Listener {
                private val sb = StringBuilder()
                override fun onText(w: WebSocket, d: CharSequence, cuoi: Boolean): java.util.concurrent.CompletionStage<*>? { sb.append(d); if (cuoi) { val s = sb.toString(); sb.clear(); try { kn.nhan(s) } catch (_: Throwable) {} }; w.request(1); return null }
                override fun onClose(w: WebSocket, m: Int, l: String): java.util.concurrent.CompletionStage<*>? { kn.chet(); return null }
                override fun onError(w: WebSocket, e: Throwable) { kn.chet() }
            }).get(30, TimeUnit.SECONDS)
        }
        return kn
    }
    @Synchronized private fun nenAn(): KetNoi { an?.takeIf { it.song() }?.let { return it }; return mo("an", true).also { an = it } }

    fun moThe(ua: String?, cau: (String, String, List<String>) -> Unit): The {
        val k = nenAn()
        val ma = k.lenh("Target.createTarget", JSONObject().put("url", "about:blank")).getString("targetId")
        val ph = k.lenh("Target.attachToTarget", JSONObject().put("targetId", ma).put("flatten", true)).getString("sessionId")
        val t = The(k, ph, ma, cau); k.the[ph] = t
        if (ua != null) t.lenh("Emulation.setUserAgentOverride", JSONObject().put("userAgent", ua))
        return t
    }
    /** Còn cửa sổ nào mở không. */
    fun conCua(k: KetNoi): Boolean = try { k.lenh("Target.getTargets", giay = 5).getJSONArray("targetInfos").let { d -> (0 until d.length()).any { d.getJSONObject(it).optString("type") in setOf("page", "app") } } } catch (_: Throwable) { false }
    internal fun quenDi() { an = null }
    fun tat() { an?.let { k -> try { k.lenh("Browser.close", giay = 3) } catch (_: Throwable) {}; k.p.destroy() }; an = null; NhatKy.tt("Đóng trình duyệt ẩn") }
}
