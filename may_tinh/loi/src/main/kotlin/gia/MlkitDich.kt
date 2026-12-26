@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package com.google.mlkit.nl.translate
import com.google.android.gms.tasks.Task
object TranslateLanguage { const val ENGLISH = "en"; const val VIETNAMESE = "vi"; fun fromLanguageTag(s: String): String? = s.substringBefore('-') }
class TranslatorOptions(val goc: String, val dich: String) {
    class Builder { private var g = "en"; private var d = "vi"; fun setSourceLanguage(s: String) = apply { g = s }; fun setTargetLanguage(s: String) = apply { d = s }; fun build() = TranslatorOptions(g, d) }
}
class Translator(private val o: TranslatorOptions) {
    fun translate(s: String) = Task { may.DichTaiMay.dich(s, o.goc, o.dich) ?: throw Exception("không dịch được trên máy") }
    fun downloadModelIfNeeded(c: com.google.mlkit.common.model.DownloadConditions) = Task { may.DichTaiMay.tai(o.goc, o.dich) }
    fun downloadModelIfNeeded() = Task { may.DichTaiMay.tai(o.goc, o.dich) }
    fun close() {}
}
object Translation { fun getClient(o: TranslatorOptions) = Translator(o) }
