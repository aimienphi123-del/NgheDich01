@file:OptIn(androidx.media3.common.util.UnstableApi::class)

package com.dichsongngu.dich_song_ngu

// TRÌNH PHÁT KHÔNG QUẢNG CÁO (1.6.5): ExoPlayer (media3) phát thẳng luồng YouTube lấy bằng NewPipe Extractor,
// giống app NewPipe. Hình vẽ lên một "texture" của Flutter (không dùng khung nhúng nên không giật, xoay ngang được).
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.dash.manifest.DashManifestParser
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import io.flutter.view.TextureRegistry

object TrinhPhatGoc {
    var player: ExoPlayer? = null; private set
    var phien: MediaSession? = null; private set
    private var be: TextureRegistry.SurfaceProducer? = null
    private val chinh = Handler(Looper.getMainLooper())

    @Volatile private var luotMo = 0
    var id = ""; private set
    var loi = ""; private set
    var nen = false; private set
    private var tuNen = false          // A1: app tự tắt hình vì ra nền (khác với người dùng bật Phát nền)
    private var dvChay = false
    /** A4: MainActivity đặt để giữ màn hình sáng khi đang phát. */
    var doiChay: ((Boolean) -> Unit)? = null
    var doNet: List<Int> = emptyList(); private set
    var caoDangPhat = 0; private set
    var live = false; private set
    private var rong = 0; private var cao = 0

    private val ytDash = YoutubeHttpDataSource.Factory().setRangeParameterEnabled(true).setRnParameterEnabled(true)
    private val ytThang = YoutubeHttpDataSource.Factory().setRangeParameterEnabled(false).setRnParameterEnabled(true)

