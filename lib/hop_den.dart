import 'man_cho.dart' show kPhienBan;
import 'may_tinh.dart' show MayTinh;
import 'cau_hinh.dart';

class HopDen {
  static final List<String> _dong = [];

  static List<String> get dong => List.unmodifiable(_dong);

  static void ghi(String loai, String noiDung) {
    if (!kHopDen) return;
    final t = DateTime.now().toIso8601String().substring(11, 23);
    _dong.add('$t [$loai] $noiDung');
    while (_dong.length > kNhatKyToiDa) {
      _dong.removeAt(0);
    }
  }

  static void thaoTac(String s) => ghi('BAM', s);
  static void loi(String s) => ghi('LOI', s);

  /// Gộp nhật ký giao diện + nhật ký lõi thành một khối để dán gửi.
  static String gop({String thongTinMay = '', String nhatKyLoi = ''}) {
    return [
      'Nghe Dịch 01 ${MayTinh.bat ? 'máy tính' : 'Android'} $kPhienBan',
      thongTinMay,
      '---- Giao diện ----',
      ..._dong,
      '---- Lõi ----',
      nhatKyLoi,
    ].join('\n');
  }

  static void xoa() => _dong.clear();
}
