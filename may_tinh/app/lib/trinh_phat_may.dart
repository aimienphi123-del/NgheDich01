import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Size;
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/may_tinh.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'loi_may.dart';

class TrinhPhatMay {
  TrinhPhatMay(this.loi);
  final LoiMay loi;
  late final Player player = Player(configuration: const PlayerConfiguration(title: 'Nghe Dịch 01', bufferSize: 192 * 1024 * 1024, logLevel: MPVLogLevel.error));
  late final VideoController hinh = VideoController(player, configuration: VideoControllerConfiguration(enableHardwareAcceleration: phanCung));
  static bool phanCung = true;
  NativePlayer get _mpv => player.platform! as NativePlayer;

  String id = '', _loi = '';
  Map _mo = const {};
  int _luot = 0, _luotGui = -1, _am = 100;
  double _heSo = 1, _toc = 1;
  bool choMang = false; // lõi báo: đang chờ mạng (TM)
  bool _muonPhat = true; // bấm dừng lúc còn đang mở (TM8)
  bool _nen = false, _duPhong = false, _daDuPhong = false, _daMo = false, _boIm = false, _dangIm = false;
  Timer? _nhip;
  int _msCuoi = 0;
  final doi = ValueNotifier<int>(0); // khung nổi nghe để vẽ lại
  bool _khoi = false;

  /// Đang phát gì (cho khung nổi): địa chỉ hình.
  String get linkHinh => '${_mo['mo'] ?? ''}';
  String get ten => '${_mo['ten'] ?? ''}';
  int get ms => player.state.position.inMilliseconds;
  bool get chay => player.state.playing;
  double get toc => _dangIm ? 4 : _toc;
  Size get co => Size((player.state.width ?? 0).toDouble(), (player.state.height ?? 0).toDouble());

  Future<void>? _dangKhoi;
  Future<void> chuanBi() => _khoiTao();
  Future<void> _khoiTao() => _dangKhoi ??= _khoiTao1();
  Future<void> _khoiTao1() async {
    final t0 = DateTime.now();
    _khoi = true;
    hinh.id.addListener(() => MayTinh.tex.value = hinh.id.value); // tạo khung hình; PC10
    MayTinh.tex.value = hinh.id.value;
    await _dat('volume-max', '200');
    await _dat('hwdec', 'auto-safe');
    await _dat('keep-open', 'yes');
    await _dat('demuxer-lavf-o', 'live_start_index=0'); // trực tiếp: phát từ đoạn đầu danh sách lõi đưa
    // MG3: tải trước 75 giây; nguồn là máy chủ trong app, tự chờ mạng tối đa 30 phút nên trình phát không được bỏ cuộc trước
    await _dat('network-timeout', '2000');
    await _dat('cache-secs', '75');
    await _dat('audio-client-name', 'Nghe Dịch 01');
    player.stream.error.listen(_khiLoi);
    player.stream.playing.listen((_) => _bao());
    player.stream.completed.listen((c) {
      if (c && _cut) unawaited(noiLai('luồng đứt giữa chừng'));
    });
    _nhip = Timer.periodic(const Duration(milliseconds: 200), (_) => _bao());
    HopDen.ghi('TT', 'Nạp trình phát sau ${DateTime.now().difference(t0).inMilliseconds}ms${phanCung ? '' : ' (không có card hình, vẽ bằng phần mềm)'}');
  }

  Future<void> _dat(String k, String v) async {
    try {
      await _mpv.setProperty(k, v);
    } catch (e) {
      HopDen.loi('mpv $k: $e');
    }
  }

  void _bao({bool tua = false}) {
    if (id.isEmpty || !_daMo) return;
    final s = player.state;
    if (!_dangNoi) _msCuoi = ms;
    unawaited(loi.goi('pcNhip', {'ms': ms, 'chay': s.playing && !s.buffering && !s.completed, 'toc': toc, 'tong': s.duration.inMilliseconds, 'tua': tua, 'dem': s.buffering}));
    if (_boIm) unawaited(_xetIm());
    doi.value++;
  }

  Future<void> _khiLoi(String e) async {
    if (id.isEmpty) return;
    HopDen.ghi('TT', 'mpv: ${e.length > 160 ? e.substring(0, 160) : e}');
    final nang = e.startsWith('Failed to open') || e.contains('Failed to recognize') || e.contains('no audio or video');
    if (nang) await hong('không mở được luồng');
  }

  // ---------- TP6 ----------
  Map<String, Object?> _lenhMo = const {};
  bool _dangNoi = false;
  int _noiMs = -99999;
  bool get _cut {
    final t = player.state.duration.inMilliseconds;
    return _daMo && !id.startsWith('tep') && _lenhMo.isNotEmpty && _mo['live'] != true && t > 0 && ms < t - 5000 && (_dangNoi || (ms - _noiMs).abs() > 2000);
  }

