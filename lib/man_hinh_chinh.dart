import 'dong_bang.dart';
import 'dart:io' show Platform;
// MÀN HÌNH CHÍNH: chọn nguồn, ngôn ngữ, tải mô hình, bắt đầu/dừng.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'bao_nhe.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'bo_tron.dart';
import 'cai_dat_ai.dart';
import 'cai_dat_giong.dart';
import 'cai_dat_phien_dich.dart';
import 'cau_hinh.dart';
import 'chu.dart';
import 'dong_co.dart';
import 'may_tinh.dart';
import 'hop_den.dart';
import 'hop_den_sheet.dart';
import 'man_hinh_ai.dart';
import 'man_hinh_giong.dart';
import 'quoc_gia.dart';
import 'man_hinh_phien_dich.dart';
import 'man_hinh_video.dart';
import 'dich_bai.dart';
import 'man_hinh_youtube.dart';
import 'youtube.dart';
import 'ung_ho.dart';
import 'logo.dart';
import 'o_chon.dart';
import 'thanh_phat_nho.dart';

class ManHinhChinh extends StatefulWidget {
  const ManHinhChinh({super.key});
  static const tenTrangVideo = '/video';

  static bool moVideoKhiMo = !Platform.environment.containsKey('FLUTTER_TEST');
  @override
  State<ManHinhChinh> createState() => _ManHinhChinhState();
}

class _ManHinhChinhState extends State<ManHinhChinh> with WidgetsBindingObserver {
  String _nguon = 'app';
  String _goc = kTuNhan;
  String _ngheNho = ''; // tiếng đã trả lời ở câu hỏi "Người nói tiếng gì?" (chỉ dùng khi nghe trực tiếp không tự nhận được)
  bool get _ngheTuNhan => _pd.ngheDung == 'whisper' && !_pd.thieuKhoa && _cachDich != 'offline';

  /// Tiếng dùng khi nghe trực tiếp. '' = chưa biết, phải hỏi.
  String get _gocNghe => _goc != kTuNhan ? _goc : (_ngheTuNhan ? kTuNhan : _ngheNho);
  String _dich = 'vi';
  String _cachDich = 'online';
  bool _docTo = false;
  double _tocDo = KichThuoc.tocDoDocMacDinh;
  String _cheDoTieng = 'long';
  double _phanTramGoc = 50;
  double _amLuongDoc = 1.0;
  CaiDatAi _ai = CaiDatAi();
  CaiDatGiong _giong = CaiDatGiong();
  CaiDatPhienDich _pd = CaiDatPhienDich();
  double _coChu = KichThuoc.coChuMacDinh;
  bool _dangChay = false;
  DateTime? _batDauLuc;          // 1.6.11 U2: đo độ dài phiên dịch
  Duration? _nhacUngHo;          // khác null → đang hiện lời nhắn ủng hộ
  bool _dangBam = false;
  String _thongBao = '';
  bool _thongBaoLoi = false;
  TrangThaiMoHinh _moHinh = const TrangThaiMoHinh();
  Timer? _hen;

