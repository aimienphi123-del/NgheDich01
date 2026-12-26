import 'package:flutter/material.dart';
import 'hop_den.dart';
import 'man_hinh_youtube.dart' show moVideoYt;
import 'may_tinh.dart' show MayTinh;
import 'phien_phat.dart' show PhienPhat, khoaDieuHuong;
import 'thanh_phat_nho.dart' show ThanhPhatNho;
import 'youtube.dart' show VideoYt;

typedef ChoXem = ({VideoYt v, int ms, String goc, String dich});
typedef _Man = ({ChoXem cho, List<ChoXem> truoc});
typedef _Lop = ({String? ten, _Man? xem, WidgetBuilder? dung});
typedef _The = ({int tab, List<_Lop> lop, ChoXem? nho});

class ChanLuiVoi with WidgetsBindingObserver {
  @override
  Future<bool> didPopRoute() async {
    final n = khoaDieuHuong.currentState, r = n == null ? null : LuiTrang._tren(n);
    return r is ModalRoute && r.subtreeContext == null;
  }
}

class LuiTrang {
  static const toiDa = 30;
  static final co = ValueNotifier<bool>(false); // còn chỗ để lùi
  static final _cua = Expando<_Man>(); // màn xem → video của nó + các video đã xem trước nó
  static final _dung = Expando<WidgetBuilder>(); // trang tự khai cách dựng lại (màn Tìm: kèm chữ đã tìm)
  static final _duoi = Expando<List<_Lop>>(); // trang vừa mở lại → các tầng bên dưới nó chưa mở
  static final _the = <_The>[]; // các mục đã rời ở menu trên
  static final _ngan = <Route<dynamic>>[]; // các trang đang mở, dưới → trên (QuanSatMay ghi)

  static void datLai() {
    _the.clear();
    _ngan.clear();
    co.value = false;
  }

  // ---------- QuanSatMay báo ----------
  static void them(Route<dynamic> r) => r is PageRoute ? _ngan.add(r) : null;
  static void bot(Route<dynamic>? r) => _ngan.remove(r);
  static void doi(Route<dynamic>? cu, Route<dynamic>? moi) {
    final i = cu == null ? -1 : _ngan.indexOf(cu);
    if (i >= 0 && moi != null) _ngan[i] = moi;
  }

  static String get tenTren => _ngan.isEmpty ? '' : '${_ngan.last.settings.name ?? ''}';

  /// Màn trên cùng (không đóng gì).
  static Route<dynamic>? _tren(NavigatorState n) {
    Route<dynamic>? r;
    n.popUntil((x) {
      r = x;
      return true;
    });
    return r;
  }

  static void _tinh() => co.value = (khoaDieuHuong.currentState?.canPop() ?? false) || _the.isNotEmpty;

  /// Gọi khi màn đổi (QuanSatMay): có thể đang giữa lúc dựng màn → tính sau khi vẽ xong.
  static void hen() => WidgetsBinding.instance.addPostFrameCallback((_) => _tinh());

  /// Trang khai cách dựng lại chính nó.
  static void nhoDung(Route<dynamic>? r, WidgetBuilder b) => r == null ? null : _dung[r] = b;

  /// moVideoYt gọi ngay trước khi đổi màn. [tu] = màn xem bị thay (null = mở từ trang khác).
  static void ghiVideo(Route<dynamic>? tu, Route<dynamic> moi, VideoYt v, {VideoYt? dangXem, int ms = 0, required String goc, required String dich, bool lui = false}) {
    final cu = tu == null ? null : _cua[tu];
    final ds = [...?cu?.truoc];
    if (tu != null) _duoi[moi] = _duoi[tu];
    if (tu != null && lui) {
      if (ds.isNotEmpty && ds.last.v.id == v.id) ds.removeLast();
    } else if (tu != null) {
      final roi = cu?.cho.v ?? dangXem;
      if (roi != null && roi.id != v.id) {
        ds.add((v: roi, ms: dangXem?.id == roi.id ? ms : 0, goc: cu?.cho.goc ?? goc, dich: cu?.cho.dich ?? dich));
        if (ds.length > toiDa) ds.removeAt(0);
      }
    }
    _cua[moi] = (cho: (v: v, ms: 0, goc: goc, dich: dich), truoc: ds);
  }

  static bool _laXem(Route<dynamic> r) => r.settings.name == 'phat' || r.settings.name == 'live';

  static _Lop _lopCua(Route<dynamic> r) {
    final p = PhienPhat.ban;
    if (_laXem(r)) {
      final m = _cua[r], v = m?.cho.v ?? p.video;
      if (v != null) return (ten: r.settings.name, xem: (cho: (v: v, ms: p.choXem(v.id, m?.cho.ms ?? 0), goc: m?.cho.goc ?? p.goc, dich: m?.cho.dich ?? p.dich), truoc: m?.truoc ?? const []), dung: null);
    }
    return (ten: r.settings.name, xem: null, dung: _dung[r] ?? (r is MaterialPageRoute ? r.builder : null));
  }

