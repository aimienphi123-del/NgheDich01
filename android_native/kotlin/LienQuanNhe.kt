package com.dichsongngu.dich_song_ngu

import com.grack.nanojson.JsonArray
import com.grack.nanojson.JsonObject
import com.grack.nanojson.JsonWriter
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamInfoItemExtractor
import org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamInfoItemLockupExtractor
import org.schabi.newpipe.extractor.stream.StreamInfoItemsCollector

object LienQuanNhe {
    fun lienQuanNhe(id: String): List<NguonYoutube.Muc> = docLienQuan(hoiNext(id)).filter { it.id != id }
    private fun hoiNext(id: String): JsonObject {
        NguonYoutube.bat()
        val than = JsonWriter.string(YoutubeParsingHelper
            .prepareDesktopJsonBuilder(NewPipe.getPreferredLocalization(), NewPipe.getPreferredContentCountry())
            .value("videoId", id).value("contentCheckOk", true).value("racyCheckOk", true).done()).toByteArray(Charsets.UTF_8)
        return YoutubeParsingHelper.getJsonPostResponse("next", than, NewPipe.getPreferredLocalization())
    }

    // ---------- 1.9.25 TT: thông tin video trẻ em (đường cũ báo "not available" nên thiếu lượt xem, kênh, Tiếp theo) ----------
    fun thongTinNhanh(id: String): Map<String, Any?> = docThongTin(id, hoiNext(id), DuongNhanh.xemSan(id))

    private fun chu(o: JsonObject?): String = o?.let { it.getString("simpleText") ?: it.getString("content") ?: it.getArray("runs").filterIsInstance<JsonObject>().joinToString("") { r -> r.getString("text") ?: "" } } ?: ""
    /** "20,4 Tr người đăng ký" → 20400000; "1.234" → 1234. Không đọc được → -1. */
    internal fun soTat(s: String): Long {
        val m = Regex("""([\d.,]+)[\s\u00a0]*(T|Tr|N|B|M|K)?(?![\p{L}])""").find(s) ?: return -1
        val he = when (m.groupValues[2]) { "T", "B" -> 1e9; "Tr", "M" -> 1e6; "N", "K" -> 1e3; else -> 1.0 }
        return if (he == 1.0) m.groupValues[1].replace(Regex("[.,]"), "").toLongOrNull() ?: -1 else ((m.groupValues[1].replace(',', '.').toDoubleOrNull() ?: return -1) * he).toLong()
    }
    internal fun docThongTin(id: String, goc: JsonObject, d: DuongNhanh.Du?): Map<String, Any?> {
        val ds = goc.getObject("contents").getObject("twoColumnWatchNextResults").getObject("results").getObject("results").getArray("contents").filterIsInstance<JsonObject>()
        val p = ds.firstOrNull { it.has("videoPrimaryInfoRenderer") }?.getObject("videoPrimaryInfoRenderer") ?: JsonObject()
        val s = ds.firstOrNull { it.has("videoSecondaryInfoRenderer") }?.getObject("videoSecondaryInfoRenderer") ?: JsonObject()
        val o = s.getObject("owner").getObject("videoOwnerRenderer")
        val dem = p.getObject("viewCount").getObject("videoViewCountRenderer")
        val kenhMa = o.getObject("navigationEndpoint").getObject("browseEndpoint").getString("browseId") ?: d?.kenhMa ?: ""
        val lq = docLienQuan(goc).filter { it.id != id }
        NhatKy.tt("Thông tin $id (đường nhanh): liên quan ${lq.size}")
        return mapOf("moTa" to chu(s.getObject("attributedDescription")).trim(), "luc" to NguonYoutube.lucViet(chu(p.getObject("relativeDateText"))), "chuong" to emptyList<Any>(), "thich" to -1L, "the" to emptyList<String>(),
            "id" to id, "ten" to chu(p.getObject("title")).ifEmpty { d?.ten ?: "" }, "kenh" to chu(o.getObject("title")).ifEmpty { d?.kenh ?: "" }, "kenhUrl" to (if (kenhMa.isEmpty()) "" else "https://www.youtube.com/channel/$kenhMa"),
            "kenhAnh" to (o.getObject("thumbnail").getArray("thumbnails").filterIsInstance<JsonObject>().lastOrNull()?.getString("url") ?: ""), "kenhSub" to soTat(chu(o.getObject("subscriberCountText"))),
            "giay" to (d?.giay ?: 0L), "xem" to (dem.getString("originalViewCount")?.toLongOrNull() ?: soTat(chu(dem.getObject("viewCount")))), "anh" to (d?.anh ?: "https://i.ytimg.com/vi/$id/hqdefault.jpg"), "lienQuan" to lq.map { it.map() })
    }

    /** Nhặt mọi thẻ video trong cột đề xuất, dù nằm thẳng hay trong nhóm; thẻ hỏng thì bỏ riêng thẻ đó. */
    internal fun docLienQuan(goc: JsonObject): List<NguonYoutube.Muc> {
        val gop = StreamInfoItemsCollector(ServiceList.YouTube.serviceId)
        val gio = ServiceList.YouTube.getTimeAgoParser(Localization("en", "US"))
        fun di(x: Any?, sau: Int) {
            if (sau > 12) return
            when (x) {
                is JsonArray -> x.forEach { di(it, sau + 1) }
                is JsonObject -> when {
                    x.has("compactVideoRenderer") -> gop.commit(YoutubeStreamInfoItemExtractor(x.getObject("compactVideoRenderer"), gio))
                    x.has("lockupViewModel") -> x.getObject("lockupViewModel").let { if (it.getString("contentType") == "LOCKUP_CONTENT_TYPE_VIDEO") gop.commit(YoutubeStreamInfoItemLockupExtractor(it, gio)) }
                    else -> x.values.forEach { if (it is JsonObject || it is JsonArray) di(it, sau + 1) }
                }
            }
        }
        di(goc.getObject("contents").getObject("twoColumnWatchNextResults").getObject("secondaryResults"), 0)
        return NguonYoutube.doi(gop.items).distinctBy { it.id }
    }
}
