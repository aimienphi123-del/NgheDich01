package com.dichsongngu.dich_song_ngu

// CẦU NỐI BẢN MÁY TÍNH: cùng tên lệnh, cùng dạng trả lời với MainActivity + CauThuVien của bản điện thoại
// (các nhánh dưới đây chép nguyên từ đó; nhánh nào khác thì ghi rõ "MÁY TÍNH").
import may.LiveMay
import android.content.Context
import android.net.Uri
import may.May
import java.io.File

class MethodCall(val method: String, private val ts: Map<String, Any?>) { @Suppress("UNCHECKED_CAST") fun <T> argument(k: String): T? = ts[k] as T? }
class Tra(private val gui: (Any?) -> Unit) { private var da = false; @Synchronized fun success(v: Any?) { if (!da) { da = true; gui(v) } } }

object CauNoi {
    private val ctx: Context get() = May.ctx
    private val chinh = android.os.Handler(android.os.Looper.getMainLooper())
    @Volatile private var banhNho: String? = null
    private fun lamMoiBanh() { banhNho = DangNhapGoogle.banh() }
    fun khoi() { DuPhongMweb.laySanBat = true; GiaiMaLink.rieng = may.GiaiMaV8::giai; ChongChan.app = ctx; TaiKhoanYt.layBanh = { banhNho }; lamMoiBanh(); NhatKy.datBatCrash(); OMang.gan(ctx) }

    private fun chayNen(r: Tra, viec: () -> Any?) { Thread { r.success(try { viec() } catch (e: Throwable) { NhatKy.loi("Việc nền", e); null }) }.start() }
    private fun chayNenLoi(r: Tra, ten: String = "YouTube", viec: () -> Map<String, Any?>) { Thread {
        val t0 = System.currentTimeMillis()
        val kq = try { viec() } catch (e: Throwable) { NhatKy.loi(ten, e); mapOf("loi" to "${e.javaClass.simpleName} ${e.message ?: ""}".take(200)) }
        val ms = System.currentTimeMillis() - t0
        if (ms >= 4000) NhatKy.tt("$ten chậm: ${ms}ms${if (kq.containsKey("loi")) " (lỗi: ${kq["loi"]})" else ""}")
        r.success(kq)
    }.start() }
    private fun aiTu(c: MethodCall) = AiDich.CauHinh(c.argument("aiLoai") ?: "openai", c.argument("aiUrl") ?: "", c.argument("aiKhoa") ?: "", c.argument("aiModel") ?: "")
    private fun giongTu(c: MethodCall) = CauHinhGiong(c.argument("gMay") ?: "heThong", c.argument("gNu") ?: "", c.argument("gNam") ?: "", c.argument("gKhoaGemini") ?: "", c.argument("gModelGemini") ?: "",
        c.argument("gKhoaEleven") ?: "", c.argument("gModelEleven") ?: "", c.argument<Boolean>("gNguDieu") ?: true, c.argument<Boolean>("gTuDoi") ?: true)
    private var ttsThu: android.speech.tts.TextToSpeech? = null
    private fun tts(xong: (android.speech.tts.TextToSpeech) -> Unit) { val t = ttsThu; if (t != null) return xong(t); ttsThu = DocDich.taoTts(ctx) { x, _ -> x?.let(xong) } }
    private var mpThu: android.media.MediaPlayer? = null; private var amCamOn: android.media.MediaPlayer? = null
    private var linkCho: String? = null
    fun nhanLink(s: String) { linkCho = s; May.bao("coLinkMoi", null) }
    /** Lưu ảnh vào Pictures/NgheDich01. */
    private fun luuAnh(ten: String, b: ByteArray): File? = if (b.isEmpty()) null else try {
        File(may.ThuMuc.chung("Pictures/NgheDich01").apply { mkdirs() }, may.ThuMuc.tenSach(ten)).let { may.ThuMuc.khongTrung(it) }.also { it.writeBytes(b); NhatKy.tt("Lưu ảnh ${it.name} (${b.size / 1024} KB)") }
    } catch (e: Throwable) { NhatKy.loi("Lưu ảnh", e); null }

    private fun thongTinMay() = "App máy tính ${System.getProperty("nghedich.ban") ?: "thử"} | ${System.getProperty("os.name")} ${System.getProperty("os.version")} | Java ${System.getProperty("java.version")}"
    /** Tìm bằng giọng nói: thu micro tới khi ngừng nói (tối đa 8 giây) rồi chép bằng Whisper (khoá Groq của người dùng). */
    private fun ngheGiong(khoa: String, nn: String): Map<String, Any?> {
        if (khoa.isBlank()) return mapOf("loi" to "Cần khoá Groq trong Cài đặt để tìm bằng giọng nói")
        val (v, dong) = may.MayTieng.thu(false); val ds = ArrayList<ShortArray>(); var im = 0; var daNoi = false
        try { for (i in 0 until 80) { val b = v.readNBytes(3200); if (b.size < 3200) break; val s = ShortArray(1600); java.nio.ByteBuffer.wrap(b).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(s); ds += s
            val m = kotlin.math.sqrt(s.sumOf { it.toDouble() * it } / 1600); if (m > 500) { daNoi = true; im = 0 } else im++; if (daNoi && im > 12) break; if (!daNoi && im > 50) break } } finally { dong() }
        if (!daNoi) return mapOf("loi" to "Không nghe thấy tiếng")
        val loi = arrayOf(""); val t = NgheWhisper.nghe(khoa, nn, "", ShortArray(ds.sumOf { it.size }).also { var o = 0; ds.forEach { d -> d.copyInto(it, o); o += d.size } }, loi)
        return if (t.isNullOrBlank()) mapOf("loi" to loi[0].ifBlank { "Không nghe rõ" }) else mapOf("chu" to t.trim())
    }

