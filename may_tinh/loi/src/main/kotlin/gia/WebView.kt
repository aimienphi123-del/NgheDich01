@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.webkit

@Retention(AnnotationRetention.RUNTIME) annotation class JavascriptInterface
class ConsoleMessage(private val m: String, private val s: String, private val l: Int) { fun message() = m; fun sourceId() = s; fun lineNumber() = l }
open class WebChromeClient { open fun onConsoleMessage(m: ConsoleMessage): Boolean = false }
open class WebViewClient { open fun onPageFinished(v: WebView, url: String?) {} }
class WebSettings { var javaScriptEnabled = false; var safeBrowsingEnabled = false; var userAgentString: String? = null; var blockNetworkLoads = false }

class WebView(ctx: android.content.Context) {
    val settings = WebSettings()
    var webChromeClient: WebChromeClient? = null
    var webViewClient: WebViewClient? = null
    private val cau = LinkedHashMap<String, Any>()
    private val chinh = android.os.Handler(android.os.Looper.getMainLooper())
    private val tho = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "webview").apply { isDaemon = true } }
    private var the: may.TrinhDuyet.The? = null
    fun addJavascriptInterface(o: Any, ten: String) { cau[ten] = o }
    private fun ham(o: Any) = o.javaClass.methods.filter { it.isAnnotationPresent(JavascriptInterface::class.java) }
    /** Hàm không tham số trả chuỗi (vd layPlayer) phải có kết quả ngay trong trang → bơm sẵn giá trị trước mỗi lần chạy. */
    private fun bomSan(): String = cau.entries.joinToString("") { (t, o) -> ham(o).filter { it.parameterCount == 0 && it.returnType == String::class.java }
        .joinToString("") { h -> h.isAccessible = true; "window.$t.${h.name}=()=>${org.json.JSONObject.quote(h.invoke(o) as String)};" } }
    fun loadDataWithBaseURL(goc: String?, html: String, mime: String?, ma: String?, h: String?) = tho.execute {
        try {
            val t = may.TrinhDuyet.moThe(settings.userAgentString) { ten, hamTen, ts ->
                val o = cau[ten] ?: return@moThe
                val m = ham(o).firstOrNull { it.name == hamTen } ?: return@moThe
                chinh.post { try { m.isAccessible = true; m.invoke(o, *ts.toTypedArray()) } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Cầu trang ẩn", e) } }
            }
            the = t
            t.loiTrang = { m -> chinh.post { webChromeClient?.onConsoleMessage(ConsoleMessage("Uncaught $m", "", 0)) } }
            val dau = cau.entries.joinToString("") { (ten, o) -> "window.$ten={" + ham(o).filter { it.parameterCount > 0 || it.returnType == Void.TYPE }
                .joinToString(",") { "${it.name}:(...a)=>window.__cau(JSON.stringify(['$ten','${it.name}',a.map(String)]))" } + "};" } + bomSan()
            t.nap(goc ?: "about:blank", html, dau)
            chinh.post { webViewClient?.onPageFinished(this, goc) }
        } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Trang ẩn", e); chinh.post { webChromeClient?.onConsoleMessage(ConsoleMessage("Uncaught $e", "", 0)) } }
    }
    fun evaluateJavascript(js: String, xong: ((String) -> Unit)?) = tho.execute {
        val k = try { the?.let { t -> val b = bomSan(); if (b.isNotEmpty()) t.chay(b); t.chay(js) } ?: "null" } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Trang ẩn: chạy lệnh", e); "null" }
        if (xong != null) chinh.post { xong(k) }
    }
    fun loadUrl(u: String) {}
    fun clearHistory() {}; fun clearCache(b: Boolean) {}; fun onPause() {}; fun removeAllViews() {}
    fun destroy() { tho.execute { the?.dong(); the = null }; tho.shutdown() }
}
