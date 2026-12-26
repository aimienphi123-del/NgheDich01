package com.dichsongngu.dich_song_ngu

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.SonicAudioProcessor
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.abs

object LongTieng {
    // ---- cấu hình (Flutter đặt) ----
    @Volatile var giongChon = "may:0"            // 1.6.8: "may:<n>" | "gem:<Tên>"
    @Volatile var tuOnDinh = true
    @Volatile var vongDat: List<String> = emptyList()     // 1.6.9: thứ tự dự phòng người dùng tự sắp (rỗng = tự tính)
    @Volatile var khoaGem = ""; @Volatile var modelGem = ""; @Volatile var khoaEl = ""
    @Volatile var soGiongMay = 1; private set
    private val ban = VongGiong.TheoDoiBan()
    private var soTam = 0
    @Volatile private var giongVua = ""                   // giọng của khúc vừa / đang đọc

    /** L17 */
    fun datGiong(ma: String) {
        if (ma == giongChon) return
        giongChon = ma; ban.xoa()
        NhatKy.tt("Lồng tiếng: đổi giọng → $ma")
        val tu = viTriNho + 2_500
        val bo = khuc.filter { it.bd > tu }.map { khoa(it) }.toSet()
        giong.keys.removeAll(bo)
    }
    @Volatile var tocGiong = 1f
    @Volatile var amGiong = 1f
    @Volatile var gocKhiNoi = 0.15f
    @Volatile var gocLucIm = 1f

    @Volatile var bat = false; private set
    @Volatile private var id = ""; @Volatile private var goc = "en"; @Volatile private var dichNN = "vi"
    @Volatile private var khuc: List<TuNoi.Khuc> = emptyList()
    @Volatile private var tu: List<TuNoi.Tu> = emptyList()
    @Volatile private var cauGoc: List<String> = emptyList()
    @Volatile private var loi = ""
    private var app: Context? = null

    private class Giong(val pcm: ShortArray, val hz: Int, val toc: Float, val tocVideo: Float, val ktDuKien: Long, val ma: String = "")
    private val giong = ConcurrentHashMap<String, Giong>()
    private val rutGonLan = ConcurrentHashMap<String, Int>()
    private val banRut = ConcurrentHashMap<String, String>()     // khoá khúc gốc → câu rút gọn (chỉ để đọc)
    private fun khoa(k: TuNoi.Khuc) = "${k.cau}|${k.thu}|${k.vi}"

    // ---- TTS ----
    private var tts: TextToSpeech? = null
    @Volatile private var ttsSan = false
    private val xongTts = ConcurrentHashMap<String, CountDownLatch>()

    private val lech = ArrayList<Long>()
    @Volatile private var truoc = 80L               // L14: bắt đầu sớm hơn (ms), tự học theo độ trễ đo được
    private fun som() = TuNoi.SOM_MS + truoc
    private var soBoChuaCo = 0; private var lucGhi = 0L
    @Volatile private var demToi = 0L                // L15: giọng đã tạo tới giờ nào
    @Volatile private var msTaoTB = 0L
    private val dangRut = java.util.Collections.newSetFromMap(ConcurrentHashMap<String, Boolean>())
    private var soBo = 0; private var soCat = 0; private var soGiua = 0; private var soRutGon = 0; private var tocMax = 1f
    private var tongToc = 0.0; private var soToc = 0

    private val chinh = Handler(Looper.getMainLooper())
    @Volatile private var luot = 0

    // ======================= bật / tắt =======================
    fun batDau(ctx: Context, vId: String, vGoc: String, vDich: String) {
        if (bat && vId == id && NhanTieng.goc(vGoc) == NhanTieng.goc(goc) && vDich == dichNN) return   // 1.9.17: phụ đề về, biết tiếng thật khác tiếng đã gửi → chạy lại theo tiếng thật
        if (bat) dung("đổi video")
        app = ctx.applicationContext; id = vId; goc = vGoc; datTiengDich(vDich); bat = true; loi = ""
        giong.clear(); rutGonLan.clear(); banRut.clear(); khuc = emptyList(); tu = emptyList()
        soHong = 0; lamLaiTtsNeuHong()
        lech.clear(); soTam = 0; soCho = 0; soDuoi = 0; choKh = ""; giongVua = ""; soBoChuaCo = 0; lucGhi = SystemClock.elapsedRealtime(); demToi = 0; dangRut.clear(); soBo = 0; soCat = 0; soGiua = 0; soRutGon = 0; tocMax = 1f; tongToc = 0.0; soToc = 0; soTua = 0; tuaBao = false
        val minh = ++luot
        khoiTts(ctx)
        luongAnToan("Lồng tiếng: vòng tạo giọng") {
            tu = try { PhuDeYoutube.layTu(vId, vGoc, File(ctx.cacheDir, "phude_yt")) } catch (e: Throwable) { NhatKy.loi("Lồng tiếng: giờ từng chữ", e); emptyList() }
            NhatKy.tt("Lồng tiếng $vId: bật, ${if (tu.isEmpty()) "không có giờ từng chữ → dùng giờ câu" else "${tu.size} chữ có giờ"}")
            vongTao(minh)
        }.start()
        chinh.removeCallbacks(nhip); chinh.post(nhip)
    }