    private fun tao(ctx: Context): ExoPlayer {
        player?.let { return it }
        val p = ExoPlayer.Builder(ctx.applicationContext)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
            .setHandleAudioBecomingNoisy(true)
            .setSeekBackIncrementMs(10_000).setSeekForwardIncrementMs(10_000)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .setLoadControl(taiTruoc())
            .setBandwidthMeter(doMang(ctx.applicationContext)).setTrackSelector(chonMuc(ctx.applicationContext))
            .setRenderersFactory(object : androidx.media3.exoplayer.DefaultRenderersFactory(ctx.applicationContext) {
                override fun buildAudioSink(c: Context, f: Boolean, pp: Boolean): androidx.media3.exoplayer.audio.AudioSink =
                    androidx.media3.exoplayer.audio.DefaultAudioSink.Builder(c).setEnableFloatOutput(f).setEnableAudioTrackPlaybackParams(pp)
                        .setAudioProcessors(arrayOf(LechTieng)).build()
                // G4 (1.9.1): máy không có bộ giải Dolby / DTS → giải bằng FFmpeg (phần mềm), đứng SAU bộ giải của máy
                override fun buildAudioRenderers(c: Context, che: Int, sel: androidx.media3.exoplayer.mediacodec.MediaCodecSelector, lui: Boolean,
                                                 sink: androidx.media3.exoplayer.audio.AudioSink, h: android.os.Handler,
                                                 nghe: androidx.media3.exoplayer.audio.AudioRendererEventListener, ra: ArrayList<androidx.media3.exoplayer.Renderer>) {
                    super.buildAudioRenderers(c, che, sel, lui, sink, h, nghe, ra)
                    try { ra.add(io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegAudioRenderer(h, nghe, sink)) }
                    catch (e: Throwable) { NhatKy.loi("Nạp FFmpeg", e) }
                }
            }.apply {
                setEnableDecoderFallback(true)
                setMediaCodecSelector { mime, an, ngam ->
                    val ds = androidx.media3.exoplayer.mediacodec.MediaCodecUtil.getDecoderInfos(mime, an, ngam)
                    when (giaiMa) {
                        "cung" -> ds.sortedBy { if (it.hardwareAccelerated) 0 else 1 }
                        "mem" -> ds.filter { it.softwareOnly }.ifEmpty { ds }
                        else -> ds
                    }
                }
            })
            .build()
        NguonYoutube.vp9Cung = try { androidx.media3.exoplayer.mediacodec.MediaCodecUtil.getDecoderInfos("video/x-vnd.on2.vp9", false, false).any { it.hardwareAccelerated && it.adaptive } } catch (_: Throwable) { false }   // DN7: VP9 nhẹ mạng hơn, chỉ dùng khi máy giải bằng phần cứng
        p.skipSilenceEnabled = boIm
        p.addListener(object : Player.Listener {
            override fun onPlayerError(e: PlaybackException) {
                if (e.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW) {
                    NhatKy.tt("Live: rơi khỏi cửa sổ trực tiếp → về vị trí mặc định")
                    player?.let { it.seekToDefaultPosition(); it.prepare() }
                    return
                }
                // MG1 (1.9.9) → MG2: lỗi mạng bình thường đã được ChinhSachMang giữ lại; tới đây là lọt lưới hoặc chờ quá 30 phút
                val loiMang = e.errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED || e.errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT || laLoiMang(e.cause)   // TN4: máy chủ bận quá 1 phút không vào đây
                if (loiMang && id.isNotEmpty()) {
                    rotMang(e.cause)
                    if (daChoMang() > CHO_MANG_TOI_DA) {
                        NhatKy.tt("Mất mạng quá 30 phút → tạm dừng, bấm Phát để tiếp")
                        player?.pause(); hetCho(); return
                    }
                    val luot = luotMo
                    chinh.postDelayed({ if (luot == luotMo) napLai("thử lại") }, 3000)
                    return
                }
                // 1.9.13 DP: 403 mà đổi link không cứu được (mạng bị chặn) → thử đường dự phòng web điện thoại + mã chống bot
                val ma403 = (e.cause as? androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException)?.responseCode == 403
                if (ma403 && !live && id.isNotEmpty() && thuDuPhong(id, player?.currentPosition ?: 0L, "403 khi phát")) return
                DuongNhanh.coHinh()
                loi = "${e.errorCodeName}: ${e.cause?.message ?: e.message ?: ""}".take(200)
                NhatKy.loi("Trình phát không quảng cáo: $loi")
            }
            override fun onPlaybackStateChanged(st: Int) { if (st == Player.STATE_READY || st == Player.STATE_ENDED) DuongNhanh.coHinh() }
            override fun onRenderedFirstFrame() { if (moTu > 0) { NhatKy.tt("Có hình sau ${System.currentTimeMillis() - moTu}ms từ lúc bấm (${rong}×$cao)"); moTu = 0L } }
            override fun onPositionDiscontinuity(cu: Player.PositionInfo, moi: Player.PositionInfo, lyDo: Int) {
                if (lyDo == Player.DISCONTINUITY_REASON_SEEK || lyDo == Player.DISCONTINUITY_REASON_SEEK_ADJUSTMENT) LongTieng.baoTua()
            }
            override fun onIsPlayingChanged(dangChay: Boolean) {
                if (dangChay && choTu > 0) { NhatKy.tt("Có mạng lại → phát tiếp (chờ ${daChoMang() / 1000} giây)"); hetCho() }
                doiChay?.invoke(dangChay)
            }
            override fun onPlayWhenReadyChanged(co: Boolean, lyDo: Int) { if (!co) canh?.nha() else if (choTu > 0) canh?.giu() }   // tự tạm dừng thì không giữ máy thức
            override fun onTracksChanged(tr: androidx.media3.common.Tracks) {
                boGiai = tr.groups.firstOrNull { it.type == C.TRACK_TYPE_VIDEO && it.isSelected }?.let { g -> (0 until g.length).firstOrNull { g.isTrackSelected(it) }?.let { g.getTrackFormat(it).codecs } } ?: ""
            }
            override fun onVideoSizeChanged(v: VideoSize) {
                if (v.width > 0 && v.height > 0) { rong = v.width; cao = v.height; be?.setSize(v.width, v.height); if (dangTuDong) doiMuc(v.width, v.height) }
            }
        })
        val mo = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val nut = listOf(
            CommandButton.Builder(CommandButton.ICON_SKIP_BACK_10).setDisplayName("Lùi 10 giây").setPlayerCommand(Player.COMMAND_SEEK_BACK).setSlots(CommandButton.SLOT_BACK).build(),
            CommandButton.Builder(CommandButton.ICON_SKIP_FORWARD_10).setDisplayName("Tới 10 giây").setPlayerCommand(Player.COMMAND_SEEK_FORWARD).setSlots(CommandButton.SLOT_FORWARD).build(),
        )
        val minh = ctx.packageName
        val b = MediaSession.Builder(ctx.applicationContext, p).setId("dich_song_ngu").setMediaButtonPreferences(nut)
            .setCallback(object : MediaSession.Callback {
                // 1.6.14 Q7: chỉ nhận hệ thống (màn khoá, thông báo, tai nghe Bluetooth) và chính app; app lạ bị từ chối
                override fun onConnect(s: MediaSession, c: MediaSession.ControllerInfo): MediaSession.ConnectionResult =
                    if (choPhepDieuKhien(c.isTrusted, c.packageName, minh)) super.onConnect(s, c)
                    else { NhatKy.tt("Phát nền: từ chối ${c.packageName}"); MediaSession.ConnectionResult.reject() }
            })
        if (mo != null) b.setSessionActivity(PendingIntent.getActivity(ctx, 7, mo, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        phien = b.build()
        p.addAnalyticsListener(object : androidx.media3.exoplayer.analytics.AnalyticsListener {
            override fun onVideoDecoderInitialized(e: androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime, ten: String, a: Long, b: Long) { tenGiai = ten; NhatKy.tt("Giải mã hình: $ten") }
        })
        player = p
        canh = CanhMang(ctx.applicationContext) { synchronized(khoaCho) { khoaCho.notifyAll() }; chinh.post { batHinhCho(); napLai("điện thoại báo có mạng") } }
        return p
    }

    private var dkCu: TextureRegistry? = null
    /** Gắn bề mặt vẽ của Flutter (một lần). Trả về mã texture cho widget Texture. */
    fun beVe(ctx: Context, dk: TextureRegistry): Long {
        val p = tao(ctx)
        // TN13: thoát app bằng Quay lại rồi mở lại → Flutter dựng bộ vẽ mới, bề mặt cũ không còn dùng được (có tiếng, màn đen)
        if (be != null && dkCu !== dk) { NhatKy.tt("Bộ vẽ mới → tạo lại bề mặt hình"); p.clearVideoSurface(); try { be?.release() } catch (_: Throwable) {}; be = null }
        be?.let { return it.id() }
        dkCu = dk
        val s = dk.createSurfaceProducer()
        s.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceAvailable() { player?.setVideoSurface(s.surface) }
            override fun onSurfaceCleanup() { player?.clearVideoSurface() }
        })
        if (rong > 0) s.setSize(rong, cao)
        p.setVideoSurface(s.surface)
        be = s
        return s.id()
    }

