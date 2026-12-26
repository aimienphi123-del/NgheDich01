import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'kho_khoa.dart';
import 'cau_hinh.dart' show kGiongGemini, kTuNhan, maTieng;
import 'bao_nhe.dart' show baoNhe;
import 'chu.dart';
import 'dich_bai.dart';
import 'dong_co.dart' show PhuDeVideo, DongCo;
import 'hop_den.dart';
import 'khung_phat_goc.dart';
import 'khung_phat_youtube.dart' show BaoHet;
import 'may_tinh.dart' show MayTinh;
import 'trinh_phat.dart';
import 'youtube.dart';

/// Điều hướng chung (thanh phát nhỏ mở lại màn phát từ bất kỳ màn nào).
final khoaDieuHuong = GlobalKey<NavigatorState>();

/// 1.9.9 NỀN1: nghe app quay lại từ nền để đưa màn phát sang video đã tự phát tiếp lúc chạy nền.
class _NgheVongDoi with WidgetsBindingObserver {
  _NgheVongDoi(this.p);
  final PhienPhat p;
  void gan() => WidgetsBinding.instance.addObserver(this);
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!PhienPhat.dangChayNen()) p.veTuNen(); // điện thoại: resumed; máy tính: cửa sổ vẽ lại được là đủ (chưa cần bấm vào)
  }
}

class PhienPhat extends ChangeNotifier {
  static final ban = PhienPhat._();
  PhienPhat._();

  KhungPhat? khung;
  VideoYt? video;
  PhuDeVideo? _pdHien;
  PhuDeVideo? get pd => _pdHien;
  set pd(PhuDeVideo? v) {
    _pdHien = v;
    // 1.9.17 NT: phụ đề về, tiếng thật (hoặc tiếng đích) khác cái đã gửi → lồng tiếng lại theo tiếng thật
    final dungVideo = v != null && v.id == id; // E4: phụ đề video cũ về muộn không được bật/tắt lồng tiếng video mới
    if (dungVideo && longTieng && !daLaTiengDich && v.ma.isNotEmpty && '$id|${maTieng(v.ma)}|$dich' != _ltGui) _batLt();
    if (dungVideo && longTieng && daLaTiengDich) {
      HopDen.ghi('TT', 'Lồng tiếng: video đã là tiếng ${v.ma}, không cần lồng tiếng');
      _hoiLt?.cancel();
      ltTT = const {};
      _ltGui = '';
      DongCoKenh.goi('ltTat');
    }
  }
  /// Tiếng nói trong video = tiếng đích: phụ đề đang dùng là tiếng đích VÀ YouTube có phụ đề TỰ ĐỘNG (nhận giọng) tiếng đích.
  /// (Video tiếng Anh chỉ có phụ đề Việt do người làm thì vẫn lồng tiếng như thường.)
  String _daBaoTiengDich = '';
  bool get daLaTiengDich {
    final p = _pdHien;
    if (p == null) return false;
    return maTieng(p.ma) == dich && (p.tuDong || p.cacRanh.any((r) => r.contains('tự động') && maTieng(r) == dich));
  }
  String _ltGui = ''; // lệnh lồng tiếng gửi gần nhất: id|tiếng gốc|tiếng đích
  String goc = 'en', _dich = 'vi';
  String get dich => _dich;

  /// 1.9.18 E3: đổi tiếng dịch → danh sách giọng máy cũng khác; bỏ danh sách cũ ngay để tên riêng không gắn nhầm giọng tiếng khác.
  set dich(String v) {
    if (v == _dich) return;
    _dich = v;
    _theoTieng();
  }

  Map<String, List<String>> _mayTheoTieng = {};
  Map<String, ({String giong, List<String> vong})> _chonTheoTieng = {};
  void _theoTieng() {
    dsGiongMay = _mayTheoTieng[_dich] ?? const [];
    TenGiong.may = dsGiongMay;
    final c = _chonTheoTieng[_dich];
    if (c != null) {
      giongLt = c.giong;
      _vongDat = c.vong;
    } else if (giongLt.startsWith('may:')) {
      giongLt = 'may:0';
      _vongDat = const [];
    }
  }

