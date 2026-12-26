@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.media

import javax.sound.sampled.AudioFormat as Dang
import javax.sound.sampled.AudioSystem
import javax.sound.sampled.SourceDataLine

class AudioAttributes { class Builder { fun setUsage(i: Int) = this; fun setContentType(i: Int) = this; fun build() = AudioAttributes() }
    companion object { const val USAGE_MEDIA = 1; const val USAGE_ALARM = 4; const val USAGE_GAME = 14; const val USAGE_UNKNOWN = 0; const val CONTENT_TYPE_SPEECH = 1; const val CONTENT_TYPE_SONIFICATION = 4 } }
class AudioFormat(val hz: Int) { class Builder { private var h = 24000; fun setEncoding(i: Int) = this; fun setSampleRate(i: Int) = apply { h = i }; fun setChannelMask(i: Int) = this; fun build() = AudioFormat(h) }
    companion object { const val ENCODING_PCM_16BIT = 2; const val CHANNEL_OUT_MONO = 4; const val CHANNEL_IN_MONO = 16 } }
class PlaybackParams { var toc = 1f; fun setSpeed(f: Float) = apply { toc = f }; fun setPitch(f: Float) = this }
class AudioTimestamp { @JvmField var framePosition = 0L; @JvmField var nanoTime = 0L }

class AudioTrack private constructor(private val hz: Int) {
    class Builder {
        private var h = 24000
        fun setAudioAttributes(a: AudioAttributes) = this
        fun setAudioFormat(f: AudioFormat) = apply { h = f.hz }
        fun setTransferMode(i: Int) = this
        fun setBufferSizeInBytes(i: Int) = this
        fun build() = AudioTrack(h)
    }
    companion object {
        const val MODE_STATIC = 0; const val PLAYSTATE_STOPPED = 1; const val PLAYSTATE_PAUSED = 2; const val PLAYSTATE_PLAYING = 3
        const val STATE_INITIALIZED = 1
        /** Máy không có loa / loa bận: vẫn chạy đúng giờ nhưng không ra tiếng (không làm hỏng việc xếp câu). */
        @Volatile var khongLoa = false
    }
    val state = STATE_INITIALIZED
    val soMau get() = pcm.size
    @Volatile var playState = PLAYSTATE_STOPPED; private set
    private var pcm = ShortArray(0); private var dau = 0
    @Volatile private var am = 1f
    @Volatile private var dong: SourceDataLine? = null
    @Volatile private var luot = 0
    private var ngheLuc = 0L; private var ngheMau = 0                // đồng hồ thay thế khi không có loa
    fun write(b: ShortArray, tu: Int, n: Int): Int { pcm = b.copyOfRange(tu, tu + n); return n }
    fun setVolume(v: Float): Int { am = v.coerceIn(0f, 1f); return 0 }
    /** Đọc nhanh thêm để đuổi kịp: co giãn giữ cao độ rồi mới phát. */
    var playbackParams = PlaybackParams(); set(p) { field = p; nhanh = p.toc }
    private var nhanh = 1f
    private var ra = ShortArray(0)
    @Synchronized fun play() {
        if (playState == PLAYSTATE_PLAYING) return
        val cu = playState; playState = PLAYSTATE_PLAYING
        val d = dong
        if (cu == PLAYSTATE_PAUSED && d != null) { d.start(); return }
        if (cu == PLAYSTATE_PAUSED && khongLoa) { ngheLuc = System.nanoTime(); return }
        val minh = ++luot
        ngheLuc = System.nanoTime(); ngheMau = dau
        ra = pcm.copyOfRange(dau, pcm.size).let { if (nhanh != 1f) com.dichsongngu.dich_song_ngu.AmThanhLt.coGian(it, hz, nhanh) else it }
        Thread({ chay(minh) }, "loa").apply { isDaemon = true; priority = Thread.MAX_PRIORITY }.start()
    }
    private fun chay(minh: Int) {
        val l = try {
            val f = Dang(hz.toFloat(), 16, 1, true, false)
            AudioSystem.getSourceDataLine(f).apply { open(f, hz * 2 * 60 / 1000 / 2 * 2) }             // đệm 60ms: dừng / hạ tiếng kịp
        } catch (e: Throwable) { if (!khongLoa) com.dichsongngu.dich_song_ngu.NhatKy.loi("Mở loa", e); khongLoa = true; return }
        khongLoa = false
        synchronized(this) { if (minh != luot || playState == PLAYSTATE_STOPPED) { l.close(); return }; dong = l; if (playState == PLAYSTATE_PLAYING) l.start() }
        val lo = hz / 100; val b = ByteArray(lo * 2); var p = 0; var amHien = am
        while (p < ra.size && minh == luot) {
            val n = minOf(lo, ra.size - p); val amDich = am
            for (i in 0 until n) { val v = amHien + (amDich - amHien) * i / n; val s = (ra[p + i] * v).toInt(); b[i * 2] = s.toByte(); b[i * 2 + 1] = (s shr 8).toByte() }
            amHien = amDich
            if (playState == PLAYSTATE_PAUSED) { Thread.sleep(5); continue }
            l.write(b, 0, n * 2); p += n
        }
        if (minh == luot) try { l.drain() } catch (_: Throwable) {}
        if (minh == luot) xong = true
    }
    @Volatile private var xong = false
    var playbackHeadPosition: Int
        set(m) { dau = m.coerceIn(0, pcm.size) }
        get() {
        if (xong) return pcm.size
        val l = dong
        if (l != null) return (dau + (l.longFramePosition * nhanh).toInt()).coerceIn(dau, pcm.size)
        if (!khongLoa) return dau
        if (playState == PLAYSTATE_PLAYING) return (ngheMau + (System.nanoTime() - ngheLuc) / 1_000_000L * hz / 1000 * nhanh).toInt().coerceAtMost(pcm.size)
        return ngheMau
    }
    fun getTimestamp(t: AudioTimestamp): Boolean {
        val l = dong ?: return false
        val f = l.longFramePosition; if (f <= 0) return false
        t.framePosition = f; t.nanoTime = System.nanoTime(); return true
    }
    @Synchronized fun pause() { if (playState != PLAYSTATE_PLAYING) return; if (khongLoa) ngheMau = playbackHeadPosition; playState = PLAYSTATE_PAUSED; dong?.stop() }
    @Synchronized fun stop() { luot++; playState = PLAYSTATE_STOPPED; dong?.let { try { it.stop(); it.flush() } catch (_: Throwable) {} } }
    @Synchronized fun release() { stop(); dong?.let { l -> dong = null; Thread { try { l.close() } catch (_: Throwable) {} }.start() } }
}