  /// Lấy lại luồng và phát tiếp đúng chỗ. Gọi khi lõi vừa sống lại, hoặc luồng đứt trước khi hết video.
  Future<void> noiLai(String lyDo) async {
    if (_dangNoi || !_daMo || id.startsWith('tep') || _lenhMo.isEmpty) return;
    final l = _luot, live = _mo['live'] == true;
    _dangNoi = true;
    _noiMs = ms;
    HopDen.ghi('TT', 'Nối lại $id ở ${ms ~/ 1000}s: $lyDo');
    try {
      for (var i = 1; l == _luot; i++) {
        final r = await loi.goi('pgMo', {..._lenhMo, 'ms': _msCuoi});
        if (l != _luot) return;
        if (r is Map && r['ok'] == true) {
          await _phat(r, live ? 0 : _msCuoi);
          HopDen.ghi('TT', 'Đã nối lại sau $i lần');
          return;
        }
        await Future<void>.delayed(Duration(seconds: (i * 2).clamp(2, 15)));
      }
    } finally {
      _dangNoi = false;
    }
  }

  Future<void> hong(String lyDo) async {
    if (_dangNoi) return;
    if (_daDuPhong || _duPhong || id.startsWith('tep_')) {
      _loi = lyDo;
      return;
    }
    final l = _luot;
    _duPhong = _daDuPhong = true;
    final r = await loi.goi('pcDuPhong', {'id': id, 'lyDo': lyDo});
    _duPhong = false;
    if (l != _luot) return;
    if (r is Map && r['ok'] == true) {
      await _phat(r, _msCuoi);
    } else {
      _loi = lyDo;
    }
  }

  Future<void> _phat(Map r, int ms) async {
    final l = _luot;
    _mo = r;
    await player.open(Media('${r['mo']}', start: ms > 0 ? Duration(milliseconds: ms) : null), play: false);
    if (l != _luot) return;
    final t = r['tieng'];
    if (t != null) await player.setAudioTrack(AudioTrack.uri('$t'));
    await player.setRate(_toc);
    await _datAm();
    if (_nen) await player.setVideoTrack(VideoTrack.no());
    if (l != _luot) return;
    if (_muonPhat) await player.play();
    _daMo = true;
    _bao(tua: true);
  }

  /// Trực tiếp: mở lại ở chỗ chậm [tre] mili giây (lõi đưa danh sách bắt đầu đúng chỗ đó).
  Future<void> _moLaiLive(int tre) async {
    if (_mo['live'] != true) return;
    final l = _luot;
    final r = await loi.goi('pcLiveMo', {'tre': tre});
    if (l != _luot || r is! Map || r['mo'] == null) return;
    await _phat({..._mo, ...r}, 0);
  }

  Future<void> _datAm() => _dat('volume', (_am * _heSo).toStringAsFixed(1));
  void heSoGoc(double f) {
    _heSo = f;
    _datAm();
  }

  Future<void> _boLoc() async {
    final b = [
      // mức tiếng nói: bớt trầm, nâng dải giọng 1–4 kHz, nén cho tiếng nhỏ to lên
      if (_canBang) 'lavfi=[highpass=f=120,equalizer=f=2500:t=q:w=1:g=5,acompressor=threshold=0.03:ratio=3.5:attack=5:release=120:makeup=2.8,alimiter=limit=0.9]',
      if (_boIm) '@im:lavfi=[silencedetect=n=-38dB:d=0.5]',
    ];
    await _dat('af', b.join(','));
  }

  bool _canBang = false;

  Future<void> _xetIm() async {
    try {
      final s = await _mpv.getProperty('af-metadata/im');
      final bd = RegExp(r'silence_start[^0-9.-]*(-?[0-9.]+)').firstMatch(s), kt = RegExp(r'silence_end[^0-9.-]*(-?[0-9.]+)').firstMatch(s);
      final im = bd != null && (kt == null || double.parse(kt[1]!) < double.parse(bd[1]!));
      if (im != _dangIm) {
        _dangIm = im;
        await player.setRate(im ? 4 : _toc);
      }
    } catch (_) {}
  }

