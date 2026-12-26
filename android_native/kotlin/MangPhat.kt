@file:OptIn(androidx.media3.common.util.UnstableApi::class)

package com.dichsongngu.dich_song_ngu

import androidx.media3.exoplayer.trackselection.AdaptiveTrackSelection
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.PowerManager
import androidx.media3.common.C
import androidx.media3.common.ParserException
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy
import java.io.FileNotFoundException
import java.io.IOException

const val CHO_MANG_TOI_DA = 30 * 60_000L
const val TAI_TRUOC_IT_NHAT = 60_000
const val TAI_TRUOC_NHIEU_NHAT = 75_000

const val CO_LA_PHAT = 800
const val SAU_KHUNG = 2_000

/** 1.9.25 DN7: "Tự động" lên nét nhanh — có sẵn 3 giây là được lên mức cao hơn, và thay luôn phần mờ đã tải sẵn (chừa 4 giây) thay vì phải xem hết phần mờ.
 *  Hình trước, nét sau: lúc mới mở hoặc vừa tua (chưa có gì trong tay) chỉ lấy mức mà mạng dư sức gấp 3, để lên hình ngay. */
private class LenNet : AdaptiveTrackSelection.Factory(LEN, XUONG, CHUA, RONG_THAY, CAO_THAY, PHAN_MANG) {
    override fun createAdaptiveTrackSelection(nhom: androidx.media3.common.TrackGroup, ds: IntArray, loai: Int, doMang: androidx.media3.exoplayer.upstream.BandwidthMeter,
                                              moc: com.google.common.collect.ImmutableList<AdaptiveTrackSelection.AdaptationCheckpoint>): AdaptiveTrackSelection =
        object : AdaptiveTrackSelection(nhom, ds, loai, doMang, LEN.toLong(), XUONG.toLong(), CHUA.toLong(), RONG_THAY, CAO_THAY, PHAN_MANG, DEFAULT_BUFFERED_FRACTION_TO_LIVE_EDGE_FOR_QUALITY_INCREASE, moc, androidx.media3.common.util.Clock.DEFAULT) {
            private var tayKhong = false
            override fun updateSelectedTrack(viTri: Long, coSan: Long, con: Long, hang: List<androidx.media3.exoplayer.source.chunk.MediaChunk>, sau: Array<out androidx.media3.exoplayer.source.chunk.MediaChunkIterator>) {
                tayKhong = coSan < 1_000_000; try { super.updateSelectedTrack(viTri, coSan, con, hang, sau) } finally { tayKhong = false } }
            override fun canSelectFormat(f: androidx.media3.common.Format, bit: Int, mang: Long) = if (tayKhong) bit * 3L <= mang else super.canSelectFormat(f, bit, mang)
        }
    companion object { const val LEN = 3_000; const val XUONG = 25_000; const val CHUA = 4_000; const val RONG_THAY = 1919; const val CAO_THAY = 1079; const val PHAN_MANG = 0.75f }
}
fun chonMuc(ctx: android.content.Context) = androidx.media3.exoplayer.trackselection.DefaultTrackSelector(ctx, LenNet())
/** Đo tốc độ mạng. Chưa đo được gì (mới mở app) mà đang dùng mạng di động thì đoán vừa phải, khỏi khựng ở video đầu tiên. */
fun doMang(ctx: android.content.Context) = androidx.media3.exoplayer.upstream.DefaultBandwidthMeter.Builder(ctx)
    .setInitialBitrateEstimate(androidx.media3.common.C.NETWORK_TYPE_4G, 3_000_000L).setInitialBitrateEstimate(androidx.media3.common.C.NETWORK_TYPE_3G, 1_000_000L).build()

fun taiTruoc(): androidx.media3.exoplayer.LoadControl = androidx.media3.exoplayer.DefaultLoadControl.Builder()
    .setBufferDurationsMs(TAI_TRUOC_IT_NHAT, TAI_TRUOC_NHIEU_NHAT, CO_LA_PHAT, SAU_KHUNG)   // 1.9.25: có 0,8 giây là lên hình
    .setBackBuffer(30_000, true)
    .build()

private fun chuoiLoi(e: Throwable?) = generateSequence(e) { it.cause }.take(6)
private val LOI_TEP = listOf("FileDataSource", "ContentDataSource", "AssetDataSource")

