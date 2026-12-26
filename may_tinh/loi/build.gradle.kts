// LÕI MÁY TÍNH: dùng lại nguyên các file lõi Kotlin của bản Android (không chép, không sửa),
// phần dính Android được thay bằng lớp giả nhỏ trong src/main/kotlin/gia và bản viết riêng trong src/main/kotlin/may.
plugins { kotlin("jvm") version "2.4.20"; application }

val chung = file("../../android_native/kotlin")
val dungLai = listOf("AiDich", "BoDich", "BoDoiLink", "ChiaViec", "ChayDichBai", "DichCaBai", "DocTep", "GiongMang", "HangDoc", "HlsLive", "HttpLan",
    "LocTim", "LongTieng", "LuongAnToan", "LuuPhuDe", "MayChu", "MoHinh", "NgheWhisper", "NguDieu", "NguonNghe", "NguonYoutube", "NhanTieng", "NhatKy",
    "OMang", "PhienDich", "PhuDeYoutube", "TaiFile", "TaiKhoanYt", "TronAm", "TuNoi", "VongGiong", "DuPhongMweb", "ChongChan", "GiaiMaLink", "NgheLive", "NgheTep", "KetRieng", "TruyenTv", "DichService", "DocDich", "TaiVideo", "LienQuanNhe", "DuongNhanh")
val chepLoi = tasks.register<Sync>("chepLoi") {
    from(chung) { include(dungLai.map { "$it.kt" }) }
    into(layout.buildDirectory.dir("loi_chung"))
}
kotlin {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }   // chạy kèm JRE 17 (tên card mạng của Windows giữ dạng wlan / eth)
    sourceSets["main"].kotlin.srcDir(chepLoi)
}
sourceSets["main"].resources.srcDir("../../android_native/res").also { sourceSets["main"].resources.include("raw/**") }
dependencies {
    implementation("com.github.TeamNewPipe:NewPipeExtractor:v0.27.1")
    implementation("com.github.TeamNewPipe:nanojson:e9d656ddb49a412a5a0a5d5ef20ca7ef09549996") // đúng bản thư viện trên đang dùng, để đọc danh sách đề xuất
    implementation("eu.agno3.jcifs:jcifs-ng:2.1.10")
    implementation("org.bouncycastle:bcprov-jdk18on:1.85")
    implementation("org.json:json:20250517")
    implementation("com.alphacephei:vosk:0.3.45")
    implementation("com.microsoft.onnxruntime:onnxruntime:1.22.0")   // dịch không cần mạng
    implementation("net.java.dev.jna:jna:5.18.1")
    implementation("net.java.dev.jna:jna-platform:5.18.1")
    implementation("org.jmdns:jmdns:3.6.1")
    implementation("com.optimaize.languagedetector:language-detector:0.6") { exclude("junit"); exclude("org.mockito") }
    implementation("javazoom:jlayer:1.0.1")
    implementation("org.slf4j:slf4j-nop:2.0.17")
    // V8 nhúng: giải mã link video trẻ em ngay trong app, không phụ thuộc Edge / Chrome (may/GiaiMaV8.kt)
    implementation("com.caoccao.javet:javet:6.0.5")
    runtimeOnly("com.caoccao.javet:javet-v8-" + (if (org.gradle.internal.os.OperatingSystem.current().isWindows) "windows" else "linux") + "-x86_64:6.0.5")
}
application { mainClass = "may.ChinhKt" }

java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