    /** Mở video: lấy luồng ở luồng phụ rồi phát. xong(null) = đang phát; xong(lỗi) = không phát được (P1). */
    fun mo(ctx: Context, vid: String, batDauMs: Long, xong: (Map<String, Any?>) -> Unit) {
        val p = tao(ctx)
        val luot = ++luotMo
        chinh.removeCallbacks(tatHan); if (nen || tuNen) NhatKy.tt("Đổi bài: giữ phát nền")   // NỀN2
        // TN6: mở lại đúng video đang phát (đổi độ nét) → cứ phát tiếp tới khi có luồng mới; lấy không được thì giữ luồng cũ
        val cu = phatCuoi
        val giu = vid == id && cu?.id == vid && !live && p.mediaItemCount > 0 && p.playerError == null && p.playbackState in listOf(Player.STATE_READY, Player.STATE_BUFFERING)
        // 1.9.25 DN7: đổi độ nét mà đã có sẵn bản kê các mức → đổi ngay tại chỗ, không hỏi lại YouTube; tiếng không ngắt
        if (giu && cu?.banKeTuDong != null && loi.isEmpty() && mucHopLe(cu) && System.currentTimeMillis() - lucPhat < 5 * 3600_000L) {
            val c = NguonYoutube.caoChon
            if (dangTuDong) apMuc(p, cu) else { val tu = p.currentPosition; p.setMediaSource(nguon(cu), tu); p.prepare() }
            NhatKy.tt("Đổi độ nét tại chỗ: ${if (c == 0) "Tự động" else "${c}p"}"); if (c > 0) caoDangPhat = c
            xong(mapOf("ok" to true, "ten" to cu.ten, "kenh" to cu.kenh, "giay" to cu.giay, "doNet" to cu.doNet, "cao" to caoDangPhat, "live" to false, "hls" to "")); return
        }
        muonPhat = true; choMo = false
        if (!giu) { moTu = System.currentTimeMillis(); DuongNhanh.choHinh() }
        ctxApp = ctx.applicationContext; duPhongDang = ""
        if (!giu) {
            hetCho(); batHinhCho()
            boBai(p); loi = ""; id = vid; rong = 0; cao = 0; live = false
        }
        batDichVu(ctx)
        NhatKy.tt("Trình phát không quảng cáo: lấy luồng $vid")
        fun ketQua(ph: NguonYoutube.Phat) = mapOf("ok" to true, "ten" to ph.ten, "kenh" to ph.kenh, "giay" to ph.giay, "doNet" to ph.doNet, "cao" to ph.cao, "live" to (ph.hls != null), "hls" to (ph.hls ?: ""))
        Thread {
            val t0 = System.currentTimeMillis()
            fun lay() = try { Result.success(layLuong(vid)) } catch (e: Throwable) { Result.failure(e) }
            var kq = lay()
            // MG2 + TN5: rớt mạng đúng lúc mở video → chờ mạng rồi lấy lại. Trước đây app đang mở thì bỏ cuộc ngay và sang trình phát có quảng cáo.
            //  Mất mạng thật hoặc app ở nền: chờ tới 30 phút. Có mạng mà vẫn không lấy được: chờ tối đa 1 phút rồi báo.
            if (!giu && kq.isFailure && laLoiMangSau(kq.exceptionOrNull())) {
                NhatKy.tt("Chưa lấy được luồng $vid vì mất mạng → chờ (${kq.exceptionOrNull()?.javaClass?.simpleName}; điện thoại báo: ${canh?.moTa()})")
                canh?.giu(); var lan = 1
                while (kq.isFailure && laLoiMangSau(kq.exceptionOrNull()) && luot == luotMo) {
                    val han = if (nen || tuNen || appNen || canh?.coMangThat() == false) CHO_MANG_TOI_DA else choMoToiDa
                    if (System.currentTimeMillis() - t0 > han) break
                    choMo = true
                    synchronized(khoaCho) { khoaCho.wait(nhipThuMang(lan++)) }                // điện thoại báo có mạng thì thử ngay
                    if (luot == luotMo) kq = lay()
                }
                if (luot == luotMo) { choMo = false; canh?.nha(); if (kq.isSuccess) NhatKy.tt("Có mạng → lấy được luồng $vid sau $lan lần, ${(System.currentTimeMillis() - t0) / 1000} giây") }
            }
            chinh.post {
                if (luot != luotMo) { NhatKy.tt("Bỏ luồng $vid (đã mở video khác)"); xong(mapOf("ok" to false, "loi" to "daThay")); return@post }   // P3; TN12: luôn trả lời, giao diện mới tắt được đồng hồ chờ
                kq.fold({ ph ->
                    try {
                        val tu = if (giu) p.currentPosition else batDauMs
                        val phat = if (giu) p.playWhenReady else muonPhat                       // bấm dừng lúc đang tải thì mở xong vẫn dừng
                        if (giu) { rong = 0; cao = 0 }
                        coBaiMoi()
                        if (tu > 0) p.setMediaSource(nguon(ph), tu) else p.setMediaSource(nguon(ph)); p.prepare()   // vào thẳng chỗ xem dở, không tải đoạn đầu
                        lucPhat = System.currentTimeMillis()
                        if (canBangBat) canBang(true)
                        apTangAm()
                        if (appNen && !nen && !tuNen && dvChay) { tuNen = true; hinh(true); NhatKy.tt("Luồng về khi app đã ra nền → chỉ phát tiếng") }
                        p.playWhenReady = phat
                        doNet = ph.doNet; caoDangPhat = ph.cao; live = ph.hls != null; phatCuoi = ph
                        NhatKy.tt("Phát $vid sau ${System.currentTimeMillis() - t0}ms: ${ph.moTa()}, ${ph.hinh?.url?.let { u -> "nguồn " + (Regex("[?&]c=([A-Za-z_]+)").find(u)?.groupValues?.get(1) ?: "?") + (if ("pot=" in u) " có" else " không") + " poToken" } ?: ""}")   // 1.9.7 A9: chẩn đoán 403 sau ~1 phút
                        xong(ketQua(ph))
                    } catch (e: Throwable) { loi = e.javaClass.simpleName + " " + (e.message ?: ""); NhatKy.loi("Dựng nguồn phát $vid", e); xong(mapOf("ok" to false, "loi" to loi)) }
                }, { e ->
                    DuongNhanh.coHinh()
                    val l = e.javaClass.simpleName + " " + (e.message ?: "").take(150)
                    NhatKy.loi("Lấy luồng $vid", e)
                    if (giu && cu != null && p.playerError == null) { NhatKy.tt("Chưa đổi được độ nét → phát tiếp luồng đang có"); xong(ketQua(cu)); return@fold }
                    loi = l
                    // 1.9.13 DP: bị bắt xác minh robot → thử đường dự phòng trước khi báo lỗi
                    if (!laChan(l)) thoiDoi()
                    if (laChan(l) && thuDuPhong(vid, batDauMs, "bị chặn khi lấy luồng") { r -> xong(if (r["ok"] == true || r["loi"] == "daThay") r else mapOf("ok" to false, "loi" to l)) }) return@fold
                    xong(mapOf("ok" to false, "loi" to l, "mang" to laLoiMangSau(e)))
                })
            }
        }.start()
    }

