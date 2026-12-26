@file:Suppress("PackageDirectoryMismatch", "unused")
package android.net

class Uri private constructor(private val s: String) {
    override fun toString() = s
    override fun equals(other: Any?) = other is Uri && other.s == s
    override fun hashCode() = s.hashCode()
    fun tep() = java.io.File(java.net.URI(s))
    companion object { fun parse(s: String) = Uri(s); val EMPTY = Uri("") }
}
