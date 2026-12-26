package may

import com.dichsongngu.dich_song_ngu.HlsLive
import com.dichsongngu.dich_song_ngu.MayChu
import com.dichsongngu.dich_song_ngu.NguonChu
import com.dichsongngu.dich_song_ngu.NhatKy
import java.net.HttpURLConnection
import java.net.URI
import kotlin.math.ceil

object LiveMay {
    class Phien(val nguon: String, val ds: ArrayList<HlsLive.Doan>, @Volatile var het: Boolean, val nguonTieng: String? = null, val dsTieng: ArrayList<HlsLive.Doan> = ArrayList(), var hetTieng: Boolean = false) { var luc = System.currentTimeMillis(); var lucTieng = luc }
    /** [tieng] null = hình đã kèm tiếng. */
    data class Nguon(val hinh: String, val tieng: String?)
    @Volatile var phien: Phien? = null; private set
    private var so = 0
    var taiChu: (String) -> String = ::tai

    private fun tai(u: String): String {
        val c = URI(u).toURL().openConnection() as HttpURLConnection; c.connectTimeout = 8000; c.readTimeout = 8000
        try { if (c.responseCode != 200) throw java.io.IOException("HTTP ${c.responseCode}"); return c.inputStream.bufferedReader().readText() } finally { c.disconnect() }
    }

    /** Bản hình rõ nhất có tiếng, không quá 1080p. LM5: tiếng nằm chung hoặc ở danh sách riêng đều được. */
    fun chon(master: String, url: String): Nguon {
        if ("#EXT-X-STREAM-INF" !in master) return Nguon(url, null)
        val d = master.lines().map { it.trim() }; var tot = -1L; var kq: Nguon? = null
        fun chu(dong: String, ten: String) = Regex("[:,]$ten=\"([^\"]*)\"").find(dong)?.groupValues?.get(1)
        val nhom = d.filter { it.startsWith("#EXT-X-MEDIA:") && "TYPE=AUDIO" in it }.groupBy { chu(it, "GROUP-ID") }
        for (i in d.indices) {
            if (!d[i].startsWith("#EXT-X-STREAM-INF")) continue
            val g = chu(d[i], "AUDIO")?.let { nhom[it] }
            val tieng = g?.let { ds -> (ds.firstOrNull { "DEFAULT=YES" in it } ?: ds.first()).let { chu(it, "URI") } }
            if (tieng == null && "mp4a" !in (chu(d[i], "CODECS") ?: "avc1,mp4a")) continue
            val cao = Regex("RESOLUTION=\\d+x(\\d+)").find(d[i])?.groupValues?.get(1)?.toLong() ?: 0
            if (cao > 1080) continue
            val bw = Regex("[,:]BANDWIDTH=(\\d+)").find(d[i])?.groupValues?.get(1)?.toLong() ?: 0
            val u = d.drop(i + 1).firstOrNull { it.isNotEmpty() && !it.startsWith("#") } ?: continue
            if (cao * 100_000_000 + bw > tot) { tot = cao * 100_000_000 + bw; kq = Nguon(URI(url).resolve(u).toString(), tieng?.let { URI(url).resolve(it).toString() }) }
        }
        return kq ?: throw java.io.IOException("trực tiếp không có mức nét nào dùng được")
    }
    fun chonHinh(master: String, url: String) = chon(master, url).hinh

    /** Danh sách tiếng bắt đầu cùng lúc với đoạn hình đầu tiên: theo giờ thật, thiếu giờ thì theo số thứ tự, thiếu nữa thì theo độ dài. */
    private fun khop(tieng: List<HlsLive.Doan>, hinh: List<HlsLive.Doan>): List<HlsLive.Doan> {
        val g = hinh[0].gioMs
        if (g != null && tieng.any { it.gioMs != null }) return tieng.dropWhile { (it.gioMs ?: 0L) + (it.giay * 1000).toLong() <= g + 50 }
        if (tieng.any { it.seq == hinh[0].seq }) return tieng.dropWhile { it.seq < hinh[0].seq }
        return tieng.drop(HlsLive.viTriBatDau(tieng, hinh.sumOf { it.giay }))
    }
    private fun doc(u: String): Pair<String, List<HlsLive.Doan>> { val c = taiChu(u); val ds = HlsLive.docDanhSach(c, u); if (ds.isEmpty() || ds.sumOf { it.giay } <= 0.0) throw java.io.IOException("danh sách trực tiếp trống"); return c to ds }

