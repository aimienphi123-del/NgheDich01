// Lõi Android (TrinhPhatGoc.kt) phát thẳng luồng YouTube bằng ExoPlayer như app NewPipe; hình vẽ lên Texture của Flutter.
import 'dart:async';
import 'package:flutter/material.dart';
import 'may_tinh.dart' show hinhVideo;
import 'dong_co.dart';
import 'hop_den.dart';
import 'tai_khoan.dart';
import 'khung_phat_youtube.dart';
import 'trinh_phat.dart';

abstract class KhungPhatThem {
  bool get laGoc; // false = đang dùng trình phát chính thức
  bool get dangChay;
  bool get nen;
  Size get coHinh; // kích thước hình (0 = chưa biết)
  void chay(bool co);
  Future<bool> datNen(bool co); // false = không dùng được (G5)
  Future<String> thuNho();
  bool get daHet; // 1.6.6: phát hết video (để phát video kế trong hàng chờ)
  void tocDo(double t); // 1.6.6
}

/// 1.7.3.4: tổng thời lượng trình phát báo (0 = chưa biết) — video không có số giây sẵn (Shorts, mở bằng link).
abstract class CoThoiLuong {
  int get tongMs;
}

/// A6: trình phát chọn được độ nét (chỉ trình phát không quảng cáo).
abstract class CoDoNet {
  static final chon = ValueNotifier<int>(0);
  List<int> get doNet; // chiều cao các độ nét video có, cao nhất trước
  int get caoPhat; // độ nét đang phát
  Future<void> doiDoNet(int cao);
}

abstract class LoiPhatGoc {
  Future<Map> mo(String id, int ms);
  Future<Map?> trangThai();
  void tua(int ms);
  void chay(bool co);
  void amLuong(int p);
  Future<void> nen(bool co);
  Future<String> thuNho(int rong, int cao);
  void dong();
  void tocDo(double t);
}

class LoiPhatThat implements LoiPhatGoc {
  /// 1.9.9 L12: video của trình phát này — lệnh đóng gửi kèm, lõi chỉ đóng nếu đang là video đó
  /// (lệnh đóng tới muộn của video cũ không được tắt nhầm video mới).
  LoiPhatThat([this.vid = '', this.luot = 0]);
  final String vid;
  final int luot; // số lượt mở (tăng dần) — lõi chỉ đóng nếu đúng lượt đang mở
  @override
  Future<Map> mo(String id, int ms) async => (await DongCo.kenh.invokeMethod<Map>('pgMo', {'id': id, 'ms': ms, if (luot > 0) 'luot': luot})) ?? const {'ok': false, 'loi': 'không trả lời'};
  @override
  Future<Map?> trangThai() => DongCo.kenh.invokeMethod<Map>('pgTrangThai');
  @override
  void tua(int ms) => DongCo.kenh.invokeMethod('pgTua', {'ms': ms});
  @override
  void chay(bool co) => DongCo.kenh.invokeMethod('pgChay', {'co': co});
  @override
  void amLuong(int p) => DongCo.kenh.invokeMethod('pgAmLuong', {'phanTram': p});
  @override
  Future<void> nen(bool co) => DongCo.kenh.invokeMethod('pgNen', {'co': co});
  @override
  Future<String> thuNho(int rong, int cao) async => (await DongCo.kenh.invokeMethod<String>('thuNho', {'rong': rong, 'cao': cao})) ?? 'khongHoTro';
  @override
  void dong() => DongCo.kenh.invokeMethod('pgDong', luot > 0 ? {'id': vid, 'luot': luot} : null);
  @override
  void tocDo(double t) => DongCo.kenh.invokeMethod('pgTocDo', {'tocDo': t});
}

/// 1.7.4.1: máy chủ video bắt "xác minh không phải robot" (chặn theo mạng/IP, mọi app bên thứ ba đều gặp).
///  BC1 gặp lần đầu → chờ 1,5 giây thử lại 1 lần   BC2 vẫn bị → báo 'biChan', KHÔNG chuyển sang trình phát nhúng
///  (trình phát nhúng cũng chỉ hiện trang bắt đăng nhập)   BC3 thuLai() để thử lại sau khi đổi mạng
/// 1.9.12: video chỉ hội viên kênh mới xem được (NewPipe: PaidContentException "only available for members").
bool laChiHoiVien(String loi) => loi.contains('PaidContent') || loi.toLowerCase().contains('members of the channel');

