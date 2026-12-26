import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import 'package:dich_song_ngu/dem_tiep.dart';
import 'package:dich_song_ngu/loi_phat.dart';
import 'package:dich_song_ngu/may_tinh.dart' show lopToi;
import 'package:dich_song_ngu/youtube.dart' show VideoYt;
import 'trinh_phat_may.dart';

/// Phía app chính.
class KhungNoiChu {
  KhungNoiChu(this.loai, {required this.khiLenh, required this.khiDong});
  final String loai; // 'video' | 'dich'
  final void Function(String viec, Object? gt) khiLenh;
  final void Function(int ma) khiDong; // mã 0 = người dùng tự đóng cửa sổ
  ServerSocket? _sv;
  Socket? _ong;
  Process? _p;
  bool get mo => _p != null;

  Future<bool> moKhung() async {
    if (_p != null) return true;
    final r = math.Random.secure(), ma = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
    final sv = _sv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    sv.listen((s) {
      const Utf8Decoder(allowMalformed: true).bind(s).transform(const LineSplitter()).listen((d) {
        if (_ong == null) {
          if (d.trim() == ma) {
            _ong = s;
          } else {
            s.destroy();
          }
          return;
        }
        if (s != _ong) return;
        try {
          final j = jsonDecode(d) as Map;
          khiLenh('${j['v']}', j['g']);
        } catch (_) {}
      }, onDone: () {}, onError: (Object _) {});
    });
    try {
      final p = _p = await Process.start(Platform.resolvedExecutable, ['--khung-noi', loai, '${sv.port}', ma]);
      unawaited(p.stdout.drain<void>());
      unawaited(p.stderr.drain<void>());
      unawaited(p.exitCode.then((ma) {
        if (_p != p) return;
        _don();
        khiDong(ma);
      }));
      return true;
    } catch (_) {
      _don();
      return false;
    }
  }

  void gui(Map<String, Object?> m) {
    try {
      _ong?.writeln(jsonEncode(m));
    } catch (_) {}
  }

  void _don() {
    _p = null;
    _ong?.destroy();
    _ong = null;
    _sv?.close();
    _sv = null;
  }

  void dong() {
    final p = _p;
    _don();
    p?.kill();
  }
}

/// Khung nổi lúc nào cũng nhìn thấy. KN8: mở mà không giành con trỏ (show inactive) thì Windows báo app "đang ẩn" → Flutter ngừng vẽ, khung đen thui.
class RangBuocNoi extends WidgetsFlutterBinding {
  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) => super.handleAppLifecycleStateChanged(state == AppLifecycleState.detached ? state : AppLifecycleState.resumed);
}

/// Phía cửa sổ nổi: hàm main riêng.
Future<void> chayKhungNoi(String loai, int cong, String ma) async {
  RangBuocNoi();
  if (loai == 'video') MediaKit.ensureInitialized();
  await windowManager.ensureInitialized();
  final Socket ong;
  try {
    ong = await Socket.connect(InternetAddress.loopbackIPv4, cong, timeout: const Duration(seconds: 5));
  } catch (_) {
    exit(0);
  }
  ong.writeln(ma);
  final p = await SharedPreferences.getInstance();
  final luu = p.getStringList('khungNoi_$loai')?.map(double.tryParse).whereType<double>().toList();
  final macDinh = loai == 'video' ? KhungVien.boc(const Size(420, 236.25)) : const Size(720, 130);
  await windowManager.waitUntilReadyToShow(WindowOptions(
    size: luu?.length == 4 ? Size(luu![2], luu[3]) : macDinh,
    minimumSize: loai == 'video' ? const Size(200, 150) : const Size(320, 90),
    title: 'Nghe Dịch 01', titleBarStyle: TitleBarStyle.hidden, windowButtonVisibility: false, skipTaskbar: true, alwaysOnTop: true, backgroundColor: Colors.black,
  ), () async {
    await windowManager.setAsFrameless();
    if (luu?.length == 4 && await _trongMan(luu!)) {
      await windowManager.setPosition(Offset(luu[0], luu[1]));
    } else {
      await windowManager.setAlignment(loai == 'video' ? Alignment.bottomRight : Alignment.bottomCenter);
    }
    await windowManager.setAlwaysOnTop(true);
    await windowManager.show(inactive: true);
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    WidgetsBinding.instance.scheduleForcedFrame();
  });
  Timer.periodic(const Duration(seconds: 2), (_) => windowManager.setAlwaysOnTop(true));
  final tin = StreamController<Map>(); // giữ lại tin tới trước khi khung dựng xong
  utf8.decoder.bind(ong).transform(const LineSplitter()).listen((d) {
    try {
      tin.add(jsonDecode(d) as Map);
    } catch (_) {}
  }, onDone: () => exit(0), onError: (Object _) => exit(0));
  void gui(String v, [Object? g]) => ong.writeln(jsonEncode({'v': v, 'g': g}));
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData.dark(useMaterial3: true), home: Material(color: Colors.black, child: loai == 'video' ? KhungVideo(tin: tin.stream, gui: gui) : KhungDich(tin: tin.stream, gui: gui))));
  gui('san');
}