    @Volatile internal var layLuong: (String) -> NguonYoutube.Phat = { NguonYoutube.layLuong(it) }
    @Volatile internal var layLinkMoi: (String) -> List<String> = { NguonYoutube.dsLinkMoi(it) }
    @Volatile internal var choMoToiDa = 60_000L
    @Volatile private var choMo = false                                      // đang chờ mạng để lấy luồng
    @Volatile private var muonPhat = true                                    // người dùng bấm dừng trong lúc còn đang tải
    @Volatile private var appNen = false                                     // app không ở trước (kể cả khi chưa phát gì)
    private val khoaCho = Object()
    fun dichVuTat() { dvChay = false }

    // ---------- 1.9.13 DP: đường dự phòng khi bị chặn (DuPhongMweb) ----------
    @Volatile private var ctxApp: Context? = null
    @Volatile private var dangThuDuPhong = false                             // 1.9.14: giao diện hiện "Đang thử đường khác"
    @Volatile private var duPhongDang = ""                                  // video đang dùng / đang thử dự phòng (không thử lặp)
    private val duPhongHong = java.util.Collections.synchronizedSet(HashSet<String>())   // đã thử mà hỏng → không thử lại

    private fun laChan(l: String): Boolean = MwebPhan.nenThu(l)

    /** Trả true nếu đã bắt đầu thử (khi đó KHÔNG báo lỗi lên giao diện; kết quả qua [xong] hoặc tự phát tiếp). */
    private fun thuDuPhong(vid: String, ms: Long, lyDo: String, xong: ((Map<String, Any?>) -> Unit)? = null): Boolean {
        val ctx = ctxApp ?: return false
        if (duPhongDang == vid || vid in duPhongHong) return false
        duPhongDang = vid
        val luot = luotMo
        dangThuDuPhong = true
        NhatKy.tt("Đường dự phòng: $lyDo → thử đường web điện thoại + mã chống bot cho $vid")
        Thread {
            val t0 = System.currentTimeMillis()
            val kq = try { Result.success(DuPhongMweb.lay(ctx, vid)) } catch (e: Throwable) { Result.failure(e) }
            chinh.post {
                dangThuDuPhong = false
                if (luot != luotMo) { xong?.invoke(mapOf("ok" to false, "loi" to "daThay")); return@post }
                kq.fold({ ph ->
                    try {
                        val p = player ?: throw IllegalStateException("chưa có trình phát")
                        coBaiMoi(); p.setMediaSource(nguon(ph, doiLink = false)); p.prepare()
                        if (ms > 0) p.seekTo(ms)
                        p.playWhenReady = true
                        loi = ""; doNet = ph.doNet; caoDangPhat = ph.cao; phatCuoi = ph
                        NhatKy.tt("Đường dự phòng: phát $vid ${ph.gop?.moTa} sau ${System.currentTimeMillis() - t0}ms")
                        xong?.invoke(mapOf("ok" to true, "ten" to ph.ten, "kenh" to ph.kenh, "giay" to ph.giay, "doNet" to ph.doNet, "cao" to ph.cao, "live" to false, "hls" to ""))
                    } catch (e: Throwable) { hong(vid, e, xong) }
                }, { e -> hong(vid, e, xong) })
            }
        }.start()
        return true
    }

    private fun hong(vid: String, e: Throwable, xong: ((Map<String, Any?>) -> Unit)?) {
        thoiDoi(); val mang = laLoiMangSau(e)
        if (mang) duPhongDang = "" else duPhongHong.add(vid)                   // TN: hụt vì mạng yếu thì không đánh dấu hỏng, lần sau thử lại
        NhatKy.loi("Đường dự phòng $vid không được", e)
        if (xong != null) xong(mapOf("ok" to false)) else if (mang) loi = "403, đường dự phòng hụt vì mạng" /* có 403 → giao diện lấy luồng mới (G6), phần lấy luồng tự chờ mạng */ else loi = "Đường dự phòng: ${e.message ?: e.javaClass.simpleName}".take(200)
    }

    // ---------- 1.9.0 ----------
    @Volatile var giaiMa = "tu"; private set
    @Volatile private var tenGiai = ""
    @Volatile private var boGiai = ""
    @Volatile var phatCuoi: NguonYoutube.Phat? = null; private set
    @Volatile var dangTuDong = false; private set                            // đang phát bằng bản kê nhiều mức
    private var lucPhat = 0L
    private var moTu = 0L                                                     // lúc bấm mở, để ghi "có hình sau … ms"
    private fun doiMuc(w: Int, h: Int) { val c = phatCuoi?.bacTuDong?.firstOrNull { it.rong == w && it.cao == h }?.net ?: return; if (c != caoDangPhat) { NhatKy.tt("Tự động: đang phát ${c}p"); caoDangPhat = c } }
    private fun mucHopLe(ph: NguonYoutube.Phat) = NguonYoutube.caoChon == 0 || ph.bacTuDong.any { it.net == NguonYoutube.caoChon }
    /** Tự động: mọi mức; chọn cố định: đúng một mức. */
    private fun apMuc(p: ExoPlayer, ph: NguonYoutube.Phat) {
        val b = ph.bacTuDong.firstOrNull { it.net == NguonYoutube.caoChon }
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon().setMinVideoSize(b?.rong ?: 0, b?.cao ?: 0).setMaxVideoSize(b?.rong ?: Int.MAX_VALUE, b?.cao ?: Int.MAX_VALUE)
            .run { if (b != null) clearViewportSizeConstraints() else setViewportSizeToPhysicalDisplaySize(true) }.build()    // Tự động: không tải quá cỡ màn hình; tự chọn thì đúng mức đã chọn
    }

