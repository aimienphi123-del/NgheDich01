package may

import android.content.Context
import com.dichsongngu.dich_song_ngu.NhatKy

/** Trạng thái chung của lõi máy tính + đường báo tin sang giao diện. */
object May {
    lateinit var ctx: Context
    @Volatile var gui: (String, Any?) -> Unit = { _, _ -> }
    /** Báo giao diện một việc (không cần trả lời). */
    fun bao(ten: String, a: Any?) = try { gui(ten, a) } catch (e: Throwable) { NhatKy.loi("Báo giao diện $ten", e) }
    fun moLink(u: String): Boolean = try {
        require(u.startsWith("https://") || u.startsWith("http://") || u.startsWith("ms-settings:")) { "đường dẫn lạ" }
        if (ThuMuc.laWin) ProcessBuilder("rundll32", "url.dll,FileProtocolHandler", u).start() else ProcessBuilder("xdg-open", u).start(); true
    } catch (e: Throwable) { NhatKy.loi("Mở đường dẫn", e); false }
    fun moTep(f: java.io.File) { try { if (ThuMuc.laWin) ProcessBuilder("explorer.exe", "/select,", f.path).start() else ProcessBuilder("xdg-open", f.parent).start() } catch (e: Throwable) { NhatKy.loi("Mở thư mục", e) } }
}
