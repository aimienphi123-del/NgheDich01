package com.dichsongngu.dich_song_ngu

import android.content.Intent
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService

/** Dịch vụ phát nền (1.6.5): giữ tiếng chạy khi tắt màn hình, hiện thẻ điều khiển trên màn khoá. media3 tự lo thông báo. */
class PhatNenService : MediaSessionService() {
    override fun onCreate() {
        super.onCreate()
        setListener(object : Listener {
            override fun onForegroundServiceStartNotAllowedException() { NhatKy.loi("Phát nền: điện thoại không cho giữ dịch vụ chạy trước → có thể bị chặn mạng") }   // NỀN3
        })
        TrinhPhatGoc.phien?.let { addSession(it) } ?: stopSelf()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = TrinhPhatGoc.phien

    /** Vuốt tắt app khỏi danh sách đa nhiệm → dừng hẳn. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        TrinhPhatGoc.player?.pause()
        stopSelf()
    }

    override fun onDestroy() {
        TrinhPhatGoc.phien?.let { removeSession(it) }
        TrinhPhatGoc.dichVuTat()                                             // TN13: lần mở video sau bật lại dịch vụ
        super.onDestroy()
    }
}
