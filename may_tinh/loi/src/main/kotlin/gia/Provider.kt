@file:Suppress("PackageDirectoryMismatch", "unused")
package android.provider

object MediaStore {
    object MediaColumns { const val DISPLAY_NAME = "_display_name"; const val MIME_TYPE = "mime_type"; const val RELATIVE_PATH = "relative_path"; const val IS_PENDING = "is_pending" }
    object Video { object Media { val EXTERNAL_CONTENT_URI = android.net.Uri.parse("content://video") } }
    object Audio { object Media { val EXTERNAL_CONTENT_URI = android.net.Uri.parse("content://audio") } }
    object Downloads { val EXTERNAL_CONTENT_URI = android.net.Uri.parse("content://downloads") }
}
