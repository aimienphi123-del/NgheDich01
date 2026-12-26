@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.graphics

import java.awt.image.BufferedImage
class Bitmap(val a: BufferedImage) { val width get() = a.width; val height get() = a.height
    enum class CompressFormat { JPEG, PNG }
    fun compress(f: CompressFormat, q: Int, o: java.io.OutputStream) = javax.imageio.ImageIO.write(a, if (f == CompressFormat.JPEG) "jpg" else "png", o)
    companion object { fun createScaledBitmap(b: Bitmap, w: Int, h: Int, l: Boolean): Bitmap { val r = BufferedImage(w, h, BufferedImage.TYPE_INT_RGB); r.createGraphics().apply { setRenderingHint(java.awt.RenderingHints.KEY_INTERPOLATION, java.awt.RenderingHints.VALUE_INTERPOLATION_BILINEAR); drawImage(b.a, 0, 0, w, h, null); dispose() }; return Bitmap(r) } } }