    fun dung(lyDo: String = "tắt") {
        if (!bat) return
        bat = false; luot++
        chinh.removeCallbacks(nhip)
        dungKhuc(nhanh = true)
        TrinhPhatGoc.heSoGoc(1f); heSoHien = 1f
        ghiThongKe(lyDo)
        giong.clear()
    }

    /** Nghe thử giọng với cấu hình hiện tại (bảng Âm thanh). */
    fun ngheThu(ctx: Context, ma: String = giongChon, xong: (String) -> Unit = {}) {
        khoiTts(ctx); app = ctx.applicationContext
        luongAnToan("Nghe thử giọng lồng tiếng") {
            var lan = 0
            while (!ttsSan && lan++ < 30) Thread.sleep(100)
            val loiG = arrayOf("")
            val r = docMot(ctx, ma, CAU_THU.let { c -> if (dichNN == "vi") c else BoDich.dichOnline(c, "", "vi", dichNN) ?: "Hello" }, loiG)
            chinh.post { xong(if (r == null) loiG[0].ifBlank { "Không đọc được giọng này" } else "") }
            val (pcm, hz) = r ?: return@luongAnToan
            chinh.post {
                try {
                    val tr = AudioTrack.Builder()
                        .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                        .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(hz).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                        .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.size * 2).build()
                    tr.write(pcm, 0, pcm.size); tr.setVolume(amGiong); tr.play()
                    chinh.postDelayed({ try { tr.stop(); tr.release() } catch (_: Throwable) {} }, pcm.size * 1000L / hz + 300)
                } catch (e: Throwable) { NhatKy.loi("Nghe thử giọng", e) }
            }
        }.start()
    }

    fun trangThai(): Map<String, Any?> = mapOf("bat" to bat, "id" to id, "co" to giong.size, "tong" to khuc.size,
        "daTao" to khuc.count { giong.containsKey(khoa(it)) }, "loi" to (if (ttsHong && coGiongMang() && loi != "taoGiong") "" else loi), "ganCo" to gan().first, "ganTong" to gan().second, "dangDoc" to (dangPhat != null), "coTu" to tu.isNotEmpty(),
        "giong" to giongVua, "giongChon" to giongChon, "soGiongMay" to soGiongMay)

    /** 1.9.18: giọng 15 giây tới đã sẵn chưa → nút Lồng tiếng hiện "Chờ giọng" / đang đọc. */
    private fun gan() = VongGiong.ganDay(khuc, viTri()) { (giong[khoa(it)]?.pcm?.size ?: 0) > 0 }

    /** 1.9.18: bộ đọc hỏng lúc đầu (chưa có giọng tiếng Việt) mà người dùng vừa cài giọng xong → mở lại bộ đọc, khỏi phải tắt app. */
    private fun lamLaiTtsNeuHong() {
        if (!ttsHong) return
        ttsHong = false; ttsSan = false; ttsTieng = ""; loi = ""
        try { tts?.shutdown() } catch (_: Throwable) {}
        tts = null
        NhatKy.tt("Lồng tiếng: mở lại bộ đọc sau khi thiếu giọng")
    }
    @Volatile private var ttsHong = false

    /** Có giọng mạng nào trong thứ tự đang dùng mà đã có khoá không. */
    private fun coGiongMang(): Boolean {
        val vong = if (!tuOnDinh) listOf(giongChon) else vongDat.ifEmpty { listOf(giongChon) }
        return vong.any { VongGiong.laMang(it) && (if (VongGiong.laEl(it)) khoaEl else khoaGem).isNotBlank() }
    }
    fun datKhoa(gem: String?, el: String?) {
        val g = gem?.trim() ?: khoaGem; val e = el?.trim() ?: khoaEl
        if (g != khoaGem || e != khoaEl) { ban.xoa(); soHong = 0; if (loi == "taoGiong") loi = "" }
        khoaGem = g; khoaEl = e
    }
    @Volatile private var soHong = 0                       // số khúc liền nhau không tạo được giọng

    /** Danh sách giọng tiếng Việt trong máy (đã lọc, xếp tên) — chờ TTS sẵn sàng tối đa 3 giây. */
    fun dsGiongMay(ctx: Context): List<String> {
        lamLaiTtsNeuHong(); khoiTts(ctx); var lan = 0
        while (!ttsSan && lan++ < 30) Thread.sleep(100)
        val ds = giongMay().map { it.name }
        if (ds.isNotEmpty()) soGiongMay = ds.size
        return ds
    }
    private fun giongMay(): List<android.speech.tts.Voice> = try {
        tts?.voices?.filter { laTiengDoc(it.locale) && !it.isNetworkConnectionRequired && it.name.contains("-x-") &&
            it.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true }?.sortedBy { it.name }.orEmpty()
    } catch (_: Throwable) { emptyList() }

    // ======================= TTS =======================
    private const val CAU_THU = "Xin chào, đây là giọng lồng tiếng của bạn."
    @Volatile private var ttsTieng = ""
    private fun mienDoc(ma: String): Locale = if (ma == "vi") Locale("vi", "VN") else Locale(if (ma == "tl") "fil" else ma)
    private fun laTiengDoc(l: Locale) = l.language == mienDoc(dichNN).language

    fun datTiengDich(ma: String?) {
        if (ma.isNullOrBlank() || ma == dichNN) return
        dichNN = ma; ban.xoa()
        val t = tts ?: return
        if (!ttsSan && ttsTieng.isEmpty()) return                 // đang mở bộ đọc → mở xong tự dùng tiếng mới
        val r = try { t.setLanguage(mienDoc(ma)) } catch (_: Throwable) { TextToSpeech.LANG_NOT_SUPPORTED }
        ttsTieng = ma
        ttsSan = r != TextToSpeech.LANG_MISSING_DATA && r != TextToSpeech.LANG_NOT_SUPPORTED
        if (!ttsSan) { loi = "thieuTiengViet"; ttsHong = true; NhatKy.loi("Lồng tiếng: máy chưa có giọng $ma ($r)") } else soGiongMay = maxOf(1, giongMay().size)
    }
    private fun khoiTts(ctx: Context) {
        if (tts != null) return
        val nghe = TextToSpeech.OnInitListener { st ->
            val t = tts ?: return@OnInitListener
            if (st != TextToSpeech.SUCCESS) { loi = "khongTts"; ttsHong = true; NhatKy.loi("Lồng tiếng: không mở được giọng đọc ($st)"); return@OnInitListener }
            val r = t.setLanguage(mienDoc(dichNN)); ttsTieng = dichNN
            if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) { loi = "thieuTiengViet"; ttsHong = true; NhatKy.loi("Lồng tiếng: máy chưa có giọng $dichNN ($r)"); return@OnInitListener }
            t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(u: String?) {}
                override fun onDone(u: String?) { u?.let { xongTts.remove(it)?.countDown() } }
                @Deprecated("") override fun onError(u: String?) { u?.let { xongTts.remove(it)?.countDown() } }
            })
            val ds = try { t.voices?.filter { laTiengDoc(it.locale) }?.sortedBy { it.name } } catch (_: Throwable) { null } ?: emptyList()
            NhatKy.tt("Lồng tiếng: giọng $dichNN trong máy: ${ds.joinToString { it.name + if (it.isNetworkConnectionRequired) "(mạng)" else "" }.ifEmpty { "mặc định" }}")
            soGiongMay = maxOf(1, giongMay().size)
            ttsSan = true
        }
        tts = if (DocDich.coGoogleTts(ctx)) TextToSpeech(ctx.applicationContext, nghe, DocDich.GOOGLE_TTS) else TextToSpeech(ctx.applicationContext, nghe)
    }

    /** 1.6.8: đọc bằng đúng một giọng (máy hoặc Gemini). null = lỗi (loiG[0] = lý do). */
    private fun docMot(ctx: Context, ma: String, cau: String, loiG: Array<String>? = null): Pair<ShortArray, Int>? =
        if (VongGiong.laEl(ma)) docWavMang(GiongMang.elevenWav("", khoaEl, VongGiong.ten(ma), cau, dichNN, loiG), loiG) else if (VongGiong.laMang(ma)) docGem(VongGiong.ten(ma), cau, loiG) else doc(ctx, cau, VongGiong.soMay(ma).coerceAtLeast(0))

    private fun docGem(ten: String, cau: String, loiG: Array<String>?): Pair<ShortArray, Int>? {
        val a = GiongMang.gemini(modelGem, khoaGem, ten, cau, NguDieu.CamXuc.BINH_THUONG, dichNN, loiG) ?: return null
        return docWavMang(a, loiG)
    }

    private fun docWavMang(a: GiongMang.AmThanh?, loiG: Array<String>?): Pair<ShortArray, Int>? {
        if (a == null) return null
        val (pcm, hz) = AmThanhLt.docWav(a.du) ?: run { loiG?.set(0, "Giọng mạng trả âm thanh lạ (${a.duoi})"); return null }
        return (if (abs(tocGiong - 1f) > 0.01f) AmThanhLt.coGian(pcm, hz, tocGiong) else pcm) to hz      // Gemini không có tốc độ đọc → co giãn
    }

    /** L18: thử lần lượt các giọng trong vòng; trả giọng + mã giọng đã đọc. */
    private fun docVong(ctx: Context, cau: String, bd: Long): Triple<ShortArray, Int, String>? {
        val vong = when {
            !tuOnDinh -> listOf(giongChon)
            vongDat.isNotEmpty() -> VongGiong.vongTuDat(vongDat, soGiongMay)
            else -> VongGiong.vong(giongChon, soGiongMay, true)
        }
        for (ma in VongGiong.thuLanLuot(vong, ban, SystemClock.elapsedRealtime(), bd - viTri(), tuOnDinh, khoaGem.isNotBlank(), khoaEl.isNotBlank())) {
            if (VongGiong.laMang(ma) && tuOnDinh && bd - viTri() < VongGiong.SAT_GIO) continue
            val loiG = arrayOf("")
            val r = docMot(ctx, ma, cau, loiG)
            if (VongGiong.laMang(ma)) {
                if (r == null) {
                    val caKhoa = loiG[0].contains("Hết lượt") || loiG[0].contains("Hết ký tự") || loiG[0].contains("Khoá ElevenLabs sai")                                    // V6: hết lượt là cả khoá
                    ban.ban(if (caKhoa) VongGiong.caKhoa(ma) else ma, SystemClock.elapsedRealtime())
                    NhatKy.tt("Lồng tiếng: ${if (caKhoa) "khoá ${if (VongGiong.laEl(ma)) "ElevenLabs" else "Gemini"} hết lượt → tạm bỏ mọi giọng của nhà này" else "giọng ${VongGiong.ten(ma)} bận"} → thử giọng kế")
                    continue
                }
                ban.ok(ma)
            }
            if (r != null) return Triple(r.first, r.second, ma)
        }
        return null
    }

    /** Đọc một câu bằng giọng máy thứ [so] ra PCM ở tốc độ tocGiong. null = lỗi. */
    private fun doc(ctx: Context, cau: String, so: Int = 0): Pair<ShortArray, Int>? {
        if (!ttsSan) return null
        val t = tts ?: return null
        val f = File(ctx.cacheDir, "lt_${SystemClock.elapsedRealtimeNanos()}.wav")
        val uid = f.name
        val l = CountDownLatch(1); xongTts[uid] = l
        synchronized(t) {
            try {
                val ds = giongMay()
                if (ds.isNotEmpty()) {
                    val v = ds.getOrElse(so) { ds[0] }
                    if (t.voice?.name != v.name) { t.voice = v; NhatKy.tt("Lồng tiếng: dùng giọng máy ${so + 1} (${v.name})") }
                }
            } catch (_: Throwable) {}
            t.setPitch(1f)
            t.setSpeechRate(tocGiong)
            if (t.synthesizeToFile(cau, Bundle(), f, uid) != TextToSpeech.SUCCESS) { xongTts.remove(uid); return null }
        }
        l.await(8, TimeUnit.SECONDS)
        return try { AmThanhLt.docWav(f.readBytes()) } catch (_: Throwable) { null } finally { f.delete() }
    }

    // ======================= tạo giọng trước (luồng phụ) =======================
    private fun vongTao(minh: Int) {
        val ctx = app ?: return
        var lanDocBan = 0L
        while (bat && minh == luot) {
            try {
                if (SystemClock.elapsedRealtime() - lanDocBan > 5000) { napBanDich(ctx); lanDocBan = SystemClock.elapsedRealtime() }
                if (!ttsSan && !(ttsHong && coGiongMang())) { Thread.sleep(300); continue }
                val pos = viTri()
                val tv = tocVideo()
                val ds = khuc
                // L9: bỏ giọng xa chỗ xem
                val giu = ds.filter { it.kt > pos - 30_000 && it.bd < pos + 75_000 }.map { khoa(it) }.toSet()
                giong.keys.retainAll(giu)
                val can = ds.withIndex().firstOrNull { (_, k) -> k.kt > pos && k.bd < pos + 60_000 && giong[khoa(k)]?.tocVideo != tv } ?: run { Thread.sleep(250); null } ?: continue
                taoMot(ctx, can.index, can.value, ds, tv)
            } catch (_: InterruptedException) { return } catch (e: Throwable) { NhatKy.loi("Lồng tiếng: tạo giọng", e); Thread.sleep(500) }
        }
    }

    private fun taoMot(ctx: Context, i: Int, k: TuNoi.Khuc, ds: List<TuNoi.Khuc>, tv: Float) {
        val t0 = SystemClock.elapsedRealtime()
        val chonLuc = giongChon
        val (pcm0, hz, ma) = docVong(ctx, k.vi, k.bd) ?: run { giong[khoa(k)] = Giong(ShortArray(0), 24000, 1f, tv, k.bd); NhatKy.tt("Lồng tiếng: không tạo được giọng câu ${k.cau + 1}"); if (++soHong >= 3) loi = "taoGiong"; return }
        soHong = 0; if (loi == "taoGiong") loi = ""
        if (chonLuc != giongChon) return
        val pcm = AmThanhLt.catLang(pcm0, hz)                                             // L19                                                   // L17: đổi giọng lúc đang tạo → bỏ, vòng sau tạo lại bằng giọng mới
        if (ma != giongChon) synchronized(this) { soTam++ }
        msTaoTB = if (msTaoTB == 0L) SystemClock.elapsedRealtime() - t0 else (msTaoTB * 4 + SystemClock.elapsedRealtime() - t0) / 5
        if (k.bd > demToi) demToi = k.bd
        val dai = pcm.size * 1000L / hz
        val sau = ds.getOrNull(i + 1)?.bd
        val t = TuNoi.tocDo(dai, k.bd, k.kt, sau, truoc)                                // L23: câu này và câu sau cùng sớm 0,5 giây → khoảng trống giữa hai câu không đổi
        if (t.canRutGon && (rutGonLan[khoa(k)] ?: 0) < 2 && dangRut.add(khoa(k))) {           // L11 + L13: không chờ
            val n = (rutGonLan[khoa(k)] ?: 0) + 1
            val minh = luot
            luongAnToan("Rút gọn câu") {
                val moi = ChayDichBai.rutGon(k.vi, TuNoi.soTiengRutGon(k.bd, sau, k.kt, DichCaBai.TIENG_MOI_GIAY * tocGiong), cauGoc.getOrNull(k.cau) ?: "")
                dangRut.remove(khoa(k))
                if (minh != luot) return@luongAnToan
                if (moi != null) {
                    synchronized(this) { soRutGon++ }
                    banRut[khoa(k)] = moi                                        // 1.6.7.2: chỉ giọng đọc dùng bản rút gọn, phụ đề giữ nguyên
                    val kMoi = k.copy(vi = moi)
                    rutGonLan[khoa(kMoi)] = n
                    khuc = khuc.map { if (it == k) kMoi else it }          // khúc mới chưa có giọng → vòng tạo giọng làm lại
                } else rutGonLan[khoa(k)] = 2
            }.start()
        }
        val toc = t.toc * tv
        giong[khoa(k)] = Giong(AmThanhLt.coGian(pcm, hz, toc), hz, t.toc, tv, t.ktDuKien, ma)
        synchronized(this) { tongToc += t.toc; soToc++; if (t.toc > tocMax) tocMax = t.toc }
    }

    private fun napBanDich(ctx: Context) {
        val m = ChayDichBai.banDich(ctx, id, goc, dichNN) ?: return
        @Suppress("UNCHECKED_CAST") val bd = (m["bd"] as List<Long>); @Suppress("UNCHECKED_CAST") val kt = (m["kt"] as List<Long>)
        @Suppress("UNCHECKED_CAST") val g = (m["goc"] as List<String>); @Suppress("UNCHECKED_CAST") val d0 = (m["dich"] as List<String>)
        @Suppress("UNCHECKED_CAST") val bo = (m["boDich"] as List<String>)
        val d = d0.mapIndexed { i, s -> if (bo.getOrNull(i) == NhanTieng.GIU) "" else s }          // 1.9.17 NT-B: câu vốn là tiếng đích → người nói đã nói rồi, không lồng đè
        val cau = bd.indices.map { DichCaBai.Cau(bd[it], kt[it], g[it]) }
        cauGoc = g
        khuc = TuNoi.dungKhuc(cau, d, tu).map { k -> banRut[khoa(k)]?.let { k.copy(vi = it) } ?: k }
    }

    @Volatile private var viTriNho = 0L
    @Volatile private var tocNho = 1f
    private fun viTri(): Long = viTriNho
    private fun tocVideo(): Float = tocNho

    // ======================= phát đúng giờ (luồng chính, 20ms một nhịp) =======================
    private class DangPhat(val khoa: String, val k: TuNoi.Khuc, val tr: AudioTrack, val soMau: Int, val hz: Int = 24000, val toc: Float = 1f)
    @Volatile private var dangPhat: DangPhat? = null
    private var viTriTruoc = -1L; private var lucTruoc = 0L
    private var heSoHien = 1f
    private val daQua = HashSet<String>()
    private var choKh = ""; private var soCho = 0; private var soDuoi = 0
    @Volatile private var tuaBao = false; private var soTua = 0
    /** L21: TrinhPhatGoc gọi khi người dùng tua (chạm phụ đề, kéo thanh, chạm 2 lần, bỏ đoạn tài trợ…). */
    fun baoTua() { tuaBao = true }

    private val nhip = object : Runnable {
        override fun run() {
            if (!bat) return
            try { buoc() } catch (e: Throwable) { NhatKy.loi("Lồng tiếng: nhịp phát", e) }
            chinh.postDelayed(this, 20)
        }
    }

    private fun buoc() {
        val p = TrinhPhatGoc.player ?: return
        val gioTv = TruyenTv.gioTv()                                     // 1.9.1: đang phát lên TV → giọng theo giờ TV, máy đã tạm dừng
        val pos = if (gioTv >= 0) gioTv else p.currentPosition
        val dangChay = if (gioTv >= 0) TruyenTv.dangChayTv() else p.isPlaying
        val bayGio = SystemClock.elapsedRealtime()
        val tv = if (gioTv >= 0) 1f else p.playbackParameters.speed
        viTriNho = pos; tocNho = tv
        // L1 + L21: phát hiện tua (trình phát báo, hoặc vị trí nhảy khác hẳn đồng hồ — kể cả lúc đang đệm)
        val bao = tuaBao; tuaBao = false
        if (TuNoi.coTua(bao, viTriTruoc, bayGio - lucTruoc, tv, dangChay, pos)) {
            dungKhuc(nhanh = true); daQua.clear(); choKh = ""; soTua++
            NhatKy.tt("Lồng tiếng: tua ${TuNoi.gio(viTriTruoc)} → ${TuNoi.gio(pos)}${if (dangChay) "" else " (đang đệm)"}")
        }
        viTriTruoc = pos; lucTruoc = bayGio
        val dp = dangPhat
        if (!dangChay) { dp?.tr?.let { if (it.playState == AudioTrack.PLAYSTATE_PLAYING) it.pause() }; haGoc(false); return }
        if (dp != null) {
            if (dp.tr.playState == AudioTrack.PLAYSTATE_PAUSED) dp.tr.play()
            if (dp.tr.playbackHeadPosition >= dp.soMau - 1) dungKhuc(nhanh = false)
        }
        // khúc tới giờ
        val ds = khuc
        val i = viTriKhuc(ds, pos)
        if (i >= 0) {
            val k = ds[i]; val kh = khoa(k)
            val dpHien = dangPhat
            val conMs = if (dpHien == null) 0L else ((dpHien.soMau - dpHien.tr.playbackHeadPosition).coerceAtLeast(0) * 1000L / dpHien.hz / dpHien.toc).toLong()
            if (dpHien != null && dpHien.khoa != kh && kh !in daQua && TuNoi.denLucDoc(pos, k.bd, truoc) && TuNoi.nenCho(conMs, pos + som() + conMs - k.bd)) {
                if (choKh != kh) { choKh = kh; soCho++ }                                   // L20: chờ câu trước đọc xong
            } else if (dangPhat?.khoa != kh && kh !in daQua && TuNoi.denLucDoc(pos, k.bd, truoc)) {
                daQua.add(kh)
                val g = giong[kh]
                val tre = pos + som() - k.bd
                if (choKh == kh && g != null && g.pcm.isNotEmpty() && g.tocVideo == tv && tre <= TuNoi.CHO_TOI_DA + 200) {   // L20: vào muộn → đọc từ đầu, nhanh thêm
                    if (dangPhat != null) { soCat++; dungKhuc(nhanh = true) }
                    choKh = ""
                    phat(kh, k, g, 0, pos, tv, TuNoi.tocDuoi(g.pcm.size * 1000L / g.hz, tre, g.toc))
                    haGoc(true)
                    return
                }
                choKh = ""
                val co = g != null && g.pcm.isNotEmpty() && g.tocVideo == tv
                when (TuNoi.lamGi(tre, co, if (g == null) 0 else g.ktDuKien - k.bd)) {
                    TuNoi.Lam.BO_CHUA_CO_GIONG -> { soBoChuaCo++; soBo++ }
                    TuNoi.Lam.BO_QUA_MUON -> soBo++
                    TuNoi.Lam.DOC_TU_DAU, TuNoi.Lam.DOC_TU_GIUA -> {
                        if (dangPhat != null) { soCat++; dungKhuc(nhanh = true) }
                        val tu = if (tre > 250) { soGiua++; ((tre / tv) * g!!.hz / 1000).toInt().coerceIn(0, g.pcm.size - 1) } else 0
                        phat(kh, k, g!!, tu, pos, tv)
                    }
                }
            }
        }
        haGoc(dangPhat != null)
        if (bayGio - lucGhi > 60_000) { lucGhi = bayGio; ghiThongKe("đang chạy") }
    }

    /** Khúc có bd ≤ pos < kt (hoặc sắp bắt đầu trong 30ms). */
    private fun viTriKhuc(ds: List<TuNoi.Khuc>, pos: Long): Int {
        var lo = 0; var hi = ds.size - 1; var kq = -1
        while (lo <= hi) { val g = (lo + hi) ushr 1; if (ds[g].bd <= pos) { kq = g; lo = g + 1 } else hi = g - 1 }
        if (kq + 1 < ds.size && ds[kq + 1].bd <= pos + som()) return kq + 1              // khúc sau sắp tới trong khoảng bắt đầu sớm
        return if (kq >= 0 && pos < maxOf(ds[kq].kt, ds[kq].bd + 300)) kq else -1
    }

    private fun phat(kh: String, k: TuNoi.Khuc, g: Giong, tu: Int, pos0: Long, tv: Float, duoi: Float = 1f) {
        val tr = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(g.hz).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(g.pcm.size * 2).build()
        tr.write(g.pcm, 0, g.pcm.size)
        if (tu > 0) tr.playbackHeadPosition = tu
        tr.setVolume(amGiong.coerceIn(0f, 1f))
        if (duoi > 1.001f) try { tr.playbackParams = android.media.PlaybackParams().setSpeed(duoi).setPitch(1f); soDuoi++ } catch (_: Throwable) {}
        val t0 = System.nanoTime()
        tr.play()
        dangPhat = DangPhat(kh, k, tr, g.pcm.size, g.hz, duoi)
        giongVua = g.ma
        if (tu == 0 && duoi <= 1.001f) chinh.postDelayed({ doTre(tr, k, g.hz, pos0, t0, tv) }, 250)
    }

    /** L14: đo giờ video lúc tiếng thật sự ra loa → độ lệch thật; tự chỉnh "bắt đầu sớm". */
    private fun doTre(tr: AudioTrack, k: TuNoi.Khuc, hz: Int, pos0: Long, t0: Long, tv: Float) {
        try {
            val ts = android.media.AudioTimestamp()
            if (!tr.getTimestamp(ts) || ts.framePosition <= 0) return
            val raLoa = ts.nanoTime - ts.framePosition * 1_000_000_000L / hz
            val videoLuc = pos0 + ((raLoa - t0) / 1_000_000L * tv).toLong()
            val l = videoLuc - (k.bd - TuNoi.SOM_MS)                                                 // + = giọng trễ hơn mốc (người nói − 0,5 giây), L23
            synchronized(this) { lech.add(l) }
            truoc = (truoc + l / 2).coerceIn(0, 300)                                           // học dần
        } catch (_: Throwable) {}
    }

    /** Dừng khúc đang đọc; nhanh = cắt đuôi êm 40ms (L4). */
    private fun dungKhuc(nhanh: Boolean) {
        val dp = dangPhat ?: return
        dangPhat = null
        if (nhanh) {
            val tr = dp.tr
            var b = 0
            val r = object : Runnable { override fun run() {
                b++; try { tr.setVolume(amGiong * (1f - b / 4f)) } catch (_: Throwable) {}
                if (b < 4) chinh.postDelayed(this, 10) else try { tr.stop(); tr.release() } catch (_: Throwable) {}
            } }
            chinh.post(r)
        } else try { dp.tr.stop(); dp.tr.release() } catch (_: Throwable) {}
    }

    /** L12: hạ / trả tiếng gốc êm. */
    private fun haGoc(dangNoi: Boolean) {
        val dich = if (dangNoi) gocKhiNoi else gocLucIm
        if (abs(heSoHien - dich) < 0.01f) return
        heSoHien += (dich - heSoHien).coerceIn(-0.15f, 0.15f)
        TrinhPhatGoc.heSoGoc(heSoHien)
    }

    private fun ghiThongKe(lyDo: String) {
        val l = synchronized(this) { lech.toList() }
        if (l.isEmpty() && soBo == 0) { NhatKy.tt("Lồng tiếng $id: $lyDo, chưa đọc câu nào"); return }
        val tb = if (l.isEmpty()) 0 else l.sum() / l.size
        val dat = if (l.isEmpty()) 0 else l.count { abs(it) <= 200 } * 100 / l.size
        NhatKy.tt("Lồng tiếng $id: $lyDo — đo ${l.size} khúc (lệch thật TB ${tb}ms, $dat% trong ±200ms, bắt đầu sớm ${som()}ms = 500 + bù loa ${truoc}), vào giữa $soGiua, tua $soTua, " +
            "bỏ $soBo (chưa có giọng $soBoChuaCo), cắt đuôi $soCat, chờ câu trước $soCho (đọc nhanh đuổi $soDuoi), đệm giọng +${((demToi - viTriNho) / 1000).coerceAtLeast(0)}s, tạo 1 câu ~${msTaoTB}ms, " +
            "giọng $giongChon (tự động ổn định ${if (tuOnDinh) "bật" else "tắt"}, đọc tạm giọng khác $soTam khúc), rút gọn $soRutGon, tốc độ TB ${if (soToc == 0) "1" else "%.2f".format(tongToc / soToc)} tối đa ${"%.2f".format(tocMax)}, ${if (tu.isEmpty()) "giờ câu" else "giờ từng chữ"}")
    }
}