    /** Mở (hoặc mở lại) ở chỗ chậm [tre] mili giây so với trực tiếp → địa chỉ cho mpv. Gọi ở luồng nền. */
    @Synchronized fun mo(hls: String, tre: Long): String {
        val cu = phien?.takeIf { hls.isEmpty() }
        val ng = if (cu != null) Nguon(cu.nguon, cu.nguonTieng) else chon(taiChu(hls), hls)
        val (c, ds) = doc(ng.hinh); val hinh = ds.drop(HlsLive.viTriBatDau(ds, tre / 1000.0))
        val ct = ng.tieng?.let { doc(it) }; val tieng = ct?.let { khop(it.second, hinh).ifEmpty { throw java.io.IOException("danh sách tiếng trống") } }
        val p = Phien(ng.hinh, ArrayList(hinh), HlsLive.ketThuc(c), ng.tieng, ArrayList(tieng ?: emptyList()), ct != null && HlsLive.ketThuc(ct.first)); phien = p
        NhatKy.tt("Live: mở chậm ${tre / 1000}s, ${p.ds.size}/${ds.size} đoạn, có giờ: ${p.ds[0].gioMs != null}, tiếng ${if (tieng == null) "chung với hình" else "riêng ${tieng.size} đoạn"}")
        MayChu.boTheoDau("live/"); val s = ++so
        fun dk(ten: String, chu: () -> String) = MayChu.dangKy("live/$s$ten.m3u8") { NguonChu(chu(), "application/vnd.apple.mpegurl") }
        val h = dk(if (tieng == null) "" else "h") { ve(p) }
        if (tieng == null) return h
        val t = dk("t") { veTieng(p) }
        return dk("") { "#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"t\",NAME=\"t\",DEFAULT=YES,AUTOSELECT=YES,URI=\"$t\"\n#EXT-X-STREAM-INF:BANDWIDTH=5000000,AUDIO=\"t\"\n$h\n" }
    }

    /** Tải thêm đoạn mới → true = buổi trực tiếp đã kết thúc. */
    private fun themMoi(u: String, ds: ArrayList<HlsLive.Doan>): Boolean = try { val c = taiChu(u); ds.addAll(HlsLive.doanMoi(HlsLive.docDanhSach(c, u), ds.last().seq)); HlsLive.ketThuc(c) } catch (e: Exception) { NhatKy.tt("Live: tải danh sách lỡ một nhịp (${e.message?.take(60)})"); false }
    @Synchronized fun ve(p: Phien): String {
        if (!p.het && System.currentTimeMillis() - p.luc > 1500) { p.luc = System.currentTimeMillis(); p.het = themMoi(p.nguon, p.ds) }
        return viet(p.ds, p.het)
    }
    @Synchronized fun veTieng(p: Phien): String {
        if (!p.hetTieng && System.currentTimeMillis() - p.lucTieng > 1500) { p.lucTieng = System.currentTimeMillis(); p.hetTieng = themMoi(p.nguonTieng ?: return viet(p.dsTieng, false), p.dsTieng) }
        return viet(p.dsTieng, p.hetTieng)
    }
    private const val TOI_DA = 900
    private fun viet(tatCa: List<HlsLive.Doan>, het: Boolean): String {
        val ds = if (tatCa.size > TOI_DA) tatCa.subList(tatCa.size - TOI_DA, tatCa.size) else tatCa
        val s = StringBuilder("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:${ceil(ds.maxOf { it.giay }).toInt().coerceAtLeast(1)}\n#EXT-X-MEDIA-SEQUENCE:${ds[0].seq}\n")
        ds.forEachIndexed { i, d -> if (i > 0 && d.seq != ds[i - 1].seq + 1) s.append("#EXT-X-DISCONTINUITY\n"); s.append("#EXTINF:${d.giay},\n${d.url}\n") }
        if (het) s.append("#EXT-X-ENDLIST\n")
        return s.toString()
    }

    /** Vị trí phát → giờ thật (-1 = nguồn không ghi giờ). */
    @Synchronized fun gio(ms: Long): Long {
        val p = phien ?: return -1; var tong = 0.0
        for (d in p.ds) { val t = d.giay * 1000; if (ms < tong + t || d === p.ds.last()) return d.gioMs?.let { it + (ms - tong).toLong() } ?: -1; tong += t }
        return -1
    }
    @Synchronized fun xemHet(ms: Long): Boolean { val p = phien ?: return false; return p.het && ms > p.ds.sumOf { it.giay } * 1000 - 1500 }
    fun dong() { phien = null; MayChu.boTheoDau("live/") }
}
