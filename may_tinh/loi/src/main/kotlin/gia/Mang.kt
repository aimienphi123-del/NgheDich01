@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.net
class ConnectivityManager { val activeNetwork: Any? = 1; fun getNetworkCapabilities(a: Any?): NetworkCapabilities? = NetworkCapabilities() }
class NetworkCapabilities { fun hasTransport(i: Int) = i != 0; companion object { const val TRANSPORT_CELLULAR = 0; const val TRANSPORT_WIFI = 1; const val TRANSPORT_ETHERNET = 3 } }