bool laBiChan(String l) {
  final t = l.toLowerCase();
  return t.contains('not a bot') || t.contains('confirm you') || t.contains('confirm that you') || t.contains('biChan'.toLowerCase());
}

class KhungPhatTuDong implements KhungPhat, KhungPhatThem, BaoHet, CoDoNet, CoThoiLuong {
  final String id;
  int _soLanBiChan = 0;
  bool _daThuTk = false; // 1.7.6 BC4
  final LoiPhatGoc loi_;
  final TaoKhungPhat taoDuPhong;
  static bool coChinhThuc = true; // bản máy tính đặt false
  final Duration nhip;

  final _viTri = StreamController<int>.broadcast();
  final _loi = StreamController<String>.broadcast();
  final _ketThuc = StreamController<void>.broadcast();
  int _soLanLayLai = 0;
  final _doi = ValueNotifier<int>(0); // đổi khung / đổi kích thước → vẽ lại
  /// LV5 (1.9.28): lõi báo video vừa mở là buổi TRỰC TIẾP (dán link, mở từ lịch sử… thì trước đó không biết) → màn xem đổi sang màn trực tiếp.
  final live = ValueNotifier<Map?>(null);
  KhungPhat? _duPhong;
  final List<StreamSubscription> _nghe = [];
  Timer? _hoi;
  bool _dong = false;
  static int _dem = 0; // L12: số lượt tạo trình phát
  final int _so;
  int? _tex;
  int _ms = 0;
  int _am = 100;
  bool _chay = false;
  bool _nen = false;
  bool _het = false;
  double _tocDo = 1;
  Size _co = Size.zero;
  List<int> _doNet = const [];
  int _caoPhat = 0;
  int _tongMs = 0;
  @override
  int get tongMs => _tongMs;

  /// Kết quả mở: 'cao' = độ nét luồng; trạng thái: 'caoPhat' = độ nét luồng ('cao' ở đó là cỡ hình).
  void _docDoNet(Map r, {required bool laKetQuaMo}) {
    final d = r['doNet'];
    if (d is List && d.isNotEmpty) _doNet = [for (final x in d) (x as num).toInt()];
    final c = (laKetQuaMo ? r['cao'] : r['caoPhat']) as num?;
    if (c != null && c > 0) _caoPhat = c.toInt();
  }

  @override
  List<int> get doNet => _doNet;
  @override
  int get caoPhat => _caoPhat;

  @override
  Future<void> doiDoNet(int cao) async {
    if (_dong || _duPhong != null) return;
    CoDoNet.chon.value = cao;
    HopDen.thaoTac('Đổi độ nét: ${cao == 0 ? 'Tự động' : '${cao}p'} ở ${_ms ~/ 1000}s');
    try {
      await DongCo.kenh.invokeMethod('pgDoNet', {'cao': cao});
    } catch (e) {
      HopDen.loi('Đổi độ nét: $e');
      return;
    }
    final dangChay = _chay;
    _dangDoiNet = true; // TN6: video cũ vẫn phát tiếp trong lúc lấy luồng mới → vẫn theo dõi vị trí
    await _mo(_ms).whenComplete(() => _dangDoiNet = false); // lấy luồng mới đúng độ nét, phát tiếp đúng chỗ
    if (!dangChay && !_dong && _duPhong == null) loi_.chay(false);
  }

  KhungPhatTuDong(this.id, int batDauMs, {LoiPhatGoc? loi, this.taoDuPhong = taoKhungYoutube, this.nhip = const Duration(milliseconds: 100)})
      : _so = ++_dem,
        loi_ = loi ?? LoiPhatThat(id, _dem) {
    _ms = batDauMs;
    _mo(batDauMs);
  }

  String _bao = '';
  DateTime? _choTu;
  void _docDuPhong(Map s) {
    _choTu = s['choMang'] == true ? (_choTu ?? DateTime.now()) : null;
    final co = s['duPhong'] == true
        ? 'duPhong'
        : _choTu != null && DateTime.now().difference(_choTu!) >= nguongBaoMang
            ? 'choMang'
            : '';
    if (co == _bao || _loi.isClosed) return;
    _bao = co;
    _loi.add(co);
  }

