package com.dichsongngu.dich_song_ngu

// của YouTube (base.js) qua bộ giải yt-dlp-ejs 0.9.0 (Unlicense, res/raw/giai_lib.js + giai_core.js) trong một
import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

object GiaiMaLink {
    data class KetQua(val sig: Map<String, String>, val n: Map<String, String>)

    private val main by lazy { Handler(Looper.getMainLooper()) }
    private val khoa = Any()
    @Volatile private var wv: WebView? = null
    @Volatile private var sanSang = false
    @Volatile private var choChay: String? = null
    @Volatile private var player = ""
    @Volatile private var cho: CountDownLatch? = null
    @Volatile private var kq: String? = null
    @Volatile private var loi: String? = null

    private object Cau {
        @JavascriptInterface fun layPlayer(): String = player
        @JavascriptInterface fun ketQua(s: String) { kq = s; cho?.countDown() }
        @JavascriptInterface fun loi(s: String) { GiaiMaLink.loi = s; cho?.countDown() }
    }

    @Volatile var rieng: ((String, String) -> String)? = null

    /** Gọi ở luồng nền. [playerJs] = nội dung base.js. */
    fun giai(ctx: Context, playerJs: String, sigs: List<String>, ns: List<String>): KetQua = synchronized(khoa) {
        player = playerJs; kq = null; loi = null
        val l = CountDownLatch(1); cho = l
        val yc = JSONObject().put("type", "player").put("output_preprocessed", false).put("requests", JSONArray()
            .put(JSONObject().put("type", "sig").put("challenges", JSONArray(sigs)))
            .put(JSONObject().put("type", "n").put("challenges", JSONArray(ns))))
        rieng?.let { f -> try { return@synchronized docKetQua(f(yc.toString(), playerJs)) } catch (e: Throwable) { NhatKy.loi("Giải mã link trong app: ${e.toString().take(200)} → dùng trang ẩn") } }
        val lenh = "giai(${JSONObject.quote(yc.toString())})"
        main.post {
            try {
                val w = wv
                if (w == null) { choChay = lenh; tao(ctx.applicationContext) }
                else if (!sanSang) choChay = lenh
                else w.evaluateJavascript("typeof giai") { r ->                            // GM4: trang ẩn bị hệ thống dọn / mã phát làm mất trang → dựng lại, không chờ 25 giây rồi báo hỏng
                    if (r.contains("function")) w.evaluateJavascript(lenh, null)
                    else { NhatKy.tt("Giải mã link: trang ẩn đã mất → dựng lại"); choChay = lenh; dungLai(ctx.applicationContext) }
                }
            } catch (e: Throwable) { loi = e.toString(); l.countDown() }
        }
        if (!l.await(25, TimeUnit.SECONDS)) { main.post { bo() }; throw Exception("Quá 25 giây giải mã link") }   // GM3: lần sau dựng trang mới
        loi?.let { throw Exception("Giải mã link lỗi: ${it.take(200)}") }
        return docKetQua(kq ?: throw Exception("Giải mã link: không có kết quả"))
    }

    fun docKetQua(s: String): KetQua {
        val j = JSONObject(s)
        if (j.optString("type") != "result") throw Exception("Giải mã link: ${j.optString("error").take(200)}")
        val r = j.getJSONArray("responses")
        fun bang(i: Int): Map<String, String> {
            val o = r.getJSONObject(i)
            if (o.optString("type") != "result") throw Exception("Giải mã link: ${o.optString("error").take(200)}")
            val d = o.getJSONObject("data")
            return d.keys().asSequence().associateWith { d.getString(it) }
        }
        return KetQua(bang(0), bang(1))
    }

    private fun bo() { val c = wv; wv = null; sanSang = false; try { c?.destroy() } catch (_: Throwable) {} }
    private fun dungLai(ctx: Context) { bo(); tao(ctx) }

    @SuppressLint("SetJavaScriptEnabled")
    private fun tao(ctx: Context): WebView {
        val lib = ctx.resources.openRawResource(R.raw.giai_lib).bufferedReader().use { it.readText() }
        val core = ctx.resources.openRawResource(R.raw.giai_core).bufferedReader().use { it.readText() }
        val w = WebView(ctx)
        w.settings.javaScriptEnabled = true
        w.settings.blockNetworkLoads = true
        w.addJavascriptInterface(Cau, "GiaiMa")
        w.webViewClient = object : WebViewClient() {
            override fun onPageFinished(v: WebView, url: String?) {
                if (v !== wv) return
                sanSang = true
                choChay?.let { choChay = null; v.evaluateJavascript(it, null) }
            }
        }
        val html = "<html><head><script>" + lib +
            "\nvar __L=(lib&&lib.lib)||lib;var require=function(n){return __L[n]};" +
            "if(typeof structuredClone==='undefined'){structuredClone=function(o){return JSON.parse(JSON.stringify(o))}}" +
            "</script><script>" + core +
            "\nvar __J=(jsc&&jsc.default)||jsc;function giai(s){try{var r=JSON.parse(s);r.player=GiaiMa.layPlayer();" +
            "GiaiMa.ketQua(JSON.stringify(__J(r)))}catch(e){GiaiMa.loi(String(e)+'\\n'+((e&&e.stack)||''))}}" +
            "</script></head><body></body></html>"
        wv = w
        w.loadDataWithBaseURL("https://www.youtube.com", html, "text/html", "utf-8", null)
        return w
    }
}
