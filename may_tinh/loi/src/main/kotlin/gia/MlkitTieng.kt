@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package com.google.mlkit.nl.languageid
import com.google.android.gms.tasks.Task
class IdentifiedLanguage(val languageTag: String, val confidence: Float)
class LanguageIdentificationOptions(val nguong: Float) { class Builder { private var n = 0.5f; fun setConfidenceThreshold(f: Float) = apply { n = f }; fun build() = LanguageIdentificationOptions(n) } }
class LanguageIdentifier(private val nguong: Float) {
    fun identifyPossibleLanguages(s: String) = Task { may.DoTieng.kha(s).filter { it.second >= nguong }.map { IdentifiedLanguage(it.first, it.second) } }
    fun close() {}
}
object LanguageIdentification { fun getClient(o: LanguageIdentificationOptions) = LanguageIdentifier(o.nguong) }
