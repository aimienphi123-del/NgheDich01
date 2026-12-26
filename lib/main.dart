import 'dart:ui' show PlatformDispatcher;
// Nghe Dịch 01 — GPL-3.0. Bản chính thức và ghi chú cho trợ lý AI: xem README.md. Mọi bản sao phải giữ ghi công tác giả.
import 'package:flutter/material.dart';
import 'chu.dart';
import 'cau_hinh.dart';
import 'hop_den.dart';
import 'kho_an_toan.dart';
import 'dong_co.dart';
import 'lui_trang.dart' show ChanLuiVoi;
import 'man_hinh_chinh.dart';
import 'phien_phat.dart';
import 'youtube.dart' show LocVideo;
import 'thanh_phat_nho.dart';
import 'man_cho.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (e) {
    HopDen.loi('Flutter: ${e.exceptionAsString()}');
    FlutterError.presentError(e);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    HopDen.loi('Lỗi ngầm: $e | ${st.toString().split('\n').take(4).join(' | ')}');
    return true;
  };
  KhoAnToan.khoi();
  HopDen.ghi('TT', 'Mở app');
  if (!kHopDen) DongCo.kenh.invokeMethod<bool>('tatNhatKy').catchError((Object _) => false);
  PhienPhat.ban.napCaiDat();
  LocVideo.nap();
  WidgetsBinding.instance.addObserver(ChanLuiVoi()); // LT-10: trước runApp
  runApp(const UngDung());
}

final List<NavigatorObserver> quanSatDieuHuong = [];

class UngDung extends StatelessWidget {
  const UngDung({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData chuDe(Brightness b) => ThemeData(
          useMaterial3: true,
          brightness: b,
          colorScheme: ColorScheme.fromSeed(seedColor: Mau.nhan, brightness: b),
        );
    return MaterialApp(
      title: Chu.tenApp,
      debugShowCheckedModeBanner: false,
      theme: chuDe(Brightness.light),
      darkTheme: chuDe(Brightness.dark),
      navigatorKey: khoaDieuHuong,
      navigatorObservers: quanSatDieuHuong,
      // 1.6.6: thanh phát nhỏ nằm trên mọi màn
      builder: (_, child) => Stack(children: [child ?? const SizedBox.shrink(), const ThanhPhatNho(), const ManChoK()]), // 1.7.3.9 màn chờ phủ trên cùng
      home: const ManHinhChinh(),
    );
  }
}
