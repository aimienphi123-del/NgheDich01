// Bản máy tính của các phần gắn chặt với Android (cùng tên, cùng cách gọi → mã dùng chung không phải sửa).
package com.dichsongngu.dich_song_ngu

import android.content.Context
import android.net.Uri
import may.ThuMuc
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.security.MessageDigest

object KhoTep {
    data class Tep(val id: String, val uri: String, val ten: String, val nhan: String)
    fun maCua(uri: String): String = "tep_" + MessageDigest.getInstance("SHA-1").digest(uri.toByteArray()).joinToString("") { "%02x".format(it) }.take(16)
    fun laTep(id: String) = id.startsWith("tep_")
    private fun cd(ctx: Context) = ctx.getSharedPreferences("tep", Context.MODE_PRIVATE)
    fun dangKy(ctx: Context, uri: String, ten: String, nhan: String): String {
        val id = maCua(uri)
        cd(ctx).edit().putString(id, JSONObject().put("uri", uri).put("ten", ten).put("nhan", nhan).put("luc", System.currentTimeMillis()).toString()).apply()
        return id
    }
    fun dsNhan(ctx: Context, nhan: String): List<Map<String, Any?>> = cd(ctx).all.mapNotNull { (k, v) ->
        try { val o = JSONObject(v as String); val u = o.getString("uri")
            if (o.optString("nhan") != nhan || (u.startsWith("file:") && !Uri.parse(u).tep().isFile)) null else mapOf("id" to k, "uri" to u, "ten" to o.optString("ten"), "luc" to o.optLong("luc"))
        } catch (_: Throwable) { null }
    }.sortedByDescending { it["luc"] as Long }
    fun lay(ctx: Context, id: String): Tep? = try { cd(ctx).getString(id, null)?.let { val o = JSONObject(it); Tep(id, o.getString("uri"), o.optString("ten"), o.optString("nhan")) } } catch (_: Throwable) { null }
    fun linkPhat(ctx: Context, t: Tep): String = if (t.uri.startsWith("file:")) t.uri else MayChu.dangKy("t/${t.id}") { nguon(ctx, t) }
    fun linkTv(ctx: Context, t: Tep): String = MayChu.choTv(MayChu.dangKy("t/${t.id}") { nguon(ctx, t) })
    fun nguon(ctx: Context, t: Tep): NguonPhat? = when {
        t.uri.startsWith("rieng:") -> KetRieng.nguonVideo(ctx, t.uri.removePrefix("rieng:"))
        t.uri.startsWith("smb://") -> OMang.nguon(t.uri)
        else -> Uri.parse(t.uri).tep().takeIf { it.isFile }?.let { nguonTep(it) }
    }
    fun nguonTep(f: File) = object : NguonPhat {
        override val kichThuoc = f.length(); override val mime = KetRieng.mime(f.name)
        override fun mo(tu: Long): InputStream = java.io.FileInputStream(f).also { v -> var c = tu; while (c > 0) { val n = v.skip(c); if (n <= 0) break; c -= n } }
    }
}

/** Thư viện: video trong thư mục Video, Tải xuống và các thư mục người dùng tự thêm. */
object ThuVien {
    private val DUOI = setOf("mp4", "mkv", "webm", "avi", "mov", "m4v", "ts", "3gp", "wmv", "flv", "mpg", "mpeg")
    private fun goc(ctx: Context): List<File> = (listOf(ThuMuc.chung("Movies"), ThuMuc.chung("Download")) + dsThem(ctx).map { File(it) }).distinctBy { it.path }.filter { it.isDirectory }
    private fun cd(ctx: Context) = ctx.getSharedPreferences("thu_vien", 0)
    fun dsThem(ctx: Context): List<String> = try { JSONArray(cd(ctx).getString("them", "[]")).map { it.toString() } } catch (_: Throwable) { emptyList() }
    fun themThuMuc(ctx: Context, d: String) { cd(ctx).edit().putString("them", JSONArray((dsThem(ctx) + d).distinct()).toString()).apply() }
    fun boThuMuc(ctx: Context, d: String) { cd(ctx).edit().putString("them", JSONArray(dsThem(ctx) - d).toString()).apply() }
    fun coQuyen(ctx: Context) = true

