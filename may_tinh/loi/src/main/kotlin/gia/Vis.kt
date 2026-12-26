@file:Suppress("PackageDirectoryMismatch", "unused", "UNUSED_PARAMETER")
package android.media.audiofx
class Visualizer(s: Int) { class MeasurementPeakRms { @JvmField var mRms = -9600 }; var measurementMode = 0; var enabled = false; fun getMeasurementPeakRms(m: MeasurementPeakRms) { m.mRms = may.MayTieng.mucGiong() }; fun release() {}; companion object { const val MEASUREMENT_MODE_PEAK_RMS = 1 } }
