@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.util

object Log { fun d(a: String, b: String) = 0 }
object Base64 {
    const val NO_WRAP = 2; const val DEFAULT = 0; const val URL_SAFE = 8; const val NO_PADDING = 1
    fun encodeToString(b: ByteArray, c: Int): String {
        val e = if (c and URL_SAFE != 0) java.util.Base64.getUrlEncoder() else java.util.Base64.getEncoder()
        return (if (c and NO_PADDING != 0) e.withoutPadding() else e).encodeToString(b)
    }
    fun decode(s: String, c: Int): ByteArray = if (c and URL_SAFE != 0) java.util.Base64.getUrlDecoder().decode(s.trim()) else java.util.Base64.getMimeDecoder().decode(s)
}
