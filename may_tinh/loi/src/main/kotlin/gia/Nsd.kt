@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.net.nsd

import java.net.InetAddress
class NsdServiceInfo(val serviceName: String, val host: InetAddress?, val port: Int, val attributes: Map<String, ByteArray>)
/** Tìm thiết bị trong mạng nhà bằng mDNS (jmdns). */
class NsdManager {
    companion object { const val PROTOCOL_DNS_SD = 1; private val may = HashMap<DiscoveryListener, List<javax.jmdns.JmDNS>>() }
    interface DiscoveryListener { fun onDiscoveryStarted(t: String); fun onDiscoveryStopped(t: String); fun onStartDiscoveryFailed(t: String, e: Int); fun onStopDiscoveryFailed(t: String, e: Int); fun onServiceLost(s: NsdServiceInfo); fun onServiceFound(s: NsdServiceInfo) }
    interface ResolveListener { fun onResolveFailed(x: NsdServiceInfo, e: Int); fun onServiceResolved(x: NsdServiceInfo) }
    fun discoverServices(loai: String, p: Int, l: DiscoveryListener) { Thread {
        val ds = java.net.NetworkInterface.getNetworkInterfaces().toList().filter { try { it.isUp && !it.isLoopback && it.supportsMulticast() } catch (_: Throwable) { false } }.flatMap { it.inetAddresses.toList() }.filterIsInstance<java.net.Inet4Address>().mapNotNull { a ->
            try { javax.jmdns.JmDNS.create(a).also { j -> j.addServiceListener("$loai.local.", object : javax.jmdns.ServiceListener {
                override fun serviceAdded(e: javax.jmdns.ServiceEvent) { j.requestServiceInfo(e.type, e.name, 3000) }
                override fun serviceRemoved(e: javax.jmdns.ServiceEvent) {}
                override fun serviceResolved(e: javax.jmdns.ServiceEvent) { val i = e.info; l.onServiceFound(NsdServiceInfo(e.name, i.inet4Addresses.firstOrNull(), i.port, listOf("fn").mapNotNull { k -> i.getPropertyString(k)?.let { k to it.toByteArray() } }.toMap())) }
            }) } } catch (_: Throwable) { null } }
        synchronized(may) { may[l] = ds } }.start() }
    fun resolveService(s: NsdServiceInfo, l: ResolveListener) = l.onServiceResolved(s)
    fun stopServiceDiscovery(l: DiscoveryListener) { val d = synchronized(may) { may.remove(l) } ?: return; Thread { d.forEach { try { it.close() } catch (_: Throwable) {} } }.start() }
}
