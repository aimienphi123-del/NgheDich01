package com.dichsongngu.dich_song_ngu

import may.LiveMay
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URI

/** TRÌNH PHÁT BẢN MÁY TÍNH, phía lõi: chọn luồng, đưa luồng qua máy chủ nội bộ (tự đổi link khi 403), đường dự phòng, hạ tiếng gốc.
 *  Phần vẽ hình và phát tiếng nằm ở giao diện (mpv); giao diện báo vị trí về đây 5 lần/giây để lồng tiếng khớp giờ.
 *  PM1 mở hai video liên tiếp rất nhanh → lượt cũ về muộn thì bỏ    PM2 bị bắt xác minh → thử đường dự phòng trước khi báo lỗi
 *  PM3 mạng đứt giữa chừng → nối lại đúng chỗ đang tải; MG3: chờ tới 30 phút (trước chỉ khoảng 30 giây rồi bỏ cuộc hẳn), phần đã tải vẫn phát    PM4 vị trí giữa hai lần báo → tự tính theo đồng hồ */
object TrinhPhatGoc {
    class May {
        @Volatile var ms = 0L; @Volatile var luc = 0L; @Volatile var isPlaying = false; @Volatile var toc = 1f; @Volatile var tong = 0L
        val currentPosition: Long get() = if (isPlaying) ms + ((SystemClock.elapsedRealtime() - luc) * toc).toLong() else ms
        class Toc(val speed: Float); val playbackParameters get() = Toc(toc)
    }
    @Volatile var player: May? = null; private set
    @Volatile var id = ""; private set
    @Volatile var loi = ""; private set
    @Volatile var phatCuoi: NguonYoutube.Phat? = null; private set
    @Volatile private var luotMo = 0
    @Volatile private var dangThuDuPhong = false
    @Volatile private var duPhongDang = ""; private val duPhongHong = java.util.Collections.synchronizedSet(HashSet<String>())
    @Volatile var liveGio = -1L; @Volatile var liveTre = -1L; @Volatile var liveHet = false; @Volatile var dem = false
    private val chinh = Handler(Looper.getMainLooper())

    /** Giao diện báo trạng thái phát. */
    fun nhip(ms: Long, chay: Boolean, toc: Float, tong: Long, tua: Boolean, dem: Boolean) {
        val p = player ?: return
        this.dem = dem
        p.toc = toc; p.ms = ms; p.luc = SystemClock.elapsedRealtime(); p.isPlaying = chay; p.tong = tong
        if (tua) LongTieng.baoTua()
    }

    /** Buổi trực tiếp giả để chạy thử thật trên Windows (máy dựng bị YouTube chặn): chỉ khi có biến NGHEDICH_HLS, chỉ với đúng mã thử này. */
    private fun liveThu(v: String) = if (v != "livethu0001") null else System.getenv("NGHEDICH_HLS")?.let { NguonYoutube.Phat(v, "Buổi trực tiếp thử", "Kênh thử", 0, "", null, null, null, hls = it) }
    @Volatile internal var layLuong: (String) -> NguonYoutube.Phat = { liveThu(it) ?: NguonYoutube.layLuong(it) }
    @Volatile internal var layLinkMoi: (String) -> List<String> = { NguonYoutube.dsLinkMoi(it) }
    @Volatile internal var choMoToiDa = 60_000L
    @Volatile private var luotPhat = -1                                       // lượt có luồng đang phát (đổi độ nét: luồng cũ còn phát tới khi luồng mới về)
    @Volatile private var choMo = false
    private val dangCho = java.util.concurrent.atomic.AtomicInteger(0)
    val choMang: Boolean get() = choMo || dangCho.get() > 0
    private fun baoCho() = may.May.bao("pcChoMang", choMang)

