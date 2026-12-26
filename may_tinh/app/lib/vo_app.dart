// VỎ APP MÁY TÍNH: menu trên + các màn dùng chung + thanh phát dưới. Phím tắt chung.
import 'dart:async';
import 'package:dich_song_ngu/bao_nhe.dart';
import 'package:dich_song_ngu/cau_hinh.dart';
import 'package:dich_song_ngu/chu.dart';
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/lui_trang.dart';
import 'package:dich_song_ngu/man_cho.dart';
import 'package:dich_song_ngu/man_hinh_chinh.dart';
import 'package:dich_song_ngu/man_hinh_youtube.dart' show ManHinhTim, chuDeToi;
import 'package:dich_song_ngu/may_tinh.dart';
import 'package:dich_song_ngu/phien_phat.dart';
import 'package:dich_song_ngu/thanh_phat_nho.dart';
import 'package:dich_song_ngu/trang_k.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import 'thanh_cua_so.dart';
import 'lenh_may.dart';

class VoApp extends StatefulWidget {
  const VoApp({super.key, this.lenh, this.manCho = true, this.thanhCuaSo = false});
  final LenhMay? lenh;
  final bool manCho, thanhCuaSo;
  @override
  State<VoApp> createState() => _VoAppState();
}

class _VoAppState extends State<VoApp> with WindowListener {
  Timer? _luu;
  @override
  void initState() {
    super.initState();
    ManHinhChinh.moVideoKhiMo = false; // trang Video là trang đầu, trang Dịch là một mục của menu
    if (widget.lenh != null) windowManager.addListener(this);
    HardwareKeyboard.instance.addHandler(_phim);
    MayTinh.moTim = _moTim;
    widget.lenh?.khiVe = ThanhPhatNho.moLaiMay;
    VoNhac.hien = (s) {
      final c = khoaDieuHuong.currentContext;
      if (c != null) baoNhe(c, s);
    };
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    HardwareKeyboard.instance.removeHandler(_phim);
    super.dispose();
  }

  // ---------- cửa sổ ----------
  void _nho() {
    _luu?.cancel();
    _luu = Timer(const Duration(milliseconds: 500), () async {
      if (await windowManager.isFullScreen() || await windowManager.isMinimized()) return;
      final p = await SharedPreferences.getInstance();
      final to = await windowManager.isMaximized();
      await p.setBool('cuaSoTo', to);
      if (to) return;
      final b = await windowManager.getBounds();
      await p.setStringList('cuaSo', ['${b.left}', '${b.top}', '${b.width}', '${b.height}']);
    });
  }

