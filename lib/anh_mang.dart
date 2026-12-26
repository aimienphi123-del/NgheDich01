// 1.7.3.9 "Ảnh nhẹ hơn": ảnh từ mạng giải mã đúng cỡ đang hiện (không giải mã ảnh 1280px cho ô 160px).
//  AM1 cacheWidth = bề rộng ô × mật độ điểm ảnh → bớt bộ nhớ, cuộn mượt hơn
//  AM2 ô nhỏ (≤ 360 điểm ảnh thật) dùng bản ảnh bìa mqdefault (320×180, ~1/3 dung lượng hqdefault)
//  AM3 lỗi / đang tải → ô màu nền như cũ
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'xem_truoc.dart';

/// Đổi link ảnh bìa video sang bản nhỏ khi ô hiện nhỏ (AM2). Link khác giữ nguyên.
String anhVua(String url, double pxRong) {
  final m = RegExp(r'^(https://i\.ytimg\.com/vi(?:_webp)?/[\w-]{11}/)(hqdefault|sddefault|hq720|maxresdefault)\.(jpg|webp)').firstMatch(url);
  if (m == null || pxRong > 360) return url;
  return '${m.group(1)}mqdefault.jpg';
}

class AnhMang extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final Color nen;
  final bool choTai; // hiện ô màu trong lúc tải
  final Widget? khiLoi;
  final bool xemTruoc; // rê chuột là video chạy (xem_truoc.dart)
  const AnhMang(this.url, {super.key, this.fit = BoxFit.cover, required this.nen, this.choTai = true, this.khiLoi, this.xemTruoc = true});

  static bool tuThuLai = !Platform.environment.containsKey('FLUTTER_TEST');
  static ImageProvider Function(String url) nguon = NetworkImage.new;

  @override
  State<AnhMang> createState() => _AnhMangState();
}

class _AnhMangState extends State<AnhMang> {
  int _lan = 0;
  Timer? _hen;

  void _loi(Object e, ImageProvider anh) {
    if (!AnhMang.tuThuLai || _hen != null || _lan >= 6 || (e is NetworkImageLoadException && e.statusCode == 404)) return;
    _hen = Timer(Duration(seconds: (3 << _lan).clamp(3, 30)), () async {
      _hen = null;
      await anh.evict();
      if (mounted) setState(() => _lan++);
    });
  }

  @override
  void didUpdateWidget(AnhMang cu) {
    super.didUpdateWidget(cu);
    if (cu.url != widget.url) {
      _hen?.cancel();
      _hen = null;
      _lan = 0;
    }
  }

  @override
  void dispose() {
    _hen?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.xemTruoc && XemTruoc.may != null ? XemTruoc.idTuAnh(widget.url) : null;
    return id == null ? _anh(context) : LopXemTruoc(id: id, con: _anh(context));
  }

  Widget _anh(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
        final rong = c.maxWidth.isFinite ? c.maxWidth : 480.0;
        final px = (rong * dpr).clamp(64.0, 1440.0);
        final o = ColoredBox(color: widget.nen);
        final anh = ResizeImage(AnhMang.nguon(anhVua(widget.url, px)), width: px.round());
        return Image(
          key: ValueKey(_lan),
          image: anh,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, e, ___) {
            _loi(e, anh);
            return widget.khiLoi ?? o;
          },
          loadingBuilder: widget.choTai ? (_, w, p) => p == null ? w : o : null,
        );
      });
}
