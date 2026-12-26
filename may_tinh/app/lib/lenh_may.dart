// Chia lệnh của giao diện: lệnh phát → mpv, chọn tệp / cửa sổ → tại đây, còn lại → lõi Java.
import 'dart:async';
import 'dart:io';
import 'package:dich_song_ngu/cai_dat_phien_dich.dart' show CaiDatPhienDich;
import 'package:dich_song_ngu/chu.dart';
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/man_hinh_youtube.dart' show moVideoYt;
import 'package:dich_song_ngu/may_tinh.dart';
import 'package:dich_song_ngu/phien_phat.dart';
import 'package:dich_song_ngu/xem_truoc.dart';
import 'package:dich_song_ngu/youtube.dart' show VideoYt;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'khung_noi.dart';
import 'loi_may.dart';
import 'rang_buoc.dart';
import 'trinh_phat_may.dart';
import 'xem_truoc_may.dart';

class LenhMay {
  final loi = LoiMay();
  late final phat = TrinhPhatMay(loi);
  late final noiVideo = KhungNoiChu('video', khiLenh: _lenhNoi, khiDong: (ma) {
    HopDen.ghi('TT', 'Khung nổi: đã tắt ($ma)');
    if (ma == 0) PhienPhat.ban.tatTheoCuaSoNho();
  });
  late final noiDich = KhungNoiChu('dich', khiLenh: _lenhDich, khiDong: (_) {
    if (_dangDich) loi.goi('dung');
  });
  bool _dangDich = false;
  Map<String, Object?> _khungDich = {};
  Timer? _nhipNoi;
  void Function()? khiVe; // trở về màn đang xem (khung nổi bấm "Trở về app")

  Future<void> khoi({required bool tatNhatKy}) async {
    loi.khiBao = _bao;
    loi.khiSongLai = () => phat.noiLai('lõi vừa mở lại');
    unawaited(loi.mo());
    RangBuocMay.tin.loi = xuLy;
    RangBuocMay.tin.toanMan = (b) async {
      MayTinh.toanMan.value = b;
      try {
        await windowManager.setFullScreen(b);
      } catch (e) {
        HopDen.loi('Toàn màn hình: $e');
      }
    };
    MayTinh.moKhungNoi = () => moKhungNoi();
    MayTinh.khungNoiMo = () => noiVideo.mo;
    XemTruoc.may = XemTruocMay(loi);
    if (tatNhatKy) unawaited(loi.goi('tatNhatKy'));
  }

  void hienCuaSo() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  /// Bấm đúp tệp video / kéo tệp vào biểu tượng app → mở và phát ngay. Trả false nếu không phải tệp video.
  Future<bool> moNgoai(String d) async {
    if (d.startsWith('http')) {
      await loi.goi('pcNhanLink', {'link': d});
      return true;
    }
    final f = File(d);
    if (!f.existsSync() || !_duoi.contains(d.split('.').last.toLowerCase())) return false;
    final ten = f.uri.pathSegments.last;
    final id = await loi.goi('tepDangKy', {'uri': Uri.file(f.absolute.path).toString(), 'ten': ten, 'nhan': 'File đã chọn'});
    final c = khoaDieuHuong.currentContext;
    if (c == null || !c.mounted || id == null) return false;
    HopDen.thaoTac('Mở tệp từ bên ngoài');
    unawaited(moVideoYt(c, VideoYt(id: '$id', ten: ten, kenh: 'File đã chọn')));
    return true;
  }

  static const _duoi = ['mp4', 'mkv', 'webm', 'avi', 'mov', 'm4v', 'ts', '3gp', 'wmv', 'flv', 'mpg', 'mpeg'];