  static Duration nguongBaoMang = const Duration(milliseconds: 1500);
  Timer? _hoiMo; // đồng hồ hỏi trạng thái trong lúc chờ mở; đóng khung là tắt (TN12: trước đây bấm vội nhiều video thì chạy ngầm mãi)
  bool _dangDoiNet = false;
  DateTime? _demTu;
  bool _hienDem = false;
  static Duration nguongHienDem = const Duration(milliseconds: 600);

  Future<void> _mo(int ms) async {
    final t0 = DateTime.now();
    Map r;
    // trong lúc chờ lõi mở video, hỏi trạng thái mỗi giây để biết lõi có đang thử đường dự phòng không
    _hoiMo?.cancel();
    final hoi = _hoiMo = Timer.periodic(const Duration(seconds: 1), (_) async {
      try {
        final s = await loi_.trangThai();
        if (s != null && !_dong) _docDuPhong(s);
      } catch (_) {}
    });
    try {
      r = await loi_.mo(id, ms);
    } catch (e) {
      r = {'ok': false, 'loi': '$e'};
    } finally {
      hoi.cancel();
    }
    if (r['loi'] == 'daThay' || r['bo'] == true) return; // TN12: đã có lượt mở khác thay lượt này
    if (_bao.isNotEmpty) _docDuPhong(const {});
    if (_dong) {
      // G3. 1.9.9 L12: đã có trình phát khác mở sau (video khác, hoặc mở lại đúng video này) → không gửi lệnh đóng tới muộn
      if (_so == _dem) loi_.dong();
      return;
    }
    if (r['ok'] != true) {
      final l = '${r['loi']}';
      if (r['mang'] == true) {
        // TN5: chờ đủ lâu mà vẫn không tới được máy chủ → báo + Thử lại. KHÔNG sang trình phát chính thức: nó cũng cần mạng và có quảng cáo.
        HopDen.loi('Không lấy được video vì mạng: $l');
        _hoi?.cancel();
        _chay = false;
        _doi.value++;
        _loi.add('khongPhat');
        return;
      }
      if (laBiChan(l)) {
        if (_soLanBiChan < 1) {
          _soLanBiChan++;
          HopDen.ghi('TT', 'Máy chủ video bắt xác minh → thử lại sau 1,5 giây');
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          if (!_dong) await _mo(ms);
          return;
        }
        // 1.7.6 BC4: đã đăng nhập Google (chế độ "Khi bị chặn") → thử lại một lần bằng tài khoản,
        // vẫn bị chặn → trình phát chính thức (WebView dùng chung cookie nên đã đăng nhập sẵn)
        final tk = TaiKhoan.ban;
        if (tk.daDangNhap && !_daThuTk) {
          _daThuTk = true;
          _loi.add('thuTk');
          if (tk.cheDo == CheDoTk.khiBiChan) {
            HopDen.ghi('TT', 'Bị chặn → thử lại bằng tài khoản');
            await tk.thuBangTk(true);
            try {
              await _mo(ms);
            } finally {
              await tk.thuBangTk(false);
            }
            return;
          }
          HopDen.ghi('TT', 'Bị chặn dù đã gửi tài khoản → trình phát chính thức (đã đăng nhập)');
          _chuyen('bị chặn, dùng trình phát chính thức có tài khoản');
          return;
        }
        if (tk.daDangNhap) {
          HopDen.ghi('TT', 'Tài khoản vẫn bị chặn → trình phát chính thức (đã đăng nhập)');
          _chuyen('bị chặn, dùng trình phát chính thức có tài khoản');
          return;
        }
        HopDen.loi('Máy chủ video bắt xác minh với mạng này: $l');
        _loi.add('biChan');
        return;
      }
      // 1.9.12: video chỉ dành cho hội viên kênh → không ai phát được nếu chưa là hội viên. Trước đây chuyển sang
      //  trình phát chính thức → hiện màn tiếng Anh "Members-only content" và đứng đó. Giờ: báo bằng tiếng Việt,
      //  2,5 giây sau coi như hết video → đang phát danh sách thì tự sang video kế tiếp.
      if (laChiHoiVien(l)) {
        HopDen.loi('Video chỉ dành cho hội viên kênh → bỏ qua');
        _loi.add('hoiVien');
        Future<void>.delayed(const Duration(milliseconds: 2500), () {
          if (!_dong) _ketThuc.add(null);
        });
        return;
      }
      _chuyen('lấy luồng: $l');
      return;
    }
    _tex = (r['tex'] as num?)?.toInt();
    if (_daThuTk) _loi.add(''); // 1.7.6: thử bằng tài khoản thành công → bỏ chữ "Thử bằng tài khoản"
    _docDoNet(r, laKetQuaMo: true);
    HopDen.ghi('TT', 'Trình phát không quảng cáo mở sau ${DateTime.now().difference(t0).inMilliseconds}ms');
    if (r['live'] == true) {
      live.value = r;
      if (_dong) return; // màn trực tiếp đã nhận trình phát
    }
    loi_.amLuong(_am);
    loi_.tocDo(_tocDo); // 1.9.9 L5: gửi cả 1x — trình phát dùng chung còn giữ tốc độ của video trước
    _doi.value++;
    _hoi?.cancel();
    _hoi = Timer.periodic(nhip, (_) => _hoiTrangThai());
  }

