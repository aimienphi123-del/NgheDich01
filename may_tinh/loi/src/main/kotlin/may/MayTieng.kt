package may

import com.dichsongngu.dich_song_ngu.NhatKy
import java.io.File
import java.io.InputStream

/** Chương trình nhỏ "maytieng" (C++) đi kèm: thu tiếng đang phát trong máy (trừ chính app này), micro, âm lượng app khác, phím phát.
 *  MT1 không có chương trình đó (vd chạy thử trên Linux) → thu im lặng, không văng; giao diện báo "Không nghe thấy tiếng" như bản điện thoại. */
object MayTieng {
    private val tep = File(ThuMuc.kem, "maytieng.exe")
    private var p: Process? = null
    /** Tiến trình cha (giao diện) — thu tiếng thì loại cả cây tiến trình này, giọng lồng tiếng không bị nghe lại. */
    @Volatile var cha: Long = ProcessHandle.current().parent().map { it.pid() }.orElse(ProcessHandle.current().pid())
    @Synchronized private fun hoi(l: String): String? {
        if (!tep.isFile) return null
        return try {
            val q = p?.takeIf { it.isAlive } ?: ProcessBuilder(tep.path, "lenh", "$cha").redirectError(ProcessBuilder.Redirect.DISCARD).start().also { p = it; ra = it.inputStream.bufferedReader() }
            q.outputStream.write((l + "\n").toByteArray()); q.outputStream.flush()
            java.util.concurrent.CompletableFuture.supplyAsync { ra!!.readLine() }.get(3, java.util.concurrent.TimeUnit.SECONDS)
        } catch (e: Throwable) { p?.destroyForcibly(); p = null; NhatKy.loi("Máy tiếng", e); null }
    }
    private var ra: java.io.BufferedReader? = null
    fun amKhac(): Int = hoi("am")?.toIntOrNull() ?: 100
    fun datAmKhac(v: Int) { hoi("am $v") }
    fun dangPhat(): Boolean = hoi("phat") == "1"
    fun phimPhat() { hoi("phim") }
    fun mucGiong(): Int = -9600
    fun thu(trongMay: Boolean): Pair<InputStream, () -> Unit> {
        if (!tep.isFile) {
            NhatKy.tt("Thu tiếng: không có maytieng.exe → chỉ có im lặng")
            var chay = true
            return object : InputStream() {
                override fun read() = if (chay) 0 else -1
                override fun read(b: ByteArray, o: Int, n: Int): Int { if (!chay) return -1; Thread.sleep(n * 1000L / 32000); b.fill(0, o, o + n); return n }
            } to { chay = false }
        }
        val q = ProcessBuilder(tep.path, if (trongMay) "thumay" else "thumic", "$cha").redirectError(ProcessBuilder.Redirect.DISCARD).start()
        return q.inputStream.buffered(1 shl 15) to { q.destroyForcibly(); Unit }
    }
    fun tat() { p?.destroyForcibly(); p = null }
}