/// Chỗ đã nhớ còn nằm trong màn hình nào không.
Future<bool> _trongMan(List<double> l) async {
  try {
    final v = WidgetsBinding.instance.platformDispatcher.displays;
    if (v.length > 1) return true; // nhiều màn: tin chỗ cũ, Windows tự kéo về nếu ngoài
    final d = v.first, co = d.size / d.devicePixelRatio;
    return l[0] > -40 && l[1] > -10 && l[0] < co.width - 80 && l[1] < co.height - 60;
  } catch (_) {
    return true;
  }
}

/// Nhớ chỗ + cỡ, kéo cửa sổ, kéo góc.
class VoKhung extends StatefulWidget {
  const VoKhung({super.key, required this.loai, required this.con, this.tiLe});
  final String loai;
  final Widget con;
  final double? tiLe;
  @override
  State<VoKhung> createState() => _VoKhungState();
}

class _VoKhungState extends State<VoKhung> with WindowListener {
  Timer? _luu;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  void _nho() {
    _luu?.cancel();
    _luu = Timer(const Duration(milliseconds: 400), () async {
      final b = await windowManager.getBounds();
      await (await SharedPreferences.getInstance()).setStringList('khungNoi_${widget.loai}', ['${b.left}', '${b.top}', '${b.width}', '${b.height}']);
    });
  }

  @override
  void onWindowMove() => _nho();
  @override
  void onWindowResize() => _nho();

  @override
  Widget build(BuildContext context) => DragToResizeArea(
        resizeEdgeSize: 7,
        child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: () {} /* KN1: có onTap thì chỉ khi thật sự kéo mới dời khung; thiếu nó, bấm một cái là khung dính vào chuột */, onPanStart: (_) => windowManager.startDragging(), child: widget.con),
      );
}

class KhungVien extends StatefulWidget {
  const KhungVien({super.key, required this.tiLe, required this.con, required this.nutTrai, required this.nutPhai});
  final double tiLe;
  final Widget con, nutTrai, nutPhai;
  static const vien = 9.0, tren = 30.0; // bề dày quanh hình
  static const _mauKhung = Color(0xFF3A3B44), _mauVien = Color(0xFFB9BAC6);

  static Size boc(Size hinh) => Size(hinh.width + vien * 2, hinh.height + tren + vien);