  bool _dangHoi = false;

  Future<void> _hoiTrangThai() async {
    if (_dong || _duPhong != null || _dangHoi) return; // lần hỏi trước chưa xong thì bỏ lần này (không chồng)
    Map? s;
    _dangHoi = true;
    try {
      s = await loi_.trangThai();
    } catch (_) {
      return;
    } finally {
      _dangHoi = false;
    }
    if (s == null || _dong || _duPhong != null) return;
    _docDuPhong(s);
    final l = (s['loi'] as String?) ?? '';
    if (l.isNotEmpty) {
      if (l.contains('403') && _soLanLayLai < 2) {
        _layLai(l);
      } else {
        _chuyen('khi phát: $l');
      }
      return;
    }
    if (_dangDoiNet && ((s['ms'] as num?) ?? 0).toInt() + 3000 < _ms) return; // luồng cũ vừa gỡ, luồng mới chưa vào chỗ
    // TN15: đang phát mà phải đợi tải quá 0,6 giây → vòng xoay trên hình (trước: hình đứng im, không biết là đang tải hay treo)
    _demTu = s['dem'] == true && (s['muonChay'] ?? true) == true ? (_demTu ?? DateTime.now()) : null;
    final hienDem = _demTu != null && DateTime.now().difference(_demTu!) >= nguongHienDem;
    if (hienDem != _hienDem) {
      _hienDem = hienDem;
      _doi.value++;
    }
    _chay = (s['muonChay'] ?? s['chay']) == true;
    final het = s['het'] == true;
    if (het && !_het) _ketThuc.add(null);
    _het = het;
    _nen = s['nen'] == true;
    _docDoNet(s, laKetQuaMo: false);
    final tg = (s['tong'] as num?)?.toInt() ?? 0;
    if (tg > 0) _tongMs = tg;
    final co = Size(((s['rong'] as num?) ?? 0).toDouble(), ((s['cao'] as num?) ?? 0).toDouble());
    if (co != _co) {
      _co = co;
      _doi.value++;
    }
    final ms = ((s['ms'] as num?) ?? 0).toInt();
    _ms = ms;
    _viTri.add(ms);
  }

  /// BC3: thử lại (vd sau khi đổi Wi-Fi / 4G).
  Future<void> thuLai() async {
    if (_dong) return;
    final d = _duPhong;
    if (d != null) {
      // TN5: nút Thử lại vẫn hiện khi đang ở trình phát chính thức mà bấm không ăn → bỏ nó, quay về trình phát không quảng cáo
      _duPhong = null;
      for (final s in _nghe) {
        s.cancel();
      }
      _nghe.clear();
      d.dong();
      _tex = null;
      _doi.value++;
    }
    _soLanBiChan = 0;
    _daThuTk = false;
    _soLanLayLai = 0;
    _hoi?.cancel();
    _loi.add('');
    HopDen.thaoTac('Thử lại phát video');
    await _mo(_ms);
  }

  /// G6: lấy luồng mới ở đúng chỗ đang xem.
  void _layLai(String lyDo) {
    _soLanLayLai++;
    _hoi?.cancel();
    HopDen.ghi('TT', 'Trình phát không quảng cáo lỗi ($lyDo) → lấy luồng mới lần $_soLanLayLai ở ${_ms ~/ 1000}s');
    _mo(_ms);
  }

