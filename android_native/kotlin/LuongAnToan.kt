package com.dichsongngu.dich_song_ngu

fun luongAnToan(ten: String, viec: () -> Unit): Thread = Thread {
    try { viec() } catch (e: Throwable) { NhatKy.loi(ten, e) }
}
