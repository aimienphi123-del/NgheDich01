@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.app

import android.content.Context
import android.content.Intent
/** Dịch vụ giả: chạy ngay trong lõi. */
open class Service : Context(may.ThuMuc.goc) {
    override val applicationContext: Context get() = may.May.ctx
    open fun onBind(i: Intent?): android.os.IBinder? = null
    open fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = 0
    open fun onDestroy() {}
    fun stopSelf() = Intent.dungLop(this)
    fun startForeground(i: Int, n: Notification, l: Int = 0) {}
    companion object { const val START_NOT_STICKY = 2 }
}
class Notification { class Builder(c: Context, k: String = "") { fun setContentTitle(s: String) = this; fun setContentText(s: String) = this; fun setSmallIcon(i: Int) = this; fun setContentIntent(p: PendingIntent?) = this; fun setOngoing(b: Boolean) = this
    fun setOnlyAlertOnce(b: Boolean) = this; fun setAutoCancel(b: Boolean) = this; fun setProgress(a: Int, b: Int, c: Boolean) = this; fun build() = Notification() } }
class NotificationChannel(a: String, b: String, c: Int)
class NotificationManager { fun createNotificationChannel(c: NotificationChannel) {}; fun notify(i: Int, n: Notification) {}; companion object { const val IMPORTANCE_LOW = 2 } }
class PendingIntent { companion object { const val FLAG_IMMUTABLE = 1; const val FLAG_UPDATE_CURRENT = 2; fun getActivity(c: Context, i: Int, t: Intent, f: Int) = PendingIntent() } }