  Future<Object?> lenh(String ten, Map<String, Object?> a) async {
    switch (ten) {
      case 'pgMo' || 'phatTep':
        await _khoiTao();
        final l = ++_luot;
        _luotGui = (a['luot'] as int?) ?? -1;
        // TM6: đổi độ nét của đúng video đang phát → cứ phát tiếp tới khi có luồng mới; lấy không được thì giữ luồng cũ
        final giu = ten == 'pgMo' && _daMo && id == '${a['id']}' && _loi.isEmpty && _mo['live'] != true && !player.state.completed;
        id = ten == 'phatTep' ? 'tep:${a['uri'].hashCode}' : '${a['id']}';
        _loi = '';
        _daDuPhong = _duPhong = false;
        if (!giu) {
          _daMo = false;
          _muonPhat = true;
          _msCuoi = (a['ms'] as num?)?.toInt() ?? 0;
          await player.stop();
        }
        _lenhMo = ten == 'pgMo' ? {...a} : const {};
        _dangNoi = false;
        _noiMs = -99999;
        Map? r;
        if (ten == 'phatTep') {
          r = {'ok': true, 'mo': a['uri'], 'ten': a['ten']};
        } else {
          final hoi = Timer(const Duration(seconds: 4), () => _duPhong = l == _luot && !_daMo && _luot == l && _chan);
          for (var i = 0; i < 3 && r == null && l == _luot; i++) { // lõi chết đúng lúc đang mở → hỏi lại lõi mới
            r = await loi.goi('pgMo', {...a, if (giu) 'giu': true}) as Map?;
          }
          hoi.cancel();
          _duPhong = false;
        }
        if (l != _luot) return {'ok': false, 'bo': true, 'loi': 'đã mở video khác'};
        if (giu && (r == null || r['ok'] != true)) return {..._mo, 'ok': true, 'tex': hinh.id.value ?? 0};
        if (r == null || r['ok'] != true) {
          _loi = '';
          return r ?? {'ok': false, 'loi': 'không trả lời'};
        }
        for (var i = 0; i < 100 && hinh.id.value == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        if (giu) _muonPhat = player.state.playing;
        await _phat(r, giu ? ms : _msCuoi);
        return {...r, 'tex': hinh.id.value ?? 0};
      case 'pgTrangThai':
        final s = player.state;
        return {
          'id': id, 'ms': _daMo ? ms : _msCuoi, 'tong': s.duration.inMilliseconds, 'chay': _daMo ? s.playing && !s.completed : _muonPhat && id.isNotEmpty, 'dem': s.buffering || _dangNoi, 'choMang': choMang && (!_daMo || s.buffering), 'het': s.completed && _daMo && !_dangNoi && !_cut,
          'rong': s.width ?? 0, 'cao': s.height ?? 0, 'loi': _loi, 'nen': _nen, 'tuNen': false, 'doNet': _mo['doNet'] ?? const <int>[], 'caoPhat': _mo['cao'] ?? 0,
          'duPhong': _duPhong, 'thuNho': false, 'live': _mo['live'] == true, 'giaiMa': '', 'maHinh': '',
        };
      case 'pgTua':
        final m = math.max(0, (a['ms'] as num?)?.toInt() ?? 0);
        _msCuoi = m;
        _noiMs = -99999;
        await player.seek(Duration(milliseconds: m));
        _bao(tua: true);
      case 'pgChay':
        _muonPhat = a['co'] != false;
        a['co'] == false ? await player.pause() : await player.play();
        _bao();
      case 'pgAmLuong':
        _am = ((a['phanTram'] as num?) ?? 100).toInt().clamp(0, 200);
        await _datAm();
      case 'pgTocDo':
        _toc = ((a['tocDo'] as num?) ?? 1).toDouble().clamp(0.25, 3.0);
        await player.setRate(_toc);
        _bao();
      case 'pgNen':
        _nen = a['co'] == true;
        await player.setVideoTrack(_nen ? VideoTrack.no() : VideoTrack.auto());
      case 'pgDong':
        final l = a['luot'] as int?;
        if (l != null && _luotGui >= 0 && l != _luotGui) return null; // lệnh đóng tới muộn của video cũ
        _luot++;
        id = '';
        _daMo = _dangNoi = false;
        _mo = _lenhMo = const {};
        await player.stop();
        await loi.goi('pgDong');
        doi.value++;
      case 'pgBoIm':
        _boIm = a['co'] == true;
        if (!_boIm && _dangIm) {
          _dangIm = false;
          await player.setRate(_toc);
        }
        await _boLoc();
      case 'pgCanBang':
        _canBang = a['co'] == true;
        await _boLoc();
      case 'pgLechTieng':
        await _dat('audio-delay', (((a['ms'] as num?) ?? 0) / 1000).toStringAsFixed(3));
      case 'pgGiaiMa':
        await _dat('hwdec', switch (a['che']) { 'mem' => 'no', 'cung' => 'auto', _ => 'auto-safe' });
      case 'pgChup':
        if (_nen || !_daMo) return {'loi': 'chuaCoHinh'};
        final anh = await player.screenshot(format: 'image/png');
        if (anh == null) return {'loi': 'chuaCoHinh'};
        return loi.goi('pgLuuAnh', {'anh': anh, 'id': id, 'ms': ms});
      case 'liveTrucTiep':
        await _moLaiLive(8000);
      case 'liveKhop':
        await _moLaiLive(30000);
      default:
        return null;
    }
    return null;
  }

  bool get _chan => false;
  static const lenhCuaMinh = {
    'pgMo', 'phatTep', 'pgTrangThai', 'pgTua', 'pgChay', 'pgAmLuong', 'pgTocDo', 'pgNen', 'pgDong', 'pgBoIm', 'pgCanBang', 'pgLechTieng', 'pgGiaiMa', 'pgChup', 'liveTrucTiep', 'liveKhop',
  };
  Future<void> tat() async {
    _nhip?.cancel();
    if (_khoi) await player.dispose();
  }
}