    /** Luồng trên mạng, tải từng khúc 4 MB (máy chủ video hay bóp chậm khi xin cả tệp), 403 thì đổi link rồi tải tiếp đúng chỗ. */
    internal class Luong(private val url: String, private val bo: BoDoiLink?, override val mime: String, private val cua: Int = luotPhat, private val phu: (() -> Boolean)? = null) : NguonPhat {   // phu: luồng xem trước (rê chuột), không được đụng tới trạng thái của video chính
        private fun song() = phu?.invoke() ?: (cua == luotPhat)
        override val kichThuoc: Long = Regex("[?&]clen=(\\d+)").find(url)?.groupValues?.get(1)?.toLongOrNull() ?: hoiCo()
        @Volatile private var luotDoc = 0                                      // trình phát mở lại chỗ khác → lượt cũ thôi chờ
        private fun noi(tu: Long, den: Long, luot: Int = -1): HttpURLConnection {
            var u = bo?.thay(url) ?: url; var lan = 0; var tuLuc = 0L; var ban = 0L
            try { while (true) {
                val c = URI(u).toURL().openConnection() as HttpURLConnection
                c.connectTimeout = 10_000; c.readTimeout = 20_000; c.setRequestProperty("User-Agent", NguonYoutube.UA)
                if (den >= 0) c.setRequestProperty("Range", "bytes=$tu-$den") else if (tu > 0) c.setRequestProperty("Range", "bytes=$tu-")
                try {
                    val ma = c.responseCode
                    if (ma in 200..299) { if (tuLuc > 0) NhatKy.tt("Có mạng lại → tải tiếp ($mime) sau ${(SystemClock.elapsedRealtime() - tuLuc) / 1000} giây"); return c }
                    c.disconnect()
                    if (ma >= 500 || ma == 408) {                                                 // TM4: máy chủ bận → chờ tối đa 1 phút
                        val gio = SystemClock.elapsedRealtime(); if (ban == 0L) { ban = gio; NhatKy.tt("Máy chủ video bận (HTTP $ma) → thử lại") }
                        if (gio - ban > 60_000 || (luot >= 0 && (luot != luotDoc || !song())) || phu != null) throw java.io.IOException("HTTP $ma")
                        Thread.sleep(1500); continue
                    }
                    if (ma == 403) { u = bo?.layMoi(u) ?: u.takeIf { bo?.choHieuLuc(it) == true } ?: throw (bo?.loiMang ?: java.io.IOException("HTTP 403")); if (++lan > 8) throw java.io.IOException("HTTP 403"); continue }
                    throw java.io.IOException("HTTP $ma")
                } catch (e: java.io.IOException) { if (e.message?.startsWith("HTTP") == true || phu != null) throw e; c.disconnect()
                    if (luot < 0) { if (++lan > 20) throw e }                                                                               // lúc mới mở: báo sớm như cũ
                    else {                                                                                                                  // MG3: đang phát dở
                        val gio = SystemClock.elapsedRealtime()
                        if (tuLuc == 0L) { tuLuc = gio; dangCho.incrementAndGet(); baoCho(); NhatKy.tt("Mất mạng khi tải ($mime) → phát phần đã tải, chờ có mạng tải tiếp (${e.javaClass.simpleName})") }
                        if (luot != luotDoc || !song() || gio - tuLuc > CHO_TOI_DA) throw e
                    }
                    Thread.sleep(1500)
                }
            } } finally { if (tuLuc != 0L) { dangCho.decrementAndGet(); baoCho() } }
        }
        private fun hoiCo(): Long = try { val c = noi(0, 0); c.getHeaderField("Content-Range")?.substringAfter('/')?.toLongOrNull().also { c.disconnect() } ?: -1 } catch (_: Throwable) { -1 }
        override fun mo(tu: Long): InputStream = object : InputStream() {
            private val luot = ++luotDoc
            private var vt = tu; private var v: InputStream? = null; private var c: HttpURLConnection? = null; private var den = -1L
            override fun read(): Int { val b = ByteArray(1); return if (read(b, 0, 1) <= 0) -1 else b[0].toInt() and 255 }
            override fun read(b: ByteArray, o: Int, n: Int): Int {
                var hong = 0; var hongTu = 0L
                while (true) {
                    if (kichThuoc in 1..vt) return -1
                    try {
                        if (v == null) { den = if (kichThuoc > 0) minOf(kichThuoc, vt + KHUC) - 1 else -1; c = noi(vt, den, luot); v = c!!.inputStream }
                        val r = v!!.read(b, o, n)
                        if (r > 0) { vt += r; hong = 0; return r }
                        dongLai(); if (kichThuoc <= 0) return -1
                    } catch (e: java.io.IOException) { dongLai(); if (e.message?.startsWith("HTTP") == true || luot != luotDoc || !song() || phu != null) { if (e.message == "HTTP 403" && phu == null && song()) baoHong("HTTP 403"); throw e }
                        // TM5: nối được nhưng cứ đứt ngay (sóng yếu) → trước đây 6 lần liền là bỏ cuộc trong vài giây
                        val gio = SystemClock.elapsedRealtime(); if (hongTu == 0L) hongTu = gio
                        if (gio - hongTu > CHO_TOI_DA) throw e
                        if (++hong > 2) Thread.sleep(minOf(500L * hong, 3000L)) }
                }
            }
            private fun dongLai() { try { v?.close() } catch (_: Throwable) {}; v = null; c?.disconnect(); c = null }
            override fun close() = dongLai()
        }
        companion object { const val KHUC = 4L * 1024 * 1024; const val CHO_TOI_DA = 30 * 60_000L }
    }
    // ---------- XT: rê chuột vào video là chạy ----------
    @Volatile private var luotXt = 0; @Volatile private var xtHong = 0; @Volatile private var xtNghi = 0L
    @Volatile internal var layInfoXt: (String) -> org.schabi.newpipe.extractor.stream.StreamInfo? = { if (NguonYoutube.chuanBi(it)) NguonYoutube.layInfo(it) else null }
    /** 1.9.25: ≤ 360p từ đường nhanh; luồng vẫn để dành cho lần bấm mở. */
    @Volatile internal var layNhanhXt: (String) -> String? = { v -> if (DuongNhanh.laySan(v)) DuongNhanh.xemSan(v)?.hinh?.filter { it.net <= 360 && it.mp4 }?.sortedWith(compareByDescending<DuongNhanh.DangTep> { it.net }.thenByDescending { it.codec.startsWith("avc") })?.firstOrNull()?.url else null }
    @Volatile internal var layDuPhongXt: (String) -> String? = { DuPhongMweb.lay(may.May.ctx, it).gop?.url }
    /** Hình nhẹ (≤ 360p, không tiếng). Thông tin lấy được giữ lại nên bấm mở video đó là phát ngay. 4 lần hỏng liền → nghỉ 5 phút để không làm YouTube chặn lây video chính. */
    fun xemTruoc(id: String): Map<String, Any?> {
        val luot = ++luotXt
        if (System.currentTimeMillis() < xtNghi || choMang) return mapOf("ok" to false)
        var mang = false                                                                                       // XT9: rớt mạng không tính là bị chặn
        val link = try {
            layNhanhXt(id) ?: layInfoXt(id)?.let { i -> i.videoOnlyStreams.filter { it.deliveryMethod == org.schabi.newpipe.extractor.stream.DeliveryMethod.PROGRESSIVE_HTTP && it.height in 1..360 }
                .sortedWith(compareByDescending<org.schabi.newpipe.extractor.stream.VideoStream> { it.height }.thenByDescending { (it.codec ?: "").startsWith("avc") }).firstOrNull()?.content }
                ?: if (luot == luotXt) layDuPhongXt(id) else null                    // TE1: video trẻ em chỉ có ở đường dự phòng
        } catch (e: Throwable) { mang = MangMay.laLoi(e); null }
        if (luot != luotXt) return mapOf("ok" to false, "bo" to true)
        if (link == null) { if (!mang && MangMay.coMang() && ++xtHong >= 4) { xtHong = 0; xtNghi = System.currentTimeMillis() + 5 * 60_000 }; return mapOf("ok" to false) }
        xtHong = 0
        val bo = BoDoiLink({ layLinkMoi(id) }, lucDoiMang = { MangMay.lucDoi() })
        MayChu.boTheoDau("xt"); val n by lazy { Luong(link, bo, "video/mp4", phu = { luot == luotXt }) }
        return mapOf("ok" to true, "mo" to MayChu.dangKy("xt$luot/v") { n })
    }
    fun thoiXemTruoc() { luotXt++ }

