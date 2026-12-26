// LỚP GIẢ của Android, chỉ đủ cho phần lõi dùng chung. Không có logic của app ở đây.
@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.content

import java.io.File
import org.json.JSONObject

open class Context(private val goc: File) {
    val filesDir: File = File(goc, "du_lieu").apply { mkdirs() }
    val cacheDir: File = File(goc, "tam").apply { mkdirs() }
    open val applicationContext: Context get() = this
    val packageName = "NgheDich01"
    val contentResolver = ContentResolver()
    val resources = Resources()
    val packageManager = PackageManager()
    fun getSystemService(t: String): Any = when (t) { AUDIO_SERVICE -> loa; NSD_SERVICE -> android.net.nsd.NsdManager(); WIFI_SERVICE -> android.net.wifi.WifiManager(); CONNECTIVITY_SERVICE -> android.net.ConnectivityManager(); MEDIA_PROJECTION_SERVICE -> android.media.projection.MediaProjectionManager(); else -> android.app.NotificationManager() }
    fun getExternalFilesDir(loai: String?): File = File(System.getProperty("user.home"), loai ?: "")
    fun getSharedPreferences(ten: String, che: Int): SharedPreferences = synchronized(khoChung) { khoChung.getOrPut(goc.path + "|" + ten) { SharedPreferences(File(filesDir, "cd_$ten.json")) } }
    companion object { const val MODE_PRIVATE = 0; const val AUDIO_SERVICE = "audio"; const val NSD_SERVICE = "nsd"; const val WIFI_SERVICE = "wifi"; const val CONNECTIVITY_SERVICE = "mang"; const val NOTIFICATION_SERVICE = "tb"; const val MEDIA_PROJECTION_SERVICE = "chieu"
        private val khoChung = HashMap<String, SharedPreferences>()
        private val loa = android.media.AudioManager() }
    fun startForegroundService(i: Intent) = i.chay(this)
    fun startService(i: Intent) = i.chay(this)
    fun stopService(i: Intent) = i.dung()
}

/** Kho cài đặt nhỏ: một tệp JSON, ghi ra tệp tạm rồi thay (mất điện giữa chừng không hỏng tệp cũ). */
class SharedPreferences(private val f: File) {
    private val m = HashMap<String, Any>()
    init { try { if (f.isFile) JSONObject(f.readText()).let { j -> j.keys().forEach { k -> m[k] = j.get(k).let { v -> if (v is org.json.JSONArray) v.map { it.toString() }.toSet() else v } } } } catch (_: Throwable) {} }
    @Synchronized fun getString(k: String, macDinh: String?): String? = m[k] as? String ?: macDinh
    @Synchronized fun getInt(k: String, d: Int) = (m[k] as? Number)?.toInt() ?: d
    @Synchronized fun getLong(k: String, d: Long) = (m[k] as? Number)?.toLong() ?: d
    @Synchronized fun getFloat(k: String, d: Float) = (m[k] as? Number)?.toFloat() ?: d
    @Synchronized fun getBoolean(k: String, d: Boolean) = m[k] as? Boolean ?: d
    @Suppress("UNCHECKED_CAST") @Synchronized fun getStringSet(k: String, d: Set<String>?): Set<String>? = m[k] as? Set<String> ?: d
    @Synchronized fun contains(k: String) = m.containsKey(k)
    val all: Map<String, Any?> @Synchronized get() = HashMap(m)
    fun edit() = Editor()
    inner class Editor {
        private val viec = ArrayList<() -> Unit>()
        fun putString(k: String, v: String?) = them { if (v == null) m.remove(k) else m[k] = v }
        fun putInt(k: String, v: Int) = them { m[k] = v }
        fun putLong(k: String, v: Long) = them { m[k] = v }
        fun putFloat(k: String, v: Float) = them { m[k] = v.toDouble() }
        fun putBoolean(k: String, v: Boolean) = them { m[k] = v }
        fun putStringSet(k: String, v: Set<String>) = them { m[k] = v }
        fun remove(k: String) = them { m.remove(k) }
        fun clear() = them { m.clear() }
        private fun them(v: () -> Unit): Editor { viec += v; return this }
        fun commit(): Boolean = synchronized(this@SharedPreferences) {
            viec.forEach { it() }; viec.clear()
            try {
                val t = File(f.path + ".moi"); t.writeText(JSONObject(m as Map<*, *>).toString())
                java.nio.file.Files.move(t.toPath(), f.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING); true
            } catch (_: Throwable) { false }
        }
        fun apply() { commit() }
    }
}