    /** G1: đổi cách giải mã → nạp lại bộ giải mã, phát tiếp đúng chỗ. */
    fun doiGiaiMa(che: String, napLai: Boolean = true) {
        if (che == giaiMa && napLai) return
        giaiMa = che; NhatKy.tt("Cách giải mã: $che")
        if (!napLai) return
        val p = player ?: return
        if (p.mediaItemCount == 0) return
        val vt = p.currentPosition; val chay = p.playWhenReady
        p.stop(); p.prepare(); p.seekTo(vt); p.playWhenReady = chay
    }

    /** G2 */
    fun khaNang(ctx: Context): Map<String, Any?> {
        val kq = HashMap<String, Any?>()
        try {
            val d = (ctx.getSystemService(Context.DISPLAY_SERVICE) as android.hardware.display.DisplayManager).getDisplay(android.view.Display.DEFAULT_DISPLAY)
            @Suppress("DEPRECATION") val loai = d?.hdrCapabilities?.supportedHdrTypes ?: IntArray(0)
            kq["hdr10"] = 2 in loai; kq["hlg"] = 3 in loai; kq["hdr10p"] = 4 in loai; kq["dv"] = 1 in loai
        } catch (_: Throwable) {}
        val ten = try { android.media.MediaCodecList(android.media.MediaCodecList.ALL_CODECS).codecInfos.filter { !it.isEncoder }.flatMap { it.supportedTypes.toList() }.map { it.lowercase() }.toSet() } catch (_: Throwable) { emptySet() }
        kq["dvGiai"] = "video/dolby-vision" in ten
        kq["dolby"] = "audio/eac3" in ten || "audio/ac3" in ten
        kq["atmos"] = "audio/eac3-joc" in ten || "audio/ac4" in ten
        kq["dts"] = ten.any { it.startsWith("audio/vnd.dts") }
        // G4: thứ máy không có thì FFmpeg giải được
        val ff = try { io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegLibrary.isAvailable() } catch (_: Throwable) { false }
        fun ffCo(m: String) = ff && try { io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegLibrary.supportsFormat(m) } catch (_: Throwable) { false }
        kq["dtsMem"] = kq["dts"] != true && ffCo("audio/vnd.dts")
        kq["dolbyMem"] = kq["dolby"] != true && (ffCo("audio/ac3") || ffCo("audio/eac3"))
        kq["truehd"] = ten.contains("audio/true-hd") || ffCo("audio/true-hd")
        kq["dvHdr"] = kq["dv"] != true && (kq["hdr10"] == true || kq["hlg"] == true)     // G5: DV hồ sơ 8 phát lớp HDR
        return kq
    }

    /** G3: mở file theo mã tep_. */
    fun moTepPhat(ctx: Context, id: String, batDauMs: Long, xong: (Map<String, Any?>) -> Unit) {
        val t = KhoTep.lay(ctx, id) ?: return xong(mapOf("ok" to false, "loi" to "khongThayFile"))
        val p = tao(ctx)
        ++luotMo
        chinh.removeCallbacks(tatHan); if (nen || tuNen) NhatKy.tt("Đổi bài: giữ phát nền")   // NỀN2
        p.stop(); p.clearMediaItems(); hetCho(); loi = ""; this.id = id; rong = 0; cao = 0; live = false; phatCuoi = null
        batDichVu(ctx)
        Thread {
            val link = try { KhoTep.linkPhat(ctx, t) } catch (e: Throwable) { null }
            chinh.post {
                if (link == null) { xong(mapOf("ok" to false, "loi" to "khongMoDuoc")); return@post }
                try {
                    val md = MediaMetadata.Builder().setTitle(t.ten).setArtist(t.nhan).build()
                    p.setMediaItem(MediaItem.Builder().setUri(Uri.parse(link)).setMediaId(id).setMediaMetadata(md).build())
                    p.prepare(); if (canBangBat) canBang(true); apTangAm()
                    if (batDauMs > 0) p.seekTo(batDauMs); p.playWhenReady = true
                    doNet = emptyList(); caoDangPhat = 0
                    NhatKy.tt("Phát file ${t.nhan}")
                    xong(mapOf("ok" to true, "ten" to t.ten, "kenh" to t.nhan, "giay" to 0L, "doNet" to emptyList<Int>(), "cao" to 0, "live" to false, "hls" to ""))
                } catch (e: Throwable) { NhatKy.loi("Phát file", e); xong(mapOf("ok" to false, "loi" to (e.message ?: "loi"))) }
            }
        }.start()
    }

    /** 1.7.3 D7: phát file đã tải trong máy (không cần mạng). */
    fun moTep(ctx: Context, uri: String, ten: String, batDauMs: Long) {
        val p = tao(ctx)
        ++luotMo
        p.stop(); p.clearMediaItems(); hetCho(); loi = ""; id = "tep:" + uri.hashCode(); rong = 0; cao = 0
        batDichVu(ctx)
        val md = MediaMetadata.Builder().setTitle(ten).build()
        p.setMediaItem(MediaItem.Builder().setUri(Uri.parse(uri)).setMediaMetadata(md).build())
        p.prepare(); if (batDauMs > 0) p.seekTo(batDauMs); p.playWhenReady = true
        doNet = emptyList(); caoDangPhat = 0
        NhatKy.tt("Phát file đã tải: $ten")
    }