    private fun quet(ctx: Context): Map<File, List<File>> {
        val kq = LinkedHashMap<File, MutableList<File>>(); var dem = 0
        for (g in goc(ctx)) g.walkTopDown().maxDepth(5).onEnter { !it.name.startsWith(".") && !java.nio.file.Files.isSymbolicLink(it.toPath()) }.onFail { _, _ -> }.forEach { f ->
            if (dem < 5000 && f.isFile && f.extension.lowercase() in DUOI) { val ds = kq.getOrPut(f.parentFile) { ArrayList() }; if (f !in ds) { ds += f; dem++ } }
        }
        return kq
    }
    private fun anh(ctx: Context, f: File): String = MayChu.dangKy("a/" + KhoTep.maCua(f.path + f.lastModified())) { anhNguon(ctx, f) }
    private val khoaAnh = java.util.concurrent.Semaphore(2)
    private fun anhNguon(ctx: Context, f: File): NguonPhat? {
        val t = File(ctx.cacheDir, "anh/" + KhoTep.maCua(f.path + f.lastModified()) + ".jpg")
        if (!t.isFile) { khoaAnh.acquire(); try { t.parentFile.mkdirs(); val ms = may.Ffmpeg.daiMs(f.path) ?: 0L; val b = may.Ffmpeg.khung(f.path, ms / 10) ?: return null
            val bm = android.graphics.Bitmap(b); t.outputStream().use { android.graphics.Bitmap.createScaledBitmap(bm, 320, maxOf(1, 320 * bm.height / maxOf(1, bm.width)), true).compress(android.graphics.Bitmap.CompressFormat.JPEG, 82, it) } } finally { khoaAnh.release() } }
        return object : NguonPhat { override val kichThuoc = t.length(); override val mime = "image/jpeg"; override fun mo(tu: Long): InputStream = t.inputStream().also { it.skip(tu) } }
    }
    fun thuMuc(ctx: Context): Map<String, Any?> = quet(ctx).map { (d, fs) -> val moi = fs.maxBy { it.lastModified() }; mapOf("id" to d.path, "ten" to d.name, "so" to fs.size, "kt" to fs.sumOf { it.length() }, "anh" to anh(ctx, moi)) }.sortedBy { (it["ten"] as String).lowercase() }.let { mapOf("tong" to it.sumOf { m -> m["so"] as Int }, "ds" to it) }
    fun video(ctx: Context, thuMuc: String?): Map<String, Any?> = mapOf("ds" to quet(ctx).filter { thuMuc == null || it.key.path == thuMuc }.values.flatten().sortedByDescending { it.lastModified() }.take(2000)
        .map { f -> val u = f.toURI().toString(); mapOf("id" to KhoTep.maCua(u), "uri" to u, "ten" to f.name, "thuMuc" to f.parentFile.name, "ms" to 0L, "kt" to f.length(), "rong" to 0, "cao" to 0, "anh" to anh(ctx, f), "ngay" to f.lastModified() / 1000) })
}

/** Khoá của app: bọc bằng DPAPI của Windows (chỉ đúng tài khoản Windows này mở được). Không có DPAPI thì khoá nằm trong tệp chỉ chủ máy đọc được. */
object KhoKhoa {
    private const val IV = 12
    private val khoa: ByteArray by lazy {
        val f = File(ThuMuc.goc, "du_lieu/khoa.bin"); f.parentFile.mkdirs()
        if (f.isFile) mo(f.readBytes()) else { val k = ByteArray(32).also { java.security.SecureRandom().nextBytes(it) }; f.writeBytes(boc(k)); if (!ThuMuc.laWin) { f.setReadable(false, false); f.setReadable(true, true) }; k }
    }
    private fun boc(k: ByteArray) = if (ThuMuc.laWin) com.sun.jna.platform.win32.Crypt32Util.cryptProtectData(k) else k
    private fun mo(b: ByteArray) = if (ThuMuc.laWin) com.sun.jna.platform.win32.Crypt32Util.cryptUnprotectData(b) else b
    private fun may(che: Int, iv: ByteArray?) = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding").apply { val s = javax.crypto.spec.SecretKeySpec(khoa, "AES"); if (iv == null) init(che, s) else init(che, s, javax.crypto.spec.GCMParameterSpec(128, iv)) }
    fun maHoa(s: String): String? = try { val c = may(1, null); java.util.Base64.getEncoder().encodeToString(c.iv + c.doFinal(s.toByteArray())) } catch (e: Throwable) { NhatKy.loi("Mã hoá khoá lỗi: ${e.javaClass.simpleName}"); null }
    fun giaiMa(b64: String): String? = try { val b = java.util.Base64.getDecoder().decode(b64); if (b.size <= IV) null else String(may(2, b.copyOf(IV)).doFinal(b, IV, b.size - IV)) } catch (e: Throwable) { NhatKy.loi("Giải mã khoá lỗi: ${e.javaClass.simpleName}"); null }
}

class TsGhep(private val h: String, private val t: String, private val tuMs: Long, @Suppress("UNUSED_PARAMETER") dau: Map<String, String>) { fun mo(): InputStream = may.Ffmpeg.ts(h, t, tuMs) }