  /// G1: chuyển sang trình phát chính thức, phát tiếp đúng chỗ.
  void _chuyen(String lyDo) {
    if (_duPhong != null || _dong) return;
    _hoi?.cancel();
    if (!coChinhThuc) {
      // PC6: máy tính không có trình phát chính thức (có quảng cáo) → báo lỗi, có Thử lại và Mở bằng app gốc
      HopDen.loi('Trình phát không quảng cáo lỗi ($lyDo) ở ${_ms ~/ 1000}s');
      _chay = false;
      _doi.value++;
      _loi.add(laBiChan(lyDo) ? 'biChan' : 'khongPhat');
      return;
    }
    HopDen.loi('Trình phát không quảng cáo lỗi ($lyDo) → chuyển sang trình phát chính thức ở ${_ms ~/ 1000}s');
    loi_.dong();
    final k = taoDuPhong(id, _ms);
    _duPhong = k;
    k.datAmLuong(_am);
    _nghe.add(k.viTriMs.listen((ms) {
      _ms = ms;
      _viTri.add(ms);
    }));
    _nghe.add(k.loi.listen(_loi.add));
    if (k is BaoHet) _nghe.add((k as BaoHet).ketThuc.listen((_) => _ketThuc.add(null)));
    _chay = true;
    _doi.value++;
    _loi.add(''); // 1.7.6: xoá trạng thái cũ (thuTk / biChan) khi đã sang trình phát chính thức
  }

  @override
  bool get laGoc => _duPhong == null;
  @override
  bool get dangChay => _chay;
  @override
  bool get nen => _nen;
  @override
  Size get coHinh => _co;
  @override
  bool get daHet => _het;
  @override
  Stream<void> get ketThuc => _ketThuc.stream;

  @override
  void tocDo(double t) {
    _tocDo = t;
    if (_duPhong == null && _tex != null) loi_.tocDo(t);
  }

  @override
  Widget khung() => ValueListenableBuilder<int>(
        valueListenable: _doi,
        builder: (_, __, ___) {
          final d = _duPhong;
          if (d != null) return d.khung();
          final tl = _co.width > 0 && _co.height > 0 ? _co.width / _co.height : 16 / 9;
          return AspectRatio(
            aspectRatio: tl,
            child: ColoredBox(
              color: Colors.black,
              child: _tex == null
                  ? const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70)))
                  : Stack(fit: StackFit.expand, children: [
                      hinhVideo(const Key('texturePhatGoc'), _tex!),
                      if (_hienDem) const Center(key: Key('dangDem'), child: SizedBox(width: 78, height: 78, child: CircularProgressIndicator(strokeWidth: 4, color: Colors.white)) /* bao quanh nút Dừng 64, nhỏ hơn là bị nút che */),
                    ]),
            ),
          );
        },
      );

  @override
  Stream<int> get viTriMs => _viTri.stream;
  @override
  Stream<String> get loi => _loi.stream;

  @override
  void tuaToi(int ms) {
    if (_dong) return; // 1.9.9 L13: khung đã đóng không được điều khiển lõi đang phát video khác
    _ms = ms;
    final d = _duPhong;
    if (d != null) return d.tuaToi(ms);
    loi_.tua(ms);
    loi_.chay(true);
  }

  @override
  void datAmLuong(int phanTram) {
    _am = phanTram;
    final d = _duPhong;
    if (d != null) return d.datAmLuong(phanTram);
    if (_tex != null) loi_.amLuong(phanTram);
  }

  @override
  void chay(bool co) {
    if (_dong) return; // 1.9.9 L13
    _chay = co;
    if (_duPhong == null) loi_.chay(co);
    _doi.value++;
  }

  @override
  Future<bool> datNen(bool co) async {
    if (_duPhong != null) return false;
    await loi_.nen(co);
    _nen = co;
    return true;
  }

  @override
  Future<String> thuNho() => loi_.thuNho(_co.width > 0 ? _co.width.round() : 16, _co.height > 0 ? _co.height.round() : 9);

  @override
  void dong() {
    if (_dong) return;
    _dong = true;
    _hoi?.cancel();
    _hoiMo?.cancel();
    for (final s in _nghe) {
      s.cancel();
    }
    _duPhong?.dong();
    if (_duPhong == null) loi_.dong();
    _viTri.close();
    _loi.close();
    _ketThuc.close();
  }
}

/// Mặc định của app từ 1.6.5: không quảng cáo, lỗi thì tự về trình phát chính thức.
KhungPhat taoKhungTuDong(String id, int batDauMs) => KhungPhatTuDong(id, batDauMs);

TaoKhungPhat taoKhungMacDinh = taoKhungTuDong;