  NgonNgu get _ngonNgu => kNgonNguGoc.firstWhere((n) => n.ma == _gocNghe, orElse: () => kNgonNguGoc.first);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DongCo.kenh.setMethodCallHandler((c) async {
      if (c.method == 'coLinkMoi') await _xemLinkChiaSe();
      if (c.method == 'thuNho') DongCo.dangThuNho.value = c.arguments == true;
    });
    _napCaiDat().then((_) {
      // 1.9.5: màn đầu tiên là trang Video; trang Dịch nằm dưới, bấm nút chữ dịch để sang
      if (mounted && ManHinhChinh.moVideoKhiMo && !_dangMoVideo) {
        HopDen.ghi('TT', 'Mở app → vào thẳng trang Video');
        _moVideo(ngay: true);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _tuDon());
  }

  bool _dangMoVideo = false;

  /// 1.6.0: được chia sẻ link từ YouTube → 1.6.5: mở thẳng trình phát trong app và tự dịch (C).
  /// Link lạ (không phải YouTube) → màn video cũ để báo lỗi bằng lời.
  Future<void> _xemLinkChiaSe() async {
    final link = await DongCo.linkChiaSe();
    if (link == null || !mounted) return;
    final id = maVideo(link);
    HopDen.ghi('TT', 'Mở từ chia sẻ: ${id ?? 'không phải link YouTube'}');
    var conTrangVideo = false; // 1.9.5: giữ trang Video ở dưới, không chồng thêm trang thứ hai
    Navigator.of(context).popUntil((r) {
      if (r.settings.name == ManHinhChinh.tenTrangVideo) conTrangVideo = true;
      return r.isFirst || conTrangVideo;
    });
    // không chờ màn đóng: kênh từ lõi và lúc mở app không bị treo theo
    if (id == null) {
      unawaited(Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManHinhVideo(goc: _goc, dich: _dich, link: link))));
      return;
    }
    if (!conTrangVideo) {
      unawaited(Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: ManHinhChinh.tenTrangVideo), builder: (_) => ManHinhYoutube(goc: _goc, dich: _dich))));
    }
    unawaited(moVideoYt(context, VideoYt(id: id), goc: _goc, dich: _dich, tuDich: true));
  }

  /// Bấm nút YouTube (chặn bấm 2 lần liền).
  Future<void> _moVideo({bool ngay = false}) async {
    if (_dangMoVideo) return;
    _dangMoVideo = true;
    try {
      await Navigator.of(context).push(PageRouteBuilder<void>(
        settings: const RouteSettings(name: ManHinhChinh.tenTrangVideo),
        transitionDuration: ngay ? Duration.zero : const Duration(milliseconds: 280), // 1.9.8: nhanh hơn (380 → 280)
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, __, ___) => ManHinhYoutube(goc: _goc, dich: _dich),
        transitionsBuilder: (_, a, __, con) => SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic)),
            child: con),
      ));
    } finally {
      _dangMoVideo = false;
    }
  }

  /// 1.6.5: tự dọn bản dịch tuần trước, lần mở app đầu tiên từ 0 giờ thứ Hai.
  Future<void> _tuDon() async {
    final db = DichBai.ban;
    final dang = {if (db.tienDo.dang) db.tienDo.id};
    final so = await TuDon.chay(dang);
    if (so > 0 && mounted) {
      baoNhe(context, '${Chu.daXoaTuan} ($so video)');
    }
  }

  Widget _nutVideo() => IconButton(
        key: const Key('theVideo'),
        tooltip: Chu.theVideo,
        icon: const Icon(Icons.smart_display_outlined),
        onPressed: () {
          HopDen.thaoTac('Mở màn video');
          _moVideo();
        },
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hen?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _lamMoi();
      _xemLinkChiaSe();
    }
  }

  Future<void> _napCaiDat() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _nguon = kNguon.containsKey(p.getString('nguon')) ? p.getString('nguon')! : _nguon;
        _goc = p.getString('goc') == kTuNhan || kNgonNguGoc.any((n) => n.ma == p.getString('goc')) ? p.getString('goc')! : _goc;
        // Máy từng dùng 1.9.17 (hai ô riêng): ô nghe trực tiếp đã chọn một tiếng khác tiếng Anh mặc định → giữ làm câu trả lời sẵn
        final cu = p.getString('gocNghe');
        final nho = p.getString('ngheNho') ?? (cu != 'en' ? cu : null);
        _ngheNho = kNgonNguGoc.any((n) => n.ma == nho) ? nho! : '';
        _dich = kNgonNguDich.containsKey(p.getString('dich')) ? p.getString('dich')! : _dich;
        TiengDich.ma = _dich;
        _cachDich = kCachDich.containsKey(p.getString('cachDich')) ? p.getString('cachDich')! : _cachDich;
        _docTo = p.getBool('docTo') ?? _docTo;
        _tocDo = (p.getDouble('tocDo') ?? _tocDo).clamp(KichThuoc.tocDoDocNho, KichThuoc.tocDoDocLon);
        _cheDoTieng = kCheDoTieng.containsKey(p.getString('cheDoTieng')) ? p.getString('cheDoTieng')! : _cheDoTieng;
        // Bản 1.3.0: "Tạm dừng video" từng là mặc định và gây ngắt quãng → chuyển một lần sang lồng tiếng
        if (p.getBool('daDoiCheDo130') != true) {
          if (_cheDoTieng == 'dung') {
            _cheDoTieng = 'long';
            HopDen.ghi('TT', 'Đổi chế độ tiếng gốc: tạm dừng → lồng tiếng (bản 1.3.0)');
          }
          p.setBool('daDoiCheDo130', true);
          p.setString('cheDoTieng', _cheDoTieng);
        }
        _phanTramGoc = (p.getDouble('phanTramGoc') ?? _phanTramGoc).clamp(15, 100);
        _amLuongDoc = (p.getDouble('amLuongDoc') ?? _amLuongDoc).clamp(0.3, 1.0);
        _coChu = (p.getDouble('coChu') ?? _coChu).clamp(KichThuoc.coChuNho, KichThuoc.coChuLon);
      });
    } catch (e) {
      HopDen.loi('Nạp cài đặt: $e');
    }
    try {
      final a = await CaiDatAi.doc();
      final g = await CaiDatGiong.doc();
      final pd = await CaiDatPhienDich.doc();
      if (mounted) {
        setState(() {
          _ai = a;
          _giong = g;
          _pd = pd;
        });
      }
    } catch (e) {
      HopDen.loi('Nạp cài đặt AI: $e');
    }
    await _lamMoi();
    await _xemLinkChiaSe();
  }

  Future<void> _luu() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('nguon', _nguon);
      await p.setString('goc', _goc);
      if (_ngheNho.isNotEmpty) await p.setString('ngheNho', _ngheNho);
      await p.setString('dich', _dich);
      await p.setString('cachDich', _cachDich);
      await p.setBool('docTo', _docTo);
      await p.setDouble('tocDo', _tocDo);
      await p.setString('cheDoTieng', _cheDoTieng);
      await p.setDouble('phanTramGoc', _phanTramGoc);
      await p.setDouble('amLuongDoc', _amLuongDoc);
      await p.setDouble('coChu', _coChu);
    } catch (e) {
      HopDen.loi('Lưu cài đặt: $e');
    }
  }

  /// Lõi đã tự đổi mô hình AI (mô hình cũ bị ngừng) → lưu vào cài đặt.
  Future<void> _nhanMoHinhDaSua() async {
    final s = await DongCo.moHinhDaSua();
    if (s == null || s.model.isEmpty || s.url != _ai.url) return;
    _ai.model = s.model;
    await _ai.luu();
    HopDen.ghi('TT', 'Lưu mô hình AI lõi đã tự đổi: ${s.model}');
    if (mounted) setState(() {});
  }

  Future<void> _lamMoi() async {
    await _nhanMoHinhDaSua();
    final m = await DongCo.trangThaiMoHinh(_ngonNgu.vosk, _gocNghe.isEmpty ? _ngonNgu.ma : _gocNghe, _dich);
    final c = await DongCo.dangChay();
    if (!mounted) return;
    setState(() {
      _moHinh = m;
      _dangChay = c;
    });
    _hen?.cancel();
    if (m.dangTai) _hen = Timer(const Duration(milliseconds: 700), _lamMoi);
  }

  void _bao(String s, {bool loi = false}) => setState(() {
        _thongBao = s;
        _thongBaoLoi = loi;
      });

  Future<void> _bamBatDau() async {
    if (_dangBam) return;
    if (_cachDich == 'ai' && !_ai.coDu) {
      _bao(Chu.canKhoaAi, loi: true);
      return;
    }
    _pd = await CaiDatPhienDich.doc();          // khoá Groq có thể vừa nhập ở Cổng nối AI
    if (_pd.thieuKhoa) {
      _bao(Chu.canKhoaGroq, loi: true);
      return;
    }
    // 1.9.18: gói nghe trên máy (Vosk) và bộ dịch offline chỉ biết một tiếng → hỏi một lần rồi nhớ, không giả vờ tự nhận được
    if (_gocNghe.isEmpty) {
      if (!await _hoiTiengNghe()) return;
    }
    setState(() => _dangBam = true);
    final r = await DongCo.batDau(nguon: _nguon, goc: _gocNghe, vosk: _ngonNgu.vosk, dich: _dich, coChu: _coChu, cachDich: _cachDich,
        docTo: _docTo, tocDo: _tocDo, cheDoTieng: _cheDoTieng, phanTramGoc: _phanTramGoc.round(),
        amLuongDoc: _amLuongDoc, ai: _cachDich == 'ai' ? _ai : null, giong: _giong, pd: _pd);
    if (!mounted) return;
    setState(() => _dangBam = false);
    switch (r) {
      case KetQua.ok:
        _batDauLuc = DateTime.now();
        setState(() => _nhacUngHo = null);
        _bao(Chu.dangChay);
      case KetQua.canQuyenNoi:
        _bao(Chu.canQuyenNoi, loi: true);
      case KetQua.canMic:
        _bao(Chu.canMic, loi: true);
      case KetQua.tuChoiChup:
        _bao(Chu.tuChoiChup, loi: true);
      case KetQua.canTai:
        _bao(Chu.canTai, loi: true);
      case KetQua.canAndroid10:
        _bao(Chu.canAndroid10, loi: true);
      case KetQua.loi:
        _bao(kHopDen ? '${Chu.loi}. Mở Hộp đen để xem chi tiết.' : '${Chu.loi}.', loi: true);
    }
    await _lamMoi();
  }

  /// "Người nói tiếng gì?" — trả lời xong nhớ cho lần sau; đóng bảng mà không chọn → không chạy.
  Future<bool> _hoiTiengNghe() async {
    if (_dangHoi) return false; // bấm dồn
    _dangHoi = true;
    HopDen.thaoTac('Hỏi: người nói tiếng gì');
    final ma = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      // bấm đúp nút Bắt đầu: chạm thứ hai rơi vào nền mờ hoặc trúng một tiếng đang trượt lên → bỏ qua tới khi bảng đứng yên
      builder: (c) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (daDong, _) {
          if (!daDong && (ModalRoute.of(c)?.animation?.isCompleted ?? true)) dongBang(c);
        },
        child: SafeArea(
        child: SingleChildScrollView(
          key: const Key('bangHoiTieng'),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(Chu.hoiTiengNghe, style: Theme.of(c).textTheme.titleLarge)),
            for (final n in kNgonNguGoc)
              ListTile(
                key: Key('tiengNghe_${n.ma}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(n.ten),
                trailing: n.ma == _ngheNho ? Icon(Icons.check, color: Theme.of(c).colorScheme.primary) : null,
                onTap: () {
                  if (ModalRoute.of(c)?.animation?.isCompleted ?? true) dongBang(c, n.ma);
                },
              ),
          ]),
        ),
      )),
    );
    _dangHoi = false;
    if (ma == null || !mounted) return false;
    HopDen.thaoTac('Người nói: $ma');
    setState(() => _ngheNho = ma);
    await _luu();
    await _lamMoi();
    return mounted;
  }

  bool _dangHoi = false;

  Future<void> _bamDung() async {
    await DongCo.dung();
    _bao('');
    final bd = _batDauLuc;
    _batDauLuc = null;
    if (bd != null) {
      final phien = DateTime.now().difference(bd);
      if (await UngHo.sauPhien(phien) && mounted) setState(() => _nhacUngHo = phien);
    }
    await _lamMoi();
  }

  // OC1 (1.9.16): ô chọn nổi ngay dưới ô (o_chon.dart) thay DropdownButtonFormField — hết lỗi app trắng khi xoay máy lúc đang mở
  Widget _chon<T>(String nhan, T giaTri, Map<T, String> ds, ValueChanged<T> doi) {
    return OChon<T>(
      nhan: nhan,
      giaTri: giaTri,
      ds: ds,
      doi: _dangChay
          ? null
          : (v) {
              HopDen.thaoTac('Chọn $nhan = $v');
              doi(v);
              _luu();
              _lamMoi();
            },
    );
  }

  void _doiDoc() {
    _luu();
    DongCo.datDoc(_docTo, _tocDo);
  }

  Widget _theDocTo() {
    return Card(
      key: const Key('theDocTo'),
      shape: hinhNut(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const Key('congTacDoc'),
              secondary: const Icon(Icons.record_voice_over_outlined),
              title: const Text(Chu.docTo),
              value: _docTo,
              onChanged: (v) {
                HopDen.thaoTac('Đọc to = $v');
                setState(() => _docTo = v);
                _doiDoc();
              },
            ),
            if (_docTo) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KichThuoc.le),
                child: Text('${Chu.tocDoDoc}: ${_tocDo.toStringAsFixed(1)}×'),
              ),
              Slider(
                value: _tocDo,
                min: KichThuoc.tocDoDocNho,
                max: KichThuoc.tocDoDocLon,
                divisions: 13,
                onChanged: (v) => setState(() => _tocDo = v),
                onChangeEnd: (_) => _doiDoc(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KichThuoc.le, vertical: 4),
                child: _chon<String>(Chu.cheDoTieng, _cheDoTieng, kCheDoTieng, (v) => setState(() => _cheDoTieng = v)),
              ),
              // 1.9.11: bỏ chữ nhỏ giải thích (nút, thanh kéo, biểu tượng đã đủ hiểu)
              ListTile(
                key: const Key('theGiong'),
                leading: const Icon(Icons.library_music_outlined),
                title: const Text(Chu.thuVienGiong),
                subtitle: Text(_giong.moTa()),
                trailing: const Icon(Icons.chevron_right),
                enabled: !_dangChay,
                onTap: () async {
                  HopDen.thaoTac('Mở thư viện giọng');
                  final moi = await CaiDatGiong.doc();
                  if (!mounted) return;
                  _giong = moi;
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManHinhGiong(caiDat: _giong, ngonNgu: _dich, tocDo: _tocDo)));
                  final g = await CaiDatGiong.doc();
                  if (mounted) setState(() => _giong = g);
                },
              ),
              if (_nguon == 'mic')
                const Padding(
                  padding: EdgeInsets.fromLTRB(KichThuoc.le, 0, KichThuoc.le, 8),
                  child: Text(Chu.docMic),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _thePhienDich() {
    final n = _pd.ngheDung;
    return Card(
      key: const Key('thePhienDich'),
      shape: hinhNut(12),
      child: ListTile(
        leading: const Icon(Icons.record_voice_over_outlined),
        title: const Text(Chu.phienDich),
        subtitle: Text(
            '${n == 'whisper' ? 'Nghe: Whisper' : 'Nghe: Vosk'}${_pd.theLoai.isNotEmpty ? ' · ${_pd.theLoai}' : ''}${_pd.soTu > 0 ? ' · ${_pd.soTu} từ riêng' : ''}${_pd.thieuKhoa ? ' · ${Chu.chuaCoKhoa}' : ''}',
            style: TextStyle(color: _pd.thieuKhoa ? Mau.chuLoi(context) : null)),
        trailing: const Icon(Icons.chevron_right),
        onTap: _dangChay
            ? null
            : () async {
                HopDen.thaoTac('Mở Phiên dịch viên');
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManHinhPhienDich(caiDat: _pd, goc: _gocNghe.isEmpty ? 'en' : _gocNghe, dich: _dich)));
                final pd = await CaiDatPhienDich.doc();
                final a = await CaiDatAi.doc();
                if (mounted) {
                  setState(() {
                    _pd = pd;
                    _ai = a;
                  });
                }
              },
      ),
    );
  }

  Widget _theAi() {
    return Card(
      key: const Key('theAi'),
      child: ListTile(
        leading: const Icon(Icons.smart_toy_outlined),
        title: Text('${Chu.congAi}: ${_ai.ncc.ten}'),
        subtitle: Text('${Chu.moHinhAi}: ${_ai.modelDung}${_ai.coDu ? '' : ' · ${Chu.chuaCoKhoa}'}',
            style: TextStyle(color: _ai.coDu ? null : Mau.chuLoi(context))),
        trailing: const Icon(Icons.chevron_right),
        enabled: !_dangChay,
        onTap: () async {
          HopDen.thaoTac('Mở cổng AI');
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManHinhAi(caiDat: _ai, goc: _gocNghe.isEmpty ? 'en' : _gocNghe, dich: _dich)));
          final a = await CaiDatAi.doc();
          final pd = await CaiDatPhienDich.doc();
          if (mounted) {
            setState(() {
              _ai = a;
              _pd = pd;
            });
          }
        },
      ),
    );
  }

  Widget _theMoHinh() {
    final m = _moHinh;
    final Widget phai;
    if (m.daCo) {
      phai = const Chip(avatar: Icon(Icons.check_circle, color: Mau.ok), label: Text(Chu.daCo));
    } else if (m.dangTai) {
      phai = Text('${m.phanTram}%');
    } else {
      phai = FilledButton.tonal(
        style: FilledButton.styleFrom(side: vienNut()),
        onPressed: () async {
          await DongCo.taiMoHinh(_ngonNgu.vosk, _gocNghe, _dich);
          await _lamMoi();
        },
        child: const Text(Chu.taiVe),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(KichThuoc.le),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text('${Chu.moHinh}\n${_ngonNgu.ten} ≈ ${_ngonNgu.mb} MB',
                    style: Theme.of(context).textTheme.bodyMedium),
              ),
              const SizedBox(width: 8),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: phai)),
            ]),
            // tiếng này là câu trả lời đã nhớ, không phải ô Tiếng gốc → có chỗ đổi lại
            if (_goc == kTuNhan && !_dangChay)
              Align(alignment: Alignment.centerLeft, child: TextButton(key: const Key('doiTiengNghe'), style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: _hoiTiengNghe, child: const Text(Chu.doiTiengNghe))),
            if (m.dangTai) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: m.phanTram / 100),
            ],
            if (m.loi.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(m.loi, style: TextStyle(color: Mau.chuLoi(context))),
            ],
          ],
        ),
      ),
    );
  }

  Widget _thanhDuoi() => ListenableBuilder(listenable: ThanhPhatNho.thayDoi, builder: (_, __) => _thanhDuoiTrong(ThanhPhatNho.chiemDuoi));

  Widget _thanhDuoiTrong(double chiem) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(KichThuoc.le, 8, KichThuoc.le, KichThuoc.le + chiem),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(60.0, MediaQuery.sizeOf(context).height * 0.5 - chiem)),
          child: SingleChildScrollView(
          reverse: true,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_nhacUngHo != null && !_dangChay) ...[
              NhacUngHo(phien: _nhacUngHo!, dong: () => setState(() => _nhacUngHo = null)),
              const SizedBox(height: 8),
            ],
            if (_thongBao.isNotEmpty) ...[
              Text(_thongBao, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: _thongBaoLoi ? Mau.chuLoi(context) : Mau.chuOk(context))),
              const SizedBox(height: 8),
            ],
            if (_dangChay)
              FilledButton.icon(
                key: const Key('nutDung'),
                style: FilledButton.styleFrom(backgroundColor: Mau.nenNutDung, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
                onPressed: _bamDung,
                icon: const Icon(Icons.stop),
                label: const Text(Chu.dung),
              )
            else
              FilledButton.icon(
                key: const Key('nutBatDau'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _dangBam ? null : _bamBatDau,
                icon: const Icon(Icons.play_arrow),
                label: const Text(Chu.batDau),
              ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MayTinh.dung(context)) return _veMay();
    return Scaffold(
      appBar: AppBar(
        title: const Row(mainAxisSize: MainAxisSize.min, children: [LogoVet(co: 30), SizedBox(width: 10), Flexible(child: Text(Chu.tenApp, overflow: TextOverflow.ellipsis))]),
        actions: [
          _nutVideo(),
          if (kHopDen)
            IconButton(tooltip: Chu.hopDen, icon: const Icon(Icons.bug_report_outlined), onPressed: () => moHopDen(context)),
        ],
      ),
      bottomNavigationBar: _thanhDuoi(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(KichThuoc.le),
          children: _cacMuc(),
        ),
      ),
    );
  }

  /// Mọi lựa chọn của trang Dịch (điện thoại: một cột; máy tính: cột trái).
  List<Widget> _cacMuc() => [
            _chon<String>(Chu.nguon, _nguon, kNguon, (v) => setState(() => _nguon = v)),
            const SizedBox(height: KichThuoc.khe),
            _chon<String>(Chu.goc, _goc, {kTuNhan: Chu.tuNhanBiet, for (final n in kNgonNguGoc) n.ma: n.ten}, (v) => setState(() => _goc = v)),
            const SizedBox(height: KichThuoc.khe),
            _chon<String>(Chu.dich, _dich, kDichKemNuoc, (v) => setState(() => _dich = TiengDich.ma = v)),
            const SizedBox(height: KichThuoc.khe),
            _chon<String>(Chu.cachDich, _cachDich, kCachDich, (v) => setState(() => _cachDich = v)),
            const SizedBox(height: KichThuoc.khe),
            const TheUngHo(),
            const SizedBox(height: KichThuoc.khe),
            if (_cachDich == 'ai') ...[_theAi(), const SizedBox(height: KichThuoc.khe)],
            _thePhienDich(),
            const SizedBox(height: KichThuoc.khe),
            if (_gocNghe != kTuNhan && _gocNghe.isNotEmpty) ...[_theMoHinh(), const SizedBox(height: KichThuoc.khe)], // tự nhận biết: không dùng gói nghe riêng từng tiếng
            _theDocTo(),
            const SizedBox(height: KichThuoc.khe),
            BoTron(dangChay: _dangChay),
            const SizedBox(height: KichThuoc.khe),
            Text('${Chu.coChu}: ${_coChu.round()}'),
            Slider(
              value: _coChu,
              min: KichThuoc.coChuNho,
              max: KichThuoc.coChuLon,
              divisions: 22,
              onChanged: (v) => setState(() => _coChu = v),
              onChangeEnd: (v) {
                HopDen.thaoTac('Cỡ chữ $v');
                _luu();
                DongCo.datCoChu(v);
              },
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(KichThuoc.bo)),
              child: Column(children: [
                Text('Hello, how are you today?',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: _coChu * 0.8)),
                Text('Xin chào, hôm nay bạn thế nào?',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Mau.dich, fontSize: _coChu, fontWeight: FontWeight.w600)),
              ]),
            ),
            // 1.9.15: bỏ đoạn hướng dẫn 3 bước (chữ nhỏ giải thích)
          ];

  // ---------- MÁY TÍNH: lựa chọn bên trái, các câu vừa dịch bên phải ----------
  Widget _veMay() => Scaffold(
        key: const Key('trangDichMay'),
        backgroundColor: const Color(0xFF141416),
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 430,
            child: Column(children: [
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(28, 22, 20, 12), children: _cacMuc())),
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 4, 0), child: _thanhDuoi()),
            ]),
          ),
          Expanded(
            child: Container(
              key: const Key('khungCauDich'),
              margin: const EdgeInsets.fromLTRB(8, 22, 28, 22),
              decoration: BoxDecoration(color: const Color(0xFF1F2024), borderRadius: BorderRadius.circular(16)),
              child: ListenableBuilder(
                listenable: Listenable.merge([MayTinh.cauDich, MayTinh.ttDich]),
                builder: (_, __) {
                  final ds = MayTinh.cauDich.value, tt = MayTinh.ttDich.value;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (tt.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(26, 18, 26, 0), child: Text(tt, style: const TextStyle(fontSize: 15, color: Color(0xFFF0B27A)))),
                    Expanded(
                      child: ds.isEmpty
                          ? const Center(child: Text(Chu.pcChuaCoCau, style: TextStyle(fontSize: 17, color: Color(0xFFB8B8BE))))
                          : SelectionArea(
                              child: ListView.builder(
                                reverse: true,
                                padding: const EdgeInsets.fromLTRB(26, 18, 26, 22),
                                itemCount: ds.length,
                                itemBuilder: (_, i) {
                                  final c = ds[ds.length - 1 - i];
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 18),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(c.dich, style: TextStyle(fontSize: 20, height: 1.4, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400, color: const Color(0xFFF2F2F2))),
                                      if (c.goc.isNotEmpty) Text(c.goc, style: const TextStyle(fontSize: 15, height: 1.4, color: Color(0xFFB8B8BE))),
                                    ]),
                                  );
                                },
                              ),
                            ),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ]),
      );
}