  Future<Object?> xuLy(String ten, Map<String, Object?> a) async {
    if (TrinhPhatMay.lenhCuaMinh.contains(ten)) return phat.lenh(ten, a);
    switch (ten) {
      case 'thuNho':
        return await moKhungNoi() ? 'ok' : 'khongHoTro';
      case 'chiaSe':
        await Clipboard.setData(ClipboardData(text: '${a['chu'] ?? ''}'));
        _nhac(Chu.pcDaChep);
        return null;
      case 'sangManHinh':
        return 1.0;
      case 'amLuongMay':
        return 1.0;
      case 'tgMoApp':
        return DateTime.now().difference(_luc).inMilliseconds;
      case 'tepChon':
        final ds = await openFiles(acceptedTypeGroups: [XTypeGroup(label: 'Video', extensions: Platform.isLinux ? null : _duoi)]);
        if (ds.isEmpty) return {'huy': true};
        final ra = [
          for (final f in ds)
            {'id': await loi.goi('tepDangKy', {'uri': Uri.file(f.path).toString(), 'ten': f.name, 'nhan': 'File đã chọn'}), 'ten': f.name, 'nhan': 'File đã chọn', 'uri': Uri.file(f.path).toString()}
        ];
        return {...ra.first, 'ds': ra};
      case 'chonTepChu':
        final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'CSV, TXT, JSON', extensions: ['csv', 'txt', 'json'])]);
        if (f == null) return {'huy': true};
        return {'chu': await f.length() > 20 * 1024 * 1024 ? '' : await f.readAsString()};
      case 'pcThemThuMuc':
        final d = await getDirectoryPath();
        if (d == null) return false;
        await loi.goi(ten, {'duong': d});
        return true;
      case 'ngheGiong':
        return loi.goi('pcNgheGiong', {'khoa': (await CaiDatPhienDich.doc()).khoaGroq, 'ngonNgu': 'vi'});
      case 'batDau':
        MayTinh.cauDich.value = const [];
        return loi.goi(ten, a);
    }
    return loi.goi(ten, a);
  }

  final _luc = DateTime.now();
  static void _nhac(String s) {
    final c = khoaDieuHuong.currentContext;
    if (c != null) VoNhac.hien(s);
  }

  void _bao(String ten, Object? a) {
    switch (ten) {
      case 'gocVideo':
        phat.heSoGoc((a! as num).toDouble());
      case 'pcChoMang':
        phat.choMang = a == true;
      case 'pcLoi':
        unawaited(phat.hong('$a'));
      case 'khungDich':
        _capNhatDich((a! as Map).cast<String, Object?>());
      case 'bao':
        _nhac('$a');
      default:
        unawaited(RangBuocMay.tin.bao(ten, a));
    }
  }

  // ---------- dịch tiếng trong máy ----------
  Future<void> _capNhatDich(Map<String, Object?> m) async {
    if (m['hien'] == true) {
      _dangDich = true;
      _khungDich = {'co': 22.0};
      await noiDich.moKhung();
    } else if (m['hien'] == false) {
      _dangDich = false;
      MayTinh.ttDich.value = '';
      noiDich.dong();
      return;
    }
    if (m['tt'] is String) MayTinh.ttDich.value = '${m['tt']}';
    final d = '${m['dich'] ?? ''}';
    if (d.isNotEmpty && d != '…' && !d.startsWith('(')) {
      final ds = MayTinh.cauDich.value;
      MayTinh.cauDich.value = [...ds.length > 299 ? ds.sublist(ds.length - 299) : ds, (goc: '${_khungDich['goc'] ?? ''}', dich: d)];
    }
    _khungDich.addAll(m);
    noiDich.gui(m);
  }

  void _lenhDich(String v, Object? g) => v == 'san' ? noiDich.gui(_khungDich) : loi.goi('pcKhung', {'viec': v, 'bat': g == true});

  // ---------- khung nổi video ----------
  Future<bool> moKhungNoi() async {
    if (phat.linkHinh.isEmpty) return false;
    final ok = await noiVideo.moKhung();
    HopDen.ghi(ok ? 'TT' : 'LOI', ok ? 'Mở khung nổi' : 'Không mở được khung nổi');
    _nhipNoi ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _guiNoi());
    return ok;
  }

  void _guiNoi() {
    if (!noiVideo.mo) {
      _nhipNoi?.cancel();
      _nhipNoi = null;
      return;
    }
    final tin = PhienPhat.ban.tinCuaSoNho();
    if (tin == null) return noiVideo.dong(); // đã tắt video
    final co = phat.co;
    noiVideo.gui({'link': phat.linkHinh, 'ms': phat.ms, 'chay': phat.chay, 'toc': phat.toc, 'tong': phat.player.state.duration.inMilliseconds, 'rong': co.width, 'cao': co.height, ...tin});
  }

  void _lenhNoi(String v, Object? g) {
    final p = PhienPhat.ban;
    if (v == 'ghi') return HopDen.ghi('TT', 'Khung nổi: $g');
    if (v != 'san') HopDen.thaoTac('Khung nổi: $v');
    switch (v) {
      case 'chay':
        if (p.khung == null) unawaited(phat.lenh('pgChay', {'co': g == true})); // trực tiếp
        p.them?.chay(g == true);
        p.baoDoi();
      case 'am':
        unawaited(p.datAm((g! as num).toDouble()));
      case 'loa':
        unawaited(p.datAm(p.mucBamLoa));
        _guiNoi();
      case 'tua':
        p.tuaTay();
        p.khung?.tuaToi((g! as num).toInt());
      case 'truoc' || 'sau':
        // 1.9.26: màn xem không mở, hoặc cửa sổ đang thu xuống → đổi bài thẳng ở trình phát (trước: mở lại màn xem rồi đợi nửa giây, danh sách về chậm thì không làm gì)
        final man = p.manMo && !PhienPhat.dangChayNen();
        v == 'sau' ? (man ? MayTinh.videoSau() : p.sangKe()) : (man ? MayTinh.videoTruoc() : p.luiTruoc());
      case 'tiepNgay':
        p.phatTiepNgay();
        _guiNoi();
      case 'huyTiep':
        p.huyPhatTiep();
        _guiNoi();
      case 'thuLai':
        p.thuLai();
      case 'tat':
        noiVideo.dong();
        PhienPhat.ban.tatTheoCuaSoNho();
      case 've':
        noiVideo.dong();
        hienCuaSo();
        khiVe?.call();
      case 'san':
        _guiNoi();
    }
  }

  Future<void> tat() async {
    noiVideo.dong();
    noiDich.dong();
    await phat.tat();
    await loi.tat();
  }
}

/// Lời nhắc ngắn (đặt bởi vỏ app).
class VoNhac {
  static void Function(String s) hien = (_) {};
}
const kDuoiVideoMay = LenhMay._duoi;