    private fun nguon(ph: NguonYoutube.Phat, doiLink: Boolean = true): MediaSource {
        val md = MediaMetadata.Builder().setTitle(ph.ten).setArtist(ph.kenh).also { m -> if (ph.anh.isNotEmpty()) m.setArtworkUri(Uri.parse(ph.anh)) }.build()
        ph.hls?.let { u ->
            val lc = MediaItem.LiveConfiguration.Builder().setTargetOffsetMs(HlsLive.DO_TRE_MS).setMinOffsetMs(1_500).setMaxOffsetMs(HlsLive.DO_TRE_MS + 90_000).build()
            val muc = MediaItem.Builder().setUri(u).setMediaId(ph.id).setMediaMetadata(md).setLiveConfiguration(lc).build()
            return HlsMediaSource.Factory(DefaultHttpDataSource.Factory().setUserAgent(NguonYoutube.UA).setAllowCrossProtocolRedirects(true)).setLoadErrorHandlingPolicy(chinhSach).createMediaSource(muc)
        }
        val muc = { u: String -> MediaItem.Builder().setUri(u).setMediaId(ph.id).setMediaMetadata(md).build() }
        val bo = BoDoiLink({ layLinkMoi(ph.id) }, lucDoiMang = { canh?.lucDoiMang ?: 0L })                              // 1.9.8: 403 → đổi link ngay khi tải
        val fDash = NguonDoiLink(ytDash, bo); val fThang = NguonDoiLink(ytThang, bo)
        fun mot(l: NguonYoutube.Luong): MediaSource =
            if (l.dash != null) {
                val bk = DashManifestParser().parse(Uri.parse(l.url), l.dash.byteInputStream())
                DashMediaSource.Factory(DefaultDashChunkSource.Factory(fDash), fDash).setLoadErrorHandlingPolicy(chinhSach).createMediaSource(bk, muc(l.url))
            } else ProgressiveMediaSource.Factory(if (doiLink) fThang else ytThang).setLoadErrorHandlingPolicy(chinhSach).createMediaSource(muc(l.url))
        val h = ph.hinh; val t = ph.tieng
        dangTuDong = ph.banKeTuDong != null && doiLink && mucHopLe(ph)
        if (dangTuDong) {
            player?.let { apMuc(it, ph) }
            val goc = ph.hinh?.url ?: ""
            val bk = DashManifestParser().parse(Uri.parse(goc), ph.banKeTuDong!!.byteInputStream())
            return DashMediaSource.Factory(DefaultDashChunkSource.Factory(fDash), fDash).setLoadErrorHandlingPolicy(chinhSach).createMediaSource(bk, muc(goc))
        }
        return if (h != null && t != null) MergingMediaSource(true, mot(h), mot(t)) else mot(ph.gop!!)
    }

    fun trangThai(): Map<String, Any?> {
        val p = player ?: return mapOf("ms" to 0, "chay" to false, "loi" to loi, "duPhong" to dangThuDuPhong, "choMang" to choMo)
        if (dangDoi) return mapOf("id" to id, "ms" to 0L, "tong" to 0L, "chay" to false, "het" to false, "dem" to false, "loi" to loi, "nen" to nen, "tuNen" to tuNen, "duPhong" to dangThuDuPhong, "choMang" to choMo, "muonChay" to muonPhat, "live" to false)   // NỀN3: bài cũ còn giữ, đừng báo nhầm "hết video"
        return mapOf("id" to id, "ms" to p.currentPosition, "tong" to p.duration.coerceAtLeast(0), "chay" to p.isPlaying,
            "dem" to (p.playbackState == Player.STATE_BUFFERING), "het" to (p.playbackState == Player.STATE_ENDED),
            "rong" to rong, "cao" to cao, "loi" to loi, "nen" to nen, "tuNen" to tuNen, "doNet" to doNet, "caoPhat" to caoDangPhat, "tuDong" to dangTuDong,
            "giaiMa" to tenGiai, "maHinh" to boGiai, "duPhong" to dangThuDuPhong,
            "choMang" to (choMo || (choTu > 0 && p.playWhenReady && !p.isPlaying)),
            "muonChay" to (if (choMo) muonPhat else p.playWhenReady && p.playbackState != Player.STATE_ENDED && (p.playbackState != Player.STATE_IDLE || choTu > 0) &&
                p.playbackSuppressionReason == Player.PLAYBACK_SUPPRESSION_REASON_NONE)) + trangThaiLive(p)
    }

    /** LV2: giờ thật đang chiếu + đang chậm bao nhiêu (chỉ khi live). */
    private fun trangThaiLive(p: ExoPlayer): Map<String, Any?> {
        if (!live) return mapOf("live" to false)
        val tre = p.currentLiveOffset.let { if (it == C.TIME_UNSET) -1L else it }
        var gio = -1L
        val tl = p.currentTimeline
        if (!tl.isEmpty) {
            val w = androidx.media3.common.Timeline.Window(); tl.getWindow(p.currentMediaItemIndex, w)
            if (w.windowStartTimeMs != C.TIME_UNSET) gio = w.windowStartTimeMs + p.currentPosition
        }
        return mapOf("live" to true, "tre" to tre, "gio" to gio, "hetLive" to (p.playbackState == Player.STATE_ENDED))
    }

    /** LV4 */
    fun veTrucTiep() { val p = player ?: return; val d = p.duration; if (d != C.TIME_UNSET && d > 0) p.seekTo((d - 2_000).coerceAtLeast(0)) else p.seekToDefaultPosition() }
    fun khopPhuDe() {
        val p = player ?: return
        val tre = p.currentLiveOffset.takeIf { it != C.TIME_UNSET } ?: return p.seekToDefaultPosition()
        p.seekTo((p.currentPosition - (HlsLive.DO_TRE_MS - tre)).coerceAtLeast(0))
    }