  Future<void> _luuTheoTieng() async {
    _chonTheoTieng[_dich] = (giong: giongLt, vong: _vongDat);
    if (dsGiongMay.isNotEmpty) _mayTheoTieng[_dich] = dsGiongMay;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('giongLt', giongLt);
      await p.setStringList('vongLt', _vongDat);
      await p.setString('giongTheoTieng', jsonEncode({
        'may': _mayTheoTieng,
        'chon': {for (final e in _chonTheoTieng.entries) e.key: [e.value.giong, ...e.value.vong]},
      }));
    } catch (_) {}
  }

  void _docTheoTieng(SharedPreferences p) {
    try {
      final m = jsonDecode(p.getString('giongTheoTieng') ?? '{}') as Map;
      _mayTheoTieng = {for (final e in ((m['may'] as Map?) ?? const {}).entries) '${e.key}': [for (final x in e.value as List) '$x']};
      _chonTheoTieng = {
        for (final e in ((m['chon'] as Map?) ?? const {}).entries)
          if ((e.value as List).isNotEmpty) '${e.key}': (giong: '${(e.value as List).first}', vong: [for (final x in (e.value as List).skip(1)) '$x']),
      };
    } catch (e) {
      _mayTheoTieng = {};
      _chonTheoTieng = {};
      HopDen.loi('Đọc giọng theo tiếng: $e');
    }
    // máy cũ: giọng đã chọn thuộc về tiếng đang dùng
    _chonTheoTieng.putIfAbsent(_dich, () => (giong: giongLt, vong: _vongDat));
    _theoTieng();
  }
  int ms = 0;
  int _soManMo = 0; // số màn phát đang mở (mở video khác từ màn phát: màn mới mở trước khi màn cũ đóng)
  bool get manMo => _soManMo > 0;
  @visibleForTesting
  String get soiMan => 'số màn $_soManMo, clip $clip, khung ${khung.runtimeType}, đè ${moCheMan != null}';
  int manGiuLai = 0;
  final List<VideoYt> hangCho = [];
  /// 1.7.9: video đã xem trước trong phiên này (nút Video trước). Tối đa 30.
  final List<VideoYt> daQua = [];
  bool lapLai = false; // 1.7.3.8 (7): lặp lại video đang xem (hết → phát lại từ đầu)
  bool clip = false; // 1.7.3.3: đang phát ở thẻ Clip → hết video thì lặp lại, không nhảy hàng chờ / video liên quan
  StreamSubscription? _nghe;

  // cài đặt nhớ lâu (S7)
  double tocDo = 1;
  bool phuDeBat = true;
  bool canBang = false; // 1.6.6.1: cân bằng tiếng nói
  bool hocTap = false; // 1.6.6.1: chế độ học (ẩn tiếng Việt, che một từ tiếng Anh)
  bool boIm = false;
  // 1.9.0: cách giải mã (tu | cung | mem), ưu tiên HDR — nhớ lâu
  String giaiMa = 'tu';
  bool pdTrenHinh = false; // 1.9.1: phụ đề trên hình ở màn dọc
  bool uuTienHdr = true;
  int lechAm = 0;
  final Map<String, int> _lechPd = {};
  int get lechPd => _lechPd[id] ?? 0;
  double _tocChung = 1;
  Map<String, double> tocRieng = {};
  bool get nhoTocVideo => tocRieng.containsKey(id);
  // hẹn giờ: 0 = tắt, -1 = hết video, > 0 = số phút
  int henGio = 0;
  DateTime? _henLuc;
  Timer? _hen;

  final _suKien = StreamController<({String chu, String? nutChu, VoidCallback? nut})>.broadcast();
  Stream<({String chu, String? nutChu, VoidCallback? nut})> get suKien => _suKien.stream;

  // 1.6.7: lồng tiếng (phần chạy ở LongTieng.kt)
  bool longTieng = false, tuOnDinh = true;
  String giongLt = 'may:0', _khoaGem = '', _modelGem = '', _khoaEl = '';   // 1.6.8: "may:<n>" | "gem:<Tên>" | 1.9.18 "el:<mã>"
  List<String> dsGiongMay = const [];
  List<String> _vongDat = const [];                          // 1.6.9: thứ tự dự phòng tự sắp (rỗng = tự tính)
  String get khoaGem => _khoaGem;
  String get khoaEl => _khoaEl;
  /// Giọng này có dùng ngay được không (giọng mạng cần khoá).
  bool dungDuoc(String ma) => ma.startsWith('gem:') ? coKhoaGem : (ma.startsWith('el:') ? _khoaEl.trim().isNotEmpty : true);
  int get soGiongMay => dsGiongMay.isEmpty ? 1 : dsGiongMay.length;
  /// Thứ tự dự phòng đang dùng (số 1 = giọng chính).
  List<String> get vongLt => _vongDat.isNotEmpty && _vongDat.first == giongLt ? _vongDat : vongGiongLt(giongLt, soGiongMay, true);
  double tocGiong = 1, amGiong = 1, gocKhiNoi = 0.15;
  Map ltTT = const {};
  Timer? _hoiLt;

  bool tuPhatTiep = true;
  List<VideoYt> lienQuan = const []; // video liên quan của video đang phát (màn phát đặt vào)
  StreamSubscription? _ngheHet;
  bool _daBaoHet = false;
  Timer? _demPhatTiep;

  // ---------- 1.9.26 CHE: từ màn xem mở trang để lướt (kênh, tìm) ----------
  // Trước: màn xem bị trang khác che mà vẫn tính là "đang mở" → không có thanh nhỏ, bấm video khác ở trang đó thì có hai màn xem,
  // Quay lại là tiếng một đằng màn một nẻo, video hết thì trang đang đọc bị đóng ngang.
  // Giờ như YouTube: video xuống thanh nhỏ; quay lại thì màn xem nhận lại video, hoặc mở lại đúng video của nó.
  /// Màn xem đặt: mở trang [r] đè lên màn xem.
  void Function(Route<void> r)? moCheMan;
  /// Mở một trang từ ngoài các màn (menu trên, phím tắt): đang xem video thì video xuống thanh nhỏ.
  void moDe(NavigatorState n, Route<void> r) {
    final che = moCheMan;
    che != null ? che(r) : n.push(r);
  }

  /// Màn xem đặt: có màn khác sắp mở đè lên → nhường trình phát.
  VoidCallback? nhuongMan;
  String clipDaThay = ''; // LT-8: video đang nghe ở thanh nhỏ bị thẻ Clip thay
  /// Tăng mỗi lần người dùng mở một video (màn xem mới).
  int lanMoMan = 0;
  /// Màn đang giữ chế độ xem ngang / toàn màn hình (1.9.26 TM: sang bài mới không bị thoát ra).
  Object? chuNgang;
  bool chuyenNgang = false;

  // ---------- 1.9.26 LB: lời báo của trình phát, giữ lại để nơi mở sau vẫn biết ----------
  String loiPhat = '';
  StreamSubscription? _ngheLoi;
  void thuLai() {
    final k = khung;
    if (k is KhungPhatTuDong) k.thuLai();
  }

  /// 1.9.26 AM: mức tiếng dùng chung; video mới (kể cả tự sang bài ở thanh nhỏ, Clip) giữ đúng mức này.
  double amLuong = 100, _amTruoc = 100;
  /// Mức sau khi bấm loa: đang có tiếng → 0; đang tắt → về mức trước khi tắt (trước đây luôn nhảy lên 100%).
  double get mucBamLoa => amLuong > 0 ? 0 : _amTruoc;
  /// Mức đã lưu. Trước đây chỉ màn xem đọc, nên vừa mở app mà vào thẳng Trực tiếp / Clip thì luôn là 100%.
  Future<void> napAm() async {
    try {
      amLuong = ((await SharedPreferences.getInstance()).getDouble('amLuongVideo') ?? 100).clamp(0.0, 200.0);
    } catch (_) {}
  }

  /// Đổi tiếng từ cửa sổ nhỏ, màn trực tiếp, màn xem. [khung] tự nhận; nơi không dùng khung (trực tiếp) tự gửi lệnh.
  Future<void> datAm(double v) async {
    v = v.clamp(0, 200).toDouble();
    if (v == 0 && amLuong > 0) _amTruoc = amLuong;
    amLuong = v;
    khung?.datAmLuong(v.round());
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setDouble('amLuongVideo', v);
    } catch (_) {}
  }

  // ---------- 1.9.26 chỗ đang xem dở của từng video trong lần mở app này ----------
  final Map<String, int> _choCuoi = {};
  bool get _oCuoi {
    final k = khung, t = k is CoThoiLuong && (k as CoThoiLuong).tongMs > 0 ? (k as CoThoiLuong).tongMs : (video?.giay ?? 0) * 1000;
    return _daBaoHet || (them?.daHet ?? false) || (t > 3000 && ms >= t - 1500);
  }

  /// Chỗ mới nhất của video [vid]; đã xem hết → 0 (mở lại là xem từ đầu, không đứng ở giây cuối rồi bị đẩy đi).
  int choXem(String vid, int macDinh) => vid == id && khung != null ? (_oCuoi ? 0 : ms) : (_choCuoi[vid] ?? macDinh);

  void nhoCho() {
    final v = video;
    if (v == null) return;
    _choCuoi[v.id] = _oCuoi ? 0 : ms;
    if (_choCuoi.length > 200) _choCuoi.remove(_choCuoi.keys.first);
  }

  /// Màn phát đặt hàm này để chuyển sang video kế (S4) khi màn đang mở.
  void Function(VideoYt v)? moTiepTrenMan;

  KhungPhatThem? get them => khung is KhungPhatThem ? khung as KhungPhatThem : null;
  bool get coMini => khung != null && !manMo;
  String get id => video?.id ?? '';

  Future<void> napCaiDat() async {
    try {
      final p = await SharedPreferences.getInstance();
      tocDo = p.getDouble('tocDoPhat') ?? 1;
      _tocChung = tocDo;
      boIm = p.getBool('boIm') ?? false;
      giaiMa = p.getString('giaiMa') ?? 'tu';
      pdTrenHinh = p.getBool('pdTrenHinh') ?? false;
      uuTienHdr = p.getBool('uuTienHdr') ?? true;
      lechAm = p.getInt('lechAm') ?? 0;
      tocRieng = docTocRieng(p.getString('tocRieng'));
      phuDeBat = p.getBool('phuDeBat') ?? true;
      canBang = p.getBool('canBang') ?? false;
      amLuong = (p.getDouble('amLuongVideo') ?? 100).clamp(0.0, 200.0);
      hocTap = p.getBool('hocTap') ?? false;
      tuPhatTiep = p.getBool('tuPhatTiep') ?? true;
      longTieng = p.getBool('longTieng') ?? false;
      giongLt = p.getString('giongLt') ?? ((p.getBool('giongNam') ?? false) ? 'may:1' : 'may:0');   // V7: chuyển từ Nữ/Nam cũ
      tuOnDinh = p.getBool('tuOnDinh') ?? true;
      _vongDat = p.getStringList('vongLt') ?? const [];
      _khoaGem = await KhoKhoa.doc(p, 'aiKhoa_gemini'); // 1.6.14 E
      _modelGem = p.getString('gModelGemini') ?? '';
      _khoaEl = await KhoKhoa.doc(p, 'gKhoaEleven');
      TenGiong.nap(p);
      _docTheoTieng(p);
      KhoKhoa.khiGhi = (ten, v) {
        if (ten == 'aiKhoa_gemini' && v != _khoaGem) {
          _khoaGem = v;
        } else if (ten == 'gKhoaEleven' && v != _khoaEl) {
          _khoaEl = v;
        } else {
          return;
        }
        _guiCauHinhLt();
        _bao();
      };
      tocGiong = p.getDouble('tocGiong') ?? 1;
      amGiong = p.getDouble('amGiong') ?? 1;
      gocKhiNoi = p.getDouble('gocKhiNoi') ?? 0.15;
      _guiCauHinhLt();
      _bao();
    } catch (_) {}
  }

  void _dichXongNgoaiMan(TienDoDich t) {
    if (manMo || t.id != id || t.giaiDoan == 'dung') return;
    final c = khoaDieuHuong.currentContext;
    if (c != null) baoNhe(c, t.loi.isEmpty && t.xong >= t.tong ? Chu.daDichXong : (t.tong > t.xong ? '${Chu.loiDichCon} ${t.tong - t.xong} ${Chu.cau}' : Chu.loiDichDung));
  }

  /// Lấy trình phát cho video [v]: cùng video đang phát → dùng lại (S1); khác → đóng cái cũ (S2).
  KhungPhat moKhung(VideoYt v, int batDauMs, TaoKhungPhat tao) {
    DichBai.khiKetThuc = _dichXongNgoaiMan;
    final k = khung;
    if (k != null && video?.id == v.id) {
      if ((v.ten.isNotEmpty)) video = v;
      HopDen.ghi('TT', 'Mở lại video đang phát ${v.id} ở ${ms ~/ 1000}s');
      return k;
    }
    if (_pdHien != null && _pdHien!.id != v.id) _pdHien = null; // 1.9.9 HD1: phụ đề của bài trước không được sót lại cho bài mới
    final nenCu = them?.nen ?? false; // 1.9.9 L3: đang Phát nền → bài mới cũng Phát nền (lõi cũng giữ, gửi lại cho chắc)
    _dongKhung();
    lapLai = false; // mục 7: lặp lại chỉ cho video đang xem
    final db = DichBai.ban;
    if (db.tienDo.dang && db.tienDo.id.isNotEmpty && db.tienDo.id != v.id) {
      HopDen.ghi('TT', 'Đổi sang video ${v.id} → dừng dịch video ${db.tienDo.id} (giữ phần đã dịch)');
      db.dung();
    }
    video = v;
    ms = batDauMs;
    final kk = tao(v.id, batDauMs);
    khung = kk;
    kk.datAmLuong(amLuong.round()); // AM
    loiPhat = '';
    _ngheLoi = kk.loi.listen((l) {
      if (l == loiPhat) return;
      loiPhat = l;
      _bao();
    });
    final t = them;
    tocDo = tocRieng[v.id] ?? _tocChung; // Đ4
    if (t != null && nenCu) t.datNen(true);
    if (t != null) t.tocDo(tocDo); // 1.9.9 L5: gửi cả 1x (trình phát dùng chung giữ tốc độ của video trước)
    if (t != null && canBang) _guiCanBang(true);
    if (t != null) {
      DongCoKenh.goi('pgGiaiMa', {'che': giaiMa, 'napLai': false});
      DongCoKenh.goi('pgUuTienHdr', {'co': uuTienHdr});
      DongCoKenh.goi('pgBoIm', {'co': boIm});
      DongCoKenh.goi('pgLechTieng', {'ms': lechAm});
    }
    _nghe = kk.viTriMs.listen(_doiViTri);
    _daBaoHet = false;
    lienQuan = const [];
    _dungDem();
    if (kk is BaoHet) _ngheHet = (kk as BaoHet).ketThuc.listen((_) => _hetVideo());
    _ltGui = ''; // khung mới: lõi đã dừng lồng tiếng của khung cũ → phải gửi lại, kể cả mở lại đúng video đó
    if (longTieng) _batLt();
    _bao();
    return kk;
  }

  void _doiViTri(int m) {
    // 1.9.9 L4: trình phát thật báo hết bằng sự kiện (BaoHet) → cờ "đã báo hết" trước không bao giờ được gỡ;
    //  người dùng tua lại / Huỷ rồi xem lại tới cuối thì lần hết sau bị bỏ qua. Giờ: sau khi hết, vị trí đổi (tua, phát lại) là gỡ cờ
    //  (lúc đứng ở cuối bài trình phát báo mãi một vị trí; lõi chỉ báo "hết" khi chuyển từ đang phát sang hết nên không báo trùng).
    if (_daBaoHet && khung is BaoHet && (m - ms).abs() > 500) _daBaoHet = false;
    ms = m;
    final t = them;
    if (t != null && khung is! BaoHet) {
      if (t.daHet) {
        _hetVideo();
      } else {
        _daBaoHet = false;
      }
    }
    if (coMini) _bao();
  }

  void _hetVideo() {
    if (_daBaoHet) return; // S8: mỗi lần hết chỉ một lần
    _daBaoHet = true;
    if (clip || (lapLai && henGio != -1)) { // 1.9.26: bật Lặp lại cùng hẹn giờ "hết video" → hẹn giờ thắng (trước: không bao giờ tắt)
      HopDen.ghi('TT', '${clip ? 'Clip' : 'Lặp lại'}: hết → phát lại từ đầu');
      khung?.tuaToi(0);
      them?.chay(true);
      _daBaoHet = false;
      return;
    }
    if (henGio == -1) {
      HopDen.ghi('TT', 'Hẹn giờ "hết video": dừng');
      datHenGio(0);
      return;
    }
    if (hangCho.isNotEmpty) {
      if (khongThay) {
        final v = layDauHangCho();
        HopDen.ghi('TT', 'Hết video → phát tiếp trong hàng chờ: ${v.id} (còn ${hangCho.length})');
        _phatTiep(v);
      } else {
        HopDen.ghi('TT', 'Hết video → đếm 5 giây rồi phát bài trong hàng chờ ${hangCho.first.id}');
        _demRoiPhat(hangCho.first);
      }
      return;
    }
    if (!tuPhatTiep) return;
    final cu = video;
    // 1.9.4: bỏ video trùng tên (bản đăng lại) và ưu tiên video chưa xem
    LichSu.doc().then((ls) {
      if (video?.id != cu?.id || cu == null) return; // đã sang video khác trong lúc đọc lịch sử
      final v = chonTiep(AnK.loc(lienQuan), cu, {for (final m in ls) m.v.id});
      if (v == null) {
        HopDen.ghi('TT', 'Hết video, chưa có video liên quan để tự phát tiếp');
        return;
      }
      HopDen.ghi('TT', 'Hết video → đếm 5 giây rồi tự phát ${v.id}');
      _demRoiPhat(v);
    });
  }

  /// Không chỗ nào của app đang hiện trên màn (cửa sổ nhỏ tính là đang hiện).
  static bool get khongThay => dangChayNen() && !DongCo.dangThuNho.value && !MayTinh.khungNoiMo();

  /// Đếm 5 giây rồi phát [v]. Màn xem, thanh nhỏ, khung nổi tự vẽ vòng đếm + Huỷ theo [sapTiep].
  void _demRoiPhat(VideoYt v) {
    _dungDem(bao: false);
    sapTiep = v;
    _daDem = 0;
    _nhipDem = Timer.periodic(const Duration(milliseconds: 100), (_) => _daDem += 100);
    _demPhatTiep = Timer(Duration(milliseconds: msDemTiep), () {
      _nhipDem?.cancel();
      sapTiep = null;
      _sangSapTiep(v);
    });
    _bao();
  }

  void _sangSapTiep(VideoYt v) {
    if (hangCho.isNotEmpty && hangCho.first.id == v.id) layDauHangCho();
    _phatTiep(v);
  }

  /// NỀN1: mở app lại → màn phát (nếu còn mở) chuyển sang video đang phát thật.
  void veTuNen() {
    final v = _choDoiMan;
    _choDoiMan = null;
    if (v == null || video?.id != v.id) return; // trong lúc nền đã sang video khác nữa → lần sau xử lý
    final f = moTiepTrenMan;
    if (!manMo || f == null) return;
    HopDen.ghi('TT', 'Mở app lại → màn phát sang video ${v.id} (đã tự phát lúc chạy nền)');
    f(v);
  }

  /// 1.9.4: video sắp tự phát tiếp (đang đếm 5 giây) — màn phát vẽ màn kết thúc theo biến này.
  VideoYt? sapTiep;
  static const msDemTiep = 5000;
  Timer? _nhipDem;
  int _daDem = 0;

  /// DT1: còn bao nhiêu mili giây nữa thì tự phát (cửa sổ nhỏ mở giữa chừng vẫn đếm đúng).
  int get conDemMs => sapTiep == null ? 0 : (msDemTiep - _daDem).clamp(0, msDemTiep);

  void huyPhatTiep() {
    if (sapTiep == null) return;
    HopDen.thaoTac('Huỷ tự phát tiếp');
    _dungDem();
  }

  /// 1.9.26: người dùng tua lại lúc đang đếm → muốn xem tiếp video này, thôi sang bài.
  void tuaTay() {
    if (sapTiep == null) return;
    HopDen.ghi('TT', 'Tua lúc đang đếm → thôi tự phát tiếp');
    _dungDem();
  }

  void phatTiepNgay() {
    final v = sapTiep;
    if (v == null) return;
    HopDen.thaoTac('Bấm phát tiếp ngay: ${v.id}');
    _dungDem(bao: false);
    _sangSapTiep(v);
  }

  void _dungDem({bool bao = true}) {
    _demPhatTiep?.cancel();
    _nhipDem?.cancel();
    final co = sapTiep != null;
    sapTiep = null;
    if (bao && co) _bao();
  }

  // 1.9.9 NỀN1: app đang chạy nền (tắt màn hình, phát nền) → máy không vẽ khung hình nên không đổi màn được.
  //  Trước đây vẫn gọi đổi màn → lệnh đứng chờ tới khi mở app lại → bài kế KHÔNG phát.
  //  Giờ: đổi video ngay ở trình phát (như khi đang ở thanh nhỏ), nhớ video đó; mở app lên thì màn phát tự sang video này
  //  (màn mới dùng lại trình phát đang chạy, không phát lại từ đầu).
  static bool Function() dangChayNen = () {
    final s = WidgetsBinding.instance.lifecycleState;
    return s != null && s != AppLifecycleState.resumed;
  };
  VideoYt? _choDoiMan;
  _NgheVongDoi? _ngheVd;

  void _phatTiep(VideoYt v) {
    final f = moTiepTrenMan;
    final nen = dangChayNen();
    if (manMo && f != null && !nen) {
      f(v);
    } else {
      if (manMo && nen) {
        _choDoiMan = v;
        _ngheVd ??= _NgheVongDoi(this)..gan();
        HopDen.ghi('TT', 'Đang chạy nền → đổi video ngay ở trình phát: ${v.id}, mở app lên sẽ sang màn video này');
      }
      LichSu.ghi(video!, ms);
      final cu = video!; // 1.9.9 L7: bài tự chuyển lúc nền / thanh nhỏ cũng vào "Video trước"
      if (cu.id != v.id) {
        daQua
          ..removeWhere((x) => x.id == cu.id)
          ..add(cu);
        if (daQua.length > 30) daQua.removeAt(0);
      }
      moNgoaiMan(v);
    }
  }

  /// Phát [v] mà không cần màn xem (thanh nhỏ, khung nổi, chạy nền).
  void moNgoaiMan(VideoYt v, {int tuMs = 0}) {
    moKhung(v, tuMs, taoKhungMacDinh);
    pd = null;
    if (longTieng && goc == kTuNhan) _layPhuDeNen(v.id);
    NguonThem.thongTin(v.id).then((t) {
      if (t != null && id == v.id) lienQuan = LocVideo.loc(t.lienQuan); // để video sau nữa cũng tự phát tiếp
    });
  }

  /// 1.9.26: Video sau / Video trước bấm từ khung nổi, thanh nhỏ — chạy được cả khi màn xem không mở hoặc cửa sổ đang thu xuống.
  Future<void> sangKe() async {
    final cu = video;
    if (cu == null || khung == null) return;
    VideoYt? v;
    if (hangCho.isNotEmpty) {
      v = layDauHangCho();
    } else {
      if (lienQuan.isEmpty) {
        final t = await NguonThem.thongTin(cu.id);
        if (id != cu.id || khung == null) return; // đã sang video khác trong lúc hỏi
        if (t != null) lienQuan = LocVideo.loc(t.lienQuan);
      }
      v = AnK.loc(lienQuan).where((x) => x.id != cu.id).firstOrNull; // giống nút Video tiếp theo ở màn xem
    }
    if (v == null) {
      final c = khoaDieuHuong.currentContext;
      if (c != null && c.mounted) baoNhe(c, Chu.khongCoVideoKe); // mất mạng / chưa có gợi ý: bấm mà im lặng thì tưởng nút hỏng
      return;
    }
    HopDen.thaoTac('Video sau: ${v.id}');
    _dungDem(bao: false);
    _phatTiep(v);
  }

  void tatTheoCuaSoNho() {
    if (khung == null) {
      if (MayTinh.cauLive != null) DongCoKenh.goi('pgChay', {'co': false}); // trực tiếp
    } else if (manMo) {
      huyPhatTiep();
      them?.chay(false);
      baoDoi();
    } else {
      dong();
    }
  }

  /// Những gì cửa sổ nhỏ cần biết ngoài hình; null = không còn gì đang phát → cửa sổ nhỏ tự đóng.
  Map<String, Object?>? tinCuaSoNho() {
    final live = khung == null ? MayTinh.cauLive : null;
    if (khung == null && live == null) return null;
    return {
      'cau': live != null ? live() : cauTai(ms),
      'am': amLuong,
      if (live != null) 'live': true,
      if (sapTiep case final v?) 'tiep': {'id': v.id, 'ten': v.ten, 'con': conDemMs},
      if (loiPhat.isNotEmpty) 'loi': loiPhat,
    };
  }

  /// Có bài sau để sang không (tệp trong máy thì chỉ có khi còn hàng chờ).
  bool get coSau => hangCho.isNotEmpty || (id.isNotEmpty && !id.startsWith('tep_'));

  void luiTruoc() {
    if (khung == null) return;
    if (ms > 3000 || daQua.isEmpty) {
      tuaTay();
      return khung!.tuaToi(0);
    }
    final v = daQua.removeLast();
    HopDen.thaoTac('Video trước: ${v.id}');
    _traHangCho(v.id);
    if (manMo && dangChayNen()) {
      _choDoiMan = v;
      _ngheVd ??= _NgheVongDoi(this)..gan();
    }
    moNgoaiMan(v);
  }

  /// X2/X3 (1.9.17): thanh nhỏ / chạy nền tự sang video kế, để "Tự nhận biết" → phải lấy phụ đề mới biết video nói tiếng gì để lồng tiếng.
  Future<void> _layPhuDeNen(String vid) async {
    final r = await DongCo.layPhuDeYoutube('https://www.youtube.com/watch?v=$vid', goc);
    if (id != vid || pd != null) return; // đã sang video khác, hoặc màn phát đã lấy rồi
    if (r.loi.isEmpty) {
      pd = r;
      _bao();
    } else if (r.doan.isEmpty) {
      ngungLtKhongPhuDe(vid);
    }
  }

  // ---------- 1.6.7: lồng tiếng ----------
  /// Bật/tắt lồng tiếng (nhớ cho các video sau). Chỉ chạy với trình phát không quảng cáo.
  Future<void> datLongTieng(bool bat) async {
    longTieng = bat;
    HopDen.thaoTac(bat ? 'Bật lồng tiếng' : 'Tắt lồng tiếng');
    if (bat) {
      _batLt();
    } else {
      _hoiLt?.cancel();
      ltTT = const {};
      _ltGui = '';
      DongCoKenh.goi('ltTat');
    }
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('longTieng', bat);
    } catch (_) {}
  }

  String _ltKhongCau = '';
  void ngungLtKhongPhuDe(String vid) {
    if (!longTieng || vid != id || _ltKhongCau == vid) return;
    _ltKhongCau = vid;
    _hoiLt?.cancel();
    ltTT = const {};
    _ltGui = '';
      DongCoKenh.goi('ltTat');
    HopDen.ghi('TT', 'Lồng tiếng: video $vid không có phụ đề → tạm dừng lồng tiếng cho video này');
    _bao();
  }

  void _batLt() {
    if (video == null) return;
    if (_ltKhongCau == id) return;
    if (_pdHien != null && _pdHien!.id == id && daLaTiengDich) { // 1.9.7: báo 1 lần mỗi video, khỏi tưởng nút hỏng
      if (_daBaoTiengDich != id) {
        _daBaoTiengDich = id;
        _suKien.add((chu: 'Video đã nói đúng ngôn ngữ bạn chọn, không cần lồng tiếng', nutChu: null, nut: null));
      }
      return;
    }
    final t = them;
    if (t != null && !t.laGoc) {
      _suKien.add((chu: 'Lồng tiếng cần trình phát không quảng cáo; video này đang dùng trình phát chính thức', nutChu: null, nut: null));
      return;
    }
    _guiCauHinhLt();
    final ma = _pdHien?.id == id ? (_pdHien?.ma ?? '') : '';
    // 1.9.17 NT: "Tự nhận biết" mà phụ đề chưa về → chưa biết tiếng gì; phụ đề về thì `set pd` gọi lại (file trong máy lưu bản dịch dưới mã 'auto' nên gửi luôn)
    final laTep = id.startsWith('tep_');
    if (ma.isEmpty && goc == kTuNhan && !laTep) return;
    final gui = laTep ? kTuNhan : (ma.isEmpty ? goc : ma); // E7: bản dịch của file trong máy luôn lưu dưới mã 'auto'
    _ltGui = '$id|${maTieng(gui)}|$dich';
    DongCoKenh.goi('ltBat', {'id': id, 'goc': gui, 'dich': dich});
    _hoiLt?.cancel();
    _hoiLt = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!longTieng) return;
      try {
        final r = await DongCo.kenh.invokeMethod<Map>('ltTrangThai');
        if (r != null) {
          if ('${r['loi'] ?? ''}' != '${ltTT['loi'] ?? ''}') HopDen.ghi('TT', 'Lồng tiếng $id: ${'${r['loi'] ?? ''}'.isEmpty ? 'hết lỗi' : 'lỗi ${r['loi']}'}');
          ltTT = r;
          _bao();
        }
      } catch (_) {}
    });
  }

  void _guiCauHinhLt() => DongCoKenh.goi('ltCauHinh', {
        'giong': giongLt, 'tuOnDinh': tuOnDinh, 'vong': _vongDat.isNotEmpty && _vongDat.first == giongLt ? _vongDat : <String>[], 'khoaGem': _khoaGem, 'modelGem': _modelGem, 'khoaEl': _khoaEl,
        'toc': tocGiong, 'amGiong': amGiong, 'gocNoi': gocKhiNoi,
      });

  bool get coKhoaGem => _khoaGem.trim().isNotEmpty;

  Future<int> taiDsGiongMay() async {
    try {
      final tieng = dich;
      final r = await DongCo.kenh.invokeMethod<List>('ltDsGiong', {'dich': tieng});
      if (r == null || tieng != dich) return 0;
      final moi = r.map((e) => '$e').toList();
      final cu = dsGiongMay;
      giongMayRong = moi.isEmpty;
      if (moi.isEmpty) return 0;
      if (cu.isNotEmpty) {
        String doi(String ma) {
          if (!ma.startsWith('may:')) return ma;
          final i = int.tryParse(ma.substring(4)) ?? 0;
          if (i >= cu.length) return i < moi.length ? ma : 'may:0';
          final k = moi.indexOf(cu[i]);
          return 'may:${k < 0 ? 0 : k}';
        }

        giongLt = doi(giongLt);
        _vongDat = _vongDat.map(doi).toSet().toList();
      }
      dsGiongMay = moi;
      TenGiong.may = moi;
      await TenGiong.ganVaoGiong();
      await _luuTheoTieng();
      _guiCauHinhLt();
      _bao();
      return moi.where((x) => !cu.contains(x)).length;
    } catch (e) {
      HopDen.loi('Lấy danh sách giọng máy: $e');
      return 0;
    }
  }

  bool giongMayRong = false; // lần hỏi gần nhất máy không có giọng nào

  // ---------- 1.9.18: đổi tên, thêm / bỏ giọng ----------
  Future<void> datTenGiong(String ma, String ten) async {
    HopDen.thaoTac('Đổi tên giọng $ma');
    await TenGiong.datTen(ma, ten);
    _bao();
  }

  Future<void> themGiongEl({required String id, required String ten, required String gt}) async {
    if (!RegExp(r'^[A-Za-z0-9]{8,40}$').hasMatch(id)) return HopDen.loi('Mã giọng ElevenLabs lạ');
    HopDen.thaoTac('Thêm giọng ElevenLabs $id');
    await TenGiong.themEl((ma: 'el:$id', ten: ten, gt: gt));
    _bao();
  }

  Future<void> boGiongEl(String ma) async {
    HopDen.thaoTac('Bỏ giọng $ma');
    final v = vongLt.where((x) => x != ma).toList();
    final laChinh = giongLt == ma;
    await TenGiong.boEl(ma);
    if (laChinh || _vongDat.contains(ma)) {
      await datGiongLt(vong: v.any((x) => x.startsWith('may:')) ? v : [...v, 'may:0']);
    } else {
      _bao();
    }
  }

  Future<void> datKhoaEl(String k) async {
    _khoaEl = k.trim();
    await KhoKhoa.ghi(await SharedPreferences.getInstance(), 'gKhoaEleven', _khoaEl);
    _guiCauHinhLt();
    _bao();
  }

  Future<String> thuKhoaGem(String k) async {
    final cu = _khoaGem;
    _khoaGem = k.trim();
    _guiCauHinhLt();
    final l = await ngheThuLt('gem:Kore');
    if (l.isEmpty || l.contains('Hết lượt')) {
      await datKhoaGem(k);
    } else {
      _khoaGem = cu;
      _guiCauHinhLt();
    }
    return l;
  }

  Future<void> datKhoaGem(String k) async {
    _khoaGem = k.trim();
    await KhoKhoa.ghi(await SharedPreferences.getInstance(), 'aiKhoa_gemini', _khoaGem);
    _guiCauHinhLt();
    _bao();
  }

  /// Chạy lại lồng tiếng cho video này (vừa cài giọng xong, bấm sửa lỗi).
  void guiLaiLt() {
    if (!longTieng || video == null) return;
    DongCoKenh.goi('ltTat');
    ltTT = const {};
    _batLt();
    _bao();
  }

  /// Nghe thử một giọng; trả "" nếu được, không thì lý do.
  Future<String> ngheThuLt(String ma) async {
    HopDen.thaoTac('Nghe thử giọng $ma');
    try {
      return await DongCo.kenh.invokeMethod<String>('ltNgheThu', {'giong': ma, 'dich': dich}) ?? '';
    } catch (e) {
      return '$e';
    }
  }

  Future<void> datGiongLt({String? giong, List<String>? vong, bool? tuDong, double? toc, double? am, double? goc}) async {
    if (vong != null && vong.isNotEmpty) {                    // 1.6.9: tự sắp thứ tự — số 1 là giọng chính
      HopDen.thaoTac('Thứ tự dự phòng: ${vong.join(' > ')}');
      _vongDat = vong;
      giong = vong.first;
    } else if (giong != null && giong != giongLt) {
      _vongDat = [giong, ...vongLt.where((x) => x != giong)];   // chạm giọng → lên số 1
    }
    if (giong != null && giong != giongLt) HopDen.thaoTac('Đổi giọng lồng tiếng → $giong');
    giongLt = giong ?? giongLt;
    tuOnDinh = tuDong ?? tuOnDinh;
    tocGiong = toc ?? tocGiong;
    amGiong = am ?? amGiong;
    gocKhiNoi = goc ?? gocKhiNoi;
    _guiCauHinhLt();
    _bao();
    try {
      final p = await SharedPreferences.getInstance();
      await _luuTheoTieng();
      await p.setBool('tuOnDinh', tuOnDinh);
      await p.setDouble('tocGiong', tocGiong);
      await p.setDouble('amGiong', amGiong);
      await p.setDouble('gocKhiNoi', gocKhiNoi);
    } catch (_) {}
  }

  Future<void> datTuPhatTiep(bool bat) async {
    tuPhatTiep = bat;
    if (!bat) _dungDem();
    HopDen.thaoTac(bat ? 'Bật tự phát tiếp' : 'Tắt tự phát tiếp');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('tuPhatTiep', bat);
    } catch (_) {}
  }

  /// Báo lại cho các nơi đang vẽ (thanh nhỏ vừa bấm dừng / phát tiếp).
  void baoDoi() => _bao();

  /// Báo đổi; đang giữa lúc vẽ (vd màn phát mở) thì đợi vẽ xong mới báo, tránh lỗi "setState during build".
  bool _choBao = false;
  void _bao() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_choBao) return;
      _choBao = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _choBao = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  /// Rời màn phát: trình phát không quảng cáo thì chạy tiếp ở thanh nhỏ; trình phát chính thức thì đóng (S3).
  void roiMan(KhungPhat cuaMan) {
    _soManMo = (_soManMo - 1).clamp(0, 99);
    if (!identical(cuaMan, khung)) { // màn này đã nhường cho video khác
      if (coMini) _bao(); // 1.9.27: không còn màn nào giữ video → thanh nhỏ phải hiện ngay (trước không báo: đang tạm dừng thì thanh nhỏ mất hút)
      return;
    }
    if (manMo) return;
    moTiepTrenMan = null;
    final t = them;
    if (t == null || !t.laGoc) {
      dong();
      return;
    }
    if (video != null) LichSu.ghi(video!, ms);
    HopDen.ghi('TT', 'Rời màn phát → thanh phát nhỏ (${video?.id})');
    _bao();
  }

  void vaoMan() {
    _soManMo++;
    _bao();
  }

  void _dongKhung() {
    _nghe?.cancel();
    _nghe = null;
    _ngheHet?.cancel();
    _ngheHet = null;
    if (video != null && khung != null && !clip) {
      LichSu.ghi(video!, ms); // clip lướt qua không ghi lịch sử
      nhoCho();
    }
    _ngheLoi?.cancel();
    _ngheLoi = null;
    loiPhat = '';
    _dungDem();
    khung?.dong();
    khung = null;
  }

  void dong() {
    if (khung == null && video == null) return;
    HopDen.ghi('TT', 'Đóng video ${video?.id}');
    _hoiLt?.cancel();
    ltTT = const {};
    _dongKhung();
    video = null;
    pd = null;
    hangCho.clear();
    _daLay.clear();
    doiHangCho++;
    datHenGio(0);
    _bao();
  }

  // 1.9.9 X8: hàng chờ đến từ một danh sách phát (album, Xem sau, danh sách tự tạo). Người dùng mở một video
  //  ngoài danh sách đó (Trang chủ, Tìm kiếm…) → bỏ phần còn lại, để bài sau đó là video liên quan chứ không bị kéo về album cũ.
  //  Không bỏ khi: mở bài lấy từ hàng chờ, mở lại bài đang phát, bấm Video trước, mở bài đang nằm trong hàng chờ.
  bool hangChoTuDs = false;
  /// Tăng mỗi khi hàng chờ được làm mới hoặc bị bỏ (để việc nối trang sau của danh sách cũ biết mà dừng).
  int doiHangCho = 0;
  String? _layTuHangCho;

  /// Lấy bài đầu hàng chờ (tự phát tiếp, nút Video tiếp theo).
  VideoYt layDauHangCho() {
    final v = hangCho.removeAt(0);
    _layTuHangCho = v.id;
    _daLay[v.id] = hangChoTuDs;
    if (hangCho.isEmpty) hangChoTuDs = false;
    return v;
  }

  // 1.9.26: danh sách 1-2-3, đang ở 2 mà lùi về 1 → 2 phải nằm lại đầu hàng chờ (trước: hết 1 nhảy thẳng sang 3).
  final Map<String, bool> _daLay = {}; // bài đã lấy ra khỏi hàng chờ → có phải từ một danh sách không
  void _traHangCho(String toi) {
    final v = video;
    if (v == null || v.id == toi) return;
    final tuDs = _daLay.remove(v.id);
    if (tuDs == null || hangCho.any((x) => x.id == v.id)) return;
    if (hangCho.isEmpty) hangChoTuDs = tuDs;
    hangCho.insert(0, v);
  }

  void moNgoaiHangCho(String id, {bool lui = false}) {
    if (lui) return _traHangCho(id);
    if (id == _layTuHangCho || id == video?.id || hangCho.any((x) => x.id == id)) return;
    _daLay.remove(id);
    doiHangCho++; // L9: việc nối trang sau của danh sách cũ dừng lại
    if (!hangChoTuDs) return;
    HopDen.ghi('TT', 'Mở video ngoài danh sách phát → bỏ ${hangCho.length} bài còn lại của danh sách');
    hangCho.clear();
    hangChoTuDs = false;
    _bao();
  }

  void themHangCho(VideoYt v) {
    hangCho.removeWhere((x) => x.id == v.id);
    hangCho.add(v);
    HopDen.thaoTac('Phát tiếp theo: ${v.id} (hàng chờ ${hangCho.length})');
    _bao();
  }

  // ---------- cài đặt ----------
  Future<void> datTocDo(double t) async {
    tocDo = t;
    them?.tocDo(t);
    HopDen.thaoTac('Tốc độ ${t}x');
    _bao();
    try {
      final p = await SharedPreferences.getInstance();
      if (nhoTocVideo) {
        tocRieng[id] = t; // Đ4
        await p.setString('tocRieng', vietTocRieng(tocRieng));
      } else {
        _tocChung = t;
        await p.setDouble('tocDoPhat', t);
      }
    } catch (_) {}
  }

  /// Đ4: bật = nhớ tốc độ đang dùng cho video này; tắt = về tốc độ chung.
  Future<void> datNhoToc(bool bat) async {
    if (id.isEmpty) return;
    HopDen.thaoTac(bat ? 'Nhớ tốc độ ${tocDo}x cho $id' : 'Bỏ nhớ tốc độ cho $id');
    if (bat) {
      tocRieng.remove(id);
      tocRieng[id] = tocDo; // đưa xuống cuối (mới nhất)
      while (tocRieng.length > 200) {
        tocRieng.remove(tocRieng.keys.first);
      }
    } else {
      tocRieng.remove(id);
      tocDo = _tocChung;
      them?.tocDo(tocDo);
    }
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setString('tocRieng', vietTocRieng(tocRieng));
    } catch (_) {}
  }

  Future<void> datPdTrenHinh(bool bat) async {
    pdTrenHinh = bat;
    HopDen.thaoTac(bat ? 'Bật phụ đề trên hình' : 'Tắt phụ đề trên hình');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('pdTrenHinh', bat);
    } catch (_) {}
  }

  Future<void> datGiaiMa(String che) async {
    giaiMa = che;
    DongCoKenh.goi('pgGiaiMa', {'che': che});
    HopDen.thaoTac('Giải mã: $che');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setString('giaiMa', che);
    } catch (_) {}
  }

  Future<void> datUuTienHdr(bool bat) async {
    uuTienHdr = bat;
    DongCoKenh.goi('pgUuTienHdr', {'co': bat});
    HopDen.thaoTac(bat ? 'Bật ưu tiên HDR' : 'Tắt ưu tiên HDR');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('uuTienHdr', bat);
    } catch (_) {}
  }

  Future<void> datBoIm(bool bat) async {
    boIm = bat;
    DongCoKenh.goi('pgBoIm', {'co': bat});
    HopDen.thaoTac(bat ? 'Bật bỏ qua im lặng' : 'Tắt bỏ qua im lặng');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('boIm', bat);
    } catch (_) {}
  }

  Future<void> datLechAm(int ms) async {
    lechAm = ms.clamp(-2000, 2000);
    DongCoKenh.goi('pgLechTieng', {'ms': lechAm});
    HopDen.thaoTac('Lệch tiếng ${lechAm}ms');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setInt('lechAm', lechAm);
    } catch (_) {}
  }

  void datLechPd(int ms) {
    if (id.isEmpty) return;
    _lechPd[id] = ms.clamp(-30000, 30000);
    HopDen.thaoTac('Lệch phụ đề ${_lechPd[id]}ms ($id)');
    _bao();
  }

  Future<void> datPhuDe(bool bat) async {
    phuDeBat = bat;
    HopDen.thaoTac(bat ? 'Bật phụ đề' : 'Tắt phụ đề');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('phuDeBat', bat);
    } catch (_) {}
  }

  void _guiCanBang(bool co) {
    try {
      DongCoKenh.goi('pgCanBang', {'co': co});
    } catch (_) {}
  }

  Future<void> datCanBang(bool bat) async {
    canBang = bat;
    _guiCanBang(bat);
    HopDen.thaoTac(bat ? 'Bật cân bằng tiếng nói' : 'Tắt cân bằng tiếng nói');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('canBang', bat);
    } catch (_) {}
  }

  Future<void> datHocTap(bool bat) async {
    hocTap = bat;
    HopDen.thaoTac(bat ? 'Bật chế độ học' : 'Tắt chế độ học');
    _bao();
    try {
      await (await SharedPreferences.getInstance()).setBool('hocTap', bat);
    } catch (_) {}
  }

  /// S5: 0 tắt, -1 hết video, > 0 số phút.
  void datHenGio(int phut) {
    _hen?.cancel();
    _hen = null;
    henGio = phut;
    _henLuc = null;
    if (phut > 0) {
      _henLuc = DateTime.now().add(Duration(minutes: phut));
      _hen = Timer(Duration(minutes: phut), () {
        HopDen.ghi('TT', 'Hẹn giờ tắt: hết $phut phút → tạm dừng');
        _dungDem(bao: false); // 1.9.9 X5: đang đếm 5 giây phát tiếp thì huỷ luôn, không tự phát bài mới sau khi đã tắt
        them?.chay(false);
        henGio = 0;
        _henLuc = null;
        _bao();
      });
    }
    if (phut != 0) HopDen.thaoTac('Hẹn giờ tắt: ${phut == -1 ? 'hết video' : '$phut phút'}');
    _bao();
  }

  /// Còn bao lâu tới giờ tắt (để hiện "Tắt sau 28 phút").
  String get conHenGio {
    if (henGio == -1) return 'hết video';
    final l = _henLuc;
    if (l == null) return '';
    final p = l.difference(DateTime.now()).inMinutes + 1;
    return '$p phút';
  }

  /// Câu phụ đề tại [m] để hiện ở thanh nhỏ: tiếng Việt nếu có, không thì câu gốc.
  /// [luon] = không theo công tắc phụ đề của màn xem (Clip có công tắc riêng); [chiGoc] = chưa bật Dịch thì để nguyên câu gốc.
  String cauTai(int m, {bool luon = false, bool chiGoc = false}) {
    final p = pd;
    if (p == null || (!phuDeBat && !luon)) return '';
    final b = DichBai.ban.cua(p.id, dich);
    final ds = b?.cau ?? p.doan;
    final i = cauDangNoi(ds, m);
    if (i < 0 || i >= ds.length) return '';
    final vi = !chiGoc && b != null && i < b.vi.length ? b.vi[i] : '';
    return vi.isNotEmpty ? vi : ds[i].chu;
  }

  @visibleForTesting
  void datLai() {
    _dongKhung();
    _choDoiMan = null;
    video = null;
    pd = null;
    _soManMo = 0;
    clip = false;
    moCheMan = null;
    nhuongMan = null;
    chuNgang = null;
    chuyenNgang = false;
    lanMoMan = 0;
    clipDaThay = '';
    amLuong = _amTruoc = 100;
    _choCuoi.clear();
    _daLay.clear();
    hangCho.clear();
    hangChoTuDs = false;
    _layTuHangCho = null;
    _hen?.cancel();
    henGio = 0;
    tocDo = 1;
    _tocChung = 1;
    tocRieng = {};
    _lechPd.clear();
    boIm = false;
    lechAm = 0;
    giaiMa = 'tu';
    uuTienHdr = true;
    pdTrenHinh = false;
    phuDeBat = true;
    canBang = false;
    hocTap = false;
    tuPhatTiep = true;
    lienQuan = const [];
    moTiepTrenMan = null;
    _dungDem();
    _daBaoHet = false;
  }
}

