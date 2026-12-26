import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'kho_khoa.dart';
import 'cai_dat_phien_dich.dart';
import 'cau_hinh.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'trinh_phat.dart';

/// Bản dịch cả bài của một video: câu đã gộp (chu = câu gốc) + câu tiếng Việt song song.
class BanDich {
  final String id;
  final List<Cau> cau;
  final List<String> vi;
  final List<String> boDich;

  /// 1.6.6.3: bản dịch còn dấu ngắt " | " do AI chèn giữa các vế (kiểu B hiện từng vế). [vi] đã bỏ dấu ngắt.
  final List<String> ngat;
  BanDich(this.id, this.cau, List<String> vi, this.boDich)
      : ngat = vi,
        vi = [for (final v in vi) boNgat(v)];

  int get xong => vi.where((v) => v.isNotEmpty).length;
  bool get hoanTat => cau.isNotEmpty && xong == cau.length;

  factory BanDich.tuMap(String id, Map m) {
    List<T> ds<T>(String k) => ((m[k] as List?) ?? const []).cast<T>();
    final bd = ds<num>('bd'), kt = ds<num>('kt'), goc = ds<String>('goc'), dich = ds<String>('dich'), bo = ds<String>('boDich');
    final n = [bd.length, kt.length, goc.length, dich.length].reduce((a, b) => a < b ? a : b);
    return BanDich(
      id,
      [for (var i = 0; i < n; i++) (bd: bd[i].toInt(), kt: kt[i].toInt(), chu: goc[i])],
      [for (var i = 0; i < n; i++) dich[i]],
      [for (var i = 0; i < n; i++) i < bo.length ? bo[i] : ''],
    );
  }
}

/// Bỏ dấu ngắt vế " | " (AI chèn để chia đoạn phụ đề) → câu liền để đọc, chép, lưu.
String boNgat(String s) => s.contains('|') ? s.split('|').map((x) => x.trim()).where((x) => x.isNotEmpty).join(' ') : s;

class TienDoDich {
  final bool dang;
  final String id, giaiDoan, nha, loi;
  final int xong, tong, ms;
  final int xongAi; // 1.6.7.2: số câu AI đã dịch (còn lại là bản Google lớp 1); -1 = không rõ
  final int cho; // đã chờ AI trả lời bao lâu (ms), 0 = không chờ (1.6.3)
  const TienDoDich({this.dang = false, this.id = '', this.giaiDoan = '', this.nha = '', this.loi = '', this.xong = 0, this.tong = 0, this.ms = 0, this.cho = 0, this.xongAi = -1});
  factory TienDoDich.tuMap(Map m) => TienDoDich(
        dang: m['dang'] == true,
        id: (m['id'] as String?) ?? '',
        giaiDoan: (m['giaiDoan'] as String?) ?? '',
        nha: (m['nha'] as String?) ?? '',
        loi: (m['loi'] as String?) ?? '',
        xong: (m['xong'] as num?)?.toInt() ?? 0,
        tong: (m['tong'] as num?)?.toInt() ?? 0,
        ms: (m['ms'] as num?)?.toInt() ?? 0,
        cho: (m['cho'] as num?)?.toInt() ?? 0,
        xongAi: (m['xongAi'] as num?)?.toInt() ?? -1,
      );

  /// " · AI 120" khi còn câu mới có bản Google lớp 1.
  String get duoiAi => xongAi >= 0 && xongAi < xong ? ' · AI $xongAi' : '';

  /// Dòng tiến độ: "Đang dịch 2/170 câu · Gemini", chờ lâu thì "… · đang chờ Gemini 18 giây".
  String get dong {
    final dau = giaiDoan == 'docLuot' ? 'Đang đọc lướt để chốt tên riêng, thuật ngữ' : 'Đang dịch $xong/$tong câu$duoiAi';
    if (cho >= 8000) return '$dau · chưa có câu mới ${cho ~/ 1000} giây${nha.isNotEmpty ? ' · $nha' : ''}';
    return nha.isNotEmpty ? '$dau · $nha' : '$dau…';
  }
}

class LanMacDinh {
  final String nha, model, ten;
  final int hang, rpm, tpm, rpd;
  const LanMacDinh(this.nha, this.model, this.ten, this.hang, {this.rpm = 0, this.tpm = 0, this.rpd = 0});
}

/// B1: bảng làn của khu AI (thêm / bớt làn, sửa hạn mức = sửa bảng này). Thứ tự = thứ tự ưu tiên trong cùng hạng.
/// Hạn mức miễn phí tính riêng từng mô hình (Groq, Gemini, Mistral) nên một khoá mở được nhiều làn.
const List<LanMacDinh> kLanDichBai = [
  LanMacDinh('gemini', '', 'Gemini', 1, rpm: 10),
  LanMacDinh('groq', '', 'Groq', 1, rpm: 30, tpm: 8000, rpd: 1000),
  LanMacDinh('groq', 'qwen/qwen3.8-27b', 'Groq Qwen', 1, rpm: 30, tpm: 8000, rpd: 1000),
  LanMacDinh('mistral', '', 'Mistral', 1, rpm: 50),
  LanMacDinh('gemini', 'gemini-flash-lite-latest', 'Gemini Lite', 2, rpm: 15),
  LanMacDinh('groq', 'openai/gpt-oss-20b', 'Groq 20b', 2, rpm: 30, tpm: 8000, rpd: 1000),
  LanMacDinh('mistral', 'mistral-small-latest', 'Mistral Small', 2, rpm: 50),
  LanMacDinh('openrouter', '', 'OpenRouter', 2, rpm: 20, rpd: 50),
];