  /// Menu trên đổi mục: gọi TRƯỚC khi đóng các màn đang mở.
  static void ghiThe(int cu, int moi) {
    final n = khoaDieuHuong.currentState;
    if (n == null) return;
    n.popUntil((r) => r is! PopupRoute); // bảng đang mở trên màn đó
    final lop = [
      for (final r in _ngan)
        if (r.isActive && r.navigator == n && !r.isFirst) ...[...?_duoi[r], _lopCua(r)], // LT-6
    ].where((l) => l.xem != null || l.dung != null).toList();
    if (lop.isEmpty && cu == moi) return; // bấm lại đúng mục đang mở → chỉ về đầu trang
    final p = PhienPhat.ban, v = p.video;
    _the.add((tab: cu, lop: lop, nho: p.coMini && v != null ? (v: v, ms: p.ms, goc: p.goc, dich: p.dich) : null));
    if (_the.length > toiDa) _the.removeAt(0);
    _tinh();
  }

  static void lui() {
    final n = khoaDieuHuong.currentState;
    if (n == null) return;
    final p = PhienPhat.ban, r = _tren(n);
    final m = r is PageRoute ? _cua[r] : null;
    if (r is PageRoute && m != null && m.truoc.isNotEmpty) {
      final c = r.subtreeContext, x = m.truoc.last; // LT-2
      if (c == null || !c.mounted) return; // bấm dồn: màn vừa đổi chưa vẽ xong
      HopDen.thaoTac('Trở về: video trước ${x.v.id}');
      p.daQua.removeWhere((y) => y.id == x.v.id);
      moVideoYt(c, x.v, goc: x.goc, dich: x.dich, ms: p.choXem(x.v.id, x.ms), lui: true); // LT-7
      return;
    }
    if (n.canPop()) {
      if (r is ModalRoute && r.subtreeContext == null) return; // hai cú bấm trong cùng một khung hình: màn vừa mở lại chưa vẽ xong thì chưa đóng được
      final d = r is PageRoute ? _duoi[r] : null;
      HopDen.thaoTac(r is PopupRoute ? 'Trở về: đóng bảng' : 'Trở về: rời màn ${r?.settings.name ?? ''}');
      if (r != null && d != null && d.isNotEmpty) {
        _moLop(n, d, thay: r); // LT-6
      } else {
        n.maybePop(); // LT-1, LT-3
      }
      return;
    }
    if (_the.isEmpty) return; // LT-5
    final t = _the.removeLast(); // LT-4
    HopDen.thaoTac('Trở về: mục ${t.tab}${t.lop.isEmpty ? '' : ' · ${t.lop.length} tầng, trên cùng ${t.lop.last.xem?.cho.v.id ?? t.lop.last.ten ?? ''}'}');
    MayTinh.tab.value = t.tab;
    if (t.lop.isNotEmpty) _moLop(n, t.lop);
    final nho = t.nho;
    if (nho != null && p.clipDaThay == nho.v.id) {
      p.clipDaThay = '';
      WidgetsBinding.instance.addPostFrameCallback((_) => p.khung == null ? p.moNgoaiMan(nho.v, tuMs: p.choXem(nho.v.id, nho.ms)) : null); // LT-8: sau khi thẻ Clip đã nhả trình phát
    }
    _tinh();
  }

  /// Mở lại tầng trên cùng của [lop], các tầng dưới để dành cho lần Trở về sau.
  static void _moLop(NavigatorState n, List<_Lop> lop, {Route<dynamic>? thay}) {
    final t = lop.last, duoi = lop.sublist(0, lop.length - 1), xem = t.xem, p = PhienPhat.ban;
    if (xem != null) {
      final x = xem.cho;
      p.video?.id == x.v.id && p.khung != null && !x.v.live && !p.manMo ? ThanhPhatNho.moLaiMay() : moVideoYt(n.context, x.v, goc: x.goc, dich: x.dich, ms: p.choXem(x.v.id, x.ms), lui: true);
      final moi = _tren(n);
      if (moi != null && _laXem(moi) && moi != thay) {
        _cua[moi] = xem;
        _duoi[moi] = duoi;
        if (thay != null) n.removeRoute(thay);
      }
      return;
    }
    final moi = MaterialPageRoute<void>(settings: RouteSettings(name: t.ten), builder: t.dung!);
    _dung[moi] = t.dung;
    _duoi[moi] = duoi;
    thay != null ? n.pushReplacement(moi) : n.push(moi);
  }
}