  /// Cỡ cửa sổ vừa khít hình tỉ lệ [tiLe]. [canh]: cạnh/góc vừa kéo (phía đối diện đứng yên); null = video đổi tỉ lệ → giữ diện tích, neo góc gần mép màn nhất.
  static Rect khop(Rect r, double tiLe, {ResizeEdge? canh, Size man = const Size(1920, 1080)}) {
    var w = math.max(40.0, r.width - vien * 2), h = math.max(40.0, r.height - tren - vien);
    final ten = canh?.name ?? '';
    if (canh == null) {
      w = math.sqrt(w * h * tiLe);
    } else if (canh == ResizeEdge.top || canh == ResizeEdge.bottom) {
      w = h * tiLe;
    }
    final toiDa = math.min(man.width * .95 - vien * 2, (man.height * .92 - tren - vien) * tiLe);
    final toiThieu = math.max(200 - vien * 2, (150 - tren - vien) * tiLe);
    w = w.clamp(toiThieu, math.max(toiThieu, toiDa));
    h = w / tiLe;
    final c = boc(Size(w, h));
    final neoPhai = canh == null ? r.center.dx > man.width / 2 : ten.toLowerCase().contains('left');
    final neoDuoi = canh == null ? r.center.dy > man.height / 2 : ten.startsWith('top');
    return Rect.fromLTWH(neoPhai ? r.right - c.width : r.left, neoDuoi ? r.bottom - c.height : r.top, c.width, c.height);
  }

  @override
  State<KhungVien> createState() => _KhungVienState();
}

class _KhungVienState extends State<KhungVien> with WindowListener {
  Timer? _luu, _choKhop;
  ResizeEdge? _canh;
  bool _tuDat = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _hen(null, 300);
  }

  @override
  void didUpdateWidget(KhungVien cu) {
    super.didUpdateWidget(cu);
    if ((cu.tiLe - widget.tiLe).abs() > .005) _hen(null, 50);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _luu?.cancel();
    _choKhop?.cancel();
    super.dispose();
  }

  void _hen(ResizeEdge? canh, int ms) {
    _choKhop?.cancel();
    _choKhop = Timer(Duration(milliseconds: ms), () => _khop(canh));
  }

  Future<void> _khop(ResizeEdge? canh) async {
    try {
      final b = await windowManager.getBounds();
      if (!mounted) return;
      final d = View.of(context).display;
      final m = KhungVien.khop(b, widget.tiLe, canh: canh, man: d.size / d.devicePixelRatio);
      if ((m.width - b.width).abs() < 1.5 && (m.height - b.height).abs() < 1.5) return;
      _tuDat = true;
      await windowManager.setBounds(m);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } catch (_) {
    } finally {
      _tuDat = false;
    }
    _nho();
  }

  void _nho() {
    _luu?.cancel();
    _luu = Timer(const Duration(milliseconds: 400), () async {
      try {
        final b = await windowManager.getBounds();
        await (await SharedPreferences.getInstance()).setStringList('khungNoi_video', ['${b.left}', '${b.top}', '${b.width}', '${b.height}']);
      } catch (_) {}
    });
  }

  @override
  void onWindowMove() => _nho();
  @override
  void onWindowResize() {
    if (_canh != null && !_tuDat && !Platform.isWindows) _hen(_canh, 350); // Windows báo riêng lúc thả tay
  }

  @override
  void onWindowResized() {
    if (_canh != null && !_tuDat) _hen(_canh, 10);
  }

  Widget _keo(ResizeEdge e, MouseCursor tro, {double? l, double? t, double? r, double? b, double? w, double? h}) => Positioned(
        left: l, top: t, right: r, bottom: b, width: w, height: h,
        child: MouseRegion(
          cursor: tro,
          child: GestureDetector(key: Key('noiKeo_${e.name}'), behavior: HitTestBehavior.opaque, onPanStart: (_) {
            _canh = e;
            windowManager.startResizing(e);
          }),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const v = KhungVien.vien, t = KhungVien.tren, g = 26.0;
    const cheo = SystemMouseCursors.resizeUpLeftDownRight, cheo2 = SystemMouseCursors.resizeUpRightDownLeft, ngang = SystemMouseCursors.resizeLeftRight, doc = SystemMouseCursors.resizeUpDown;
    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: MouseRegion(
          cursor: SystemMouseCursors.move,
          child: GestureDetector(key: const Key('noiNam'), behavior: HitTestBehavior.opaque, onTap: () {}, onPanStart: (_) => windowManager.startDragging(), child: const CustomPaint(painter: _VeVien())),
        ),
      ),
      Positioned(key: const Key('noiHinh'), left: v, right: v, top: t, bottom: v, child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: () {} /* KN1 */, onPanStart: (_) => windowManager.startDragging(), child: widget.con)),
      Positioned(left: g, top: 4, height: g, width: 34, child: widget.nutTrai),
      Positioned(right: g, top: 4, height: g, width: 34, child: widget.nutPhai),
      _keo(ResizeEdge.top, doc, l: g, r: g, t: 0, h: 4),
      _keo(ResizeEdge.bottom, doc, l: g, r: g, b: 0, h: v),
      _keo(ResizeEdge.left, ngang, l: 0, t: g, b: g, w: v),
      _keo(ResizeEdge.right, ngang, r: 0, t: g, b: g, w: v),
      _keo(ResizeEdge.topLeft, cheo, l: 0, t: 0, w: g, h: g),
      _keo(ResizeEdge.topRight, cheo2, r: 0, t: 0, w: g, h: g),
      _keo(ResizeEdge.bottomLeft, cheo2, l: 0, b: 0, w: g, h: g),
      _keo(ResizeEdge.bottomRight, cheo, r: 0, b: 0, w: g, h: g),
    ]);
  }
}