/// Nhà này có được dùng cho Dịch cả bài không: nhà miễn phí mặc định BẬT, nhà trả phí mặc định TẮT.
bool dungChoDichBai(SharedPreferences p, NhaCungCapAi n) => p.getBool('dichBai_${n.id}') ?? n.mienPhi;

Future<List<Map<String, Object>>> dsLanDichBai() async {
  final p = await SharedPreferences.getInstance();
  final kk = await KhoKhoa.docHet(p); // 1.6.14 E: giải mã một lần
  final kq = <Map<String, Object>>[];
  final daCo = <String>{};
  void them(NhaCungCapAi n, String model, String ten, int hang, int rpm, int tpm, int rpd) {
    if (!dungChoDichBai(p, n)) return;
    final khoa = (kk['aiKhoa_${n.id}'] ?? '').trim();
    final url = n.id == 'tuychinh' ? (p.getString('aiUrlTuNhap') ?? '').trim() : n.url;
    final chon = (p.getString('aiModel_${n.id}') ?? '').trim();
    final m = model.isEmpty ? (chon.isEmpty ? n.model : chon) : model;
    if (khoa.isEmpty || url.isEmpty || m.isEmpty || !daCo.add('${n.id}|$m')) return;
    kq.add({'ten': ten, 'loai': n.loai, 'url': url, 'khoa': khoa, 'model': m, 'hang': hang, 'rpm': rpm, 'tpm': tpm, 'rpd': rpd});
  }
  NhaCungCapAi? nha(String id) => kNhaCungCapAi.where((n) => n.id == id).firstOrNull;
  for (final l in kLanDichBai) {
    final n = nha(l.nha);
    if (n != null) them(n, l.model, l.ten, l.hang, l.rpm, l.tpm, l.rpd);
  }
  // nhà khác (trả phí / tự nhập) chỉ khi người dùng bật rõ ràng
  for (final n in kNhaCungCapAi) {
    if (kLanDichBai.any((l) => l.nha == n.id)) continue;
    them(n, '', n.ten.split(' – ').first.split(' (').first, 1, 30, 0, 0);
  }
  return kq;
}

class DichBai extends ChangeNotifier {
  DichBai._();
  static final ban = DichBai._();

  /// Bao lâu hỏi tiến độ một lần.
  static Duration nhip = const Duration(milliseconds: 700);

  final Map<String, BanDich> _theoId = {};
  TienDoDich tienDo = const TienDoDich();
  String loi = '';
  String loiDich = ''; // tiếng đích của lần lỗi
  String loiId = ''; // 1.9.18: lỗi thuộc video nào (đổi video thì không hiện lỗi của video cũ)
  Timer? _hen;
  int _xongDaNap = -1;

  // DT1–DT3 (1.9.17): nhớ bản dịch đang giữ là từ tiếng nào sang tiếng nào, và việc đang chạy là cặp tiếng nào
  final Map<String, ({String goc, String dich})> _cap = {};
  ({String id, String goc, String dich})? _viec;

  /// Bản dịch sang [dich]; đang giữ bản tiếng khác → null.
  BanDich? cua(String id, String dich) => (_cap[id]?.dich ?? dich) == dich ? _theoId[id] : null;
  bool dangDich(String id) => tienDo.dang && tienDo.id == id;

  bool cungViec(String id, String dich) => tienDo.id == id && (_viec == null || _viec!.id != id || _viec!.dich == dich);
  bool dangDichSang(String id, String dich) => tienDo.dang && cungViec(id, dich);

  /// Báo một lần lúc việc dịch kết thúc (màn phát đang đóng thì thanh phát nhỏ vẫn cần lời báo).
  static void Function(TienDoDich t)? khiKetThuc;

  /// Nạp bản dịch đã lưu (hoặc đang dịch) của video. Gọi khi mở màn video / màn phát.
  Future<BanDich?> nap(String id, String goc, String dich) async {
    final m = await DongCo.layBanDich(id, goc, dich);
    if (m != null) {
      final b = BanDich.tuMap(id, m);
      if (b.cau.isNotEmpty) {
        _theoId[id] = b;
        _cap[id] = (goc: goc, dich: dich);
        notifyListeners();
      }
    } else if (_cap[id] != null && (_cap[id]!.dich != dich || maTieng(_cap[id]!.goc) != maTieng(goc))) {
      _theoId.remove(id); // DT1, DT2: bản đang giữ là của cặp tiếng khác
      _cap.remove(id);
      notifyListeners();
    }
    // B5: đang dịch ở nền → hỏi tiếp tiến độ
    final t = await DongCo.tienDoDichBai();
    if (t != null) {
      tienDo = t;
      final v = _viec; // DT3: việc nền có thể là video khác, tiếng khác
      if (t.dang) v != null && v.id == t.id ? _batHoi(v.goc, v.dich) : _batHoi(goc, dich);
      notifyListeners();
    }
    return _theoId[id];
  }

