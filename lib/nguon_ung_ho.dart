import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'hop_den.dart';

class ThongTinUngHo {
  final String nganHang, so, chu;
  final List<({String ten, Uint8List anh})> ma;
  const ThongTinUngHo({required this.nganHang, required this.so, required this.chu, required this.ma});

  /// Số chia nhóm 4 cho dễ đọc.
  String get soDep => so.replaceAllMapped(RegExp(r'.{4}(?=.)'), (m) => '${m[0]} ');

  static Future<ThongTinUngHo> _doc(Future<Uint8List> Function(String tep) lay) async {
    final j = jsonDecode(utf8.decode(await lay('ung_ho.json'))) as Map;
    final so = '${j['soTaiKhoan'] ?? ''}'.replaceAll(RegExp(r'[\s.]'), '');
    if (so.isNotEmpty && !RegExp(r'^\d{6,19}$').hasMatch(so)) throw const FormatException('số tài khoản sai dạng');
    final ma = await Future.wait([
      for (final m in (j['ma'] as List? ?? const []))
        () async {
          final tep = '${(m as Map)['anh']}';
          if (!RegExp(r'^[\w-]+\.(png|jpg|jpeg|webp)$').hasMatch(tep)) throw FormatException('tên ảnh lạ: $tep');
          final b = await lay(tep);
          (await (await ui.instantiateImageCodec(b)).getNextFrame()).image.dispose(); // ảnh hỏng → văng → dùng bản đi kèm
          return (ten: '${m['ten']}', anh: b);
        }(),
    ]);
    if (so.isEmpty && ma.isEmpty) throw const FormatException('trống');
    return ThongTinUngHo(nganHang: '${j['nganHang'] ?? ''}', so: so, chu: '${j['chuTaiKhoan'] ?? ''}', ma: ma);
  }
}

class NguonUngHo {
  /// Trang chính thức của app. Mỗi lượt lấy trọn từ đây, không được thì dùng trọn bản trong app.
  static const _goc = 'https://raw.githubusercontent.com/aimienphi123-del/NgheDich01/main/assets/ung_ho/';
  static const _cho = Duration(seconds: 5);

  static Future<Uint8List> Function(String link)? mang = Platform.environment.containsKey('FLUTTER_TEST') ? null : _taiMang;

  static Future<Uint8List> _taiMang(String link) async {
    final h = HttpClient()..connectionTimeout = _cho;
    try {
      final r = await (await h.getUrl(Uri.parse(link))).close();
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      final b = BytesBuilder(copy: false);
      await for (final d in r) {
        b.add(d);
        if (b.length > 3000000) throw const HttpException('tệp quá lớn');
      }
      return b.takeBytes();
    } finally {
      h.close(force: true);
    }
  }

  static Future<Uint8List> _trongApp(String tep) async {
    final b = await rootBundle.load('assets/ung_ho/$tep');
    return b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
  }

  static Future<ThongTinUngHo> lay() async {
    final m = mang;
    if (m != null) {
      try {
        final t = await ThongTinUngHo._doc((tep) => m('$_goc$tep')).timeout(_cho);
        HopDen.ghi('TT', 'Ủng hộ: dùng thông tin mới nhất trên mạng');
        return t;
      } catch (e) {
        HopDen.ghi('TT', 'Ủng hộ: dùng thông tin trong app (${e.runtimeType})');
      }
    }
    return ThongTinUngHo._doc(_trongApp);
  }
}