    private fun baoHong(l: String) { may.May.bao("pcLoi", l) }

    private fun kq(ph: NguonYoutube.Phat, luot: Int): Map<String, Any?> {
        luotPhat = luot; MangMay.lucDoi()
        val m = HashMap<String, Any?>(mapOf("ok" to true, "ten" to ph.ten, "kenh" to ph.kenh, "giay" to ph.giay, "doNet" to ph.doNet, "cao" to ph.cao, "live" to (ph.hls != null), "hls" to (ph.hls ?: "")))
        if (ph.hls != null) { m["mo"] = LiveMay.mo(ph.hls!!, com.dichsongngu.dich_song_ngu.HlsLive.DO_TRE_MS); return m }
        val bo = if (duPhongDang == ph.id) null else BoDoiLink({ layLinkMoi(ph.id) }, lucDoiMang = { MangMay.lucDoi() })
        fun link(l: NguonYoutube.Luong, t: String): String { val n by lazy { Luong(l.url, bo, if (t == "a") "audio/mp4" else "video/mp4", luot) }; return MayChu.dangKy("p$luot/$t") { n } }
        MayChu.boTheoDau("p${luot - 2}/")
        if (ph.hinh != null && ph.tieng != null) { m["mo"] = link(ph.hinh, "v"); m["tieng"] = link(ph.tieng, "a") } else m["mo"] = link(ph.gop!!, "g")
        return m
    }

