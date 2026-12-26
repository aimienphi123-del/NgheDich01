@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.media.projection
class MediaProjection { open class Callback { open fun onStop() {} }; fun registerCallback(c: Callback, h: android.os.Handler) {}; fun stop() {} }
class MediaProjectionManager { fun getMediaProjection(m: Int, i: android.content.Intent): MediaProjection? = MediaProjection() }
