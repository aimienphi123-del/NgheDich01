import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'bao_nhe.dart';
import 'cau_hinh.dart';
import 'chu.dart';
import 'dich_bai.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'may_tinh.dart';
import 'phien_phat.dart';
import 'trang_k.dart' show MauK;
import 'trang_thai_nut.dart';

class PhuDeClip extends ChangeNotifier {
  PhuDeClip({required this.goc, required this.dich});
  final String goc, dich;
  static const doi = Duration(milliseconds: 700), lauBao = Duration(milliseconds: 2500);

  bool chu = false, dichChu = false;
  bool get noi => PhienPhat.ban.longTieng;
  bool get _can => chu || dichChu || noi;

  String _id = '', _dangLay = '', _khong = '', _loi = '', _bao = '';
  Timer? _hen, _anBao;
  bool _dong = false;

  bool get dangLay => _dangLay.isNotEmpty && _dangLay == _id;
  bool get khongCo => _khong.isNotEmpty && _khong == _id;

  Future<void> nap() async {
    try {
      final p = await SharedPreferences.getInstance();
      chu = p.getBool('clipPhuDe') ?? false;
      dichChu = p.getBool('clipDich') ?? false;
    } catch (_) {}
    if (_dong) return;
    notifyListeners();
    _xet();
  }

  Future<void> _luu() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('clipPhuDe', chu);
      await p.setBool('clipDich', dichChu);
    } catch (_) {}
  }

  /// Clip [id] vừa bắt đầu phát ('' = thôi phát).
  void vao(String id) {
    if (id == _id) return;
    _id = id;
    _bao = '';
    _anBao?.cancel();
    _dangLay = '';
    _xet();
  }

  void _xet({bool ngay = false}) {
    _hen?.cancel();
    if (_dong || _id.isEmpty || !_can || dangLay) return;
    final id = _id;
    if (PhienPhat.ban.pd?.id == id) {
      unawaited(_dichNeuCan(id));
      return;
    }
    if (khongCo && !ngay) return;
    ngay ? unawaited(_lay(id)) : _hen = Timer(doi, () => _lay(id));
  }

  bool _con(String id) => !_dong && _id == id && PhienPhat.ban.clip && PhienPhat.ban.id == id;

  Future<void> _lay(String id) async {
    if (!_con(id)) return;
    _dangLay = id;
    _khong = _loi = '';
    notifyListeners();
    final r = await DongCo.layPhuDeYoutube('https://www.youtube.com/watch?v=$id', goc);
    if (_dangLay == id) _dangLay = '';
    if (!_con(id)) return;
    if (r.doan.isEmpty) {
      _khong = id;
      _loi = r.loi;
      PhienPhat.ban.ngungLtKhongPhuDe(id);
      _baoHinh(cauLoi);
      return;
    }
    PhienPhat.ban.pd = r;
    await DichBai.ban.nap(id, r.ma.isEmpty ? goc : r.ma, dich);
    if (!_con(id)) return;
    notifyListeners();
    await _dichNeuCan(id);
  }

  String get cauLoi => switch (_loi) { 'biChan' || 'khongMang' || 'canDangNhap' => Chu.loiPhuDe[_loi]!, _ => Chu.clipKhongPhuDe };

  bool get daSan => PhienPhat.ban.pd?.id == _id && maTieng(PhienPhat.ban.pd!.ma) == dich;

  Future<void> _dichNeuCan(String id) async {
    if (!(dichChu || noi) || daSan) return;
    final db = DichBai.ban, pd = PhienPhat.ban.pd!;
    if (db.cua(id, dich)?.hoanTat == true || db.dangDichSang(id, dich)) return;
    await db.batDau(pd, dich, tuNhan: goc == kTuNhan);
    if (_con(id)) {
      db.uuTien(id, PhienPhat.ban.ms);
    } else if (db.dangDich(id)) {
      await db.dung();
    }
    if (!_dong) notifyListeners();
  }

  void _baoHinh(String s) {
    _bao = s;
    _anBao?.cancel();
    _anBao = Timer(lauBao, () {
      _bao = '';
      if (!_dong) notifyListeners();
    });
    notifyListeners();
  }

  // ---------- bấm nút ----------
  void bamChu() {
    chu = !chu;
    HopDen.thaoTac('Clip: ${chu ? 'bật' : 'tắt'} phụ đề');
    if (!chu && dichChu) {
      dichChu = false; // tắt chữ thì thôi dịch chữ (lồng tiếng vẫn tự dịch để đọc)
      _thoiDich();
    }
    _sauBam(chu);
  }

  void bamDich() {
    dichChu = !dichChu;
    HopDen.thaoTac('Clip: ${dichChu ? 'bật' : 'tắt'} dịch');
    if (dichChu) {
      chu = true;
    } else {
      _thoiDich();
    }
    _sauBam(dichChu);
    if (dichChu && daSan) _baoHinh(Chu.daSanNgonNgu);
  }

  void bamNoi() {
    final bat = !noi;
    PhienPhat.ban.datLongTieng(bat);
    if (!bat && !dichChu) _thoiDich();
    _sauBam(bat);
  }

  void _thoiDich() {
    if (!noi && DichBai.ban.dangDich(_id)) DichBai.ban.dung();
  }

  void _sauBam(bool bat) {
    _bao = ''; // bấm tiếp → lời báo cũ nhường chỗ cho chữ mới
    unawaited(_luu());
    notifyListeners();
    if (!bat) return _can ? null : _hen?.cancel();
    if (khongCo && _loi.isEmpty) return _baoHinh(cauLoi); // đã biết clip này không có phụ đề
    _xet(ngay: true);
  }

  /// Dòng chữ đang hiện trên hình: lời báo, hoặc câu phụ đề. Trống = không vẽ gì.
  ({String chu, bool bao}) get dong {
    if (_bao.isNotEmpty) return (chu: _bao, bao: true);
    if (!chu) return (chu: '', bao: false);
    return (chu: PhienPhat.ban.cauTai(PhienPhat.ban.ms, luon: true, chiGoc: !dichChu), bao: false);
  }

  /// Nút Dịch: đang dịch (vòng tiến độ), lỗi.
  TrangThaiNut get ttDichChu {
    final db = DichBai.ban, b = db.cua(_id, dich);
    return ttDich(dang: db.dangDichSang(_id, dich), td: db.tienDo, cungVideo: db.cungViec(_id, dich), hoanTat: b?.hoanTat ?? false, daCo: b?.xong ?? 0, tongCau: b?.cau.length ?? 0, loi: db.loiId == _id && db.loiDich == dich ? db.loi : '');
  }

  @override
  void dispose() {
    _dong = true;
    _hen?.cancel();
    _anBao?.cancel();
    super.dispose();
  }
}