class AudioFocusRequest { class Builder(loai: Int) { fun setAudioAttributes(a: AudioAttributes) = this; fun build() = AudioFocusRequest() } }
/** Âm lượng: MUSIC = tiếng các app khác, ALARM = giọng dịch của app này (0–100). */
class AudioManager {
    companion object { const val STREAM_MUSIC = 3; const val STREAM_ALARM = 4; const val AUDIOFOCUS_GAIN_TRANSIENT = 2; const val AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK = 3; const val AUDIOFOCUS_REQUEST_GRANTED = 1
        @Volatile var giongDich = 100 }
    private var nho = false; private var dungGiup = false
    fun getStreamMaxVolume(l: Int) = 100
    fun getStreamVolume(l: Int) = if (l == STREAM_ALARM) giongDich else may.MayTieng.amKhac()
    fun setStreamVolume(l: Int, v: Int, c: Int) { if (l == STREAM_ALARM) giongDich = v.coerceIn(0, 100) else may.MayTieng.datAmKhac(v.coerceIn(0, 100)) }
    val isMusicActive: Boolean get() = may.MayTieng.dangPhat()
    private var truoc = -1; private var loaiXin = 0
    fun requestAudioFocus(y: AudioFocusRequest): Int { if (may.MayTieng.dangPhat()) { may.MayTieng.phimPhat(); dungGiup = true }; return AUDIOFOCUS_REQUEST_GRANTED }
    fun abandonAudioFocusRequest(y: AudioFocusRequest): Int { dungGiup = false; return 1 }
    fun dispatchMediaKeyEvent(e: android.view.KeyEvent) { if (e.action == android.view.KeyEvent.ACTION_DOWN) may.MayTieng.phimPhat() }
}
/** Phát tệp WAV / MP3 ngắn (giọng đọc). */
class MediaPlayer {
    private var f = ""; private var am = 1f; private var tr: AudioTrack? = null
    private var chuanBi: ((MediaPlayer) -> Unit)? = null; private var xong: ((MediaPlayer) -> Unit)? = null; private var loi: ((MediaPlayer, Int, Int) -> Boolean)? = null
    private val chinh = android.os.Handler(android.os.Looper.getMainLooper())
    @Volatile private var bo = false
    val audioSessionId = 0
    var playbackParams = PlaybackParams()
    val isPlaying: Boolean get() = tr?.playState == AudioTrack.PLAYSTATE_PLAYING
    fun setAudioAttributes(a: AudioAttributes) {}
    fun setDataSource(d: String) { f = d }
    fun setVolume(a: Float, b: Float) { am = a }
    fun setOnPreparedListener(v: (MediaPlayer) -> Unit) { chuanBi = v }
    fun setOnCompletionListener(v: (MediaPlayer) -> Unit) { xong = v }
    fun setOnErrorListener(v: (MediaPlayer, Int, Int) -> Boolean) { loi = v }
    fun prepare() { val b = java.io.File(f).readBytes(); val w = if (b.size > 4 && String(b, 0, 4) == "RIFF") b else may.AmThanh.mp3Wav(b) ?: throw Exception("âm thanh hỏng")
        val (pcm, hz) = com.dichsongngu.dich_song_ngu.AmThanhLt.docWav(w) ?: throw Exception("âm thanh lạ")
        tr = AudioTrack.Builder().setAudioFormat(AudioFormat.Builder().setSampleRate(hz).build()).build().also { it.write(pcm, 0, pcm.size) } }
    fun prepareAsync() { Thread { try { prepare(); chinh.post { if (!bo) chuanBi?.invoke(this) } } catch (e: Throwable) { chinh.post { if (!bo) loi?.invoke(this, 1, 0) } } }.start() }
    fun start() { val t = tr ?: return; t.setVolume(am * AudioManager.giongDich / 100f); t.playbackParams = playbackParams; t.play(); canh() }
    private fun canh() { chinh.postDelayed({ val t = tr; if (!bo && t != null) { if (t.playbackHeadPosition >= t.soMau - 1) xong?.invoke(this) else canh() } }, 50) }
    fun stop() { tr?.stop() }
    fun release() { bo = true; tr?.release(); tr = null }
}
class MediaRecorder { object AudioSource { const val VOICE_RECOGNITION = 6 } }
class AudioPlaybackCaptureConfiguration { class Builder(c: android.media.projection.MediaProjection) { fun addMatchingUsage(i: Int) = this; fun build() = AudioPlaybackCaptureConfiguration() } }
/** Thu tiếng 16 kHz một kênh: tiếng trong máy (trừ chính app này) hoặc micro. */
class AudioRecord(private val trongMay: Boolean) {
    constructor(nguon: Int, hz: Int, k: Int, m: Int, d: Int) : this(false)
    class Builder { fun setAudioFormat(f: AudioFormat) = this; fun setBufferSizeInBytes(i: Int) = this; fun setAudioPlaybackCaptureConfig(c: AudioPlaybackCaptureConfiguration) = this; fun build() = AudioRecord(true) }
    companion object { const val STATE_INITIALIZED = 1; fun getMinBufferSize(a: Int, b: Int, c: Int) = 3200 }
    private var vao: java.io.InputStream? = null; private var dong: (() -> Unit)? = null
    val state = STATE_INITIALIZED
    fun startRecording() { val (v, d) = may.MayTieng.thu(trongMay); vao = v; dong = d }
    fun read(b: ShortArray, tu: Int, n: Int): Int {
        val v = vao ?: return -1; val t = ByteArray(n * 2); var o = 0
        while (o < t.size) { val k = try { v.read(t, o, t.size - o) } catch (_: Throwable) { -1 }; if (k < 0) { Thread.sleep(50); return -1 }; o += k }
        java.nio.ByteBuffer.wrap(t).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(b, tu, n); return n
    }
    fun stop() { dong?.invoke(); dong = null }
    fun release() { stop() }
}
class MediaFormat(private val m: MutableMap<String, Any> = HashMap()) {
    fun getString(k: String) = m[k] as? String; fun getInteger(k: String) = (m[k] as Number).toInt(); fun getLong(k: String) = (m[k] as Number).toLong(); fun containsKey(k: String) = k in m
    operator fun set(k: String, v: Any) { m[k] = v }
    companion object { const val KEY_MIME = "mime"; const val KEY_DURATION = "durationUs"; const val KEY_CHANNEL_COUNT = "channel-count"; const val KEY_SAMPLE_RATE = "sample-rate" }
}
/** Đọc tệp / địa chỉ bằng ffmpeg đi kèm. Không đưa từng gói đã nén ra ngoài: bộ giải mã bên dưới lấy thẳng tiếng đã giải. */
class MediaExtractor {
    companion object { const val SEEK_TO_PREVIOUS_SYNC = 0; const val SEEK_TO_CLOSEST_SYNC = 2; const val SAMPLE_FLAG_SYNC = 1 }
    var nguon = ""; private set
    internal var viTriUs = 0L
    private var ray: List<MediaFormat> = emptyList()
    val trackCount get() = ray.size
    val sampleTime get() = viTriUs; val sampleFlags = 0
    fun setDataSource(d: String) { nguon = if (d.startsWith("file:")) android.net.Uri.parse(d).tep().path else d; ray = may.Ffmpeg.cacRay(nguon).map { r -> MediaFormat(HashMap(r)).also { it["nguon"] = nguon } }; if (ray.isEmpty()) throw java.io.IOException("không đọc được tệp") }
    fun setDataSource(c: android.content.Context, u: android.net.Uri, h: Any?) = setDataSource(u.toString())
    fun getTrackFormat(i: Int) = ray[i]
    fun selectTrack(i: Int) { dangChon = ray[i]; MediaCodec.nguonVua.set(this) }
    internal var dangChon: MediaFormat? = null
    fun seekTo(us: Long, k: Int) { viTriUs = us.coerceAtLeast(0); MediaCodec.nguonVua.set(this) }
    fun readSampleData(b: java.nio.ByteBuffer, o: Int) = -1
    fun advance() = false
    fun release() {}
}
class MediaCodec private constructor() {
    companion object {
        const val BUFFER_FLAG_END_OF_STREAM = 4; const val BUFFER_FLAG_KEY_FRAME = 1; const val INFO_OUTPUT_FORMAT_CHANGED = -2; const val INFO_TRY_AGAIN_LATER = -1
        internal val nguonVua = ThreadLocal<MediaExtractor>()
        fun createDecoderByType(m: String) = MediaCodec()
    }
    class BufferInfo { @JvmField var size = 0; @JvmField var offset = 0; @JvmField var presentationTimeUs = 0L; @JvmField var flags = 0 }
    private var p: Process? = null; private var v: java.io.InputStream? = null; private var us = 0L; private var baoDang = false; private var het = false
    private val dem = java.nio.ByteBuffer.allocate(6400)
    val outputFormat = MediaFormat().also { it[MediaFormat.KEY_CHANNEL_COUNT] = 1; it[MediaFormat.KEY_SAMPLE_RATE] = 16000 }
    fun configure(f: MediaFormat, a: Any?, b: Any?, c: Int) {}
    fun start() { val e = nguonVua.get() ?: throw IllegalStateException("chưa chọn nguồn"); us = e.viTriUs; p = may.Ffmpeg.tieng16k(e.nguon, us / 1000); v = p!!.inputStream.buffered(1 shl 16) }
    fun dequeueInputBuffer(t: Long) = 0
    fun getInputBuffer(i: Int): java.nio.ByteBuffer? = java.nio.ByteBuffer.allocate(0)
    fun queueInputBuffer(i: Int, a: Int, b: Int, c: Long, d: Int) {}
    fun dequeueOutputBuffer(i: BufferInfo, t: Long): Int {
        if (!baoDang) { baoDang = true; return INFO_OUTPUT_FORMAT_CHANGED }
        if (het) return INFO_TRY_AGAIN_LATER
        val a = dem.array(); var o = 0
        while (o < a.size) { val k = v!!.read(a, o, a.size - o); if (k < 0) break; o += k }
        o -= o % 2; dem.clear(); dem.limit(o); i.size = o; i.offset = 0; i.presentationTimeUs = us; us += o / 2 * 1_000_000L / 16000
        i.flags = if (o < a.size) { het = true; BUFFER_FLAG_END_OF_STREAM } else 0
        return 0
    }
    fun getOutputBuffer(i: Int): java.nio.ByteBuffer? = dem
    fun releaseOutputBuffer(i: Int, b: Boolean) {}
    fun stop() { p?.destroyForcibly() }
    fun release() { p?.destroyForcibly(); try { v?.close() } catch (_: Throwable) {} }
}
/** Ghép hình + tiếng: chép nguyên luồng bằng ffmpeg khi stop(). */
class MediaMuxer(private val ra: String, d: Int) {
    object OutputFormat { const val MUXER_OUTPUT_MPEG_4 = 0 }
    private val vao = LinkedHashSet<String>()
    fun addTrack(f: MediaFormat): Int { vao += f.getString("nguon")!!; return vao.size - 1 }
    fun start() {}
    fun writeSampleData(i: Int, b: java.nio.ByteBuffer, t: MediaCodec.BufferInfo) {}
    fun stop() = may.Ffmpeg.ghep(vao.toList(), ra)
    fun release() {}
}
class MediaMetadataRetriever {
    companion object { const val METADATA_KEY_DURATION = 9; const val OPTION_CLOSEST_SYNC = 3 }
    private var n = ""
    fun setDataSource(c: android.content.Context, u: android.net.Uri) { n = u.tep().path }
    fun setDataSource(d: String) { n = d }
    fun extractMetadata(k: Int): String? = may.Ffmpeg.daiMs(n)?.toString()
    fun getFrameAtTime(us: Long, o: Int): android.graphics.Bitmap? = may.Ffmpeg.khung(n, us / 1000)?.let { android.graphics.Bitmap(it) }
    fun release() {}
}