  static final Map<String, String> _daNap = {};
  static Future<String> _skill(String ten) async {
    try {
      // giữ chữ đã nạp (không giữ Future của rootBundle: tránh treo khi gọi lại ở lượt khác)
      return _daNap[ten] ??= await rootBundle.loadString('assets/$ten', cache: false);
    } catch (_) {
      return '';
    }
  }

  /// Trả về 'ok', 'dangChay', 'banViecKhac' hoặc 'loi'.
  Future<String> batDau(PhuDeVideo pd, String dich, {bool tuNhan = false}) async {
    loi = '';
    loiId = pd.id;
    loiDich = dich;
    final nha = await dsLanDichBai();
    final pdc = await CaiDatPhienDich.doc();
    HopDen.thaoTac('Dịch cả bài ${pd.id} ${pd.ma}${tuNhan ? ' (tự nhận biết)' : ''}→$dich, ${pd.doan.length} đoạn, khu AI ${nha.length} làn: ${nha.map((n) => '${n['ten']}/${n['model']}${n['hang'] == 2 ? '(phụ)' : ''}').join(', ')}${nha.isEmpty ? '(không có khoá)' : ''} → Google');
    final r = await DongCo.batDauDichBai(
      id: pd.id,
      goc: pd.ma.isEmpty ? 'en' : pd.ma,
      dich: dich,
      doan: pd.doan,
      nha: nha,
      skill: await _skill('dich_ca_bai.md'),
      skillLuot: await _skill('doc_luot.md'),
      theLoai: pdc.theLoai,
      xungHo: pdc.xungHo,
      tuDien: pdc.tuDien,
      tuNhan: tuNhan,
    );
    HopDen.ghi('TT', 'Dịch cả bài → $r');
    if (r == 'ok' || r == 'dangChay') {
      tienDo = TienDoDich(dang: true, id: pd.id, giaiDoan: 'docLuot', tong: _theoId[pd.id]?.cau.length ?? 0);
      _xongDaNap = -1;
      _viec = (id: pd.id, goc: pd.ma.isEmpty ? 'en' : pd.ma, dich: dich);
      _batHoi(_viec!.goc, dich);
    } else {
      loi = r == 'loi' ? 'khongChay' : r; // B6 (1.9.18: khác với 'loi' = đang dịch thì hỏng)
    }
    notifyListeners();
    return r;
  }

  /// K16: đang xem / vừa tua → dịch phần đó trước.
  void uuTien(String id, int ms) {
    if (dangDich(id)) DongCo.uuTienDichBai(id, ms);
  }

  Future<void> dung() async {
    HopDen.thaoTac('Dừng dịch cả bài ở ${tienDo.xong}/${tienDo.tong}');
    await DongCo.dungDichBai();
  }

  void _batHoi(String goc, String dich) {
    _hen?.cancel();
    _hen = Timer.periodic(nhip, (_) => _hoi(goc, dich));
  }

  bool _dangHoi = false;
  Future<void> _hoi(String goc, String dich) async {
    if (_dangHoi) return;
    _dangHoi = true;
    try {
      final viec = _viec;
      final t = await DongCo.tienDoDichBai();
      if (t == null || !identical(viec, _viec)) return;
      final truoc = tienDo;
      tienDo = t;
      if (t.xong != _xongDaNap || !t.dang) {
        _xongDaNap = t.xong;
        final m = await DongCo.layBanDich(t.id, goc, dich);
        if (!identical(viec, _viec)) return;
        if (m != null) {
          _theoId[t.id] = BanDich.tuMap(t.id, m);
          _cap[t.id] = (goc: goc, dich: dich);
        }
      }
      if (t.nha != truoc.nha && t.nha.isNotEmpty) HopDen.ghi('TT', 'Dịch cả bài: đang dùng ${t.nha} (${t.xong}/${t.tong})');
      if (!t.dang) {
        _hen?.cancel();
        _hen = null;
        if (t.loi.isNotEmpty) {
          loi = 'loi';
          loiId = t.id;
          loiDich = dich;
        }
        HopDen.ghi('TT', 'Dịch cả bài ${t.giaiDoan}: ${t.xong}/${t.tong} câu, ${(t.ms / 1000).round()} giây${t.loi.isNotEmpty ? ', lỗi ${t.loi}' : ''}');
      }
      notifyListeners();
      if (!t.dang) khiKetThuc?.call(t);
    } finally {
      _dangHoi = false;
    }
  }

  @visibleForTesting
  void datLai() {
    _hen?.cancel();
    _hen = null;
    _theoId.clear();
    _cap.clear();
    _viec = null;
    tienDo = const TienDoDich();
    loi = '';
    _xongDaNap = -1;
    _dangHoi = false;
  }
}