/// Ba công tắc. [doc] = cột nút tròn ở mép phải hình (điện thoại); ngược lại là hàng nút có chữ (máy tính).
class NutPhuDeClip extends StatelessWidget {
  const NutPhuDeClip({super.key, required this.c, required this.doc});
  final PhuDeClip c;
  final bool doc;

  @override
  Widget build(BuildContext context) {
    final tt = c.ttDichChu, co = !c.khongCo;
    final dangDich = c.dichChu && (tt.tt == TtNut.dang || c.dangLay);
    final loi = c.dichChu && tt.tt == TtNut.loi;
    final ds = [
      (khoa: 'clipCC', ic: co ? (c.chu ? Icons.closed_caption_rounded : Icons.closed_caption_outlined) : Icons.closed_caption_disabled_outlined, chu: Chu.tabPhuDe, bat: c.chu, dang: c.chu && !c.dichChu && c.dangLay, pt: null, loi: false, bam: c.bamChu),
      (khoa: 'clipDich', ic: Icons.translate, chu: Chu.nutDich, bat: c.dichChu, dang: dangDich, pt: c.dangLay ? null : tt.pt, loi: loi, bam: c.bamDich),
      (khoa: 'clipNoi', ic: Icons.record_voice_over_outlined, chu: Chu.longTieng, bat: c.noi, dang: c.noi && !c.dichChu && (tt.tt == TtNut.dang || c.dangLay), pt: c.dangLay ? null : tt.pt, loi: false, bam: c.bamNoi),
    ];
    if (doc) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        for (final n in ds)
          SizedBox(
            width: 48,
            height: 48,
            child: Stack(alignment: Alignment.center, children: [
              Material(
                color: n.bat ? MauK.timNen : const Color(0x99000000),
                shape: const CircleBorder(),
                child: InkWell(
                  key: Key(n.khoa),
                  customBorder: const CircleBorder(),
                  onTap: () => _bam(context, n.bam, n.khoa == 'clipDich' && n.loi, tt),
                  child: SizedBox(width: 40, height: 40, child: Icon(n.ic, size: 22, color: n.loi ? const Color(0xFFFF8A8E) : (n.bat ? MauK.tim : Colors.white), semanticLabel: n.chu)),
                ),
              ),
              if (n.dang) IgnorePointer(child: SizedBox(width: 40, height: 40, child: CircularProgressIndicator(value: n.pt, strokeWidth: 2.4, color: MauK.cam))),
            ]),
          ),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final n in ds)
        Material(
          color: n.bat ? MauK.timNen : nenNut(MauK.the2),
          shape: hinhNut(19, chon: n.bat),
          child: InkWell(
            key: Key(n.khoa),
            borderRadius: BorderRadius.circular(19),
            onTap: () => _bam(context, n.bam, n.khoa == 'clipDich' && n.loi, tt),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                n.dang
                    ? SizedBox(width: 17, height: 17, child: CircularProgressIndicator(value: n.pt, strokeWidth: 2.2, color: MauK.cam))
                    : Icon(n.ic, size: 17, color: n.loi ? const Color(0xFFFF8A8E) : (n.bat ? MauK.tim : MauK.chu)),
                const SizedBox(width: 6),
                Text(n.chu, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: n.bat ? MauK.tim : MauK.chu)),
              ]),
            ),
          ),
        ),
    ]);
  }

  /// Đang báo lỗi dịch → bấm là nói rõ lỗi gì và cho thử lại (không tắt mất công tắc).
  void _bam(BuildContext context, VoidCallback bam, bool loi, TrangThaiNut tt) {
    if (!loi) return bam();
    baoNhe(context, tt.bao.isEmpty ? Chu.nutLoiDich : tt.bao, nut: Chu.thuLai, bamNut: () => c._xet(ngay: true));
  }
}

/// Câu phụ đề ở đáy hình.
class DongPhuDeClip extends StatelessWidget {
  const DongPhuDeClip({super.key, required this.c, this.co = 16});
  final PhuDeClip c;
  final double co;
  @override
  Widget build(BuildContext context) {
    final d = c.dong;
    if (d.chu.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Container(
          key: Key(d.bao ? 'clipBaoPd' : 'clipCau'),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
          child: Text(d.chu, textAlign: TextAlign.center, style: TextStyle(color: d.bao ? Colors.white : MauRap.phuDe, fontSize: d.bao ? 14 : co, fontWeight: FontWeight.w600, height: 1.3)),
        ),
      ),
    );
  }
}