/** Âm thanh cho lồng tiếng: đọc WAV, co giãn giữ cao độ. Không dùng luồng chính → kiểm được trên máy build. */
object AmThanhLt {
    fun docWav(b: ByteArray): Pair<ShortArray, Int>? {
        val bb = ByteBuffer.wrap(b).order(ByteOrder.LITTLE_ENDIAN)
        if (b.size < 44 || String(b, 0, 4) != "RIFF") return null
        var p = 12; var hz = 24000; var kenh = 1
        while (p + 8 <= b.size) {
            val ten = String(b, p, 4); val dai = bb.getInt(p + 4)
            if (ten == "fmt ") { kenh = bb.getShort(p + 10).toInt(); hz = bb.getInt(p + 12) }
            if (ten == "data") {
                val n = minOf(dai, b.size - p - 8) / 2 / kenh
                val ra = ShortArray(n)
                for (i in 0 until n) ra[i] = bb.getShort(p + 8 + i * 2 * kenh)
                return ra to hz
            }
            p += 8 + dai + (dai and 1)
        }
        return null
    }

    /** Co giãn giữ cao độ (Sonic của media3). toc > 1 = nhanh hơn. */
    fun catLang(pcm: ShortArray, hz: Int, nguong: Int = 400): ShortArray {
        var a = 0; while (a < pcm.size && abs(pcm[a].toInt()) < nguong) a++
        if (a >= pcm.size) return pcm
        var b = pcm.size - 1; while (b > a && abs(pcm[b].toInt()) < nguong) b--
        val dem = hz * 30 / 1000
        val tu = (a - dem).coerceAtLeast(0); val den = (b + dem + 1).coerceAtMost(pcm.size)
        return if (tu == 0 && den == pcm.size) pcm else pcm.copyOfRange(tu, den)
    }

    fun coGian(pcm: ShortArray, hz: Int, toc: Float): ShortArray {
        if (abs(toc - 1f) < 0.01f) return pcm
        val s = SonicAudioProcessor()
        s.setSpeed(toc); s.setPitch(1f)
        s.configure(AudioProcessor.AudioFormat(hz, 1, androidx.media3.common.C.ENCODING_PCM_16BIT))
        s.flush(AudioProcessor.StreamMetadata.DEFAULT)
        val vao = ByteBuffer.allocateDirect(pcm.size * 2).order(ByteOrder.nativeOrder())
        vao.asShortBuffer().put(pcm); vao.limit(pcm.size * 2)
        val ra = java.io.ByteArrayOutputStream()
        fun rut() { val o = s.output; val a = ByteArray(o.remaining()); o.get(a); ra.write(a) }
        while (vao.hasRemaining()) { s.queueInput(vao); rut() }
        s.queueEndOfStream()
        var lan = 0
        while (!s.isEnded && lan++ < 1000) rut()
        s.reset()
        val by = ra.toByteArray()
        val kq = ShortArray(by.size / 2)
        ByteBuffer.wrap(by).order(ByteOrder.nativeOrder()).asShortBuffer().get(kq)
        return kq
    }

}