    fun mo(ctx: Context, vid: String, giu: Boolean = false, xong: (Map<String, Any?>) -> Unit) {
        val cu = phatCuoi; val luot = ++luotMo; choMo = false
        if (!giu) { luotPhat = -1; baoCho() }
        id = vid; loi = ""; duPhongDang = ""; phatCuoi = null; player = May(); liveGio = -1; liveTre = -1; liveHet = false; LiveMay.dong()
        if (LongTieng.bat) LongTieng.dung("đổi video")
        Thread {
            val t0 = System.currentTimeMillis()
            try {
                if (KhoTep.laTep(vid)) {
                    val t = KhoTep.lay(ctx, vid) ?: return@Thread xong(mapOf("ok" to false, "loi" to "khongThayFile"))
                    if (t.uri.startsWith("file:") && !android.net.Uri.parse(t.uri).tep().isFile) return@Thread xong(mapOf("ok" to false, "loi" to "khongMoDuoc"))
                    NhatKy.tt("Phát file ${t.nhan}")
                    xong(mapOf("ok" to true, "ten" to t.ten, "kenh" to t.nhan, "giay" to 0L, "doNet" to emptyList<Int>(), "cao" to 0, "live" to false, "hls" to "", "mo" to KhoTep.linkPhat(ctx, t))); return@Thread
                }
                NhatKy.tt("Trình phát không quảng cáo: lấy luồng $vid")
                val ph = lay(vid, luot, giu)
                if (luot != luotMo) { NhatKy.tt("Bỏ luồng $vid (đã mở video khác)"); xong(mapOf("ok" to false, "bo" to true)); return@Thread }
                phatCuoi = ph; NhatKy.tt("Phát $vid sau ${System.currentTimeMillis() - t0}ms: ${ph.moTa()}")
                xong(kq(ph, luot))
            } catch (e: Throwable) {
                if (luot != luotMo) { xong(mapOf("ok" to false, "bo" to true)); return@Thread }
                NhatKy.loi("Lấy luồng $vid", e)
                if (giu) { phatCuoi = cu; NhatKy.tt("Chưa đổi được độ nét → phát tiếp luồng đang có"); xong(mapOf("ok" to false, "giuCu" to true)); return@Thread }
                loi = e.javaClass.simpleName + " " + (e.message ?: "").take(150)
                val r = if (laChan(loi)) duPhong(ctx, vid, luot, "bị chặn khi lấy luồng") else null
                xong(r ?: mapOf("ok" to false, "loi" to loi, "mang" to MangMay.laLoi(e)))
            }
        }.start()
    }
    /** TM7: mạng chớp đúng lúc mở video → chờ rồi lấy lại. Máy không có mạng: chờ tới 30 phút; có mạng mà không lấy được: 1 phút. */
    private fun lay(vid: String, luot: Int, giu: Boolean): NguonYoutube.Phat {
        val t0 = System.currentTimeMillis(); var lan = 0
        try {
            while (true) {
                try { return layLuong(vid).also { if (lan > 0) NhatKy.tt("Có mạng → lấy được luồng $vid sau ${(System.currentTimeMillis() - t0) / 1000} giây") } }
                catch (e: Throwable) {
                    if (giu || !MangMay.laLoi(e) || luot != luotMo || System.currentTimeMillis() - t0 > (if (MangMay.coMang()) choMoToiDa else Luong.CHO_TOI_DA)) throw e
                    if (lan++ == 0) { NhatKy.tt("Chưa lấy được luồng $vid vì mất mạng → chờ (${e.javaClass.simpleName}; máy ${if (MangMay.coMang()) "có" else "không có"} mạng)"); choMo = true; baoCho() }
                    Thread.sleep((lan * 1000L).coerceAtMost(3000L))
                }
            }
        } finally { if (luot == luotMo && choMo) { choMo = false; baoCho() } }
    }
    private fun laChan(l: String): Boolean = MwebPhan.nenThu(l)

