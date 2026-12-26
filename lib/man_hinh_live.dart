import 'dong_bang.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'may_tinh.dart';
import 'bao_nhe.dart';
import 'phien_phat.dart';
import 'package:flutter/services.dart';
import 'cai_dat_ai.dart';
import 'cai_dat_phien_dich.dart';
import 'cau_hinh.dart';
import 'chu.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'man_hinh_ai.dart';
import 'man_hinh_kenh.dart' show ManHinhKenh;
import 'man_hinh_youtube.dart' show moVideoYt;
import 'kho_khoa.dart';
import 'nguon_nghe.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'trang_k.dart' show MauK;
import 'youtube.dart';

const int kDoTreMs = 30000;
const _mauLive = Color(0xFFC42A31); // nhãn TRỰC TIẾP, chữ trắng 5,6:1
const _mauPd = Color(0xFFFFE27A); // phụ đề vàng (giữ như phụ đề thường)

class ManHinhLive extends StatefulWidget {
  final VideoYt video;
  final String goc, dich;
  const ManHinhLive({super.key, required this.video, this.goc = 'en', this.dich = 'vi'});
  @override
  State<ManHinhLive> createState() => _ManHinhLiveState();
}

class _ManHinhLiveState extends State<ManHinhLive> {
  late VideoYt _v = widget.video;
  int? _tex;
  String _hls = '';
  DateTime? _moLuc;
  bool _coHinh = false;
  int _lanDem = 0, _soHoi = 0, _choMs = 0;
  String _loiMo = '';
  Timer? _nhip, _demNguoc;
  Map _tt = const {};
  bool _khop = true, _dich = true, _long = false, _hienNut = false, _toan = false, _daKiemDem = false, _theo = false;
  int _dem = 0;
  String _goc = 'auto';
  int _bdDaDoc = -1;
  CauHinhNguon _nguon = CauHinhNguon(CauHinhNguon.docChuoi(null));
  int _skDaXem = -1; // LI9: số sự kiện chuyển nguồn đã hiện
  ({String id, bool quayVe})? _baoNguon;
  Timer? _anBao;
  Map? _goi2; // LI10: tiến độ tải gói nghe

