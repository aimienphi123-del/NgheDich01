import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'bao_nhe.dart';
import 'logo.dart';
import 'may_tinh.dart';
import 'cam_on.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'chu.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'nguon_ung_ho.dart';
import 'phien_phat.dart' show PhienPhat, khoaDieuHuong;

const kPhienToiThieu = Duration(minutes: 3);
const kCachNhac = Duration(days: 7);

bool nenNhacUngHo({required int? lanCuoiMs, required int bayGioMs, required int phienMs}) =>
    phienMs >= kPhienToiThieu.inMilliseconds && (lanCuoiMs == null || bayGioMs - lanCuoiMs >= kCachNhac.inMilliseconds);

class UngHo {
  static const _khoa = 'ungHoLanNhac';

  /// Gọi khi người dùng bấm Dừng. Trả true nếu nên hiện lời nhắn (và ghi lại lần nhắc).
  static Future<bool> sauPhien(Duration phien) async {
    try {
      final p = await SharedPreferences.getInstance();
      final bay = DateTime.now().millisecondsSinceEpoch;
      if (!nenNhacUngHo(lanCuoiMs: p.getInt(_khoa), bayGioMs: bay, phienMs: phien.inMilliseconds)) return false;
      await p.setInt(_khoa, bay);
      HopDen.ghi('TT', 'Nhắc ủng hộ sau phiên ${phien.inMinutes} phút');
      return true;
    } catch (_) {
      return false;
    }
  }

  static void moTrang(BuildContext context, String tu) {
    // UH6: menu trên của máy tính nằm ngoài các màn và luôn bấm được → bấm nhiều lần chỉ mở một trang
    final nav = Navigator.maybeOf(context) ?? khoaDieuHuong.currentState;
    if (nav == null) return;
    var dangMo = false;
    nav.popUntil((r) {
      dangMo = r.settings.name == 'ungHo';
      return true; // chỉ xem tên màn trên cùng, không đóng gì
    });
    if (dangMo) return;
    HopDen.thaoTac('Mở Ủng hộ ($tu)');
    PhienPhat.ban.moDe(nav, MaterialPageRoute<void>(settings: const RouteSettings(name: 'ungHo'), builder: (_) => const ManHinhUngHo())); // CHE: đang xem video → video xuống thanh nhỏ, vẫn tắt / dừng được
  }
}

Widget _tim(BuildContext c) => Icon(Icons.favorite_border, color: Theme.of(c).colorScheme.tertiary);

class TheUngHo extends StatelessWidget {
  const TheUngHo({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      key: const Key('theUngHo'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: cs.tertiary.withValues(alpha: 0.5))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(children: [
          _tim(context),
          const SizedBox(width: 12),
          const Expanded(child: Text(Chu.ungHoLoiMoi, style: TextStyle(fontSize: 14.5, height: 1.4))),
          const SizedBox(width: 8),
          // UH1 (1.9.18): máy 280 chữ gấp đôi → nút từng tràn 17 điểm
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: FilledButton.tonal(key: const Key('nutUngHoThe'), style: FilledButton.styleFrom(side: vienNut()), onPressed: () => UngHo.moTrang(context, 'thẻ'), child: const Text(Chu.ungHo)))),
        ]),
      ),
    );
  }
}

class NhacUngHo extends StatelessWidget {
  final Duration phien;
  final VoidCallback dong;
  const NhacUngHo({super.key, required this.phien, required this.dong});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const Key('nhacUngHo'),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      decoration: BoxDecoration(
          color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.tertiary.withValues(alpha: 0.5))),
      child: Row(children: [
        Expanded(
            child: Text('${Chu.ungHoNhacDau}${phien.inMinutes}${Chu.ungHoNhacCuoi}', style: const TextStyle(fontSize: 14, height: 1.4))),
        FilledButton.tonal(
            key: const Key('nutUngHoNhac'),
            style: FilledButton.styleFrom(side: vienNut()),
            onPressed: () {
              dong();
              UngHo.moTrang(context, 'lời nhắn');
            },
            child: const Text(Chu.ungHo)),
        IconButton(key: const Key('dongNhacUngHo'), tooltip: Chu.dong, onPressed: dong, icon: const Icon(Icons.close)),
      ]),
    );
  }
}

class ManHinhUngHo extends StatefulWidget {
  const ManHinhUngHo({super.key});
  @override
  State<ManHinhUngHo> createState() => _ManHinhUngHoState();
}

class _ManHinhUngHoState extends State<ManHinhUngHo> {
  late final Future<ThongTinUngHo> _tt = NguonUngHo.lay();

  Future<void> _luu(String ten, Uint8List anh) async {
    HopDen.thaoTac('Lưu ảnh QR $ten');
    String kq;
    try {
      kq = await DongCo.kenh.invokeMethod<String>('luuAnh', {'ten': 'ung-ho-$ten.png', 'byte': anh}) ?? 'loi';
    } catch (e) {
      HopDen.loi('Lưu QR $ten: $e');
      kq = 'loi';
    }
    if (!mounted) return;
    baoNhe(context, kq == 'ok' ? Chu.daLuuQr : Chu.khongLuuQr);
    if (kq == 'ok') moCamOn(context); // 1.6.13 CO1: lưu QR thành công → hoạt ảnh cảm ơn; CO2 lỗi thì không
  }