class _VeVien extends CustomPainter {
  const _VeVien();
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = KhungVien._mauKhung);
    c.drawRect((Offset.zero & s).deflate(.75), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = KhungVien._mauVien);
    final but = Paint()..style = PaintingStyle.stroke..strokeWidth = 3.5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = Colors.white;
    const x = 4.75, d = 21.0; // tay nắm góc, gọn trong bề dày viền
    for (final (a, b) in const [(false, false), (true, false), (false, true), (true, true)]) {
      Offset o(double u, double w) => Offset(a ? s.width - u : u, b ? s.height - w : w);
      c.drawPath(Path()..moveTo(o(x, d).dx, o(x, d).dy)..lineTo(o(x, x).dx, o(x, x).dy)..lineTo(o(d, x).dx, o(d, x).dy), but);
    }
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(s.width / 2, KhungVien.tren / 2 + 1), width: math.min(54, s.width * .18), height: 5), const Radius.circular(3)), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_VeVien cu) => false;
}

/// Giữ hình của khung nổi khớp giờ với app chính.
///  KN9 máy chậm: tua xong chưa kịp hiện hình đã lệch tiếp → cứ 0,8 giây lại tua, không khung hình nào kịp ra, khung nổi đen mãi.
///  Giờ: chờ có hình đầu tiên, mỗi lần tua cách nhau ít nhất 2,5 giây, và tua đón đầu đúng bằng thời gian máy cần để ra hình.
class DongBoNoi {
  static const nghi = 2500, choPhep = 600, donToiDa = 5000;
  int _luc = 0, _don = 150;
  bool _daTua = false;
  void mo(int luc) {
    _luc = luc;
    _daTua = false;
  }

  ({int? tua, double toc}) xet({required int ms, required int minh, required bool chay, required bool coHinh, required int luc}) {
    if (!coHinh) return (tua: null, toc: 1);
    final lech = ms - minh;
    if (lech.abs() <= choPhep) return (tua: null, toc: chay ? 1 + (lech / 4000).clamp(-0.08, 0.08) : 1);
    if (luc - _luc < nghi) return (tua: null, toc: 1);
    if (!chay) {
      _luc = luc;
      return (tua: ms, toc: 1);
    }
    // lần tua trước vẫn hụt cùng cỡ vài giây = máy ra hình chậm chừng đó → đón đầu thêm
    if (_daTua && luc - _luc < nghi * 3 && lech.abs() < donToiDa) _don = (_don + lech).clamp(0, donToiDa);
    _luc = luc;
    _daTua = true;
    return (tua: ms + _don, toc: 1);
  }
}

class KhungVideo extends StatefulWidget {
  const KhungVideo({super.key, required this.tin, required this.gui, this.giaLap = false});
  final Stream<Map> tin;
  final void Function(String v, [Object? g]) gui;
  final bool giaLap;
  @override
  State<KhungVideo> createState() => _KhungVideoState();
}