class Resources { fun openRawResource(ten: String): java.io.InputStream = Context::class.java.getResourceAsStream("/raw/$ten") ?: throw Exception("thiếu tài nguyên $ten") }
class ContentValues { val m = HashMap<String, Any?>(); fun put(k: String, v: Any?) { m[k] = v }; fun clear() { m.clear() } }
/** Lưu ra thư mục thật của máy: RELATIVE_PATH + DISPLAY_NAME nằm dưới thư mục người dùng. */
class ContentResolver {
    fun insert(bang: android.net.Uri, cv: ContentValues): android.net.Uri? {
        val thu = may.ThuMuc.chung(cv.m["relative_path"] as? String ?: "Download").apply { mkdirs() }
        return android.net.Uri.parse(may.ThuMuc.khongTrung(File(thu, may.ThuMuc.tenSach(cv.m["_display_name"] as? String ?: "tep"))).apply { createNewFile() }.toURI().toString())
    }
    fun openInputStream(u: android.net.Uri): java.io.InputStream? = u.tep().inputStream()
    class Mo(val statSize: Long) : java.io.Closeable { override fun close() {} }
    fun openFileDescriptor(u: android.net.Uri, c: String): Mo? = u.tep().let { if (it.isFile) Mo(it.length()) else null }
    fun openOutputStream(u: android.net.Uri): java.io.OutputStream? = u.tep().outputStream()
    fun update(u: android.net.Uri, cv: ContentValues, a: String?, b: Array<String>?) = 1
    fun delete(u: android.net.Uri, a: String?, b: Array<String>?) = if (u.tep().delete()) 1 else 0
}

class PackageManager { fun getPackageInfo(t: String, c: Int): Any = throw Exception("không có"); fun getLaunchIntentForPackage(t: String): Intent? = null }
/** Intent giả: chỉ để mở / dừng dịch vụ dịch trong máy và mang tham số. */
class Intent(private val c: Context? = null, private val lop: Class<*>? = null) {
    private val m = HashMap<String, Any?>()
    fun putExtra(k: String, v: Any?): Intent { m[k] = v; return this }
    fun getStringExtra(k: String) = m[k] as? String
    fun getIntExtra(k: String, d: Int) = m[k] as? Int ?: d
    fun getFloatExtra(k: String, d: Float) = m[k] as? Float ?: d
    fun getBooleanExtra(k: String, d: Boolean) = m[k] as? Boolean ?: d
    fun <T> getParcelableExtra(k: String, l: Class<T>): Intent? = m[k] as? Intent
    fun getParcelableExtra(k: String): Intent? = m[k] as? Intent
    fun chay(x: Context) { val l = lop ?: return
        android.os.Handler(android.os.Looper.getMainLooper()).post { val s = dang.getOrPut(l) { l.getDeclaredConstructor().newInstance() as android.app.Service }; s.onStartCommand(this, 0, 1) } }
    fun dung() { val l = lop ?: return; android.os.Handler(android.os.Looper.getMainLooper()).post { dang.remove(l)?.onDestroy() } }
    companion object { internal val dang = HashMap<Class<*>, android.app.Service>()
        internal fun dungLop(s: android.app.Service) { android.os.Handler(android.os.Looper.getMainLooper()).post { if (dang.values.remove(s)) s.onDestroy() } } }
}