  Future<void> _chepSo(String so) async {
    HopDen.thaoTac('Sao chép số tài khoản ủng hộ');
    await Clipboard.setData(ClipboardData(text: so));
    if (mounted) baoNhe(context, Chu.daChepSo);
  }

  Widget _the(({String ten, Uint8List anh}) m, double co) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(m.ten, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(color: Colors.white, width: co, height: co, alignment: Alignment.center, child: Image.memory(m.anh, key: Key('qr_${m.ten}'), fit: BoxFit.contain)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: Key('luu_${m.ten}'),
              onPressed: () => _luu(m.ten.toLowerCase(), m.anh),
              icon: Icon(Icons.download_outlined, color: cs.primary),
              label: const Text(Chu.luuQr),
            ),
          ]),
        ),
      ),
    );
  }

  /// UH5: chuyển khoản bằng số tài khoản.
  Widget _nganHang(ThongTinUngHo t) => Card(
        key: const Key('theNganHang'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(t.nganHang, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(t.soDep, key: const Key('soTaiKhoan'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]))),
              const SizedBox(height: 4),
              Text(t.chu, style: const TextStyle(fontSize: 15)),
            ]),
            OutlinedButton.icon(key: const Key('chepSoTaiKhoan'), onPressed: () => _chepSo(t.so), icon: Icon(Icons.copy, color: Theme.of(context).colorScheme.primary), label: const Text(Chu.chepSo)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final may = MayTinh.dung(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Chu.ungHo)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, PhienPhat.ban.coMini ? 84 : 16), children: [
              Center(child: LogoVet(co: may ? 72 : 112)),
              const SizedBox(height: 16),
              const Text(Chu.ungHoGioiThieu, style: TextStyle(fontSize: 15, height: 1.5)),
              const SizedBox(height: 16),
              FutureBuilder<ThongTinUngHo>(
                future: _tt,
                builder: (_, s) {
                  final t = s.data;
                  if (s.hasError) return const Text(Chu.chuaCoQr);
                  if (t == null) return SizedBox(height: 200, child: NguonUngHo.mang == null ? null : const Center(child: CircularProgressIndicator(strokeWidth: 2.5))); // đọc trong app là có ngay, không cần vòng chờ
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (t.so.isNotEmpty) ...[_nganHang(t), const SizedBox(height: 12)],
                    for (var i = 0; i < t.ma.length; i += 2) ...[
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _the(t.ma[i], may ? 220 : 140),
                        if (i + 1 < t.ma.length) ...[const SizedBox(width: 12), _the(t.ma[i + 1], may ? 220 : 140)],
                      ]),
                      const SizedBox(height: 12),
                    ],
                  ]);
                },
              ),
              // máy tính: đưa điện thoại lên quét thẳng màn hình, không cần lưu ảnh
              if (!may) Text(Chu.ungHoHuongDan, style: TextStyle(fontSize: 13.5, height: 1.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
    );
  }
}

class NutUngHoDap extends StatefulWidget {
  final bool gon;
  const NutUngHoDap({super.key, this.gon = false});
  static bool epDap = false;
  @override
  State<NutUngHoDap> createState() => _NutUngHoDapState();
}

class _NutUngHoDapState extends State<NutUngHoDap> with SingleTickerProviderStateMixin {
  static bool get _dungYen => !NutUngHoDap.epDap && Platform.environment.containsKey('FLUTTER_TEST');
  static const _cam = Color(0xFFF08A3C);
  static const _chu = Color(0xFF2A1606); // trên cam ≈ 8:1
  late final AnimationController _ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  // nhịp tim: to – co – to – nghỉ
  late final Animation<double> _co = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.28), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.28, end: 0.92), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.15), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 10),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 60),
  ]).animate(_ac);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tat = _dungYen || (MediaQuery.maybeDisableAnimationsOf(context) ?? false); // máy tắt hiệu ứng → tim đứng yên
    if (tat) {
      _ac.stop();
    } else if (!_ac.isAnimating) {
      _ac.repeat();
    }
  }

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tim = ScaleTransition(scale: _co, child: const Icon(Icons.favorite, color: _chu, size: 22));
    return Semantics(
      button: true,
      label: Chu.ungHo,
      child: Material(
        color: _cam,
        shape: const StadiumBorder(),
        child: InkWell(
          key: const Key('nutUngHoK'),
          customBorder: const StadiumBorder(),
          onTap: () => UngHo.moTrang(context, 'trang Video'),
          child: SizedBox(
            height: 40,
            width: widget.gon ? 40 : null,
            child: widget.gon
                ? Center(child: tim)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      tim,
                      const SizedBox(width: 6),
                      const Text(Chu.ungHo, style: TextStyle(color: _chu, fontWeight: FontWeight.w800, fontSize: 15)),
                    ])),
          ),
        ),
      ),
    );
  }
}
