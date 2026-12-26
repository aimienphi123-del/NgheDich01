import 'dart:async';
import 'dart:io' show Platform;
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/xem_truoc.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'loi_may.dart';
import 'trinh_phat_may.dart';

class XemTruocMay implements MayXemTruoc {
  XemTruocMay(this.loi);
  final LoiMay loi;
  static const _rong = (chu: null, tex: null, hien: false, tiLe: 16 / 9);
  final _tt = ValueNotifier<TtXemTruoc>(_rong);
  @override
  ValueListenable<TtXemTruoc> get tt => _tt;

  final _tien = ValueNotifier<double>(0);
  @override
  ValueListenable<double> get tien => _tien;

  Player? _p;
  VideoController? _h;
  Object? _chu;
  String _id = '';
  int _luot = 0;
  bool _dangLay = false;
  Timer? _bo;

  @override
  void batDau(Object chu, String id) {
    _bo?.cancel();
    _chu = chu;
    _id = id;
    _luot++;
    if (!_dangLay) unawaited(_lay());
  }

  @override
  void thoi(Object chu) {
    if (_chu != chu) return;
    _chu = null;
    _luot++;
    _tt.value = _rong;
    unawaited(_p?.stop());
    unawaited(loi.goi('xemTruocThoi'));
    _bo?.cancel();
    _bo = Timer(const Duration(seconds: 60), _donDi);
  }

  Future<void> _donDi() async {
    final p = _p;
    _p = null;
    _h = null;
    await p?.dispose();
  }

  Future<void> _lay() async {
    _dangLay = true;
    try {
      while (_chu != null) {
        final l = _luot, chu = _chu;
        await _chay(l, chu!, _id);
        if (l == _luot || _chu == null) return;
      }
    } catch (e) {
      HopDen.ghi('TT', 'Xem trước: $e');
    } finally {
      _dangLay = false;
    }
  }

  Future<Object?> _cho(Future<Object?> f, int l) async {
    var xong = false;
    Object? kq;
    final g = f.then((v) {
      xong = true;
      kq = v;
    });
    DateTime? doiLuc;
    while (!xong) {
      await Future.any([g, Future<void>.delayed(const Duration(milliseconds: 100))]);
      if (!xong && l != _luot && DateTime.now().difference(doiLuc ??= DateTime.now()).inMilliseconds >= 1200) return null;
    }
    return kq;
  }

  Future<void> _chay(int l, Object chu, String id) async {
    final t0 = DateTime.now();
    final thu = Platform.environment['NGHEDICH_XT']; // chạy thử trên máy dựng (YouTube chặn mạng ở đó): dùng tệp có sẵn
    final r = thu != null ? {'ok': true, 'mo': thu} : await _cho(loi.goi('xemTruoc', {'id': id}), l);
    if (l != _luot || r is! Map || r['ok'] != true) return;
    if (_p == null) {
      final p = _p = Player(configuration: const PlayerConfiguration(bufferSize: 8 * 1024 * 1024));
      _h = VideoController(p, configuration: VideoControllerConfiguration(enableHardwareAcceleration: TrinhPhatMay.phanCung));
      _h!.id.addListener(() { // Windows đổi số khung khi video có cỡ (như PC10)
        final t = _tt.value;
        if (t.chu != null && _h?.id.value != null && t.tex != _h!.id.value) _tt.value = (chu: t.chu, tex: _h!.id.value, hien: t.hien, tiLe: t.tiLe);
      });
      p.stream.position.listen((v) {
        final t = p.state.duration.inMilliseconds;
        _tien.value = t > 0 ? v.inMilliseconds / t : 0;
      });
      final m = p.platform! as NativePlayer;
      await m.setProperty('aid', 'no');
      await m.setProperty('cache-secs', '12');
      await p.setVolume(0);
      await p.setPlaylistMode(PlaylistMode.single);
    }
    final p = _p!, h = _h!;
    for (var i = 0; i < 100 && h.id.value == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (l != _luot) return;
    _tien.value = 0;
    _tt.value = (chu: chu, tex: h.id.value, hien: false, tiLe: 16 / 9);
    await p.open(Media('${r['mo']}'));
    // XT3: có khung hình đầu tiên mới thay ảnh bìa
    for (var i = 0; i < 400 && l == _luot && !((h.rect.value?.width ?? 0) > 1 && p.state.position > Duration.zero); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    if (l != _luot) return;
    final co = h.rect.value;
    if (co == null || co.width <= 1 || p.state.position == Duration.zero) return;
    _tt.value = (chu: chu, tex: h.id.value, hien: true, tiLe: co.width / co.height);
    HopDen.ghi('TT', 'Xem trước $id sau ${DateTime.now().difference(t0).inMilliseconds}ms');
  }
}
