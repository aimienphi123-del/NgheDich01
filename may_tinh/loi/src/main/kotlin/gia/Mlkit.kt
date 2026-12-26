// Bộ dịch / bộ dò tiếng chạy trên máy: bản máy tính dùng may.DoTieng và may.DichTaiMay.
@file:Suppress("PackageDirectoryMismatch", "unused")
package com.google.android.gms.tasks
import java.util.concurrent.TimeUnit
class Task<T>(val viec: () -> T) {
    private val tl by lazy { java.util.concurrent.CompletableFuture.supplyAsync { viec() } }
    fun addOnSuccessListener(f: (T) -> Unit) = apply { tl.thenAccept { k -> android.os.Handler(android.os.Looper.getMainLooper()).post { f(k) } } }
    fun addOnFailureListener(f: (Exception) -> Unit) = apply { tl.exceptionally { e -> android.os.Handler(android.os.Looper.getMainLooper()).post { f(Exception(e.cause?.message ?: e.message)) }; null } }
}
object Tasks { fun <T> await(t: Task<T>, n: Long, u: TimeUnit): T = t.viec(); fun <T> await(t: Task<T>): T = t.viec() }
