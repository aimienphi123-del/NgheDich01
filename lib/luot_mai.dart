import 'dart:async';
import 'dart:collection';
import 'hop_den.dart';
import 'youtube.dart';

class LuotMai {
  LuotMai({required this.loc, Future<List<VideoYt>?> Function(String id)? lienQuan}) : _lienQuan = lienQuan ?? _hoi;
  final List<VideoYt> Function(List<VideoYt>) loc;
  final Future<List<VideoYt>?> Function(String id) _lienQuan;
  final _daXem = Queue<String>(), _hang = Queue<String>();
  final _daCo = <String>{}, _daHoi = <String>{};
  bool dangLay = false;
  int luot = 0;

  // LM5: lệnh riêng chỉ lấy danh sách đề xuất; dùng ytThongTin thì mỗi lần xin cả link phát, lướt nhiều là bị chặn
  static Future<List<VideoYt>?> _hoi(String id) async {
    final r = await NguonThem.lienQuan(id);
    return ((r?['muc']) as List?)?.map((m) => VideoYt.tuMap(m as Map)).toList();
  }

  /// Khai báo video đang hiện và video đã xem (gọi nhiều lần được).
  void biet({Iterable<String> hien = const [], Iterable<String> daXem = const [], Iterable<String> xemXong = const []}) {
    for (final id in hien) {
      if (_daCo.add(id)) _hang.add(id);
    }
    _daCo.addAll(xemXong); // sau cùng: video đang hiện mà từng hiện lần trước vẫn làm nguồn để lần theo
    for (final id in daXem) {
      if (!_daHoi.contains(id) && !_daXem.contains(id)) _daXem.add(id);
    }
  }

  Future<List<VideoYt>?> _hoiAn(String id) async {
    // LM6: hết 20 giây hoặc rời trang (huy) là thôi, không để hẹn giờ treo lại
    final xong = Completer<List<VideoYt>?>();
    void tra(List<VideoYt>? v) => xong.isCompleted ? null : xong.complete(v);
    final han = Timer(const Duration(seconds: 20), () => tra(null));
    _dangHoi[han] = () => tra(null);
    Future.sync(() => _lienQuan(id)).then<void>(tra, onError: (Object _) => tra(null));
    try {
      return await xong.future;
    } finally {
      han.cancel();
      _dangHoi.remove(han);
    }
  }

  static Duration choThem = const Duration(seconds: 4);
  Future<List<List<VideoYt>?>> _hoiNhom(List<String> ids) async {
    final kq = List<List<VideoYt>?>.filled(ids.length, null);
    final xong = Completer<void>();
    var con = ids.length;
    Timer? som;
    void het() => xong.isCompleted ? null : xong.complete();
    for (final (i, id) in ids.indexed) {
      _hoiAn(id).then((v) {
        if (xong.isCompleted) return;
        kq[i] = v;
        if (--con == 0) {
          het();
        } else if (v != null && v.isNotEmpty) {
          som ??= Timer(choThem, het);
        }
      });
    }
    await xong.future;
    som?.cancel();
    return kq;
  }

  final _dangHoi = <Timer, void Function()>{};
  bool _bo = false;
  void huy() {
    _bo = true;
    for (final e in Map.of(_dangHoi).entries) {
      e.key.cancel();
      e.value();
    }
  }

  String? _keTiep(Queue<String> q) {
    while (q.isNotEmpty) {
      final id = q.removeFirst();
      if (_daHoi.add(id)) return id;
    }
    return null;
  }

  /// null = đang có lượt khác chạy; rỗng = lần này không lấy được gì.
  Future<List<VideoYt>?> them({int can = 15}) async {
    if (dangLay) return null;
    dangLay = true;
    luot++;
    final ra = <VideoYt>[];
    var hong = 0;
    final dem = Stopwatch()..start();
    try {
      for (var vong = 0; vong < 4 && ra.length < can && !_bo; vong++) {
        final hoi = <String>[];
        final x = _keTiep(_daXem);
        if (x != null) hoi.add(x);
        while (hoi.length < 3) {
          final h = _keTiep(_hang) ?? _keTiep(_daXem);
          if (h == null) break;
          hoi.add(h);
        }
        if (hoi.isEmpty) break;
        final kq = await _hoiNhom(hoi);
        for (var i = 0; i < hoi.length; i++) {
          if (kq[i] != null) continue;
          hong++;
          _daHoi.remove(hoi[i]);
          _hang.add(hoi[i]);
        }
        final co = [for (final k in kq) if (k != null) loc(k)];
        final dai = co.fold(0, (a, b) => a > b.length ? a : b.length);
        for (var i = 0; i < dai; i++) {
          for (final d in co) {
            if (i < d.length && _daCo.add(d[i].id)) {
              ra.add(d[i]);
              _hang.add(d[i].id);
            }
          }
        }
        if (ra.isNotEmpty && dem.elapsed > choThem) break; // LM7: mạng chậm → có video nào đưa ra ngay, không bắt đợi đủ 15
        if (kq.every((k) => k == null)) break; // mất mạng → thôi, không hỏi dồn
      }
    } finally {
      dangLay = false;
    }
    if (_bo) return ra;
    HopDen.ghi('TT', 'Lướt mãi: lượt $luot thêm ${ra.length} video${hong > 0 ? ', $hong lần hỏi hỏng' : ''}');
    return ra;
  }
}
