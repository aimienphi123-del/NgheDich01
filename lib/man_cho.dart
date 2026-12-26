import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'logo.dart';
import 'tai_khoan.dart';

const _nen = Color(0xFF141416), _chu = Color(0xFFF2F2F2), _vang = Color(0xFFFFC233), _mo = Color(0xFF8E8E96), _ray = Color(0xFF2A2A2E);
const kPhienBan = '1.9.28';
const kCoLogo = 120.0; // khớp biểu tượng màn chờ hệ thống (120dp giữa màn)
const kGiuMs = 2500, kMoMs = 250;

class ManChoK extends StatefulWidget {
  static bool epHien = false;
  const ManChoK({super.key});
  @override
  State<ManChoK> createState() => _ManChoKState();
}

class _ManChoKState extends State<ManChoK> with TickerProviderStateMixin {
  late final AnimationController _song = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final AnimationController _ten = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  late final AnimationController _ra = AnimationController(vsync: this, duration: const Duration(milliseconds: kMoMs));
  Timer? _hen;
  bool _xong = false;

  bool get _hien => ManChoK.epHien || !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    if (!_hien) {
      _xong = true;
      return;
    }
    _song.repeat();
    _ten.forward();
    // MC3: chạy nền, không chờ
    DongCo.kenh.invokeMethod<bool>('ytKhoiDong').catchError((Object e) {
      HopDen.loi('Khởi động thư viện video: $e');
      return false;
    });
    TaiKhoan.ban.nap(); // 1.7.6: kiểm phiên đăng nhập Google (chạy nền)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DongCo.kenh.invokeMethod<int>('tgMoApp').then((ms) {
        if (ms != null && ms > 0) HopDen.ghi('TT', 'Mở app: ${ms}ms từ lúc bấm biểu tượng tới khung đầu');
      }).catchError((Object _) {});
    });
    _hen = Timer(const Duration(milliseconds: kGiuMs), _ketThuc);
  }

  Future<void> _ketThuc() async {
    if (!mounted) return;
    await _ra.forward();
    if (!mounted) return;
    _song.stop();
    setState(() => _xong = true);
  }

  @override
  void dispose() {
    _hen?.cancel();
    _song.dispose();
    _ten.dispose();
    _ra.dispose();
    super.dispose();
  }

  Widget _vong(double lech) => AnimatedBuilder(
        animation: _song,
        builder: (_, __) {
          final t = (_song.value + lech) % 1.0;
          return Transform.scale(
            scale: 1 + 0.6 * t, // giống khung hình của biểu tượng hệ thống: bán kính 60 → 96
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _vang.withValues(alpha: 0.55 * (1 - t)), width: 2)),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    if (_xong) return const SizedBox.shrink();
    final tinh = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final duoi = MediaQuery.paddingOf(context).bottom;
    return FadeTransition(
      key: const Key('manCho'),
      opacity: ReverseAnimation(_ra),
      child: Material(
        color: _nen,
        child: Stack(alignment: Alignment.center, children: [
          // logo đúng giữa màn như biểu tượng hệ thống → chuyển cảnh không bị nhảy
          SizedBox(
            width: kCoLogo,
            height: kCoLogo,
            child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
              if (!tinh) _vong(0),
              if (!tinh) _vong(0.5),
              ClipOval(child: Image.asset(kLogo, width: kCoLogo, height: kCoLogo, fit: BoxFit.cover)),
            ]),
          ),
          Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.only(top: 2 * (96 + 30)), // tâm chữ cách tâm logo 126: ngay dưới vòng sóng lớn nhất (bán kính 96)
              child: FadeTransition(
                opacity: _ten,
                child: Text.rich(
                  const TextSpan(children: [TextSpan(text: 'Nghe Dịch '), TextSpan(text: '01', style: TextStyle(color: _vang))]),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: _chu, decoration: TextDecoration.none),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 96 + duoi,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                width: 120,
                height: 3,
                child: ColoredBox(
                  color: _ray,
                  child: tinh
                      ? null
                      : AnimatedBuilder(
                          animation: _song,
                          builder: (_, __) => FractionalTranslation(
                            translation: Offset(-1 + 3.5 * Curves.easeInOut.transform(_song.value), 0),
                            child: const FractionallySizedBox(widthFactor: 0.4, alignment: Alignment.centerLeft, child: ColoredBox(color: _vang)),
                          ),
                        ),
                ),
              ),
            ),
          ),
          Positioned(bottom: 56 + duoi, child: const Text(kPhienBan, style: TextStyle(fontSize: 12, color: _mo, decoration: TextDecoration.none))),
        ]),
      ),
    );
  }
}
