// TextToSpeech giả: đọc bằng giọng của Windows (may.GiongWin) rồi tới giọng mạng miễn phí (may.GiongMien).
@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.speech.tts

import android.content.Context
import java.io.File
import java.util.Locale

class Voice(val name: String, val locale: Locale, val isNetworkConnectionRequired: Boolean, val features: Set<String>? = emptySet(), val quality: Int = 300)
abstract class UtteranceProgressListener { abstract fun onStart(u: String?); abstract fun onDone(u: String?); abstract fun onError(u: String?) }

class TextToSpeech(ctx: Context, nghe: OnInitListener) {
    constructor(ctx: Context, nghe: OnInitListener, may: String?) : this(ctx, nghe)
    fun interface OnInitListener { fun onInit(st: Int) }
    object Engine { const val KEY_FEATURE_NOT_INSTALLED = "notInstalled"; const val KEY_PARAM_VOLUME = "volume" }
    companion object { const val SUCCESS = 0; const val ERROR = -1; const val LANG_AVAILABLE = 0; const val LANG_MISSING_DATA = -1; const val LANG_NOT_SUPPORTED = -2; const val QUEUE_FLUSH = 0; const val QUEUE_ADD = 1 }
    private val chinh = android.os.Handler(android.os.Looper.getMainLooper())
    private val tho = java.util.concurrent.Executors.newFixedThreadPool(2) { r -> Thread(r, "tts").apply { isDaemon = true } }
    @Volatile private var tieng = "vi"; @Volatile private var toc = 1f
    private var bao: UtteranceProgressListener? = null
    @Volatile private var am: android.media.AudioTrack? = null
    init { tho.execute { may.GiongDoc.khoi(); chinh.post { nghe.onInit(SUCCESS) } } }
    val voices: Set<Voice> get() = may.GiongDoc.ds().toSet()
    @Volatile var voice: Voice? = null
    var language: Locale? = null; set(v) { field = v; v?.let { setLanguage(it) } }
    fun setLanguage(l: Locale): Int { tieng = l.language; voice = null; return if (may.GiongDoc.ds().any { it.locale.language == l.language }) LANG_AVAILABLE else LANG_NOT_SUPPORTED }
    val defaultEngine = "may tinh"; val isSpeaking: Boolean get() = am?.let { it.playState == android.media.AudioTrack.PLAYSTATE_PLAYING && it.playbackHeadPosition < it.soMau } == true
    fun setAudioAttributes(a: android.media.AudioAttributes) = SUCCESS
    fun setPitch(f: Float) = SUCCESS
    fun setSpeechRate(f: Float): Int { toc = f; return SUCCESS }
    fun setOnUtteranceProgressListener(b: UtteranceProgressListener) { bao = b }
    fun synthesizeToFile(cau: CharSequence, b: android.os.Bundle?, f: File, uid: String): Int {
        val v = voice?.name; val t = tieng; val tc = toc
        tho.execute { try { f.writeBytes(may.GiongDoc.wav(cau.toString(), v, t, tc) ?: throw Exception("không có tiếng")); bao?.onDone(uid) } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Giọng đọc", e); bao?.onError(uid) } }
        return SUCCESS
    }
    fun speak(cau: CharSequence, q: Int, b: android.os.Bundle?, uid: String?): Int {
        val v = voice?.name; val t = tieng; val tc = toc
        if (q == QUEUE_FLUSH) stop()
        tho.execute { try { may.GiongDoc.wav(cau.toString(), v, t, tc)?.let { w -> am = may.AmThanh.phatWav(w, 1f) }; bao?.onDone(uid) } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Giọng đọc", e); bao?.onError(uid) } }
        return SUCCESS
    }
    fun stop(): Int { am?.let { try { it.stop(); it.release() } catch (_: Throwable) {} }; am = null; return SUCCESS }
    fun shutdown() { stop(); tho.shutdown() }
}