/** Lỗi mạng nằm ở lớp ngoài hay bọc bên trong đều tính. */
fun laLoiMangSau(e: Throwable?): Boolean = chuoiLoi(e).any { laLoiMang(it) }

fun mayChuBan(e: Throwable?): Boolean = e is HttpDataSource.InvalidResponseCodeException && (e.responseCode >= 500 || e.responseCode == 408)

fun laLoiMang(e: Throwable?): Boolean = e is IOException && chuoiLoi(e).none { it is FileNotFoundException || LOI_TEP.any { t -> it.javaClass.simpleName.startsWith(t) } } &&
    e !is HttpDataSource.InvalidResponseCodeException && e !is HttpDataSource.InvalidContentTypeException &&
    e !is HttpDataSource.CleartextNotPermittedException && e !is ParserException && e !is FileNotFoundException &&
    !e.javaClass.simpleName.contains("UnexpectedLoader") && !e.javaClass.simpleName.contains("BehindLiveWindow")

/** Nhịp thử lại: 1, 2, 3 rồi mỗi 3 giây. */
fun nhipThuMang(lan: Int): Long = (lan * 1000L).coerceIn(1000L, 3000L)

class ChinhSachMang(private val khiRot: (IOException) -> Unit, private val daCho: () -> Long) : DefaultLoadErrorHandlingPolicy() {
    override fun getMinimumLoadableRetryCount(dataType: Int): Int = Int.MAX_VALUE
    override fun getRetryDelayMsFor(t: LoadErrorHandlingPolicy.LoadErrorInfo): Long {
        if (laLoiMang(t.exception) || mayChuBan(t.exception)) {
            khiRot(t.exception)
            return if (daCho() > (if (mayChuBan(t.exception)) 60_000L else CHO_MANG_TOI_DA)) C.TIME_UNSET else nhipThuMang(t.errorCount)
        }
        return if (t.errorCount > 3) C.TIME_UNSET else super.getRetryDelayMsFor(t)   // MG2d: đúng số lần mặc định của trình phát
    }
}

/** Giữ máy thức trong lúc chờ mạng + nghe điện thoại báo có mạng. */
class CanhMang(ctx: Context, private val coMang: () -> Unit) {
    private val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val khoa = (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "NgheDich01:choMang").apply { setReferenceCounted(false) }
    @Volatile private var biChan = false
    /** TN7: lần gần nhất điện thoại đổi sang mạng khác (giờ máy) → link cũ gắn với địa chỉ cũ, hỏng theo. */
    @Volatile var lucDoiMang = 0L; private set

    init {
        try {
            cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
                private var kiem: Network? = null
                override fun onAvailable(n: Network) { kiem = null; lucDoiMang = System.currentTimeMillis(); coMang() }
                override fun onCapabilitiesChanged(n: Network, c: NetworkCapabilities) {
                    if (c.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) && kiem != n) { kiem = n; coMang() }
                }
                override fun onBlockedStatusChanged(n: Network, chan: Boolean) {
                    if (chan != biChan) NhatKy.tt(if (chan) "Điện thoại đang chặn mạng của app khi chạy nền" else "Điện thoại bỏ chặn mạng của app")
                    biChan = chan
                    if (!chan) coMang()
                }
            })
        } catch (e: Throwable) { NhatKy.loi("Nghe trạng thái mạng", e) }
    }

    fun moTa(): String = try {
        val c = cm.getNetworkCapabilities(cm.activeNetwork)
        when {
            biChan -> "app đang bị chặn mạng"
            c == null -> "không có mạng"
            !c.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) -> "có sóng nhưng chưa ra Internet"
            else -> "có mạng"
        } + if (c?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true) ", di động" else if (c != null) ", Wi-Fi" else ""
    } catch (_: Throwable) { "không rõ" }

    fun coMangThat(): Boolean = try { !biChan && cm.getNetworkCapabilities(cm.activeNetwork)?.let { it.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) && it.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) } == true } catch (_: Throwable) { true }

    fun giu() { try { khoa.acquire(CHO_MANG_TOI_DA + 60_000) } catch (e: Throwable) { NhatKy.loi("Giữ máy thức chờ mạng", e) } }
    fun nha() { try { if (khoa.isHeld) khoa.release() } catch (_: Throwable) {} }
}
