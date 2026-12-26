package may

import java.io.File

/** Chỗ để tệp trên máy tính. */
object ThuMuc {
    val laWin = System.getProperty("os.name").lowercase().contains("win")
    @Volatile var goc: File = File(System.getenv("NGHEDICH_DU_LIEU") ?: if (laWin) (System.getenv("LOCALAPPDATA") ?: System.getProperty("user.home")) + "\\NgheDich01" else System.getProperty("user.home") + "/.nghedich01")
    @Volatile var nguoi: File = File(System.getenv("NGHEDICH_NGUOI") ?: System.getProperty("user.home"))
    /** Thư mục cạnh lõi (ffmpeg, …). */
    val kem: File get() = File(System.getProperty("nghedich.kem") ?: ".")

    /** "Download/NgheDich01" → C:\Users\<tên>\Downloads\NgheDich01 (đọc đúng chỗ người dùng đã dời thư mục, nếu có). */
    fun chung(duong: String): File {
        val p = duong.trim('/').split('/'); val dau = p.firstOrNull() ?: "Download"
        val ten = when (dau) { "Download" -> "Downloads"; "Movies" -> "Videos"; "Pictures" -> "Pictures"; "Music" -> "Music"; else -> dau }
        val g = (if (laWin && System.getenv("NGHEDICH_NGUOI") == null) winThuMuc(ten) else null) ?: File(nguoi, ten)
        return p.drop(1).fold(g) { a, b -> File(a, tenSach(b)) }
    }
    private fun winThuMuc(ten: String): File? = try {
        val k = com.sun.jna.platform.win32.KnownFolders::class.java.getField("FOLDERID_$ten").get(null) as com.sun.jna.platform.win32.Guid.GUID
        File(com.sun.jna.platform.win32.Shell32Util.getKnownFolderPath(k))
    } catch (_: Throwable) { null }

    private val cam = Regex("[\\\\/:*?\"<>|\\x00-\\x1f]")
    private val giuCho = setOf("con", "prn", "aux", "nul") + (1..9).flatMap { listOf("com$it", "lpt$it") }
    /** Tên tệp hợp lệ trên Windows (không ký tự cấm, không kết thúc bằng dấu chấm / cách, không trùng tên dành riêng). */
    fun tenSach(s: String): String {
        val t = s.replace(cam, " ").replace(Regex("\\s+"), " ").trim().trimEnd('.', ' ').ifEmpty { "tep" }
        return if (t.substringBefore('.').lowercase() in giuCho) "_$t" else t
    }
    fun khongTrung(f: File): File {
        if (!f.exists()) return f
        val t = f.nameWithoutExtension; val d = f.extension.let { if (it.isEmpty()) "" else ".$it" }
        var i = 1; while (true) { val k = File(f.parentFile, "$t ($i)$d"); if (!k.exists()) return k; i++ }
    }
}