/// Dùng lại cho mọi nơi cần mở video có lệnh đặc biệt sau khi mở (menu ⋮: phát nền / cửa sổ nhỏ).
enum CheDoMo { thuong, nen, nho }

class DongCoKenh {
  static void goi(String ham, [Map<String, Object?>? ts]) => DongCo.kenh.invokeMethod(ham, ts).catchError((_) => null);
}

// ---------- 1.6.8: giọng lồng tiếng (giữ giống VongGiong.kt) ----------
typedef GiongEl = ({String ma, String ten, String gt});

/// 1.9.18: tên người dùng tự đặt + các giọng ElevenLabs đã thêm.
class TenGiong {
  static Map<String, String> rieng = {};
  static List<String> may = const []; // tên kỹ thuật của giọng máy, theo số thứ tự
  static List<GiongEl> el = const [];

  /// TG1: giọng máy nhớ theo tên kỹ thuật, không theo số thứ tự.
  static String khoa(String ma) {
    if (!ma.startsWith('may:')) return ma;
    final i = int.tryParse(ma.substring(4)) ?? -1;
    return i >= 0 && i < may.length ? 'may@${may[i]}' : ma;
  }

  static void nap(SharedPreferences p) {
    try {
      rieng = {for (final e in (jsonDecode(p.getString('tenGiong') ?? '{}') as Map).entries) '${e.key}': '${e.value}'};
    } catch (e) {
      rieng = {};
      HopDen.loi('Đọc tên giọng: $e');
    }
    try {
      el = [
        for (final m in jsonDecode(p.getString('giongEl') ?? '[]') as List)
          if (m is Map && '${m['ma']}'.startsWith('el:')) (ma: '${m['ma']}', ten: '${m['ten'] ?? 'ElevenLabs'}', gt: '${m['gt'] ?? ''}'),
      ];
    } catch (e) {
      el = const [];
      HopDen.loi('Đọc giọng ElevenLabs: $e');
    }
  }

