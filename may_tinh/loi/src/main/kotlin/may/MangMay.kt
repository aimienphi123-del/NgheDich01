package com.dichsongngu.dich_song_ngu

import java.io.FileNotFoundException
import java.io.IOException
import java.net.Inet4Address
import java.net.NetworkInterface

object MangMay {
    fun laLoi(e: Throwable?): Boolean {
        val c = generateSequence(e) { it.cause }.take(6).toList()
        return c.any { it is IOException && it.message?.startsWith("HTTP") != true } && c.none { it is FileNotFoundException }
    }
    private fun diaChi(): Set<String> = try {
        NetworkInterface.getNetworkInterfaces().asSequence().filter { it.isUp && !it.isLoopback }.flatMap { it.inetAddresses.asSequence() }.filterIsInstance<Inet4Address>().filter { !it.isLinkLocalAddress }.map { it.hostAddress }.toSet()
    } catch (_: Throwable) { emptySet() }
    @Volatile internal var xem: () -> Set<String> = ::diaChi
    private var cu: Set<String>? = null; private var luc = 0L
    fun coMang() = xem().isNotEmpty()
    @Synchronized fun lucDoi(): Long { val m = xem(); if (cu != null && m != cu && m.isNotEmpty()) luc = System.currentTimeMillis(); if (m.isNotEmpty() || cu == null) cu = m; return luc }
}