  Future<T?> _goi<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await DongCo.kenh.invokeMethod<T>(m, a);
    } catch (e) {
      HopDen.loi('Live $m: $e');
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    HopDen.thaoTac('Mở live ${_v.id}');
    _dangGiu = this;
    PhienPhat.ban
      ..nhuongMan = _nhuongGiu
      ..moCheMan = _moDeGiu
      ..addListener(_doiAm);
    if (MayTinh.bat) {
      MayTinh.phim.add(_phimGiu);
      MayTinh.cauLive = _cauGiu;
    }
    DongCo.dangThuNho.addListener(_doiThuNho);
    _mo();
    _xemTheoDoi();
    if (_v.ten.isEmpty || _v.kenhUrl.isEmpty) _napTen();
  }

  void _xemTheoDoi() => _v.kenhUrl.isEmpty ? null : KhoRieng.dangTheoDoi(_v.kenhUrl).then((v) => mounted ? setState(() => _theo = v) : null);

  Future<void> _napTen() async {
    final t = await NguonThem.thongTin(_v.id);
    if (t == null || !mounted) return;
    setState(() => _v = VideoYt(id: _v.id, ten: _v.ten.isNotEmpty ? _v.ten : t.v.ten, kenh: _v.kenh.isNotEmpty ? _v.kenh : t.v.kenh, anh: _v.anh, xem: _v.xem, kenhUrl: _v.kenhUrl.isNotEmpty ? _v.kenhUrl : t.kenhUrl, live: true));
    _xemTheoDoi();
  }

  /// LI11: hỏi trình phát đã có hình chưa, có lỗi gì không. true = vừa báo hỏng, thôi việc còn lại.
  static const _nhipMs = 400, _choToiDaMs = 25000;
  Future<bool> _xemHinh() async {
    if (_coHinh && _soHoi++ % 5 != 0) return false;
    final s = await _goi<Map>('pgTrangThai');
    if (!mounted || _daNhuong) return false;
    if (s == null) return !(_coHinh = true); // không hỏi được trình phát thì không đoán
    final loi = '${s['loi'] ?? ''}';
    if (loi.isNotEmpty) return _hong(loi);
    if (_coHinh) return false;
    if (((s['rong'] as num?) ?? 0) > 0) {
      _coHinh = true;
      HopDen.ghi('TT', 'Live: có hình sau ${DateTime.now().difference(_moLuc ?? DateTime.now()).inMilliseconds}ms');
      return false;
    }
    final d = WidgetsBinding.instance.lifecycleState;
    if (_dem > 0 || (s['muonChay'] ?? s['chay']) == false || (d != null && d != AppLifecycleState.resumed)) return false; // đang đếm, đang dừng, app ở nền: không tính giờ
    _choMs += _nhipMs;
    return _choMs > _choToiDaMs && _hong('chờ ${_choToiDaMs ~/ 1000} giây không có hình');
  }

  bool _hong(String l) {
    HopDen.loi('Live: không phát được ${_v.id}: $l');
    _nhip?.cancel();
    _demNguoc?.cancel();
    _goi('liveDung');
    _goi('liveNgungDoc');
    setState(() {
      _loiMo = l;
      _tt = const {}; // câu cũ, nguồn nghe cũ không còn đúng
      _tex = null;
      _dem = 0;
    });
    return true;
  }

  // 1.9.26 CHE: đang xem live mà mở trang khác đè lên rồi bấm một video → live nhường trình phát; quay lại thì mở lại live
  // ---------- 1.9.27: âm lượng, cửa sổ nhỏ, mở kênh, phím tắt ----------
  late final _moDeGiu = _moDe, _phimGiu = _phim, _cauGiu = _cauNoi;
  bool _reVao = false; // máy tính: chuột đang trên hình → hiện thanh âm lượng
  double _amDaGui = -1;
  /// Mức gửi xuống trình phát: lồng tiếng thì tiếng gốc còn 30%.
  double get _amThat => PhienPhat.ban.amLuong * (_long ? 0.3 : 1);
  void _doiAm() {
    if (!mounted || _daNhuong || _amThat == _amDaGui) return;
    _amDaGui = _amThat;
    _goi('pgAmLuong', {'phanTram': _amThat.round()});
    setState(() {});
  }

  /// Icon trắng đặt thẳng trên hình thì mất hút khi cảnh sáng → luôn có nền tròn tối phía sau.
  static final _nenIcon = IconButton.styleFrom(backgroundColor: const Color(0x99000000), foregroundColor: Colors.white, minimumSize: const Size(36, 36), maximumSize: const Size(36, 36), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.padded);
  void _doiRe(bool co) => MayTinh.bat && mounted && co != _reVao ? setState(() => _reVao = co) : null;
  void _doiThuNho() => mounted ? setState(() {}) : null;
  String _cauNoi() => _dich && !_het ? '${_cauHien(_tt)?['dich'] ?? ''}' : '';

  Future<void> _thuNho() async {
    HopDen.thaoTac('Live: cửa sổ nhỏ');
    final r = await _goi<String>('thuNho', {'rong': 16, 'cao': 9});
    if (r != 'ok' && mounted) baoNhe(context, Chu.khongThuNho);
  }

  /// Mở trang khác đè lên (kênh, tìm): thôi phát, thôi nghe (khỏi tốn lượt AI); quay lại thì mở lại ở chỗ mới nhất.
  /// Đang có cửa sổ nhỏ trên máy tính thì vẫn xem được ở đó nên cứ để chạy.
  void _moDe(Route<void> r) {
    if (!MayTinh.khungNoiMo()) {
      _goi('pgChay', {'co': false});
      _nhuong();
    }
    Navigator.of(context).push(r);
  }

  void _moKenh() {
    final v = _v;
    HopDen.thaoTac('Live → mở kênh ${v.kenh}');
    _moDe(MaterialPageRoute<void>(settings: const RouteSettings(name: 'kenh'), builder: (_) => ManHinhKenh(kenh: KenhYt(url: v.kenhUrl, ten: v.kenh), goc: widget.goc, dich: widget.dich)));
  }

  bool _phim(LogicalKeyboardKey k) {
    if (!mounted || _daNhuong || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final p = PhienPhat.ban;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      if (_dem <= 0 && !_het) _doiChay();
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      p.datAm(p.amLuong + (k == LogicalKeyboardKey.arrowUp ? 5 : -5));
    } else if (k == LogicalKeyboardKey.keyM) {
      p.datAm(p.mucBamLoa);
    } else if (k == LogicalKeyboardKey.keyF) {
      _toanMan();
    } else if (k == LogicalKeyboardKey.keyP) {
      _thuNho();
    } else if (k == LogicalKeyboardKey.escape && _toan) {
      _toanMan();
    } else {
      return false;
    }
    return true;
  }

  void _doiChay() {
    HopDen.thaoTac('Live: ${_tt['chay'] == true ? 'dừng' : 'phát'}');
    _goi('pgChay', {'co': _tt['chay'] != true});
  }

  static Object? _dangGiu; // màn live đang giữ trình phát (màn mới mở trước khi màn cũ đóng → màn cũ không được đóng nhầm)
  late final _nhuongGiu = _nhuong;
  bool _daNhuong = false;
  void _nhuong() {
    if (_daNhuong) return;
    _daNhuong = true;
    _nhip?.cancel();
    _demNguoc?.cancel();
    _goi('liveDung');
    _goi('liveNgungDoc');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = ModalRoute.of(context);
    if (!_daNhuong || r == null || !r.isCurrent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && r.isCurrent ? moVideoYt(context, _v, goc: widget.goc, dich: widget.dich, lui: true, thay: true) : null);
  }

  Future<void> _mo() async {
    final r = await _goi<Map>('pgMo', {'id': _v.id, 'ms': 0}) ?? const {'ok': false, 'loi': 'không trả lời'};
    if (!mounted) return;
    if (r['ok'] != true || r['live'] != true) {
      setState(() => _loiMo = (r['loi'] as String?) ?? 'không phát được');
      HopDen.loi('Live: không mở được ${_v.id}: $_loiMo');
      return;
    }
    HopDen.ghi('TT', 'Live: mở được, chờ hình');
    setState(() {
      _tex = (r['tex'] as num?)?.toInt();
      _hls = (r['hls'] as String?) ?? '';
      _moLuc = DateTime.now();
      _coHinh = _daKiemDem = false;
      _lanDem = _soHoi = _choMs = 0;
    });
    await PhienPhat.ban.napAm();
    if (!mounted) return;
    _amDaGui = -1;
    _doiAm(); // mức tiếng đang dùng ở các video khác
    await _batNghe();
    if (!mounted || _daNhuong) return;
    _nhip?.cancel();
    _nhip = Timer.periodic(const Duration(milliseconds: _nhipMs), (_) => _hoi());
  }

  /// "Tiếng Anh" → "tiếng Anh" (giữa câu).
  String get _tenNho => _ngonNguMay.ten.replaceFirst('Tiếng', 'tiếng');

  /// Gói nghe trên máy theo tiếng gốc (Tự nhận → tiếng Anh).
  NgonNgu get _ngonNguMay => kNgonNguGoc.firstWhere((n) => n.ma == (_goc == 'auto' ? 'en' : _goc), orElse: () => kNgonNguGoc.first);

  Future<void> _batNghe() async {
    final ai = await CaiDatAi.doc();
    final pd = await CaiDatPhienDich.doc();
    _nguon = await CauHinhNguon.doc();
    final khoaGemini = await KhoKhoa.doc(await SharedPreferences.getInstance(), 'aiKhoa_gemini');
    final tt = await _goi<String>('liveBat', {
      'hls': _hls,
      'goc': _goc,
      'dich': widget.dich,
      ...ai.thamSo(),
      ...await pd.thamSo(),
      'khoaGemini': khoaGemini,
      'nguonNghe': _nguon.chuoi,
      'quayVe': _nguon.quayVe,
      'vosk': _ngonNguMay.vosk,
    });
    _skDaXem = -1;
    HopDen.ghi('TT', 'Live: phần nghe → $tt (tiếng gốc $_goc)');
  }

  bool _dangHoi = false;
  Future<void> _hoi() async {
    if (_dangHoi) return; // lần hỏi trước chưa xong thì bỏ lần này
    _dangHoi = true;
    try {
      await _hoi1();
    } finally {
      _dangHoi = false;
    }
  }

  Future<void> _hoi1() async {
    final m = await _goi<Map>('liveTrangThai');
    if (m == null || !mounted || _daNhuong || _loiMo.isNotEmpty || await _xemHinh() || !mounted || _daNhuong) return;
    _lanDem = m['dem'] == true ? _lanDem + 1 : 0;
    // LI1: chậm chưa đủ → dừng hình đếm ngược (chỉ kiểm một lần lúc mở)
    final tre = (m['tre'] as num?)?.toInt() ?? -1;
    if (!_daKiemDem && tre >= 0 && m['dem'] != true) {
      _daKiemDem = true;
      if (tre < kDoTreMs - 5000) _batDem(((kDoTreMs - tre) / 1000).ceil());
    }
    // LI6: đọc câu mới
    final c = _cauHien(m);
    final bd = (c?['bd'] as num?)?.toInt() ?? -1;
    if (_long && c != null && bd != _bdDaDoc) {
      _bdDaDoc = bd;
      _goi('liveDoc', {'cau': c['dich']});
    }
    // LI9: sự kiện chuyển nguồn mới
    final sk = (m['suKien'] as List?)?.whereType<Map>().toList() ?? const [];
    if (_skDaXem < 0) {
      _skDaXem = sk.isEmpty ? 0 : (sk.last['so'] as num).toInt(); // lần đầu: nguồn ban đầu không cần báo
    } else {
      for (final e in sk.where((e) => (e['so'] as num).toInt() > _skDaXem)) {
        _skDaXem = (e['so'] as num).toInt();
        HopDen.ghi('TT', 'Live: chuyển nguồn nghe → ${e['id']}${e['quayVe'] == true ? ' (quay về)' : ''}');
        if (e['bao'] == true) _hienBaoNguon(e['id'] as String, e['quayVe'] == true);
      }
    }
    // LI10: đang tải gói nghe
    if (_goi2?['dangTai'] == true) {
      final g = await _goi<Map>('liveGoiTt', {'vosk': _ngonNguMay.vosk});
      if (mounted && g != null) _goi2 = g['dangTai'] == true ? g : null; // xong hoặc lỗi → ẩn thanh tải (lỗi thì thẻ Cần tải hiện lại)
      if (g?['loi'] is String && (g!['loi'] as String).isNotEmpty) HopDen.loi('Live: tải gói nghe ${g['loi']}');
    }
    setState(() => _tt = m);
  }

  void _hienBaoNguon(String id, bool quayVe) {
    _anBao?.cancel();
    setState(() => _baoNguon = (id: id, quayVe: quayVe));
    _anBao = Timer(const Duration(seconds: 5), () => mounted ? setState(() => _baoNguon = null) : null);
  }

  Future<void> _moNguon() async {
    HopDen.thaoTac('Live: mở Nguồn nghe');
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: MauK.the,
      showDragHandle: true,
      isScrollControlled: true, useSafeArea: true,
      builder: (_) => ToNguonNghe(
        cauHinh: _nguon,
        trangThai: (_tt['nguonTt'] as Map?) ?? const {},
        doi: (c) async {
          await c.luu();
          HopDen.thaoTac('Live: nguồn nghe ${c.chuoi}${c.quayVe ? '' : ' (không tự quay về)'}');
          await _goi('liveNguon', {'nguonNghe': c.chuoi, 'quayVe': c.quayVe});
        },
      ),
    );
  }

  Future<void> _taiGoi() async {
    HopDen.thaoTac('Live: tải gói nghe ${_ngonNguMay.ma}');
    setState(() => _goi2 = {'dangTai': true, 'phanTram': 0});
    await _goi('liveTaiGoi', {'vosk': _ngonNguMay.vosk});
  }

  void _batDem(int giay) {
    HopDen.ghi('TT', 'Live: chậm chưa đủ → chờ $giay giây cho khớp phụ đề');
    _goi('pgChay', {'co': false});
    setState(() => _dem = giay);
    _demNguoc = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _dem--);
      if (_dem <= 0) {
        t.cancel();
        _goi('pgChay', {'co': true});
      }
    });
  }

  Map? _cauHien(Map m) => (_khop ? m['cau'] : m['cauMoi']) as Map?;

  bool get _het => _tt['tt'] == 'het' || _tt['hetLive'] == true;

  void _doiKhop() {
    HopDen.thaoTac(_khop ? 'Live: về trực tiếp' : 'Live: khớp phụ đề');
    _goi(_khop ? 'liveTrucTiep' : 'liveKhop');
    setState(() => _khop = !_khop);
  }

  void _doiLong() {
    setState(() => _long = !_long);
    HopDen.thaoTac('Live: lồng tiếng ${_long ? 'bật' : 'tắt'}');
    _doiAm();
    if (!_long) _goi('liveNgungDoc');
  }

  Future<void> _chonTieng() async {
    final ds = [('auto', Chu.tuNhanTieng), for (final n in kNgonNguGoc.where((n) => n.ma != widget.dich)) (n.ma, n.ten)];
    final chon = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: MauK.the,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(Chu.kTiengGoc, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: MauK.chu))),
          for (final (ma, ten) in ds)
            ListTile(
              key: Key('tiengLive_$ma'),
              title: Text(ten, style: const TextStyle(color: MauK.chu)),
              trailing: ma == _goc ? const Icon(Icons.check, color: MauK.tim) : null,
              onTap: () => dongBang(c, ma),
            ),
        ]),
      ),
    );
    if (chon == null || chon == _goc || !mounted) return;
    HopDen.thaoTac('Live: tiếng gốc $chon');
    setState(() => _goc = chon);
    await _batNghe();
  }

  Future<void> _nhapKhoa() async {
    final ai = await CaiDatAi.doc();
    if (!mounted) return;
    // LI15 (1.9.28): như mọi trang đè lên trực tiếp: thôi phát, quay lại thì màn này mở lại và nghe bằng khoá mới. Trước: vẫn kêu ở dưới, không chỗ nào tắt
    final r = MaterialPageRoute<void>(builder: (_) => ManHinhAi(caiDat: ai, goc: widget.goc, dich: widget.dich));
    _moDe(r);
    await r.popped;
    if (mounted && !_daNhuong) await _batNghe(); // LI3: đang có cửa sổ nhỏ trên máy tính thì vẫn chạy → chỉ bật lại phần nghe
  }

  void _toanMan() {
    setState(() => _toan = !_toan);
    if (_toan) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  @override
  void dispose() {
    _nhip?.cancel();
    _demNguoc?.cancel();
    _anBao?.cancel();
    if (identical(PhienPhat.ban.nhuongMan, _nhuongGiu)) PhienPhat.ban.nhuongMan = null;
    if (identical(PhienPhat.ban.moCheMan, _moDeGiu)) PhienPhat.ban.moCheMan = null;
    PhienPhat.ban.removeListener(_doiAm);
    DongCo.dangThuNho.removeListener(_doiThuNho);
    MayTinh.phim.remove(_phimGiu);
    if (identical(MayTinh.cauLive, _cauGiu)) MayTinh.cauLive = null;
    final conGiu = identical(_dangGiu, this);
    if (conGiu) {
      _dangGiu = null;
      _goi('liveDung');
      _goi('liveNgungDoc');
    }
    if (conGiu && PhienPhat.ban.khung == null) _goi('pgDong');
    if (_toan) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  // ---------------- giao diện ----------------
  @override
  Widget build(BuildContext context) {
    if (DongCo.dangThuNho.value) return _veThuNho();
    final video = _khungVideo();
    // 1.9.9 X31: xoay ngang → video chiếm cả màn (như màn phát video), không đẩy nội dung tràn khỏi màn
    final cm = MediaQuery.sizeOf(context);
    if (!_toan && !MayTinh.bat && cm.width > cm.height && cm.height < 480) { // điện thoại xoay ngang (máy tính bảng ngang vẫn đủ chỗ)
      return Scaffold(backgroundColor: Colors.black, body: Center(child: video));
    }
    if (_toan) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (daPop, _) => daPop ? null : _toanMan(),
        child: Scaffold(backgroundColor: Colors.black, body: Center(child: video)),
      );
    }
    final ghim = _theGhim;
    return Scaffold(
      backgroundColor: MauK.nen,
      body: Stack(children: [
        SafeArea(
        bottom: false,
        // LV (1.9.26): màn rộng thì hình 16:9 cao hơn cả cửa sổ → phụ đề, nút Dịch, Lồng tiếng, Nguồn nghe bị đẩy ra ngoài. Hình chừa đủ chỗ cho chúng.
        child: LayoutBuilder(builder: (_, kt) {
          final co = MediaQuery.textScalerOf(context), can = 290 + (ghim ? 24 + co.scale(44) : 0);
          final hinh = math.min(kt.maxWidth * 9 / 16, math.max(160.0, kt.maxHeight - can));
          final thap = ghim && kt.maxHeight - hinh < 120 + co.scale(210); // máy thấp hoặc chữ to: thẻ vào đầu phần cuộn, không giữ cố định ở đáy (tràn)
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _khungVideo(cao: kt.maxWidth * 9 / 16 <= kt.maxHeight - can ? null : math.max(160.0, kt.maxHeight - can)),
          if (_tt['tt'] == 'khoa' || (_dich && !_het && _loiMo.isEmpty))
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: math.max(72.0, kt.maxHeight - hinh - 110)), // màn chia đôi + chữ gấp đôi: câu dài thì kéo trong khung, không đẩy hết nút ra ngoài
              child: SingleChildScrollView(child: _tt['tt'] == 'khoa' ? _oKhoa() : _dongPhuDe()),
            ),
          Expanded(
            child: ListView(padding: EdgeInsets.only(bottom: (ghim && !thap ? 0 : MediaQuery.paddingOf(context).bottom) + 16), children: [
              if (thap) Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: _theDay()),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(_v.ten, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.35, color: MauK.chu))),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 40,
                    height: 32,
                    child: IconButton(key: const Key('nutChiaSeLive'), padding: EdgeInsets.zero, tooltip: Chu.chiaSe, color: MauK.chu, icon: const Icon(Icons.share_outlined, size: 22), onPressed: () => NguonThem.chiaSe(_v)),
                  ),
                ]),
              ),
              _dongKenh(),
              _hangNut(),
            ]),
          ),
          if (ghim && !thap) Padding(padding: EdgeInsets.fromLTRB(12, 6, 12, MediaQuery.paddingOf(context).bottom + 12), child: _theDay()),
        ]); }),
      ),
        if (!ghim) Positioned(left: 12, right: 12, bottom: MediaQuery.paddingOf(context).bottom + 18, child: _theDay()),
      ]),
    );
  }

  /// LI13 (1.9.28): thẻ đứng yên lâu (cần tải gói nghe, đang tải) phải có chỗ riêng, không nổi đè lên hàng nút Dịch / Nguồn nghe / Lồng tiếng.
  bool get _theGhim => _goi2?['dangTai'] == true || _tt['tt'] == 'tai';

  /// Thẻ ở đáy màn: tải gói nghe (LI10) > cần tải (LI10) > đã chuyển nguồn (LI9).
  Widget _theDay() {
    final g = _goi2;
    if (g != null && g['dangTai'] == true) {
      final pt = ((g['phanTram'] as num?) ?? 0).toInt().clamp(0, 100);
      return _the(
        key: const Key('theTaiGoi'),
        bieu: Icons.download_rounded,
        mau: MauK.cam,
        nen: MauK.camNen,
        chu: '${Chu.nguonGoiNghe} ${_tenNho}',
        phai: Text('$pt%', style: const TextStyle(fontSize: 13, color: MauK.phu, fontFeatures: [FontFeature.tabularFigures()])),
        duoi: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: pt / 100, minHeight: 3, color: MauK.cam, backgroundColor: MauK.the2)),
      );
    }
    if (_tt['tt'] == 'tai') {
      return _the(
        key: const Key('theCanTai'),
        bieu: Icons.smartphone_rounded,
        mau: MauK.cam,
        nen: MauK.camNen,
        chu: '${Chu.nguonCanTai} ${_tenNho} · ${_ngonNguMay.mb}\u00A0MB',
        phai: TextButton(key: const Key('nutTaiGoi'), onPressed: _taiGoi, child: const Text(Chu.nguonTai, style: TextStyle(color: MauK.tim, fontWeight: FontWeight.w600))),
      );
    }
    final b = _baoNguon;
    if (b == null) return const SizedBox.shrink();
    final v = veNguon(b.id);
    return _the(
      key: Key('baoNguon_${b.id}'),
      bieu: v.ic,
      mau: v.chu,
      nen: v.nen,
      chu: '${b.quayVe ? Chu.nguonDaQuayVe : Chu.nguonDaChuyen} ${v.ten}',
      phai: b.quayVe ? null : TextButton(key: const Key('nutDoiNguon'), onPressed: _moNguon, child: const Text(Chu.nguonDoi, style: TextStyle(color: MauK.tim, fontWeight: FontWeight.w600))),
    );
  }

  Widget _the({required Key key, required IconData bieu, required Color mau, required Color nen, required String chu, Widget? phai, Widget? duoi}) => Material(
        key: key,
        color: MauBao.nen, // 1.9.8: cùng kiểu thông báo nhẹ
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: MauBao.vien, width: 0.5)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(width: 30, height: 30, decoration: BoxDecoration(color: nen, shape: BoxShape.circle), child: Icon(bieu, size: 17, color: mau)),
              const SizedBox(width: 10),
              Expanded(child: Text(chu, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: MauBao.chu, height: 1.3))),
              if (phai != null) phai,
            ]),
            if (duoi != null) Padding(padding: const EdgeInsets.fromLTRB(0, 10, 4, 0), child: duoi),
          ]),
        ),
      );

  Widget _khungVideo({double? cao}) {
    final chu = _khop && !_het;
    final con = MouseRegion(
        onEnter: (_) => _doiRe(true),
        onExit: (_) => _doiRe(false),
        child: GestureDetector(
        onTap: () => setState(() => _hienNut = !_hienNut),
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(
            color: Colors.black,
            child: _tex != null
                ? Center(child: AspectRatio(aspectRatio: 16 / 9, child: hinhVideo(const Key('textureLive'), _tex!)))
                : _loiMo.isNotEmpty
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(Chu.khongPhatDuoc, style: const TextStyle(color: Colors.white)),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          key: const Key('nutThuLaiLive'),
                          style: TextButton.styleFrom(foregroundColor: Colors.white),
                          onPressed: () {
                            HopDen.thaoTac('Thử lại mở live ${_v.id}');
                            setState(() => _loiMo = '');
                            _mo();
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text(Chu.thuLai),
                        ),
                      ]))
                    : const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))),
          ),
          if (_tex != null && _dem <= 0 && !_het && (!_coHinh || _lanDem >= 2) && !(_hienNut && _coHinh))
            const Center(key: Key('dangTaiLive'), child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))),
          if (_toan && _dich) Positioned(left: 24, right: 24, bottom: 24, child: _phuDeTrenHinh()),
          if (_dich && !_het && _tt['nguon'] is String) Positioned(left: 10, bottom: 12, child: NhanNguon(_tt['nguon'] as String)),
          if (_dem > 0) _vongDem(),
          if (_het) _ketThuc(),
          if (_hienNut && _dem <= 0 && !_het)
            Center(
              child: Material(
                color: Colors.white.withValues(alpha: 0.92),
                shape: const CircleBorder(),
                child: IconButton(
                  key: const Key('nutChayLive'),
                  iconSize: 36,
                  padding: const EdgeInsets.all(12),
                  color: const Color(0xFF141416),
                  tooltip: _tt['chay'] == true ? Chu.tamDung : Chu.tiepTuc,
                  icon: Icon(_tt['chay'] == true ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  onPressed: _doiChay,
                ),
              ),
            ),
          Positioned(
            left: 10,
            top: 10,
            child: Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: _mauLive, borderRadius: BorderRadius.circular(4)),
                child: const Text(Chu.nhanLive, style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.3)),
              ),
              if (chu && _loiMo.isEmpty && (_toan || MediaQuery.sizeOf(context).width >= 160 + MediaQuery.textScalerOf(context).scale(154))) ...[ // máy hẹp + chữ to: nhường chỗ cho nút Trực tiếp
                const SizedBox(width: 6),
                Container(
                  key: const Key('nhanTreLive'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.timer_outlined, size: 13, color: Colors.white),
                    SizedBox(width: 4),
                    Text(Chu.liveTre, style: TextStyle(color: Colors.white, fontSize: 12)),
                  ]),
                ),
              ],
            ]),
          ),
          Positioned(
            left: 0,
            top: 36,
            child: IconButton(
                key: const Key('nutThuNhoLive'), style: _nenIcon,
                tooltip: Chu.dong,
                color: Colors.white,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
                onPressed: () => _toan ? _toanMan() : Navigator.of(context).maybePop()),
          ),
          if (_dem <= 0 && !_het && _loiMo.isEmpty)
            Positioned(
              right: 50,
              top: 8,
              child: Material(
                color: _khop ? Colors.black.withValues(alpha: 0.65) : MauK.timNen,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  key: const Key('nutKhopLive'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: _doiKhop,
                  child: SizedBox(
                    height: 32,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(_khop ? Icons.skip_next_rounded : Icons.timer_outlined, size: 15, color: _khop ? Colors.white : MauK.tim),
                        const SizedBox(width: 5),
                        Text(_khop ? Chu.liveVeTrucTiep : Chu.liveKhop,
                            style: TextStyle(fontSize: 12.5, color: _khop ? Colors.white : MauK.tim, fontWeight: _khop ? FontWeight.w400 : FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            right: 0,
            top: 2,
            child: IconButton(
                key: const Key('nutToanManLive'), style: _nenIcon,
                tooltip: Chu.toanManHinh,
                color: Colors.white,
                icon: Icon(_toan ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                onPressed: _toanMan),
          ),
          if (_tex != null && _dem <= 0 && !_het)
            Positioned(
              right: 0,
              top: 44,
              child: IconButton(key: const Key('nutNoiLive'), style: _nenIcon, tooltip: Chu.cuaSoNho, color: Colors.white, icon: const Icon(Icons.picture_in_picture_alt_outlined, size: 21), onPressed: _thuNho),
            ),
          if (MayTinh.bat && _tex != null && (_hienNut || _reVao)) Positioned(right: 4, bottom: 6, child: _amMayLive()),
          Positioned(left: 0, right: 0, bottom: 0, height: 3, child: _thanhTienDo(chu)),
        ]),
      ));
    // [cao] có = màn rộng: vùng hình trải hết bề ngang, hình ở giữa → các nút trên hình không chen nhau
    return cao == null ? AspectRatio(aspectRatio: 16 / 9, child: con) : SizedBox(height: cao, width: double.infinity, child: con);
  }

  /// Máy tính: loa + thanh âm lượng ngay trên hình (điện thoại đã có phím âm lượng của máy).
  Widget _amMayLive() {
    final am = PhienPhat.ban.amLuong;
    return Container(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.only(right: 10),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          key: const Key('nutLoaLive'),
          tooltip: Chu.amLuongVideo,
          color: Colors.white,
          icon: Icon(am <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded),
          onPressed: () => PhienPhat.ban.datAm(PhienPhat.ban.mucBamLoa),
        ),
        SizedBox(
          width: 110,
          child: SliderTheme(
            data: const SliderThemeData(trackHeight: 3, thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6), overlayShape: RoundSliderOverlayShape(overlayRadius: 11), activeTrackColor: Colors.white, inactiveTrackColor: Colors.white38, thumbColor: Colors.white),
            child: Slider(key: const Key('amLive'), max: 100, value: am.clamp(0, 100).toDouble(), onChanged: PhienPhat.ban.datAm),
          ),
        ),
      ]),
    );
  }

  /// Cửa sổ nhỏ của điện thoại: chỉ hình và phụ đề, không nút.
  Widget _veThuNho() {
    final cau = _cauNoi();
    return Scaffold(
      key: const Key('liveThuNho'),
      backgroundColor: Colors.black,
      body: Stack(children: [
        Center(
          child: _het
              ? const Text(Chu.liveHet, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))
              : _tex == null
                  ? const SizedBox.shrink()
                  : AspectRatio(aspectRatio: 16 / 9, child: hinhVideo(const Key('textureLive'), _tex!)),
        ),
        if (cau.isNotEmpty)
          Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                color: Colors.black.withValues(alpha: 0.72),
                child: Text(cau, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _mauPd, fontSize: 12, height: 1.3)),
              ),
            ),
          ),
      ]),
    );
  }

  /// Phần xanh lá = chỗ đang xem; đoạn gạch cam = 30 giây đang nghe + dịch trước.
  Widget _thanhTienDo(bool khop) => LayoutBuilder(builder: (_, c) {
        final duoi = khop ? c.maxWidth * 0.07 : 0.0;
        return Stack(children: [
          Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.2))),
          Positioned(left: 0, top: 0, bottom: 0, width: c.maxWidth - duoi, child: const ColoredBox(color: MauK.tienDo)),
          if (khop) Positioned(right: 0, top: 0, bottom: 0, width: duoi, child: const CustomPaint(painter: _VeGach())),
        ]);
      });

  Widget _vongDem() => ColoredBox(
        key: const Key('demLive'),
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: SizedBox(
            width: 64,
            height: 64,
            child: Stack(alignment: Alignment.center, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: _dem / (kDoTreMs / 1000)),
                duration: const Duration(milliseconds: 900),
                builder: (_, v, __) => CircularProgressIndicator(value: 1 - v.clamp(0, 1), strokeWidth: 4, color: MauK.cam, backgroundColor: Colors.white24),
              ),
              Text('$_dem', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      );

  Widget _ketThuc() => ColoredBox(
        key: const Key('hetLive'),
        color: Colors.black.withValues(alpha: 0.6),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text(Chu.liveHet, style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('nutXemLaiLive'),
            style: FilledButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.92), foregroundColor: const Color(0xFF141416), shape: const StadiumBorder()),
            onPressed: () => moVideoYt(context, _v.doi(live: false), goc: widget.goc, dich: widget.dich),
            icon: const Icon(Icons.replay_rounded),
            label: const Text(Chu.liveXemLai, style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Widget _dongPhuDe() {
    final c = _cauHien(_tt);
    final dangCho = c == null;
    return Container(
      key: const Key('phuDeLive'),
      color: Colors.black,
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      alignment: Alignment.center,
      child: AnimatedSwitcher(
        layoutBuilder: lopDoi,
        duration: const Duration(milliseconds: 180),
        child: dangCho
            ? const _SongCho(key: ValueKey('cho'))
            : Column(key: ValueKey(c['bd']), mainAxisSize: MainAxisSize.min, children: [
                Text('${c['dich']}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _khop ? _mauPd : const Color(0xFFE8E2C0), fontSize: 18, height: 1.4, fontWeight: FontWeight.w500)),
                if (_khop) ...[
                  const SizedBox(height: 4),
                  Text('${c['goc']}', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9A9AA0), fontSize: 14, height: 1.35)),
                ],
              ]),
      ),
    );
  }

  Widget _phuDeTrenHinh() {
    final c = _cauHien(_tt);
    if (c == null) return const SizedBox.shrink();
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        color: Colors.black.withValues(alpha: 0.72),
        child: Text('${c['dich']}', textAlign: TextAlign.center, style: const TextStyle(color: _mauPd, fontSize: 20, height: 1.4)),
      ),
    );
  }

  Widget _oKhoa() => Container(
        key: const Key('oKhoaLive'),
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: MauK.the, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: MauK.camNen, shape: BoxShape.circle),
            child: const Icon(Icons.key_rounded, color: MauK.cam, size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Text(Chu.liveCanKhoa, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: MauK.chu))),
          FilledButton(
            key: const Key('nutNhapKhoaLive'),
            style: FilledButton.styleFrom(backgroundColor: MauK.chu, foregroundColor: MauK.nen, shape: const StadiumBorder()),
            onPressed: _nhapKhoa,
            child: const Text(Chu.liveNhapKhoa, style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Widget _dongKenh() {
    final v = _v;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(children: [
        Expanded(
          child: InkWell(
            key: const Key('dongKenhLive'),
            borderRadius: BorderRadius.circular(10),
            onTap: v.kenhUrl.isEmpty ? null : _moKenh,
            child: Row(children: [
              CircleAvatar(radius: 19, backgroundColor: MauK.the2, child: Text(v.kenh.isEmpty ? '' : v.kenh.characters.first.toUpperCase(), style: const TextStyle(color: MauK.chu))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v.kenh, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: MauK.chu)),
                  if (v.xem > 0) Text('${_so(v.xem)} ${Chu.liveDangXem}', style: const TextStyle(fontSize: 12.5, color: MauK.phu)),
                ]),
              ),
              if (v.kenhUrl.isNotEmpty) const Icon(Icons.chevron_right, size: 20, color: MauK.phu),
              const SizedBox(width: 6),
            ]),
          ),
        ),
        if (v.kenhUrl.isNotEmpty)
          FilledButton(
            key: const Key('nutTheoDoiLive'),
            style: FilledButton.styleFrom(
                side: _theo ? vienNut() : null, backgroundColor: _theo ? nenNut(MauK.the2) : MauK.chu, foregroundColor: _theo ? MauK.chu : MauK.nen, shape: const StadiumBorder(), minimumSize: const Size(0, 36)),
            onPressed: () async {
              await KhoRieng.theoDoi(KenhYt(url: v.kenhUrl, ten: v.kenh), !_theo);
              if (mounted) setState(() => _theo = !_theo);
            },
            child: Text(_theo ? Chu.daTheoDoi : Chu.theoDoi, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }

  static String _so(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

  Widget _hangNut() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          _nut(Icons.subtitles_outlined, Chu.nutDich, _dich, 'nutDichLive', () {
            HopDen.thaoTac('Live: phụ đề ${_dich ? 'tắt' : 'bật'}');
            setState(() => _dich = !_dich);
          }),
          _nut(_tt['nguon'] is String ? veNguon(_tt['nguon'] as String).ic : Icons.mic_none_rounded, Chu.nguonNghe, false, 'nutNguonLive', _moNguon),
          _nut(Icons.record_voice_over_outlined, Chu.longTieng, _long, 'nutLongLive', _doiLong),
          _nut(Icons.translate_rounded, _goc == 'auto' ? Chu.kTiengGoc : (kNgonNguGoc.where((n) => n.ma == _goc).firstOrNull?.ten ?? _goc), false, 'nutTiengGocLive', _chonTieng),
        ]),
      );

  Widget _nut(IconData ic, String chu, bool bat, String khoa, VoidCallback bam) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: bat ? MauK.timNen : nenNut(MauK.the2),
          shape: hinhNut(19, chon: bat),
          child: InkWell(
            key: Key(khoa),
            borderRadius: BorderRadius.circular(19),
            onTap: bam,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(children: [
                Icon(ic, size: 17, color: bat ? MauK.tim : MauK.chu),
                const SizedBox(width: 6),
                Text(chu, style: TextStyle(fontSize: 13.5, color: bat ? MauK.tim : MauK.chu, fontWeight: bat ? FontWeight.w600 : FontWeight.w400)),
              ]),
            ),
          ),
        ),
      );
}

/// Ba vạch cam nhún nhảy: đang nghe, câu sắp tới.
class _SongCho extends StatefulWidget {
  const _SongCho({super.key});
  @override
  State<_SongCho> createState() => _SongChoState();
}

class _SongChoState extends State<_SongCho> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              width: 3,
              height: 3 + 11 * (0.5 + 0.5 * (1 - ((_a.value + i * 0.15) % 1 * 2 - 1).abs())),
              decoration: BoxDecoration(color: MauK.cam, borderRadius: BorderRadius.circular(2)),
            ),
        ]),
      );
}

class _VeGach extends CustomPainter {
  const _VeGach();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = MauK.cam;
    for (double x = 0; x < s.width; x += 7) {
      c.drawRect(Rect.fromLTWH(x, 0, 4, s.height), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
