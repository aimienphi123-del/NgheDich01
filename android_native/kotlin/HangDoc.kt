package com.dichsongngu.dich_song_ngu

class HangDoc<T> {
    var dangDoc: T? = null; private set
    var cho: T? = null; private set
    var daBo = 0; private set

    /** Trả về câu cần đọc ngay, hoặc null nếu phải chờ. */
    fun them(cau: T): T? {
        if (cau == null || (cau is String && cau.isBlank())) return null
        if (dangDoc == null) { dangDoc = cau; return cau }
        if (cho != null) daBo++
        cho = cau
        return null
    }

    /** Đọc xong một câu: trả về câu tiếp theo (đọc nhanh hơn để đuổi kịp) hoặc null nếu hết. */
    fun xong(): T? { dangDoc = cho; cho = null; return dangDoc }

    fun xoa() { dangDoc = null; cho = null }
}

class LuotDoc {
    @Volatile var hienTai = 0; private set
    fun huy() { hienTai++ }
    fun conHieuLuc(luot: Int) = luot == hienTai
}