  /// Tên đặt lúc chưa biết tên kỹ thuật ("may:2") → gắn vào giọng thật khi danh sách về.
  static Future<void> ganVaoGiong() async {
    final cho = rieng.keys.where((k) => k.startsWith('may:') && khoa(k) != k).toList();
    if (cho.isEmpty) return;
    final m = {...rieng};
    for (final k in cho) {
      m[khoa(k)] = m.remove(k)!;
    }
    rieng = m;
    await _luu();
  }

  static Future<void> _luu() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('tenGiong', jsonEncode(rieng));
    await p.setString('giongEl', jsonEncode([for (final g in el) {'ma': g.ma, 'ten': g.ten, 'gt': g.gt}]));
  }

  /// [ma] có thể là mã ("may:1") hoặc khoá đã gắn giọng ("may@tên kỹ thuật", lấy lúc mở hộp đổi tên).
  static Future<void> datTen(String ma, String ten) {
    if (ma.startsWith('may@')) {
      final i = may.indexOf(ma.substring(4));
      if (i < 0) return Future.value();
      ma = 'may:$i';
    }
    final t = ten.trim().replaceAll(RegExp(r'\s+'), ' ');
    rieng = {...rieng}..remove(khoa(ma))..remove(ma);
    if (t.isNotEmpty && t != tenGocGiongLt(ma)) rieng[khoa(ma)] = t.characters.take(40).toString();
    return _luu();
  }

  static Future<void> themEl(GiongEl g) {
    if (!el.any((x) => x.ma == g.ma)) el = [...el, g];
    return _luu();
  }

  static Future<void> boEl(String ma) {
    el = el.where((x) => x.ma != ma).toList();
    rieng = {...rieng}..remove(ma);
    return _luu();
  }
}

