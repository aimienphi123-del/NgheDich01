// Nối các màn dùng chung với phần máy tính mà KHÔNG sửa chúng: chặn đúng 3 kênh nhắn của Flutter.
//  - 'dich_song_ngu/dong_co' (kênh lõi Android) → lõi máy tính / trình phát mpv
//  - 'flutter/platform' đổi chế độ toàn màn → cửa sổ toàn màn hình thật
//  - 'flutter/assets' → tài nguyên nằm trong gói dich_song_ngu
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

typedef XuLyLenh = Future<Object?> Function(String ten, Map<String, Object?> ts);

class RangBuocMay extends WidgetsFlutterBinding {
  static late TruyenTin tin;
  static WidgetsBinding khoi() {
    RangBuocMay();
    return WidgetsBinding.instance;
  }

  @override
  BinaryMessenger createBinaryMessenger() => tin = TruyenTin(super.createBinaryMessenger());
}

class TruyenTin implements BinaryMessenger {
  TruyenTin(this.goc);
  final BinaryMessenger goc;
  static const kenhLoi = 'dich_song_ngu/dong_co';
  static const _ma = StandardMethodCodec();
  static const _maJ = JSONMethodCodec();
  XuLyLenh? loi;
  void Function(bool toanMan)? toanMan;
  final Map<String, MessageHandler> _nghe = {};

  /// Lõi chủ động báo giao diện (vd có link mới).
  Future<void> bao(String ten, [Object? a]) async => _nghe[kenhLoi]?.call(_ma.encodeMethodCall(MethodCall(ten, a)));

  @override
  Future<ByteData?>? send(String kenh, ByteData? tin) {
    if (kenh == kenhLoi && tin != null) return _guiLoi(tin);
    if (kenh == 'flutter/assets' && tin != null) {
      final k = utf8.decode(Uint8List.sublistView(tin));
      if (k.startsWith('assets/')) return goc.send(kenh, ByteData.sublistView(utf8.encode('packages/dich_song_ngu/$k')));
    }
    if (kenh == 'flutter/platform' && tin != null) {
      final c = _maJ.decodeMethodCall(tin);
      if (c.method == 'SystemChrome.setEnabledSystemUIMode') {
        toanMan?.call('${c.arguments}'.contains('immersive'));
        return Future.value(_maJ.encodeSuccessEnvelope(null));
      }
    }
    return goc.send(kenh, tin);
  }

  Future<ByteData?> _guiLoi(ByteData tin) async {
    final c = _ma.decodeMethodCall(tin);
    final x = loi;
    if (x == null) return null;
    try {
      final a = c.arguments;
      return _ma.encodeSuccessEnvelope(await x(c.method, a is Map ? a.map((k, v) => MapEntry('$k', v)) : const {}));
    } catch (e) {
      return _ma.encodeErrorEnvelope(code: 'loi', message: '$e');
    }
  }

  @override
  void setMessageHandler(String kenh, MessageHandler? x) {
    if (kenh == kenhLoi) {
      x == null ? _nghe.remove(kenh) : _nghe[kenh] = x;
      return;
    }
    goc.setMessageHandler(kenh, x);
  }

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(String kenh, ByteData? tin, ui.PlatformMessageResponseCallback? tra) => goc.handlePlatformMessage(kenh, tin, tra);
}

/// Ảnh và tệp đi kèm nằm trong gói dich_song_ngu: 'assets/x' → 'packages/dich_song_ngu/assets/x'.
class GoiTaiNguyen extends PlatformAssetBundle {
  static String _k(String k) => k.startsWith('assets/') ? 'packages/dich_song_ngu/$k' : k;
  @override
  Future<ByteData> load(String key) => super.load(_k(key));
  @override
  Future<ui.ImmutableBuffer> loadBuffer(String key) => super.loadBuffer(_k(key));
}