class _KhungVideoState extends State<KhungVideo> {
  Player? _p;
  VideoController? _h;
  String _link = '', _cau = '';
  bool _chay = false, _hien = false;
  int _ms = 0, _tong = 0;
  double _tiLe = 16 / 9;
  Timer? _an;
  StreamSubscription<Map>? _nghe;
  final _dongBo = DongBoNoi();
  DateTime? _lucMo;
  Timer? _soi;
  int _moLai = 0;
  // KN14 (1.9.27): âm lượng. Tiếng phát ở app chính, khung này chỉ gửi lệnh. Lăn chuột, phím mũi tên lên xuống, phím M, nút loa.
  double _am = 100;
  int _amDen = 0;
  bool _live = false; // trực tiếp: không tua, không bài trước / sau
  void _datAm(double v) {
    v = v.clamp(0, 200).toDouble();
    _amDen = DateTime.now().millisecondsSinceEpoch + 700; // vừa chỉnh thì chờ app chính theo kịp
    setState(() => _am = v);
    _cham();
    widget.gui('am', v);
  }

  KeyEventResult _phim(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      _datAm(_am + (k == LogicalKeyboardKey.arrowUp ? 5 : -5));
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.ignored;
    } else if (k == LogicalKeyboardKey.keyM) {
      _cham();
      widget.gui('loa');
    } else if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      _cham();
      widget.gui('chay', !_chay);
    } else if (!_live && (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
      _nhay(k == LogicalKeyboardKey.arrowRight ? 5000 : -5000);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  String _loi = ''; // KN13 (1.9.26): chờ mạng / không phát được → báo ngay trong khung (trước: hình đứng im)
  VideoYt? _tiep;
  int _conTiep = 0;
  String _boTiep = ''; // vừa bấm Phát ngay / Huỷ: tin cũ còn trên đường tới thì không hiện lại
  void _lenhTiep(String viec) {
    _boTiep = _tiep?.id ?? '';
    setState(() => _tiep = null);
    widget.gui(viec);
  }

  Timer? _giu;
  int _giuPhia = 0, _hetGiu = 0, _tuaDen = 0;

  void _nhay(int them) {
    if (_tong <= 0 && _ms <= 0) return;
    final m = math.max(0, _tong > 0 ? math.min(_tong, _ms + them) : _ms + them);
    _tuaDen = DateTime.now().millisecondsSinceEpoch + 900;
    setState(() => _ms = m);
    _cham();
    widget.gui('tua', m);
    _p?.seek(Duration(milliseconds: m));
    _dongBo.mo(DateTime.now().millisecondsSinceEpoch);
  }

  void _batGiu(int phia) {
    _giu?.cancel();
    _giu = Timer(const Duration(milliseconds: 450), () {
      setState(() => _giuPhia = phia);
      _nhay(phia * 2500);
      _giu = Timer.periodic(const Duration(milliseconds: 500), (_) => _nhay(phia * 2500)); // 2,5 giây mỗi nửa giây = gấp 5
    });
  }

  void _thaGiu() {
    _giu?.cancel();
    if (_giuPhia == 0) return;
    _hetGiu = DateTime.now().millisecondsSinceEpoch;
    if (mounted) setState(() => _giuPhia = 0);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.giaLap) {
      _p = Player(configuration: const PlayerConfiguration(bufferSize: 16 * 1024 * 1024));
      _h = VideoController(_p!, configuration: VideoControllerConfiguration(enableHardwareAcceleration: TrinhPhatMay.phanCung));
      (_p!.platform! as NativePlayer).setProperty('demuxer-lavf-o', 'live_start_index=0'); // trực tiếp: cùng gốc giờ với app chính
      _p!.setVolume(0);
      (_p!.platform! as NativePlayer).setProperty('aid', 'no');
    }
    _nghe = widget.tin.listen(_nhan);
    _soi = Timer(const Duration(seconds: 5), () {
      final s = _p?.state;
      widget.gui('ghi', 'khung hình ${_h?.id.value} cỡ ${_h?.rect.value?.width.round()}x${_h?.rect.value?.height.round()}, video ${s?.width}x${s?.height} ở ${s?.position.inSeconds}s ${s?.playing == true ? 'đang chạy' : 'đứng'}, vẽ ${WidgetsBinding.instance.framesEnabled ? 'bật' : 'TẮT'}, mở lại $_moLai lần');
    });
  }

  @override
  void dispose() {
    _nghe?.cancel();
    _an?.cancel();
    _giu?.cancel();
    _soi?.cancel();
    _p?.dispose();
    super.dispose();
  }

  Future<void> _nhan(Map m) async {
    final p = _p, l = '${m['link'] ?? ''}', ms = (m['ms'] as num?)?.toInt() ?? 0, chay = m['chay'] == true;
    final toc = (m['toc'] as num?)?.toDouble() ?? 1;
    final rong = (m['rong'] as num?)?.toDouble() ?? 0, cao = (m['cao'] as num?)?.toDouble() ?? 0;
    if (mounted) {
      setState(() {
        _cau = '${m['cau'] ?? ''}';
        _chay = chay;
        if (DateTime.now().millisecondsSinceEpoch > _tuaDen) _ms = ms; // KN11: vừa bấm tua thì chờ app chính theo kịp
        _tong = (m['tong'] as num?)?.toInt() ?? 0;
        if (rong > 0 && cao > 0) _tiLe = rong / cao;
        _loi = '${m['loi'] ?? ''}';
        _live = m['live'] == true;
        final am = (m['am'] as num?)?.toDouble();
        if (am != null && DateTime.now().millisecondsSinceEpoch > _amDen) _am = am;
        final t = m['tiep'];
        if (t is! Map) {
          _tiep = null;
          _boTiep = '';
        } else if ('${t['id']}' != _boTiep && _tiep?.id != '${t['id']}') {
          _tiep = VideoYt(id: '${t['id']}', ten: '${t['ten'] ?? ''}');
          _conTiep = (t['con'] as num?)?.toInt() ?? 0;
        }
      });
    }
    if (p == null) return;
    if (l != _link) {
      _link = l;
      if (l.isEmpty) {
        await p.stop();
      } else {
        // KN2: mở video khi khung hình chưa tạo xong thì mpv bỏ luôn phần hình → khung nổi đen (gặp trên Windows, lúc được lúc không)
        for (var i = 0; i < 160 && _h?.id.value == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        if (!mounted || l != _link) return;
        _lucMo = DateTime.now();
        _dongBo.mo(_lucMo!.millisecondsSinceEpoch);
        await p.open(Media(l, start: Duration(milliseconds: _ms)), play: _chay);
      }
      return;
    }
    // KN2: đã phát 10 giây mà vẫn chưa có hình → mở lại (tối đa 3 lần)
    if (chay && _moLai < 3 && _lucMo != null && DateTime.now().difference(_lucMo!).inSeconds >= 10 && p.state.duration > Duration.zero && rong > 0 && (_h?.rect.value?.width ?? 0) <= 1) {
      _moLai++;
      _link = '';
      return;
    }
    if (l.isEmpty) return;
    if (chay != p.state.playing) chay ? await p.play() : await p.pause();
    if (p.state.buffering || p.state.duration == Duration.zero) return;
    final v = _dongBo.xet(ms: ms, minh: p.state.position.inMilliseconds, chay: chay, coHinh: (_h?.rect.value?.width ?? 0) > 1, luc: DateTime.now().millisecondsSinceEpoch);
    if (v.tua != null) {
      await p.seek(Duration(milliseconds: v.tua!));
    } else if (chay) {
      await p.setRate(toc * v.toc);
    }
  }

  void _cham() {
    if (!_hien) setState(() => _hien = true);
    _an?.cancel();
    _an = Timer(const Duration(seconds: 2), () => mounted ? setState(() => _hien = false) : null);
  }

  @override
  Widget build(BuildContext context) {
    Widget nut(String khoa, IconData ic, String ten, VoidCallback bam, {double co = 26}) => IconButton(
        key: Key(khoa), tooltip: ten, visualDensity: VisualDensity.compact, color: Colors.white, icon: Icon(ic, size: co), onPressed: () {
          _cham();
          bam();
        });
    Widget nut5(String khoa, int phia) => Listener(
          onPointerDown: (_) => _batGiu(phia), onPointerUp: (_) => _thaGiu(), onPointerCancel: (_) => _thaGiu(),
          child: nut(khoa, _giuPhia == phia ? (phia < 0 ? Icons.fast_rewind_rounded : Icons.fast_forward_rounded) : (phia < 0 ? Icons.replay_5_rounded : Icons.forward_5_rounded), phia < 0 ? 'Lùi 5 giây' : 'Tới 5 giây', () {
            if (DateTime.now().millisecondsSinceEpoch - _hetGiu > 250) _nhay(phia * 5000);
          }),
        );
    Widget nutKhung(String khoa, IconData ic, String ten, VoidCallback bam, double co) => IconButton(
        key: Key(khoa), tooltip: ten, padding: EdgeInsets.zero, constraints: const BoxConstraints(), color: Colors.white, icon: Icon(ic, size: co), onPressed: bam);
    return KhungVien(
      tiLe: _tiLe,
      nutTrai: nutKhung('noiVe', Icons.open_in_full_rounded, 'Trở về app', () => widget.gui('ve'), 18),
      nutPhai: nutKhung('noiTat', Icons.close_rounded, 'Tắt', () => widget.gui('tat'), 22),
      con: Focus(
        autofocus: true,
        onKeyEvent: _phim,
        child: Listener(
        onPointerSignal: (e) => e is PointerScrollEvent && e.scrollDelta.dy != 0 ? _datAm(_am + (e.scrollDelta.dy < 0 ? 5 : -5)) : null,
        child: MouseRegion(
        onHover: (_) => _cham(),
        onExit: (_) => setState(() => _hien = false),
        child: LayoutBuilder(builder: (_, kt) {
          final chu = (kt.maxWidth / 24).clamp(13.0, 30.0);
          return Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Colors.black),
            if (_h != null) Center(child: AspectRatio(aspectRatio: _tiLe, child: Video(controller: _h!, controls: NoVideoControls))),
            if (_hien && _tiep == null && _loi.isEmpty) ...[lopToi(tren: true, cao: 56), lopToi(tren: false, cao: 104)], // dưới phụ đề, để rê chuột chữ không xỉn
            if (_cau.isNotEmpty && _tiep == null && _loi.isEmpty)
              Positioned(
                left: 10, right: 10, bottom: _hien ? 52 : 8,
                child: Center(child: DecoratedBox(
                  decoration: BoxDecoration(color: const Color(0xA6000000), borderRadius: BorderRadius.circular(6)),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), child: Text(_cau, key: const Key('noiCau'), maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: chu, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white))),
                )),
              ),
            if (_tiep != null)
              DemTiepNho(v: _tiep!, conMs: _conTiep, phat: () => _lenhTiep('tiepNgay'), huy: () => _lenhTiep('huyTiep'))
            else if (_loi.isNotEmpty)
              LopLoiNho(loi: _loi, thuLai: () => widget.gui('thuLai'))
            else if (_hien) ...[
              Positioned(
                left: 2, top: 0,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  nut('noiLoa', _am <= 0 ? Icons.volume_off_rounded : _am < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded, _am <= 0 ? 'Bật tiếng' : 'Tắt tiếng', () => widget.gui('loa'), co: 22),
                  if (kt.maxWidth >= 260)
                    SizedBox(
                      width: 90,
                      child: SliderTheme(
                        data: const SliderThemeData(trackHeight: 3, thumbShape: RoundSliderThumbShape(enabledThumbRadius: 5.5), overlayShape: RoundSliderOverlayShape(overlayRadius: 9), activeTrackColor: Colors.white, inactiveTrackColor: Colors.white38, thumbColor: Colors.white),
                        child: Slider(key: const Key('noiAm'), max: 100, value: _am.clamp(0, 100), onChanged: _datAm),
                      ),
                    ),
                ]),
              ),
              Positioned(
                left: 8, right: 8, bottom: 2,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!_live)
                  SizedBox(
                    height: 16,
                    child: SliderTheme(
                      data: const SliderThemeData(trackHeight: 3, thumbShape: RoundSliderThumbShape(enabledThumbRadius: 5), overlayShape: RoundSliderOverlayShape(overlayRadius: 8), activeTrackColor: Color(0xFF65B53F), thumbColor: Color(0xFF65B53F), inactiveTrackColor: Colors.white30),
                      child: Slider(key: const Key('noiTua'), value: _tong > 0 ? (_ms / _tong).clamp(0.0, 1.0) : 0, onChanged: _tong > 0 ? (x) => widget.gui('tua', (x * _tong).round()) : null),
                    ),
                  ),
                  FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!_live) ...[nut('noiTruoc', Icons.skip_previous_rounded, 'Video trước', () => widget.gui('truoc')), nut5('noiLui5', -1)],
                    nut('noiChay', _chay ? Icons.pause_rounded : Icons.play_arrow_rounded, _chay ? 'Tạm dừng' : 'Phát', () => widget.gui('chay', !_chay), co: 30),
                    if (!_live) ...[nut5('noiToi5', 1), nut('noiSau', Icons.skip_next_rounded, 'Video sau', () => widget.gui('sau'))],
                  ])),
                ]),
              ),
            ],
          ]);
        }),
      ),
      ),
      ),
    );
  }
}

