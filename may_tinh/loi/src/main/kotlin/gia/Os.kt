@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.os

import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.TimeUnit

object SystemClock { fun elapsedRealtime() = System.nanoTime() / 1_000_000L; fun elapsedRealtimeNanos() = System.nanoTime(); fun uptimeMillis() = elapsedRealtime() }
object Build { object VERSION { const val SDK_INT = 35 } }
class Bundle { fun putFloat(k: String, v: Float) {} }
interface IBinder

/** Một luồng chính duy nhất, thay cho luồng chính của Android. */
class Looper private constructor() {
    val thread: Thread get() = luong
    companion object {
        private lateinit var luong: Thread
        private val mot = Looper()
        val chay = ScheduledThreadPoolExecutor(1) { r -> Thread(r, "chinh").apply { isDaemon = true; luong = this } }.apply { removeOnCancelPolicy = true }
        fun getMainLooper() = mot
        fun myLooper(): Looper? = if (::luong.isInitialized && Thread.currentThread() === luong) mot else null
    }
}
class Handler(l: Looper) {
    private val hen = ConcurrentHashMap<Runnable, MutableList<ScheduledFuture<*>>>()
    private fun boc(r: Runnable) = Runnable { try { r.run() } catch (e: Throwable) { com.dichsongngu.dich_song_ngu.NhatKy.loi("Luồng chính", e) } }
    fun post(r: Runnable): Boolean = postDelayed(r, 0)
    fun postDelayed(r: Runnable, ms: Long): Boolean {
        val f = Looper.chay.schedule(boc(r), ms.coerceAtLeast(0), TimeUnit.MILLISECONDS)
        hen.compute(r) { _, ds -> (ds ?: ArrayList()).also { d -> d.removeAll { it.isDone }; d += f } }
        if (hen.size > 200) hen.entries.removeIf { e -> e.value.all { it.isDone } }
        return true
    }
    fun removeCallbacks(r: Runnable) { hen.remove(r)?.forEach { it.cancel(false) } }
}
object Process { fun myPid() = ProcessHandle.current().pid().toInt(); fun killProcess(p: Int) {} }