    fun xu(call: MethodCall, r: Tra) {
        when (call.method) {
            // ---------- MÁY TÍNH ----------
            "batDau" -> {
                val nguon = call.argument<String>("nguon") ?: "app"; val pd = listOf("nghe", "khoaGroq", "skill", "theLoai", "xungHo", "tuDien", "luuSrt").associateWith { k -> call.argument<String>("pd_$k") ?: "" }
                val vosk = call.argument<String>("vosk") ?: ""; val goc = call.argument<String>("goc") ?: "en"; val dich = call.argument<String>("dich") ?: "vi"
                if (DichService.dangChay) return r.success("ok")
                if (pd["nghe"] != "whisper" && !MoHinh.daCoVosk(ctx, vosk)) return r.success("canTai")
                DichService.bat(ctx, nguon, goc, vosk, dich, call.argument("cachDich") ?: "online", (call.argument<Number>("coChu") ?: 18).toFloat(), call.argument<Boolean>("docTo") ?: false, (call.argument<Number>("tocDo") ?: 1.1).toFloat(),
                    call.argument("cheDoTieng") ?: "dung", call.argument<Int>("phanTramGoc") ?: 15, (call.argument<Number>("amLuongDoc") ?: 1.0).toFloat(), if (call.argument<String>("cachDich") == "ai") aiTu(call) else null, giongTu(call), pd, 1, if (nguon == "app") android.content.Intent() else null)
                r.success("ok")
            }
            "dung" -> { DichService.tat(ctx); r.success(null) }
            "pcKhung" -> { KhungNoi.hien?.bam(call.argument("viec") ?: "", call.argument<Boolean>("bat") == true); r.success(null) }
            "dsGiongMay" -> chayNen(r) { val nn = java.util.Locale.forLanguageTag(call.argument<String>("ngonNgu") ?: "vi").language
                may.GiongDoc.ds().filter { it.locale.language == nn }.map { mapOf("ten" to it.name, "mang" to false, "chatLuong" to it.quality, "thieu" to false) } }
            "ngheThuGiong" -> {
                val g = giongTu(call); val ten = call.argument<String>("giong") ?: ""; val nn = call.argument<String>("ngonNgu") ?: "vi"; val cx = NguDieu.CamXuc.tu(call.argument<String>("camXuc"))
                val toc = (call.argument<Number>("tocDo") ?: 1.0).toFloat(); val cau = call.argument<String>("cau") ?: "Xin chào!"
                if (g.may == "heThong") tts { t -> DocDich.apGiongHeThong(t, nn, ten, cx, g.nguDieu, toc); t.speak(cau, 0, null, "thu"); r.success("ok") }
                else Thread {
                    val loi = arrayOf(""); val a = try { DocDich.tongHopMang(g, ten, cau, cx, nn, loi) } catch (e: Throwable) { NhatKy.loi("Nghe thử giọng", e); loi[0] = e.javaClass.simpleName; null }
                    if (a == null) r.success(loi[0].ifBlank { "Lỗi" }) else { val f = File(ctx.cacheDir, "thu.${a.duoi}").apply { writeBytes(a.du) }; mpThu?.release(); mpThu = DocDich.phatFile(f, DocDich.thuocTinh("giam"), toc, 1f) {}; r.success("ok") }
                }.start()
            }
            "ltDsGiong" -> chayNen(r) { may.GiongDoc.lamMoi(); LongTieng.datTiengDich(call.argument("dich")); LongTieng.dsGiongMay(ctx) }   // vừa cài giọng Windows xong thì thấy ngay
            "moLink" -> { May.moLink(call.argument("url") ?: ""); r.success(null) }
            "thuGiongDoc" -> { val nn = call.argument<String>("ngonNgu") ?: "vi"; tts { t -> t.setLanguage(java.util.Locale.forLanguageTag(nn)); t.setSpeechRate((call.argument<Number>("tocDo") ?: 1.1).toFloat())
                t.speak(if (nn == "vi") "Xin chào, đây là giọng đọc bản dịch." else "Hello, this is the translation voice.", 0, null, "thu"); r.success("ok") } }
            "caiGiongDoc" -> { May.moLink("ms-settings:speech"); r.success(null) }
            "docTu" -> { val chu = call.argument<String>("chu") ?: ""; tts { t -> t.setLanguage(java.util.Locale.forLanguageTag(call.argument<String>("ngonNgu") ?: "en")); t.setSpeechRate(0.9f); t.speak(chu.take(200), 0, null, "tu") }; r.success(null) }
            "xinThongBao", "xoayNgang", "riengBaoMat" -> r.success(null)
            "liveTrangThai" -> { val tt = TrinhPhatGoc.trangThai(); val gio = (tt["gio"] as Long).takeIf { it > 0 } ?: (System.currentTimeMillis() - HlsLive.DO_TRE_MS)
                r.success(NgheLive.moi() + mapOf("tre" to tt["tre"], "gio" to gio, "hetLive" to tt["hetLive"], "chay" to tt["chay"], "dem" to tt["dem"], "cau" to NgheLive.cauLuc(gio), "cauMoi" to NgheLive.cauMoi())) }
            "tkDangNhap" -> DangNhapGoogle.mo { kq -> lamMoiBanh(); r.success(kq) }
            "tkTrangThai" -> chayNen(r) { lamMoiBanh(); TaiKhoanYt.coDangNhap(banhNho) }
            "tkDangXuat" -> { DangNhapGoogle.dangXuat(); TaiKhoanYt.luon = false; TaiKhoanYt.thu = false; lamMoiBanh(); r.success(true) }
            "linkChiaSe" -> { r.success(linkCho); linkCho = null }
            "moYoutube" -> { val u = call.argument<String>("url")?.takeIf { it.startsWith("https://www.youtube.com/") } ?: "https://www.youtube.com/watch?v=${call.argument<String>("id") ?: ""}&t=${call.argument<Number>("giay")?.toInt() ?: 0}s"; r.success(if (May.moLink(u)) "trinhDuyet" else "loi") }
            "pgMo" -> TrinhPhatGoc.mo(ctx, call.argument("id") ?: "", call.argument<Boolean>("giu") == true) { m -> r.success(m) }
            "xemTruoc" -> chayNen(r) { TrinhPhatGoc.xemTruoc(call.argument("id") ?: "") }
            "pcThuGiaiMa" -> chayNen(r) { try { may.GiaiMaV8.thu() } catch (e: Throwable) { "hỏng $e" } }
            "xemTruocThoi" -> { TrinhPhatGoc.thoiXemTruoc(); r.success(null) }
            "pcDuPhong" -> chayNen(r) { TrinhPhatGoc.duPhong(ctx, call.argument("id") ?: "", lyDo = call.argument("lyDo") ?: "phát lỗi") }
            "pcLoi" -> { TrinhPhatGoc.baoLoi(call.argument("loi") ?: ""); r.success(null) }
            "pcNhip" -> { TrinhPhatGoc.nhip((call.argument<Number>("ms") ?: 0).toLong(), call.argument<Boolean>("chay") == true, (call.argument<Number>("toc") ?: 1).toFloat(), (call.argument<Number>("tong") ?: 0).toLong(), call.argument<Boolean>("tua") == true, call.argument<Boolean>("dem") == true)
                if (LiveMay.phien != null) { val m = (call.argument<Number>("ms") ?: 0).toLong(); val g = LiveMay.gio(m); TrinhPhatGoc.liveGio = g; TrinhPhatGoc.liveTre = if (g > 0) System.currentTimeMillis() - g else -1; TrinhPhatGoc.liveHet = LiveMay.xemHet(m) }
                r.success(null) }
            "pcLiveMo" -> chayNen(r) { mapOf("mo" to LiveMay.mo(call.argument("hls") ?: "", (call.argument<Number>("tre") ?: 30000).toLong())) }
            "pgDong" -> { TrinhPhatGoc.dong(); r.success(null) }
            "pcTrangThai" -> r.success(TrinhPhatGoc.trangThai())
            "pgLuuAnh" -> chayNen(r) { val b = call.argument<ByteArray>("anh"); val ms = (call.argument<Number>("ms") ?: 0).toLong()
                val f = b?.let { luuAnh("${call.argument<String>("id") ?: "video"}-${LuuPhuDe.gio(ms).replace(':', '-').substringBefore(',')}.png", it) }; if (f == null) mapOf("loi" to "anhHong") else mapOf("uri" to f.toURI().toString(), "ok" to true) }
            "anhXem", "anhChiaSe" -> { val u = call.argument<String>("uri") ?: ""; if (u.startsWith("file:")) May.moTep(Uri.parse(u).tep()); r.success(null) }
            "luuAnh" -> chayNen(r) { if (luuAnh(call.argument<String>("ten") ?: "anh.png", call.argument<ByteArray>("byte") ?: ByteArray(0)) != null) "ok" else "loi" }
            "mangDiDong" -> r.success(false)
            "phatAm" -> chayNen(r) { val b = call.argument<ByteArray>("byte") ?: ByteArray(0); if (b.isEmpty()) "khong" else { val f = File(ctx.cacheDir, "tieng_cam_on.mp3").apply { writeBytes(b) }; amCamOn?.release()
                amCamOn = android.media.MediaPlayer().apply { setDataSource(f.path); setOnPreparedListener { it.start() }; setOnCompletionListener { it.release() }; prepareAsync() }; "ok" } }
            "dungAm" -> { amCamOn?.release(); amCamOn = null; r.success(true) }
            "taiXoa" -> r.success(TaiVideo.xoa(ctx, call.argument("uri") ?: ""))
            "tvXinQuyen" -> r.success(true)
            "pcThemThuMuc" -> { ThuVien.themThuMuc(ctx, call.argument("duong") ?: ""); r.success(null) }
            "pcMoTep" -> { val u = call.argument<String>("uri") ?: ""; if (u.startsWith("file:")) May.moTep(Uri.parse(u).tep()); r.success(null) }
            "riengCoVanTay" -> r.success(false)
            "riengVanTay" -> r.success("loi")
            "riengThem" -> { val u = Uri.parse(call.argument<String>("uri") ?: ""); chayNen(r) { KetRieng.them(ctx, u, call.argument("ten") ?: "video.mp4") { x -> x.tep().delete() } } }
            "pgKhaNang" -> { NguonYoutube.mayHdr = false; r.success(mapOf("hdr10" to false, "hlg" to false, "hdr10p" to false, "dv" to false, "dvGiai" to false, "dolby" to true, "atmos" to false, "dts" to true, "dtsMem" to false, "dolbyMem" to false, "truehd" to true, "dvHdr" to false)) }
            "pcNgheGiong" -> chayNen(r) { ngheGiong(call.argument("khoa") ?: "", call.argument("ngonNgu") ?: "vi") }
            "pcNhanLink" -> { nhanLink(call.argument("link") ?: ""); r.success(null) }
            "pcThoat" -> { r.success(null); Chot.tat() }
            // ---------- như bản điện thoại (MainActivity) ----------
        "dangChay" -> r.success(DichService.dangChay)
        "datCoChu" -> { DichService.ban?.datCo((call.argument<Double>("coChu") ?: 18.0).toFloat()); r.success(null) }
        "trangThaiMoHinh" -> r.success(MoHinh.trangThai(ctx, call.argument("vosk")!!, call.argument("goc")!!, call.argument("dich")!!))
        "taiMoHinh" -> { MoHinh.tai(ctx, call.argument("vosk")!!, call.argument("goc")!!, call.argument("dich")!!); r.success(null) }
        "thongTinMay" -> r.success(thongTinMay())
        "datDoc" -> { DichService.ban?.datDoc(call.argument<Boolean>("docTo") ?: false, (call.argument<Double>("tocDo") ?: 1.1).toFloat()); r.success(null) }
        "thuAi" -> chayNen(r) {
            val loi = arrayOf(""); val maLoi = intArrayOf(0)
            var ch = aiTu(call); var moHinhMoi: String? = null
            val cau = call.argument("cau") ?: ""; val nc = listOf(call.argument<String>("nguCanh") ?: "")
            val goc = call.argument("goc") ?: "en"; val dich = call.argument("dich") ?: "vi"
            val t0 = System.currentTimeMillis()
            var kq = AiDich.dich(ch, cau, nc, goc, dich, loi, maLoi)
            if (kq == null && maLoi[0] == 404) AiDich.timThayThe(ch)?.let { moi ->
                moHinhMoi = moi; ch = ch.copy(model = moi); kq = AiDich.dich(ch, cau, nc, goc, dich, loi, maLoi)
            }
            val (cx, chu) = if (kq != null) NguDieu.tachCamXuc(kq!!) else NguDieu.CamXuc.BINH_THUONG to ""
            mapOf("ok" to (kq != null), "kq" to (if (kq != null) chu else loi[0]), "camXuc" to cx.ma,
                "ms" to (System.currentTimeMillis() - t0), "moHinhMoi" to moHinhMoi, "nho" to NguDieu.laNho(ch.model))
        }
        "layTron" -> r.success(DichService.ban?.layTron())
        "datTron" -> { DichService.ban?.datTron(call.argument<Double>("goc")?.toFloat(), call.argument<Double>("doc")?.toFloat()); r.success(null) }
        "thuPhienDich" -> chayNen(r) {
            val ch0 = aiTu(call); var ch = ch0; var moHinhMoi: String? = null
            val he = PhienDich.dienSkill(call.argument("pd_skill") ?: "", "en", call.argument("dich") ?: "vi", call.argument("pd_theLoai") ?: "", call.argument("pd_xungHo") ?: "")
            val nd = PhienDich.noiDung(call.argument("cau") ?: "", emptyList(), emptyMap(), call.argument("pd_tuDien") ?: "", false)
            val loi = arrayOf(""); val maLoi = intArrayOf(0); val t0 = System.currentTimeMillis()
            var tho = AiDich.goiTho(ch, he, nd, loi, maLoi)
            if (tho == null && maLoi[0] == 404) AiDich.timThayThe(ch)?.let { moi -> moHinhMoi = moi; ch = ch.copy(model = moi); tho = AiDich.goiTho(ch, he, nd, loi, maLoi) }
            val kq = tho?.let { PhienDich.docKetQua(it) }
            mapOf("ok" to (kq != null), "dich" to (kq?.dich ?: loi[0].ifBlank { "AI trả lời không đúng dạng" }), "conLai" to (kq?.conLai ?: ""),
                "camXuc" to (kq?.camXuc?.ma ?: ""), "ms" to (System.currentTimeMillis() - t0), "moHinhMoi" to moHinhMoi, "nho" to NguDieu.laNho(ch.model))
        }
        "soThuatNgu" -> {
            val so = SoThuatNgu.doc(ctx, call.argument("goc") ?: "en", call.argument("dich") ?: "vi")
            r.success(so.tatCa().map { mapOf("goc" to it.goc, "dich" to it.dich, "lan" to it.lan) })
        }
        "xoaThuatNgu" -> {
            val g = call.argument<String>("goc") ?: "en"; val d = call.argument<String>("dich") ?: "vi"
            val so = SoThuatNgu.doc(ctx, g, d); val muc = call.argument<String>("muc")
            if (muc == null) so.xoaHet() else so.xoa(muc)
            SoThuatNgu.luu(ctx, g, d, so); NhatKy.tt("Xoá thuật ngữ: ${if (muc == null) "tất cả" else "1 mục"}, còn ${so.size}")
            r.success(so.size)
        }
        "phuDeCuoi" -> {
            val p = ctx.getSharedPreferences("phu_de", 0)
            r.success(p.getString("cuoi", null)?.let { mapOf("cho" to it, "soCau" to p.getInt("soCau", 0)) })
        }
        "thuWhisper" -> chayNen(r) {
            // thử khoá Groq cho phần nghe: gửi 1 giây im lặng, chỉ cần máy chủ nhận khoá
            val loi = arrayOf(""); val van = NgheWhisper.nghe(call.argument("khoa") ?: "", "en", "", ShortArray(16000), loi)
            mapOf("ok" to (van != null), "loi" to loi[0])
        }
        "moHinhDaSua" -> {
            val p = ctx.getSharedPreferences("ai_sua", 0)
            r.success(if (p.contains("model")) mapOf("url" to p.getString("url", ""), "model" to p.getString("model", "")).also { p.edit().clear().apply() } else null)
        }
        "dsGiongEleven" -> chayNen(r) { val (ds, loi) = GiongMang.dsGiongEleven(call.argument("khoa") ?: ""); mapOf("ds" to ds, "loi" to loi) }
        "dsMoHinhAi" -> chayNen(r) { val (ds, loi) = AiDich.dsMoHinh(aiTu(call)); mapOf("ds" to ds, "loi" to loi) }
        "nhatKy" -> r.success(NhatKy.noiDung())
        "layPhuDeYoutube" -> chayNen(r) {
            PhuDeYoutube.choGiaoDien(PhuDeYoutube.lay(call.argument("link") ?: "", call.argument("goc") ?: "en", java.io.File(ctx.cacheDir, "phude_yt")))
        }
        "batDauDichBai" -> chayNen(r) {
            val bd = call.argument<List<Number>>("bd") ?: emptyList(); val kt = call.argument<List<Number>>("kt") ?: emptyList()
            val chu = call.argument<List<String>>("chu") ?: emptyList()
            val doan = (0 until minOf(bd.size, kt.size, chu.size)).map { PhuDeYoutube.Doan(bd[it].toLong(), kt[it].toLong(), chu[it]) }
            val nha = (call.argument<List<Map<String, Any?>>>("nha") ?: emptyList()).map {     // 1.6.4: mỗi phần tử là một làn của khu AI
                fun so(k: String) = (it[k] as? Number)?.toInt() ?: 0
                ChiaViec.Lan(it["ten"] as? String ?: "AI", AiDich.CauHinh(it["loai"] as? String ?: "openai", it["url"] as? String ?: "",
                    it["khoa"] as? String ?: "", it["model"] as? String ?: ""), so("hang").coerceIn(1, 2), so("rpm"), so("tpm"), so("rpd"))
            }.filter { it.ch.coDu }.distinctBy { it.ten }
            ChayDichBai.batDau(ctx, call.argument("id") ?: "", call.argument("goc") ?: "en", call.argument("dich") ?: "vi", doan, nha,
                call.argument("skill") ?: "", call.argument("skillLuot") ?: "", call.argument("theLoai") ?: "", call.argument("xungHo") ?: "", call.argument("tuDien") ?: "", call.argument<Boolean>("tuNhan") ?: false)
        }
        "demTiengLa" -> chayNen(r) {      // 1.9.17 NT-B: video tiếng đích có câu nào là tiếng khác không
            val bd = call.argument<List<Number>>("bd") ?: emptyList(); val kt = call.argument<List<Number>>("kt") ?: emptyList(); val chu = call.argument<List<String>>("chu") ?: emptyList()
            ChayDichBai.demTiengLa((0 until minOf(bd.size, kt.size, chu.size)).map { PhuDeYoutube.Doan(bd[it].toLong(), kt[it].toLong(), chu[it]) }, call.argument("goc") ?: "en", call.argument("dich") ?: "vi")
        }
        "tienDoDichBai" -> r.success(ChayDichBai.tienDo())
        "layBanDich" -> chayNen(r) { ChayDichBai.banDich(ctx, call.argument("id") ?: "", call.argument("goc") ?: "en", call.argument("dich") ?: "vi") }
        "dungDichBai" -> { ChayDichBai.dung(); r.success(null) }
        "uuTienDichBai" -> { ChayDichBai.uuTien(call.argument("id") ?: "", (call.argument<Number>("ms") ?: 0).toLong()); r.success(null) }
        // ---- 1.6.5: YouTube trong app (NewPipe Extractor) + trình phát không quảng cáo ----
        "ytTimLoc" -> chayNenLoi(r, ten = "ytTimLoc", viec = { NguonYoutube.timLoc(call.argument("q") ?: "", call.argument<Map<String, Any?>>("loc"), call.argument("trang")) })
        "ytAnhTua" -> chayNenLoi(r, ten = "ytAnhTua", viec = { NguonYoutube.anhTua(call.argument("id") ?: "") })
        // 1.9.11: tải phụ đề video đang xem ra tệp .srt trong Download/NgheDich01
        "luuSrtTep" -> chayNenLoi(r, ten = "luuSrtTep") {
            val ten = (call.argument<String>("ten") ?: "phu-de").replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().take(80).ifEmpty { "phu-de" } + ".srt"
            val tam = java.io.File(ctx.cacheDir, "xuat_phude.srt"); tam.writeText(call.argument<String>("noiDung") ?: "")
            val noi = LuuPhuDe.xuatRaDownload(ctx, tam, ten); tam.delete()
            if (noi == null) mapOf("loi" to "khongLuu") else mapOf("noi" to noi)
        }
        "ytTim" -> chayNenLoi(r, ten = "ytTim", viec = { NguonYoutube.timKiem(call.argument("q") ?: "", call.argument("trang")).let { t -> mapOf("muc" to t.muc.map { it.map() }, "tiep" to t.tiep) } })
        "ytThinhHanh" -> chayNenLoi(r, ten = "ytThinhHanh", viec = { NguonYoutube.thinhHanh(call.argument("trang")).let { t -> mapOf("muc" to t.muc.map { it.map() }, "tiep" to t.tiep) } })
        "ytGoiY" -> chayNenLoi(r) { mapOf("ds" to NguonYoutube.goiY(call.argument("q") ?: "").take(8)) }
        "tatNhatKy" -> { NhatKy.tat(); r.success(true) }
        // 1.7.7 xem live: nghe + dịch trước, khớp câu theo giờ thật đang chiếu
        "liveBat" -> {
            val ai = call.argument<String>("aiKhoa")?.takeIf { it.isNotBlank() }?.let {
                AiDich.CauHinh(call.argument<String>("aiLoai") ?: "openai", call.argument<String>("aiUrl") ?: "", it, call.argument<String>("aiModel") ?: "") }
            NgheLive.batDau(ctx, NgheLive.CauHinh(call.argument<String>("hls") ?: "", call.argument<String>("goc") ?: "en", call.argument<String>("dich") ?: "vi",
                call.argument<String>("pd_khoaGroq") ?: "", ai, call.argument<String>("pd_skill") ?: "", call.argument<String>("pd_tuDien") ?: "",
                khoaGemini = call.argument<String>("khoaGemini") ?: "", nguon = call.argument<String>("nguonNghe") ?: "",
                quayVe = call.argument<Boolean>("quayVe") ?: true, vosk = call.argument<String>("vosk") ?: "",
                thuMucVosk = MoHinh.thuMucVosk(ctx, call.argument<String>("vosk") ?: "_").absolutePath))
            r.success(NgheLive.trangThai)
        }
        "liveDung" -> { NgheLive.dung(); r.success(true) }
        // 1.7.8 nguồn nghe dự phòng
        "liveNguon" -> { NgheLive.doiNguon(call.argument<String>("nguonNghe") ?: "", call.argument<Boolean>("quayVe") ?: true); r.success(true) }
        "liveTaiGoi" -> { val v = call.argument<String>("vosk") ?: ""; MoHinh.taiChiVosk(ctx, v) { NgheLive.nguonSanSang(ctx, "may") }; r.success(true) }
        "liveGoiTt" -> r.success(mapOf("dangTai" to MoHinh.dangTai, "phanTram" to MoHinh.phanTram, "loi" to MoHinh.loi,
            "daCo" to MoHinh.daCoVosk(ctx, call.argument<String>("vosk") ?: "_")))
        "liveDoc" -> { NgheLive.doc(ctx, call.argument<String>("cau") ?: ""); r.success(true) }
        "liveNgungDoc" -> { NgheLive.ngungDoc(); r.success(true) }
        // 1.7.6 đăng nhập Google
        "tkThongTin" -> { lamMoiBanh(); chayNen(r) { DangNhapGoogle.layThongTin() } }
        "tkKenh" -> { lamMoiBanh(); chayNen(r) { DangNhapGoogle.layKenh() } }
        "tkCheDo" -> { TaiKhoanYt.luon = call.argument<Boolean>("luon") == true; lamMoiBanh(); r.success(true) }
        "tkThu" -> { TaiKhoanYt.thu = call.argument<Boolean>("bat") == true; lamMoiBanh(); r.success(true) }
        "ytKhoiDong" -> chayNen(r) { NguonYoutube.khoiDong(); true }
        "ytChuanBi" -> chayNen(r) { NguonYoutube.chuanBi(call.argument("id") ?: ""); true }
        "ytThongTin" -> chayNenLoi(r, ten = "ytThongTin", viec = { NguonYoutube.thongTin(call.argument("id") ?: "") })
        "ytLienQuan" -> chayNenLoi(r, ten = "ytLienQuan", viec = { mapOf("muc" to LienQuanNhe.lienQuanNhe(call.argument("id") ?: "").map { it.map() }) })
        "ytKenh" -> chayNenLoi(r, ten = "ytKenh", viec = { NguonYoutube.kenh(call.argument("url") ?: "", call.argument("trang")) })
        "ytTheKenh" -> chayNenLoi(r, ten = "ytTheKenh", viec = { NguonYoutube.theKenh(call.argument("ma") ?: "", call.argument("trang")) })
        "ytDanhSach" -> chayNenLoi(r) { NguonYoutube.danhSachPhat(call.argument("url") ?: "", call.argument("trang")) }
        "ytThich" -> chayNenLoi(r) { NguonYoutube.thichKhong(call.argument("id") ?: "") ?: mapOf("loi" to "không có") }
        "dichTieuDe" -> chayNenLoi(r) {
            val ds = call.argument<List<String>>("ds") ?: emptyList()
            val kq = ArrayList<String>()
            for (lo in ds.chunked(20)) {
                val gop = BoDich.dichOnline(lo.joinToString("\n") { it.replace('\n', ' ') }, "", "auto", call.argument<String>("dich") ?: "vi")?.lines()?.map { it.trim() }?.filter { it.isNotEmpty() }
                if (gop != null && gop.size == lo.size) kq += gop else kq += lo.map { "" }
            }
            mapOf("ds" to kq)
        }
        "ltBat" -> { LongTieng.batDau(ctx, call.argument("id") ?: "", call.argument("goc") ?: "en", call.argument("dich") ?: "vi"); r.success(true) }
        "ltTat" -> { LongTieng.dung("người dùng tắt"); r.success(true) }
        "ltTrangThai" -> r.success(LongTieng.trangThai())
        "ltNgheThu" -> { LongTieng.datTiengDich(call.argument("dich")); LongTieng.ngheThu(ctx, call.argument<String>("giong") ?: LongTieng.giongChon) { loi -> r.success(loi) } }   // "" = được
        "ltCauHinh" -> {
            call.argument<String>("giong")?.let { LongTieng.datGiong(it) }
            call.argument<List<String>>("vong")?.let { LongTieng.vongDat = it }
            call.argument<Boolean>("tuOnDinh")?.let { LongTieng.tuOnDinh = it }
            LongTieng.datKhoa(call.argument("khoaGem"), call.argument("khoaEl"))
            call.argument<String>("modelGem")?.let { LongTieng.modelGem = it }
            call.argument<Number>("toc")?.let { LongTieng.tocGiong = it.toFloat().coerceIn(0.8f, 1.2f) }
            call.argument<Number>("amGiong")?.let { LongTieng.amGiong = it.toFloat().coerceIn(0f, 1f) }
            call.argument<Number>("gocNoi")?.let { LongTieng.gocKhiNoi = it.toFloat().coerceIn(0f, 1f) }
            call.argument<Number>("gocIm")?.let { LongTieng.gocLucIm = it.toFloat().coerceIn(0f, 1f) }
            r.success(true)
        }
        "pgDoNet" -> { NguonYoutube.caoChon = call.argument<Number>("cao")?.toInt() ?: 0; r.success(null) }      // A6 (giao diện mở lại đúng chỗ)
        "dichChu" -> chayNenLoi(r) {      // 1.7.3 B5/B10/B11: dịch mô tả, bình luận, một từ (Google Dịch online)
            val chu = call.argument<String>("chu") ?: ""
            mapOf("kq" to (if (chu.isBlank()) "" else BoDich.dichOnline(chu, "", call.argument("goc") ?: "auto", call.argument("dich") ?: "vi") ?: ""))
        }
        "aiViet" -> chayNenLoi(r) {
            val loi = arrayOf("")
            val kq = AiDich.goiTho(aiTu(call), call.argument("he") ?: "", call.argument("nd") ?: "", loi, null, call.argument<Number>("toiDa")?.toInt() ?: 900)
            if (kq == null) mapOf("loi" to loi[0].ifEmpty { "AI không trả lời" }) else mapOf("kq" to kq)
        }
        "ytBinhLuan" -> chayNenLoi(r) { NguonYoutube.binhLuan(call.argument("id") ?: "", call.argument("trang")) }
        "taiBatDau" -> r.success(TaiVideo.batDau(ctx, call.argument("id") ?: "", call.argument("loai") ?: "video", call.argument("ten") ?: ""))
        "taiHuy" -> { TaiVideo.huy(call.argument("ma") ?: ""); r.success(null) }
        "taiTienDo" -> r.success(TaiVideo.tienDo())
        "dsBanDich" -> chayNen(r) { (ChayDichBai.thuMuc(ctx).listFiles() ?: emptyArray()).filter { it.name.endsWith(".json") }
            .map { mapOf("ten" to it.name, "id" to it.name.take(11), "byte" to it.length(), "sua" to it.lastModified()) } }
        "xoaBanDich" -> chayNen(r) {
            val dsTen = call.argument<List<String>>("ds") ?: emptyList(); var byte = 0L; var n = 0
            for (t in dsTen) { val f = java.io.File(ChayDichBai.thuMuc(ctx), t); if (!t.contains('/') && f.isFile) { val b = f.length(); if (f.delete()) { byte += b; n++ } } }
            NhatKy.tt("Tự dọn: xoá $n bản dịch, ${byte / 1024} KB"); mapOf("so" to n, "byte" to byte)
        }
        "maHoaKhoa" -> r.success(KhoKhoa.maHoa(call.argument<String>("v") ?: ""))     // 1.6.14 E
        "giaiMaKhoa" -> r.success(KhoKhoa.giaiMa(call.argument<String>("v") ?: ""))   // 1.6.14 E
            // ---------- như bản điện thoại (CauThuVien) ----------
            "tvCoQuyen" -> r.success(ThuVien.coQuyen(ctx))
            "tvThuMuc" -> chayNen(r) { ThuVien.thuMuc(ctx) }
            "tvVideo" -> chayNen(r) { ThuVien.video(ctx, call.argument<String>("thuMuc")) }
            "tepDangKy" -> r.success(KhoTep.dangKy(ctx, call.argument("uri") ?: "", call.argument("ten") ?: "", call.argument("nhan") ?: ""))
            "tepDsNhan" -> r.success(KhoTep.dsNhan(ctx, call.argument("nhan") ?: ""))
            // ---- dịch file ----
            "tepDich" -> {
                val id = call.argument<String>("id") ?: ""
                val t = KhoTep.lay(ctx, id)
                if (t == null) r.success("khongThayFile")
                else chayNen(r) { NgheTep.batDau(ctx, id, KhoTep.linkPhat(ctx, t), (call.argument<Number>("ms") ?: 0).toLong(), call.argument("khoa") ?: "", call.argument("dich") ?: "vi"); "ok" }
            }
            "tepDichDung" -> { NgheTep.dung(); r.success(null) }
            "tepDichUuTien" -> { NgheTep.uuTien(call.argument("id") ?: "", (call.argument<Number>("ms") ?: 0).toLong()); r.success(null) }
            "tepDichTT" -> r.success(NgheTep.tt)
            // ---- ổ mạng ----
            "omDs" -> r.success(OMang.dsMay(ctx).map { mapOf("ten" to it.ten, "host" to it.host, "user" to it.user) })
            "omThem" -> chayNen(r) { OMang.them(ctx, call.argument("diaChi") ?: "", call.argument("user") ?: "", call.argument("matKhau") ?: "", call.argument("ten") ?: "") }
            "omXoa" -> { OMang.xoaMay(ctx, call.argument("host") ?: ""); r.success(null) }
            "omQuet" -> chayNen(r) { OMang.quet() }
            "omMo" -> chayNen(r) { OMang.ds(call.argument("host") ?: "", call.argument("duong") ?: "") }
            // ---- Riêng tư ----
            "riengCoPin" -> r.success(KetRieng.coPin(ctx))
            "riengDatPin" -> chayNen(r) { KetRieng.datPin(ctx, call.argument("pin") ?: "") }
            "riengThuPin" -> chayNen(r) { KetRieng.thuPin(ctx, call.argument("pin") ?: "") }
            "riengKhoa" -> { KetRieng.khoaLai(); r.success(null) }
            "riengChoPin" -> r.success(KetRieng.choPin(ctx))
            "riengMo" -> r.success(KetRieng.mo)
            "riengDs" -> chayNen(r) { KetRieng.dsMap(ctx).map { m -> m + ("anh" to MayChu.dangKy("r/a/${m["id"]}") { KetRieng.nguonAnh(ctx, m["id"] as String) }) } }
            "riengTienDo" -> r.success(KetRieng.tienDo)
            "riengXoa" -> chayNen(r) { KetRieng.xoa(ctx, call.argument("id") ?: ""); true }
            "riengDuaRa" -> chayNen(r) { KetRieng.duaRa(ctx, call.argument("id") ?: "") }
            "riengPhat" -> r.success(KhoTep.dangKy(ctx, "rieng:" + (call.argument<String>("id") ?: ""), call.argument("ten") ?: "", "Riêng tư"))
            // ---- giải mã, HDR ----
            "pgUuTienHdr" -> { NguonYoutube.uuTienHdr = call.argument<Boolean>("co") != false; r.success(null) }
            // ---- TV ----
            "tvTim" -> { TruyenTv.tim(ctx); r.success(TruyenTv.coMangNha(ctx)) }
            "tvDungTim" -> { TruyenTv.dungTim(); r.success(null) }
            "tvDs" -> r.success(TruyenTv.dsMap())
            "tvPhat" -> chayNen(r) {
                val ma = call.argument<String>("ma") ?: ""
                val loai = TruyenTv.ds[ma]?.loai ?: return@chayNen "khongThay"
                val id = call.argument<String>("id") ?: ""
                val ms = (call.argument<Number>("ms") ?: 0).toLong()
                val l = TruyenTv.chuanBi(ctx, loai, id, call.argument("goc") ?: "en", call.argument("dich") ?: "vi", call.argument<Boolean>("phuDe") != false, ms) ?: return@chayNen "khongPhatDuoc"
                TruyenTv.phat(ma, call.argument("ten") ?: "", l, ms)
            }
            "tvLenh" -> { TruyenTv.lenh(call.argument("lenh") ?: "", (call.argument<Number>("ms") ?: 0).toLong()); r.success(null) }
            "tvNgat" -> { TruyenTv.ngat(); r.success(null) }
            "tvTrangThai" -> r.success(TruyenTv.trangThai())
            else -> { NhatKy.loi("Lõi máy tính chưa có lệnh ${call.method}"); r.success(null) }
        }
    }
}
object Chot { fun tat() { try { if (DichService.dangChay) { DichService.tat(May.ctx); Thread.sleep(800) } } catch (_: Throwable) {}; try { LongTieng.dung("tắt app"); TruyenTv.ngat(); may.TrinhDuyet.tat(); may.MayTieng.tat() } catch (_: Throwable) {}; Runtime.getRuntime().halt(0) } }
