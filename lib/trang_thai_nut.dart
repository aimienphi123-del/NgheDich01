import 'chu.dart';
import 'dich_bai.dart' show TienDoDich;

enum TtNut { thuong, dang, xong, loi }

enum SuaLoi { khong, dich, caiGiong, chonGiong }

class TrangThaiNut {
  final TtNut tt;
  final String nhan, bao;
  final double? pt; // null khi đang chạy mà chưa biết tổng
  final SuaLoi sua;
  const TrangThaiNut(this.tt, this.nhan, {this.pt, this.bao = '', this.sua = SuaLoi.khong});
}

TrangThaiNut ttDich({required bool dang, required TienDoDich td, required bool cungVideo, required bool hoanTat, required int daCo, required int tongCau, String loi = ''}) {
  if (dang) {
    if (td.giaiDoan == 'docLuot' || td.tong == 0) return const TrangThaiNut(TtNut.dang, Chu.dangDich);
    final p = (td.xong / td.tong).clamp(0.0, 1.0);
    return TrangThaiNut(TtNut.dang, '${Chu.nutDich} ${(p * 100).floor()}%', pt: p);
  }
  if (hoanTat) return const TrangThaiNut(TtNut.xong, Chu.nutDaDich);
  if (loi.isNotEmpty && loi != 'loi') return TrangThaiNut(TtNut.loi, Chu.nutLoiDich, bao: loi == 'banViecKhac' ? Chu.loiDichBai[loi]! : Chu.loiDichKhongChay, sua: SuaLoi.dich);
  final con = tongCau - daCo;
  if (loi == 'loi' || (cungVideo && td.giaiDoan == 'xong' && td.tong > 0 && td.xong < td.tong)) {
    return TrangThaiNut(TtNut.loi, Chu.nutLoiDich, bao: con > 0 && tongCau > 0 ? '${Chu.loiDichCon} $con ${Chu.cau}' : Chu.loiDichDung, sua: SuaLoi.dich);
  }
  return TrangThaiNut(TtNut.thuong, daCo > 0 ? Chu.dichTiep : Chu.nutDich);
}

/// File trong máy (NgheTep): lõi trả {dang, tongMs, vung: [[bd, kt]…], loi}.
TrangThaiNut ttDichTep(Map tt, {bool coBanDich = false}) {
  final tong = (tt['tongMs'] as num?)?.toInt() ?? 0;
  var xong = 0;
  for (final v in (tt['vung'] as List?) ?? const []) {
    xong += ((v as List)[1] as num).toInt() - (v[0] as num).toInt();
  }
  final p = tong > 0 ? (xong / tong).clamp(0.0, 1.0) : 0.0;
  if (tt['dang'] == true && tt['loi'] == 'mang') return const TrangThaiNut(TtNut.dang, Chu.nutChoMang); // lõi tự thử lại mỗi 5 giây
  if (tt['dang'] == true) return tong > 0 ? TrangThaiNut(TtNut.dang, '${Chu.nutDich} ${(p * 100).floor()}%', pt: p) : const TrangThaiNut(TtNut.dang, Chu.dangDich);
  final loi = '${tt['loi'] ?? ''}';
  if (loi.isNotEmpty && tt['dang'] != true) {
    return TrangThaiNut(TtNut.loi, Chu.nutLoiDich,
        bao: switch (loi) { 'khoa' => Chu.canKhoaGroqTep, 'khongTieng' => Chu.khongCoTieng, _ => Chu.loiDichDung }, sua: SuaLoi.dich);
  }
  if (tt['xong'] == true || tong > 0 && p >= 0.98) return const TrangThaiNut(TtNut.xong, Chu.nutDaDich);
  return TrangThaiNut(TtNut.thuong, coBanDich ? Chu.dichTiep : Chu.nutDich);
}

/// [tt] = trạng thái lõi trả cho ĐÚNG video này (khác video → truyền {}).
TrangThaiNut ttLongTieng({required bool bat, required bool dungDuoc, required bool dangDich, required bool coBanDich, required Map tt}) {
  const nghi = TrangThaiNut(TtNut.thuong, Chu.longTieng);
  if (!bat || !dungDuoc) return nghi;
  switch ('${tt['loi'] ?? ''}') {
    case '':
      break;
    case 'taoGiong':
      return const TrangThaiNut(TtNut.loi, Chu.nutLoiGiong, bao: Chu.loiTaoGiong, sua: SuaLoi.chonGiong);
    default: // thieuTiengViet, khongTts
      return const TrangThaiNut(TtNut.loi, Chu.nutLoiGiong, bao: Chu.loiThieuGiong, sua: SuaLoi.caiGiong);
  }
  if (tt.isEmpty) return nghi;
  final tong = (tt['tong'] as num?)?.toInt() ?? 0;
  if (tong == 0) {
    if (dangDich) return const TrangThaiNut(TtNut.dang, Chu.nutChoDich);
    if (!coBanDich) return const TrangThaiNut(TtNut.loi, Chu.nutChuaDich, bao: Chu.loiChuaDich, sua: SuaLoi.dich);
    return const TrangThaiNut(TtNut.dang, Chu.nutChoGiong);
  }
  final co = (tt['ganCo'] as num?)?.toInt() ?? 0, can = (tt['ganTong'] as num?)?.toInt() ?? 0;
  if (tt['dangDoc'] == true || can == 0 || co > 0) return nghi;
  return const TrangThaiNut(TtNut.dang, Chu.nutChoGiong);
}
