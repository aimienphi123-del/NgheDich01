package may

import com.caoccao.javet.interop.V8Host
import com.caoccao.javet.interop.V8Runtime
import com.dichsongngu.dich_song_ngu.NhatKy
import org.json.JSONObject
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

object GiaiMaV8 {
    private val canh = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "canh-v8").apply { isDaemon = true } }
    private var khoa = 0; private var sanDung: String? = null
    private fun raw(ten: String) = GiaiMaV8::class.java.getResource("/raw/$ten.js")!!.readText()
    private val bo by lazy {
        "globalThis.structuredClone=globalThis.structuredClone||function(o){return JSON.parse(JSON.stringify(o))};\n" + raw("giai_lib") + "\nvar __L=(lib&&lib.lib)||lib;var require=function(n){return __L[n]};" +
            "\n" +
            raw("giai_core") + "\nvar __J=(jsc&&jsc.default)||jsc;"
    }
    fun thu(): String { val r = V8Host.getV8Instance().createV8Runtime<V8Runtime>(); try { r.getExecutor(bo).executeVoid(); return r.getExecutor("typeof __J").executeString() } finally { r.close() } }

    @Synchronized fun giai(yeuCau: String, playerJs: String): String {
        val t0 = System.currentTimeMillis(); val k = playerJs.hashCode(); val co = if (k == khoa) sanDung else null
        val yc = JSONObject(yeuCau)
        if (co != null) yc.put("type", "preprocessed").put("preprocessed_player", co) else yc.put("output_preprocessed", true).put("player", playerJs)
        val r = V8Host.getV8Instance().createV8Runtime<V8Runtime>()
        val hen: ScheduledFuture<*> = canh.schedule({ try { r.terminateExecution() } catch (_: Throwable) {} }, 20, TimeUnit.SECONDS)
        try {
            r.getExecutor(bo).executeVoid()
            r.globalObject.set("__yc", yc.toString())
            val s = r.getExecutor("JSON.stringify(__J(JSON.parse(__yc)))").executeString()
            val j = JSONObject(s); j.optString("preprocessed_player").ifEmpty { null }?.let { khoa = k; sanDung = it }
            if (j.optString("type") != "result") sanDung = null
            NhatKy.tt("Giải mã link trong app: ${System.currentTimeMillis() - t0}ms${if (co != null) " (nhớ sẵn)" else ""}")
            return s
        } catch (e: Throwable) { sanDung = null; throw e }
        finally { hen.cancel(false); try { r.close() } catch (_: Throwable) {} }
    }
}