    /** Gọi ở luồng nền. null = không được. */
    fun duPhong(ctx: Context, vid: String, luot: Int = luotMo, lyDo: String): Map<String, Any?>? {
        if (duPhongDang == vid || vid in duPhongHong || KhoTep.laTep(vid)) return null
        duPhongDang = vid; dangThuDuPhong = true
        NhatKy.tt("Đường dự phòng: $lyDo → thử cho $vid")
        return try { val ph = DuPhongMweb.lay(ctx, vid); if (luot != luotMo) null else { loi = ""; phatCuoi = ph; kq(ph, luot) } }
        catch (e: Throwable) { if (MangMay.laLoi(e)) duPhongDang = "" else duPhongHong.add(vid); NhatKy.loi("Đường dự phòng $vid không được", e); null } finally { dangThuDuPhong = false }
    }
    fun trangThai(): Map<String, Any?> { val p = player; return mapOf("id" to id, "ms" to (p?.currentPosition ?: 0L), "chay" to (p?.isPlaying == true), "dem" to dem, "loi" to loi, "duPhong" to dangThuDuPhong,
        "tre" to liveTre, "gio" to liveGio, "hetLive" to liveHet) }
    fun heSoGoc(f: Float) = may.May.bao("gocVideo", f.coerceIn(0f, 1f).toDouble())
    fun baoLoi(l: String) { loi = l; NhatKy.loi("Trình phát không quảng cáo: $l") }
    fun dong() { luotMo++; luotPhat = -1; choMo = false; baoCho(); LongTieng.dung("đóng video"); LiveMay.dong(); player = null; id = ""; loi = "" }
}

fun choPhepDieuKhien(tinCay: Boolean, goi: String, minh: String): Boolean =
    tinCay || goi == minh || goi == "com.android.systemui" || goi == "com.android.bluetooth"