  @override
  void onWindowMoved() => _nho();
  @override
  void onWindowResized() => _nho();
  @override
  void onWindowMaximize() => _nho();
  @override
  void onWindowUnmaximize() => _nho();
  @override
  void onWindowClose() async {
    HopDen.ghi('TT', 'Đóng app');
    try {
      PhienPhat.ban.dong(); // ghi chỗ đang xem
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await widget.lenh?.tat().timeout(const Duration(seconds: 5));
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  // ---------- phím tắt ----------
  bool _phim(KeyEvent e) {
    if (e is KeyUpEvent) return false;
    final f = FocusManager.instance.primaryFocus?.context;
    if (f != null && f.findAncestorStateOfType<EditableTextState>() != null) return false; // đang gõ chữ
    final hk = HardwareKeyboard.instance;
    if (hk.isControlPressed || hk.isAltPressed || hk.isMetaPressed) return false;
    final k = e.logicalKey;
    if (e is KeyRepeatEvent && k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight && k != LogicalKeyboardKey.arrowUp && k != LogicalKeyboardKey.arrowDown) return false;
    for (final x in MayTinh.phim.reversed.toList()) {
      if (x(k)) return true;
    }
    if (k == LogicalKeyboardKey.slash) {
      _moTim();
      return true;
    }
    if (k == LogicalKeyboardKey.escape) {
      final n = khoaDieuHuong.currentState;
      if (n != null && n.canPop()) {
        n.maybePop();
        return true;
      }
    }
    return false;
  }

  void _moTim() {
    final n = khoaDieuHuong.currentState;
    if (n == null || MayTinh.manTren.value == 'tim') return;
    PhienPhat.ban.moDe(n, MaterialPageRoute<void>(settings: const RouteSettings(name: 'tim'), builder: (_) => Theme(data: chuDeToi(), child: const ManHinhTim()))); // 1.9.26 CHE: đang xem video → video xuống thanh nhỏ
  }

  void _chon(int i) {
    HopDen.thaoTac('Menu trên: $i');
    LuiTrang.ghiThe(MayTinh.tab.value, i); // LT-4: nhớ chỗ đang đứng để nút Trở về đưa về đúng đó
    final dangTren = MayTinh.tab.value == i && khoaDieuHuong.currentState?.canPop() == false;
    khoaDieuHuong.currentState?.popUntil((r) => r.isFirst);
    MayTinh.tab.value = i;
    if (dangTren) MayTinh.chamLai.value++;
  }

  late final _qs = QuanSatMay();
  late final OverlayEntry _lop = OverlayEntry(builder: _khung, maintainState: true);
  Widget? _con;

  Widget _khung(BuildContext context) => ValueListenableBuilder(
        valueListenable: MayTinh.toanMan,
        builder: (context, toan, _) {
          final mq = MediaQuery.of(context), tren = toan ? 0.0 : MenuTren.cao;
          return Column(children: [
            if (!toan) MenuTren(khiChon: _chon),
            Expanded(
              child: MediaQuery(
                data: mq.copyWith(size: Size(mq.size.width, (mq.size.height - tren).clamp(0, double.infinity))),
                child: ClipRect(child: Stack(children: [_con ?? const SizedBox.shrink(), if (!toan) const ThanhPhatNho()])),
              ),
            ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) {
    ThemeData chuDe(Brightness b) => ThemeData(useMaterial3: true, brightness: b, visualDensity: VisualDensity.standard, colorScheme: ColorScheme.fromSeed(seedColor: Mau.nhan, brightness: b));
    return MaterialApp(
      title: Chu.tenApp,
      debugShowCheckedModeBanner: false,
      theme: chuDe(Brightness.dark).copyWith(chipTheme: chipMay(), pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.windows: _KhungTrang(), TargetPlatform.linux: _KhungTrang()})),
      navigatorKey: khoaDieuHuong,
      navigatorObservers: [_qs],
      scrollBehavior: const _CuonMay(),
      builder: (_, child) {
        _con = child;
        WidgetsBinding.instance.addPostFrameCallback((_) => _lop.mounted ? _lop.markNeedsBuild() : null);
        final than = Stack(children: [Overlay(initialEntries: [_lop]), if (widget.manCho) const ManChoK()]);
        return Material(
          color: const Color(0xFF141416),
          child: widget.lenh == null && !widget.thanhCuaSo
              ? than
              : ValueListenableBuilder(
                  valueListenable: MayTinh.toanMan,
                  builder: (c, toan, _) {
                    final mq = MediaQuery.of(c), tren = toan ? 0.0 : ThanhCuaSo.cao;
                    return Column(children: [
                      SizedBox(height: tren, child: toan ? null : const ThanhCuaSo()),
                      Expanded(child: MediaQuery(data: mq.copyWith(size: Size(mq.size.width, (mq.size.height - tren).clamp(0, double.infinity))), child: than)),
                    ]);
                  }),
        );
      },
      home: const TrangK(),
    );
  }
}

/// Kéo bằng chuột cuộn được các hàng ngang.
class _CuonMay extends MaterialScrollBehavior {
  const _CuonMay();
  @override
  Set<PointerDeviceKind> get dragDevices => {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus};
}

/// Trang con (Đã tải, Giọng đọc, Cài đặt, Sổ tay…) giữ nội dung như điện thoại, gom vào giữa cho dễ đọc trên màn rộng.
/// Màn đang xem, tìm kiếm, kênh, trực tiếp dùng hết bề rộng.
class _KhungTrang extends PageTransitionsBuilder {
  const _KhungTrang();
  static const _rong = {'phat', 'live', 'tim', 'kenh', '/'};
  static const _toiDa = 1000.0;
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final mq = MediaQuery.of(context);
    final gom = !_rong.contains(route.settings.name) && mq.size.width > _toiDa;
    return FadeTransition(
      opacity: animation,
      child: gom
          ? ColoredBox(color: const Color(0xFF141416), child: Center(child: SizedBox(width: _toiDa, child: MediaQuery(data: mq.copyWith(size: Size(_toiDa, mq.size.height)), child: child))))
          : child,
    );
  }
}