/** Khung phụ đề nổi khi dịch tiếng trong máy: giao diện vẽ, lõi chỉ gửi chữ. */
class KhungNoi(ctx: Context, private val khiDong: () -> Unit, private val khiBamLoa: (Boolean) -> Unit = {}, private val khiTron: (Float?, Float?) -> Unit = { _, _ -> }, private val khiMoTron: (Boolean) -> Unit = {}) {
    var dangMoTron = false; private set
    private fun gui(vararg p: Pair<String, Any?>) = may.May.bao("khungDich", mapOf(*p))
    init { hien = this }
    fun hienLoa(co: Boolean, bat: Boolean) = gui("coLoa" to co, "loa" to bat)
    fun datCo(co: Float) = gui("co" to co.toDouble())
    fun hien() = gui("hien" to true)
    fun an() { gui("hien" to false); if (hien === this) hien = null }
    fun capNhatTron(goc: Float, doc: Float, mucGoc: Float, mucDoc: Float) = gui("tron" to listOf(goc.toDouble(), doc.toDouble(), mucGoc.toDouble(), mucDoc.toDouble()))
    fun trangThai(s: String) = gui("tt" to s)
    fun goc(s: String) = gui("goc" to s)
    fun dich(s: String) = gui("dich" to s)
    /** Người dùng bấm nút trên khung. */
    fun bam(v: String, bat: Boolean) { when (v) { "dong" -> khiDong(); "loa" -> khiBamLoa(bat); "tron" -> { dangMoTron = bat; khiMoTron(bat) } } }
    companion object { @Volatile var hien: KhungNoi? = null }
}

object DangNhapGoogle {
    private const val TRANG = "https://accounts.google.com/ServiceLogin?service=youtube&uilel=3&passive=true&hl=vi&continue=https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26app%3Ddesktop%26hl%3Dvi%26next%3D%252F"
    private fun cd() = may.May.ctx.getSharedPreferences("tk", 0)
    @Volatile private var nho: String? = null; @Volatile private var daDoc = false
    fun banh(): String? { if (!daDoc) { nho = cd().getString("b", null)?.let { KhoKhoa.giaiMa(it) }; daDoc = true }; return nho }
    fun dangXuat() { nho = null; daDoc = true; cd().edit().clear().apply(); File(ThuMuc.goc, "trinh_duyet/dang_nhap").deleteRecursively(); NhatKy.tt("Tài khoản: đã đăng xuất") }
    internal var trang = TRANG; internal var them = emptyList<String>()
    fun mo(xong: (String) -> Unit) { Thread({
        val kq = try {
            val k = may.TrinhDuyet.mo("dang_nhap", false, listOf("--app=$trang", "--window-size=520,760") + them)
            NhatKy.tt("Tài khoản: mở trang đăng nhập")
            var r = "huy"
            while (!k.hong) {   // TD4: tiến trình đầu có thể tự thoát dù cửa sổ vẫn mở
                Thread.sleep(700)
                if (!may.TrinhDuyet.conCua(k)) break   // người dùng đã đóng cửa sổ
                val ds = try { k.lenh("Storage.getCookies").getJSONArray("cookies") } catch (_: Throwable) { break }
                val b = (0 until ds.length()).map { ds.getJSONObject(it) }.filter { it.getString("domain").trimStart('.') in setOf("youtube.com", "www.youtube.com") }.joinToString("; ") { it.getString("name") + "=" + it.getString("value") }
                if (TaiKhoanYt.coDangNhap(b)) { nho = b; daDoc = true; KhoKhoa.maHoa(b)?.let { cd().edit().putString("b", it).apply() }; r = "ok"; break }
            }
            try { k.lenh("Browser.close", giay = 3) } catch (_: Throwable) {}
            r
        } catch (e: Throwable) { NhatKy.loi("Tài khoản: mở đăng nhập", e); "chan" }
        NhatKy.tt("Tài khoản: đăng nhập → $kq"); xong(kq)
    }, "dang-nhap").start() }
    fun layThongTin(): Map<String, Any?> {
        val b = banh(); if (!TaiKhoanYt.coDangNhap(b)) return mapOf("ok" to false)
        val (ten, email) = goiApi("account/accounts_list", TaiKhoanYt.than(), b)?.let { TaiKhoanYt.docTaiKhoan(it) } ?: ("" to "")
        return mapOf("ok" to true, "ten" to ten, "email" to email)
    }
    fun layKenh(): List<Map<String, String>> = goiApi("browse", TaiKhoanYt.than("\"browseId\":\"FEchannels\""), banh())?.let { TaiKhoanYt.docKenh(it) }.orEmpty().map { mapOf("id" to it.id, "ten" to it.ten, "anh" to it.anh) }
    private fun goiApi(duong: String, than: String, b: String?): String? {
        val url = "${TaiKhoanYt.GOC}/youtubei/v1/$duong?prettyPrint=false"; val c = java.net.URI(url).toURL().openConnection() as java.net.HttpURLConnection
        return try {
            c.connectTimeout = 15_000; c.readTimeout = 20_000; c.requestMethod = "POST"; c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json"); c.setRequestProperty("User-Agent", NguonYoutube.UA)
            TaiKhoanYt.dauThem(url, b, batBuoc = true).forEach { (k, v) -> c.setRequestProperty(k, v) }
            c.outputStream.use { it.write(than.toByteArray()) }
            if (c.responseCode != 200) { NhatKy.loi("Tài khoản: $duong trả mã ${c.responseCode}"); null } else c.inputStream.bufferedReader().use { it.readText() }
        } catch (e: Exception) { NhatKy.loi("Tài khoản: $duong lỗi ${e.javaClass.simpleName}"); null } finally { c.disconnect() }
    }
}