    fun tua(ms: Long) { player?.seekTo(ms.coerceAtLeast(0)) }
    fun chay(co: Boolean) {
        val p = player ?: return
        muonPhat = co
        p.playWhenReady = co
        if (!co) return
        if (p.playbackState == Player.STATE_IDLE && p.mediaItemCount > 0) { loi = ""; NhatKy.tt("Bấm Phát khi trình phát đang đứng → nạp lại"); p.prepare() }
        else napLai("bấm Phát")
    }
    // 1.6.6.1: cân bằng tiếng nói — nén dải động (DynamicsProcessing, Android 9+): tiếng nhỏ to lên, tiếng nhạc to bị ghìm
    private var boNen: android.media.audiofx.DynamicsProcessing? = null
    private var canBangBat = false
    fun canBang(co: Boolean) {
        canBangBat = co
        try {
            boNen?.release(); boNen = null
            val p = player ?: return
            if (!co || android.os.Build.VERSION.SDK_INT < 28) return
            val cfg = android.media.audiofx.DynamicsProcessing.Config.Builder(
                android.media.audiofx.DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION, 2, true, 4, true, 1, false, 0, true).build()
            // D4: lọc tiếng trầm (nhạc nền, ù), nâng dải giọng nói
            for ((i, b) in listOf(150f to -6f, 1000f to 0f, 4000f to 5f, 20000f to 0f).withIndex())
                cfg.setPreEqBandAllChannelsTo(i, android.media.audiofx.DynamicsProcessing.EqBand(true, b.first, b.second))
            val mbc = cfg.getMbcBandByChannelIndex(0, 0)
            mbc.isEnabled = true; mbc.threshold = -32f; mbc.ratio = 3.5f; mbc.attackTime = 5f; mbc.releaseTime = 120f; mbc.postGain = 9f
            cfg.setMbcBandAllChannelsTo(0, mbc)
            val lim = cfg.getLimiterByChannelIndex(0)
            lim.isEnabled = true; lim.threshold = -2f; lim.ratio = 10f
            cfg.setLimiterAllChannelsTo(lim)
            boNen = android.media.audiofx.DynamicsProcessing(0, p.audioSessionId, cfg).also { it.enabled = true }
            NhatKy.tt("Bật cân bằng tiếng nói (phiên âm ${p.audioSessionId})")
        } catch (e: Throwable) { NhatKy.loi("Cân bằng tiếng nói", e) }
    }

    /** 1.6.6: tốc độ phát (giữ cao độ giọng). 1.7.3 A7: 0,25–3x. */
    fun tocDo(t: Float) { player?.setPlaybackSpeed(t.coerceIn(0.25f, 3f)) }

    /** A2: bật dịch vụ phát nền (một lần mỗi video), chỉ gọi khi app đang ở trước. */
    private fun batDichVu(ctx: Context) {
        if (dvChay) return
        try { ctx.startService(Intent(ctx, PhatNenService::class.java)); dvChay = true }
        catch (e: Throwable) { NhatKy.loi("Bật dịch vụ phát nền", e) }
    }