/// Khung chữ khi dịch tiếng đang phát trong máy.
class KhungDich extends StatefulWidget {
  const KhungDich({super.key, required this.tin, required this.gui});
  final Stream<Map> tin;
  final void Function(String v, [Object? g]) gui;
  @override
  State<KhungDich> createState() => _KhungDichState();
}

class _KhungDichState extends State<KhungDich> {
  final _m = <String, Object?>{'goc': '', 'dich': '', 'tt': '', 'co': 22.0, 'coLoa': false, 'loa': false};
  StreamSubscription<Map>? _nghe;
  @override
  void initState() {
    super.initState();
    _nghe = widget.tin.listen((m) => setState(() => m.forEach((k, v) => _m['$k'] = v)));
  }

  @override
  void dispose() {
    _nghe?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final co = (_m['co'] as num).toDouble();
    return VoKhung(
      loai: 'dich',
      con: ColoredBox(
        color: const Color(0xFF101012),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 4, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Center(child: SingleChildScrollView(reverse: true, child: Column(mainAxisSize: MainAxisSize.min, children: [
              if ('${_m['tt']}'.isNotEmpty) Text('${_m['tt']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFFF0B27A))),
              if ('${_m['goc']}'.isNotEmpty) Text('${_m['goc']}', textAlign: TextAlign.center, style: TextStyle(fontSize: co * 0.75, height: 1.3, color: const Color(0xFFB8B8BE))),
              if ('${_m['dich']}'.isNotEmpty) Text('${_m['dich']}', key: const Key('khungDichChu'), textAlign: TextAlign.center, style: TextStyle(fontSize: co, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white)),
            ])))),
            Column(mainAxisSize: MainAxisSize.min, children: [
              IconButton(key: const Key('khungDichTat'), tooltip: 'Dừng dịch', icon: const Icon(Icons.close_rounded, size: 22), color: Colors.white, onPressed: () => widget.gui('dong', true)),
              if (_m['coLoa'] == true) IconButton(key: const Key('khungDichLoa'), tooltip: 'Đọc to', icon: Icon(_m['loa'] == true ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 22), color: Colors.white, onPressed: () {
                final b = _m['loa'] != true;
                setState(() => _m['loa'] = b);
                widget.gui('loa', b);
              }),
            ]),
          ]),
        ),
      ),
    );
  }
}
