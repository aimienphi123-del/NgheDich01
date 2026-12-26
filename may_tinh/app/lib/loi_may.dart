import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/man_cho.dart' show kPhienBan;

class LoiMay {
  Process? _p;
  int _so = 0;
  bool _dangTat = false;
  final _cho = <int, Completer<Object?>>{};
  final _lanMo = <DateTime>[];
  Completer<void> _san = Completer<void>();
  void Function(String ten, Object? a) khiBao = (_, __) {};
  Future<void> Function()? khiSongLai;
  final _nho = <String, Map<String, Object?>>{};
  int _soLanMo = 0;
  Timer? _hen, _nhip;
  static Duration nhip = const Duration(seconds: 10);
  static String? thuMucThu;

  static String get _thuMuc => File(Platform.resolvedExecutable).parent.path;

  /// Thư mục lõi: biến môi trường (chạy thử) → loi/ cạnh app.
  static String get thuMucLoi => thuMucThu ?? Platform.environment['NGHEDICH_LOI'] ?? '$_thuMuc${Platform.pathSeparator}loi';

  Future<void> mo() async {
    final s = Platform.pathSeparator, d = thuMucLoi;
    final java = Platform.isWindows ? '$d${s}jre${s}bin${s}javaw.exe' : '$d/jre/bin/java';
    final co = File(java).existsSync();
    _lanMo.add(DateTime.now());
    if (_lanMo.length > 20) _lanMo.removeAt(0);
    final gan = _ganDay;
    try {
      final p = await Process.start(co ? java : 'java', [
        gan >= 3 ? '-Xmx256m' : '-Xmx640m', '-XX:+ExitOnOutOfMemoryError', '-XX:+UseSerialGC', '-Dfile.encoding=UTF-8', '-Dstdout.encoding=UTF-8', '-Dnghedich.kem=$d', '-Dnghedich.ban=$kPhienBan', '-Djava.net.useSystemProxies=true',
        '-cp', '$d${s}lib$s*', 'may.ChinhKt',
      ]);
      _p = p;
      unawaited(p.stdin.done.catchError((Object _) {})); // lõi chết đúng lúc đang gửi lệnh
      _canh(p);
      p.stderr.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen((l) {
        if (l.isNotEmpty && !l.startsWith('Picked up')) stderr.writeln('[lõi] $l');
      });
      p.stdout.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen(_nhan);
      unawaited(p.exitCode.then((m) => _chet(p, m)));
    } catch (e) {
      HopDen.loi('Mở lõi máy tính: $e');
      _henMo();
    }
  }

  int get _ganDay => _lanMo.where((t) => DateTime.now().difference(t).inSeconds < 60).length;
  void _henMo() {
    if (_dangTat) return;
    final moi = _ganDay;
    _hen?.cancel();
    _hen = Timer(moi < 5 ? Duration(milliseconds: 300 * moi) : const Duration(seconds: 20), mo);
  }

  void _canh(Process p) {
    var lo = 0, truoc = DateTime.now();
    _nhip?.cancel();
    _nhip = Timer.periodic(nhip, (_) {
      if (_p != p) return;
      final gio = DateTime.now(), tre = gio.difference(truoc);
      truoc = gio;
      if (tre > nhip * 2) lo = 0; // cả máy vừa ngủ hoặc đơ
      if (!_san.isCompleted) return;
      if (lo >= 4) {
        HopDen.loi('Lõi máy tính treo, ${lo * nhip.inSeconds} giây không trả lời → tắt và mở lại');
        lo = 0;
        p.kill(ProcessSignal.sigkill);
        return;
      }
      lo++;
      unawaited(goi('song').then((v) {
        if (v != null) lo = 0;
      }));
    });
  }

  void _chet(Process p, int ma) {
    if (_p != p) return;
    _p = null;
    for (final c in _cho.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _cho.clear();
    if (_dangTat) return;
    HopDen.loi('Lõi máy tính tắt đột ngột (mã $ma) → mở lại');
    if (_san.isCompleted) _san = Completer<void>();
    _henMo();
  }

  void _nhan(String d) {
    if (!d.startsWith('{')) return;
    final Object? j;
    try {
      j = jsonDecode(d);
    } catch (e) {
      HopDen.loi('Lõi máy tính gửi dòng hỏng');
      return;
    }
    final m = j! as Map;
    if (m['i'] is int) {
      final c = _cho.remove(m['i']);
      if (c != null && !c.isCompleted) c.complete(_doc(m['k']));
    } else if (m['e'] == 'san') {
      if (!_san.isCompleted) _san.complete();
      if (_soLanMo++ > 0) unawaited(_songLai());
    } else {
      khiBao('${m['e']}', _doc(m['a']));
    }
  }

  Future<void> _songLai() async {
    HopDen.ghi('TT', 'Lõi máy tính đã chạy lại');
    for (final t in const ['tatNhatKy', 'ltCauHinh']) {
      if (_nho[t] != null) unawaited(goi(t, _nho[t]!));
    }
    await khiSongLai?.call();
    if (_nho['ltBat'] != null) unawaited(goi('ltBat', _nho['ltBat']!));
  }

  static Object? _doc(Object? v) => switch (v) {
        Map m when m.length == 1 && m.containsKey(r'$b') => base64Decode(m[r'$b'] as String),
        Map m => {for (final e in m.entries) '${e.key}': _doc(e.value)},
        List l => [for (final x in l) _doc(x)],
        _ => v,
      };

  Future<Object?> goi(String ten, [Map<String, Object?> ts = const {}]) async {
    if (const {'tatNhatKy', 'ltCauHinh', 'ltBat'}.contains(ten)) _nho[ten] = ts;
    if (ten == 'ltTat' || ten == 'pgDong') _nho.remove('ltBat');
    if (!_san.isCompleted && (ten == 'pcNhip' || ten == 'song')) return null; // nhịp cũ gửi lại sau không còn nghĩa
    if (!_san.isCompleted) await _san.future.timeout(const Duration(seconds: 30), onTimeout: () {});
    final p = _p;
    if (p == null || !_san.isCompleted) return null;
    final i = ++_so, c = Completer<Object?>();
    _cho[i] = c;
    p.stdin.writeln(jsonEncode({'i': i, 'm': ten, 'a': ts}, toEncodable: (o) => o is Uint8List ? {r'$b': base64Encode(o)} : '$o'));
    return c.future;
  }

  Future<void> tat() async {
    _dangTat = true;
    _hen?.cancel();
    _nhip?.cancel();
    final p = _p;
    if (p == null) return;
    try {
      await p.stdin.close();
      await p.exitCode.timeout(const Duration(seconds: 4));
    } catch (_) {
      p.kill();
    }
  }
}
