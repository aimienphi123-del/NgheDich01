// NGHE DỊCH 01 — BẢN MÁY TÍNH. Chạy chung màn hình với bản điện thoại (gói dich_song_ngu), chỉ đổi bố cục (lib/may_tinh.dart).
//  C1 mở app lần hai → đưa cửa sổ đang mở lên trước, không chạy hai bản     C2 bấm ✕ → ghi chỗ đang xem rồi tắt cả lõi, khung nổi
//  C3 nhớ cỡ và chỗ cửa sổ                                                  C4 thu cửa sổ xuống vẫn phát tiếp
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dich_song_ngu/cau_hinh.dart';
import 'package:dich_song_ngu/chu.dart';
import 'package:dich_song_ngu/hop_den.dart';
import 'package:dich_song_ngu/kho_an_toan.dart';
import 'package:dich_song_ngu/khung_phat_goc.dart' show KhungPhatTuDong;
import 'package:dich_song_ngu/may_tinh.dart';
import 'package:dich_song_ngu/phien_phat.dart';
import 'package:dich_song_ngu/youtube.dart' show LocVideo;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import 'kho_cai_dat.dart';
import 'khung_noi.dart';
import 'lenh_may.dart';
import 'rang_buoc.dart';
import 'trinh_phat_may.dart';
import 'vo_app.dart';

const _congMotBan = 47811;

Future<void> main(List<String> thamSo) async {
  TrinhPhatMay.phanCung = !thamSo.contains('--ve-mem'); // máy không có card hình (runner Windows báo)
  final args = [for (final a in thamSo) if (a != '--ve-mem') a];
  if (args.length == 4 && args[0] == '--khung-noi') return chayKhungNoi(args[1], int.parse(args[2]), args[3]);
  final ServerSocket? cua = await ServerSocket.bind(InternetAddress.loopbackIPv4, _congMotBan).then<ServerSocket?>((s) => s, onError: (Object _) => null);
  if (cua == null) {
    try {
      final s = await Socket.connect(InternetAddress.loopbackIPv4, _congMotBan, timeout: const Duration(seconds: 2));
      s.writeln('nghe-dich-01 ${args.firstOrNull ?? ''}');
      final d = await utf8.decoder.bind(s).first.timeout(const Duration(seconds: 2), onTimeout: () => '');
      if (d.startsWith('co')) exit(0);
    } catch (_) {} // cổng bị app khác giữ → cứ chạy bình thường
  }
  RangBuocMay.khoi();
  await KhoCaiDat.khoi();
  KhoAnToan.khoi();
  MediaKit.ensureInitialized();
  await windowManager.ensureInitialized();
  FlutterError.onError = (e) {
    HopDen.loi('Flutter: ${e.exceptionAsString()}');
    FlutterError.presentError(e);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (e, st) {
    HopDen.loi('Lỗi ngầm: $e | ${st.toString().split('\n').take(4).join(' | ')}');
    return true;
  };
  final lenh = LenhMay();
  await lenh.khoi(tatNhatKy: !kHopDen);
  cua?.listen((s) => utf8.decoder.bind(s).listen((d) {
        if (!d.startsWith('nghe-dich-01')) return s.destroy();
        s.write('co');
        s.flush().whenComplete(s.destroy);
        lenh.hienCuaSo();
        final link = d.substring(12).trim();
        if (link.isNotEmpty) lenh.moNgoai(link);
      }, onError: (Object _) {}));
  final p = await SharedPreferences.getInstance();
  final luu = p.getStringList('cuaSo')?.map(double.tryParse).whereType<double>().toList();
  await windowManager.waitUntilReadyToShow(
      WindowOptions(size: luu?.length == 4 ? Size(luu![2], luu[3]) : const Size(1360, 820), minimumSize: const Size(880, 460), center: luu?.length != 4, title: Chu.tenApp, titleBarStyle: TitleBarStyle.hidden, backgroundColor: const Color(0xFF141416)), () async {
    if (luu?.length == 4 && luu![0] > -200 && luu[1] > -20) await windowManager.setPosition(Offset(luu[0], luu[1]));
    if (p.getBool('cuaSoTo') ?? false) await windowManager.maximize();
    await windowManager.show();
    await windowManager.focus();
  });
  await windowManager.setPreventClose(true);
  MayTinh.bat = true;
  KhungPhatTuDong.coChinhThuc = false;
  // C4 + NM (1.9.26): cửa sổ thu xuống thì Flutter ngừng vẽ, màn mới không dựng được → đổi bài ngay ở trình phát, mở cửa sổ lên màn mới theo.
  //  Trước để `false`: nghe nhạc mà thu cửa sổ xuống thì hết bài là đứng im tới khi mở lại.
  PhienPhat.dangChayNen = () => !SchedulerBinding.instance.framesEnabled;
  PhienPhat.ban.napCaiDat();
  LocVideo.nap();
  if (Platform.environment['NGHEDICH_THU'] != null) {
    Timer.periodic(const Duration(seconds: 1), (_) async => File(Platform.environment['NGHEDICH_THU']!).writeAsStringSync('${HopDen.dong.join('\n')}\n=== LÕI\n${await lenh.loi.goi('nhatKy')}\n'));
  }
  if (args.isNotEmpty) Timer(const Duration(seconds: 2), () => lenh.moNgoai(args.first));
  Timer(const Duration(milliseconds: 1500), lenh.phat.chuanBi); // nạp trình phát trước, bấm video đầu tiên không phải chờ
  runApp(DefaultAssetBundle(bundle: GoiTaiNguyen(), child: VoApp(lenh: lenh)));
}