/// Tên gốc của app; [tenGiongLt] = tên người dùng đặt nếu có.
String tenGocGiongLt(String ma) => ma.startsWith('gem:')
    ? ma.substring(4)
    : ma.startsWith('el:')
        ? (TenGiong.el.where((g) => g.ma == ma).map((g) => g.ten).firstOrNull ?? 'ElevenLabs')
        : 'Giọng máy ${(int.tryParse(ma.split(':').last) ?? 0) + 1}';
String tenGiongLt(String ma) => TenGiong.rieng[TenGiong.khoa(ma)] ?? tenGocGiongLt(ma);

/// Vòng giọng: giọng chọn + (tự động) 2 giọng Gemini cùng giới + giọng máy kế bên. Giọng máy luôn cuối.
List<String> vongGiongLt(String chon, int soMay, bool tuDong) {
  final c = chon.startsWith('gem:') || chon.startsWith('el:') || chon.startsWith('may:') ? chon : 'may:0';
  if (!tuDong) return [c];
  final n = soMay < 1 ? 1 : soMay;
  final kq = [c];
  final laGem = c.startsWith('gem:');
  if (laGem) {
    final gt = kGiongGemini.where((g) => g.ten == c.substring(4)).map((g) => g.gioiTinh).firstOrNull ?? 'nu';
    kq.addAll(kGiongGemini.where((g) => g.gioiTinh == gt && g.ten != c.substring(4)).take(2).map((g) => 'gem:${g.ten}'));
  }
  final dau = laGem || c.startsWith('el:') ? 0 : (int.tryParse(c.substring(4)) ?? 0);
  final may = [for (var i = 0; i < n; i++) 'may:$i'].where((m) => !kq.contains(m)).toList()
    ..sort((a, b) => ((int.parse(a.substring(4)) - dau + 100) % n).compareTo((int.parse(b.substring(4)) - dau + 100) % n));
  if (may.isNotEmpty) kq.add(may.first);
  return kq;
}

/// Đ4: "id=1.25;id2=0.75" (thứ tự = cũ → mới).
Map<String, double> docTocRieng(String? s) {
  final m = <String, double>{};
  for (final p in (s ?? '').split(';')) {
    final i = p.lastIndexOf('=');
    if (i <= 0) continue;
    final v = double.tryParse(p.substring(i + 1));
    if (v != null && v >= 0.25 && v <= 3) m[p.substring(0, i)] = v;
  }
  return m;
}

String vietTocRieng(Map<String, double> m) => [for (final e in m.entries) '${e.key}=${e.value}'].join(';');

/// 1.9.4: chọn video tự phát tiếp — bỏ chính video vừa xem và video trùng tên (bản đăng lại),
/// ưu tiên video chưa có trong lịch sử; tất cả đã xem thì lấy video đầu tiên hợp lệ.
VideoYt? chonTiep(List<VideoYt> lienQuan, VideoYt cu, Set<String> daXem) {
  String chuan(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  final ten = chuan(cu.ten);
  final hopLe = lienQuan.where((x) => x.id != cu.id && (ten.isEmpty || chuan(x.ten) != ten)).toList();
  return hopLe.where((x) => !daXem.contains(x.id)).firstOrNull ?? hopLe.firstOrNull;
}