    private fun hinh(tat: Boolean) {
        val p = player ?: return
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, tat).build()
    }
    private var amGoc = 1f
    private var heSo = 1f        // 1.6.7: hệ số hạ tiếng gốc khi giọng lồng tiếng đang nói
    private var boTo: android.media.audiofx.LoudnessEnhancer? = null
    private var phanTramAm = 100
    /** D1: 0–200%. */
    fun amLuong(phanTram: Int) {
        phanTramAm = phanTram.coerceIn(0, 200)
        amGoc = minOf(phanTramAm, 100) / 100f; player?.volume = amGoc * heSo
        apTangAm()
    }
    fun loiTang(phanTram: Int): Int = if (phanTram <= 100) 0 else (2000 * kotlin.math.log10(phanTram.coerceAtMost(200) / 100.0)).toInt()
    private fun apTangAm() {
        val p = player ?: return
        val mb = loiTang(phanTramAm)
        try {
            if (mb == 0) { boTo?.enabled = false; return }
            val b = boTo ?: android.media.audiofx.LoudnessEnhancer(p.audioSessionId).also { boTo = it }
            b.setTargetGain(mb); b.enabled = true
        } catch (e: Throwable) { NhatKy.loi("Tăng âm lượng quá 100%", e) }
    }
    /** D2 */
    private var boIm = false
    fun boQuaIm(co: Boolean) { boIm = co; player?.skipSilenceEnabled = co; NhatKy.tt(if (co) "Bật bỏ qua im lặng" else "Tắt bỏ qua im lặng") }
    /** D3 */
    fun lechTieng(ms: Int) { LechTieng.dat(ms); NhatKy.tt("Lệch tiếng ${ms}ms") }
    /** D5 */
    fun chup(ctx: Context, xong: (Map<String, Any?>) -> Unit) {
        if (nen || tuNen) { xong(mapOf("loi" to "chuaCoHinh")); return }
        ChupKhung.chup(ctx, be?.surface, rong, cao, id, player?.currentPosition ?: 0) { m -> chinh.post { xong(m) } }
    }
    fun heSoGoc(f: Float) { heSo = f.coerceIn(0f, 1f); player?.volume = amGoc * heSo }

    /** P5: bật/tắt phát nền không hình. */
    fun datNen(ctx: Context, co: Boolean) {
        val p = player ?: return
        nen = co
        hinh(co || tuNen)
        if (co) batDichVu(ctx)
        NhatKy.tt(if (co) "Bật phát nền (chỉ tiếng)" else "Tắt phát nền")
    }

    /** A1/A3: app ra nền (hoặc tắt màn hình). */
    fun raNen(dangThuNho: Boolean) {
        appNen = !dangThuNho
        val p = player ?: return
        if (dangThuNho || !(p.isPlaying || (p.playWhenReady && p.playbackState == Player.STATE_BUFFERING)) || nen) return   // MG2: đang chờ mạng cũng là đang phát
        if (!dvChay) { p.pause(); NhatKy.tt("App ra nền, dịch vụ phát nền chưa bật → tạm dừng"); return }   // A2: không bật được lúc này
        tuNen = true; choHinh = false; hinh(true)
        NhatKy.tt("App ra nền → phát tiếp chỉ tiếng")
    }

    /** A1: quay lại app → bật lại hình (nếu người dùng không tự bật Phát nền). */
    fun vaoLai() {
        appNen = false
        napLai("mở app lên")
        if (!tuNen) return
        tuNen = false
        if (nen) return
        if (id.startsWith("tep") || canh?.coMangThat() != false) { hinh(false); NhatKy.tt("Quay lại app → bật lại hình") }
        else { choHinh = true; NhatKy.tt("Quay lại app khi mất mạng → phát tiếp phần tiếng đã tải, có mạng sẽ bật hình") }
    }

    // 1.9.9 NỀN2 (luồng kiểm 2 tìm ra): đổi bài = đóng video cũ rồi mở video mới ngay. Trước đây đóng là tắt hẳn Phát nền
    //  và dừng dịch vụ phát nền, rồi mở bài mới bật lại dịch vụ — nhưng lúc app đang nền Android KHÔNG cho bật lại
    //  (lỗi "Bật dịch vụ phát nền") → bài kế không phát khi tắt màn hình. Giờ: đóng chỉ dừng video; tắt nền + dịch vụ
    //  hoãn 3 giây, mở bài mới trong lúc đó thì huỷ hoãn → giữ nguyên dịch vụ, Phát nền và chế độ chỉ tiếng.
    private var ctxTat: Context? = null
    // ---------- MG2: chờ mạng (xem MangPhat.kt) ----------
    private var canh: CanhMang? = null
    @Volatile private var choTu = 0L                                         // mốc bắt đầu chờ mạng, 0 = không chờ
    private fun daChoMang() = if (choTu == 0L) 0L else android.os.SystemClock.elapsedRealtime() - choTu
    private val chinhSach = ChinhSachMang({ e -> chinh.post { rotMang(e) } }, { daChoMang() })

    private fun rotMang(e: Throwable?) {
        val p = player ?: return
        if (choTu > 0 || id.isEmpty() || p.isPlaying) return                 // còn phần đã tải để phát thì chưa tính là chờ
        choTu = android.os.SystemClock.elapsedRealtime()
        if (p.playWhenReady) canh?.giu()
        NhatKy.tt("Mất mạng khi phát → chờ có mạng rồi phát tiếp tại chỗ (${e?.cause?.javaClass?.simpleName ?: e?.javaClass?.simpleName}; điện thoại báo: ${canh?.moTa()})")
    }
    private var lanNap = -60_000L
    private var choHinh = false                                              // MG3: mở app lúc mất mạng, hình đợi có mạng mới bật
    private fun batHinhCho() { if (choHinh && (id.startsWith("tep") || canh?.coMangThat() != false)) { choHinh = false; if (!nen && !tuNen) { hinh(false); NhatKy.tt("Có mạng → bật lại hình") } } }
    private fun hetCho() { choTu = 0; canh?.nha() }

    /** Nạp lại ngay tại chỗ. Chỉ làm khi đang chờ mạng hoặc trình phát đã đứng vì lỗi. */
    private fun napLai(lyDo: String) {
        val p = player ?: return
        if (id.isEmpty() || p.mediaItemCount == 0 || !p.playWhenReady || p.isPlaying) return
        when (p.playbackState) {
            Player.STATE_IDLE -> { if (choTu > 0) { NhatKy.tt("Chờ mạng: nạp lại ($lyDo)"); p.prepare() } }
            Player.STATE_BUFFERING -> if (choTu > 0 && p.totalBufferedDuration < 1_000 && android.os.SystemClock.elapsedRealtime() - lanNap > 8_000) {
                lanNap = android.os.SystemClock.elapsedRealtime(); NhatKy.tt("Chờ mạng: nạp lại ($lyDo)"); p.stop(); p.prepare() }
            else -> {}
        }
    }
    @Volatile private var dangDoi = false
    private fun boBai(p: ExoPlayer) {
        if (appNen && dvChay && p.mediaItemCount > 0 && p.playbackState != Player.STATE_IDLE) { p.pause(); dangDoi = true; canh?.giu() }   // giữ máy thức tới khi có bài mới
        else { p.stop(); p.clearMediaItems(); dangDoi = false }
    }
    private fun coBaiMoi() { if (dangDoi) { dangDoi = false; canh?.nha() } }
    private fun thoiDoi() { if (dangDoi) { coBaiMoi(); player?.let { it.stop(); it.clearMediaItems() } } }

    private val tatHan = Runnable {
        val c = ctxTat ?: return@Runnable
        thoiDoi()
        if (nen) datNen(c, false)
        tuNen = false; hinh(false)
        if (dvChay) { try { c.stopService(Intent(c, PhatNenService::class.java)) } catch (_: Throwable) {}; dvChay = false }
        NhatKy.tt("Đã đóng video: tắt phát nền")
    }

    fun dong(ctx: Context) {
        luotMo++
        LongTieng.dung("đóng video")
        player?.let { boBai(it) }; id = ""; loi = ""; hetCho()
        ctxTat = ctx.applicationContext
        chinh.removeCallbacks(tatHan); chinh.postDelayed(tatHan, 3000)
    }
}

fun choPhepDieuKhien(tinCay: Boolean, goi: String, minh: String): Boolean =
    tinCay || goi == minh || goi == "com.android.systemui" || goi == "com.android.bluetooth"
