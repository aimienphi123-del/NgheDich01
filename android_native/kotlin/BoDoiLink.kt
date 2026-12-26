package com.dichsongngu.dich_song_ngu

import java.util.concurrent.ConcurrentHashMap

/** Phần tính toán (không đụng Android, kiểm được trên máy tính). [layDs]: lấy mới danh sách link luồng của video. */
class BoDoiLink(private val layDs: () -> List<String>, private val bayGio: () -> Long = System::currentTimeMillis,
                private val lucDoiMang: () -> Long = { 0L }, private val ngu: (Long) -> Unit = Thread::sleep) {
    private val doi = ConcurrentHashMap<String, String>()
    @Volatile private var dsMoi: List<String>? = null
    @Volatile private var luc = 0L
    var soLanLay = 0; private set
    /** MG2e: lần xin link vừa rồi hỏng vì mạng (không tính vào 20 lần, lần sau xin lại ngay). */
    var loiMang: java.io.IOException? = null; private set

    /** DL2: link đã từng đổi → trả link mới nhất. */
    fun thay(url: String): String = doi[url] ?: url

    private fun thamSo(u: String, ten: String) = Regex("[?&]$ten=([^&]+)").find(u)?.groupValues?.get(1)

    private val lanCho = ConcurrentHashMap<String, Int>()
    fun choHieuLuc(u: String): Boolean {
        if (dsMoi?.contains(u) != true || bayGio() - luc > 15_000) return false
        val n = lanCho.merge(u, 1, Int::plus) ?: 1
        if (n > 2) return false
        ngu(700L * n); return true
    }

    /** DL1/DL3/DL4/DL5: link [cu] vừa bị 403 → link mới, hoặc null nếu không đổi được. */
    @Synchronized fun layMoi(cu: String): String? {
        loiMang = null
        val itag = thamSo(cu, "itag") ?: return null
        val t = bayGio()
        if (dsMoi == null || t - luc > 20_000 || lucDoiMang() > luc || dsMoi?.contains(cu) == true) {   // TN7: vừa đổi mạng → link xin trước đó hỏng theo, xin lại ngay                                   // DL3
            if (soLanLay >= 20) return null
            soLanLay++
            dsMoi = try { layDs() } catch (e: Throwable) { NhatKy.tt("403 khi phát: lấy link mới lỗi ${e.javaClass.simpleName}"); if (e is java.io.IOException) { loiMang = e; soLanLay--; dsMoi = null; return null }; null }
            luc = t
        }
        val ds = dsMoi?.filter { thamSo(it, "itag") == itag } ?: return null
        val xt = thamSo(cu, "xtags")
        val moi = (ds.firstOrNull { thamSo(it, "xtags") == xt } ?: ds.firstOrNull()) ?: return null
        if (moi == cu) return null
        for (k in doi.keys) if (doi[k] == cu) doi[k] = moi
        doi[cu] = moi
        NhatKy.tt("403 khi phát: đổi link itag $itag (lần $soLanLay), phát tiếp không dừng")
        return moi
    }
}
