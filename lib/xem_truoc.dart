import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'noi_video.dart' show NoiVideoState;

/// [chu] = ô đang được xem trước; [tex] = khung hình; [hien] = đã có hình.
///  XT7 khung hình phải nằm sẵn trên màn (dưới ảnh bìa) thì trình phát mới bắt đầu vẽ → đặt dưới trước, có hình mới đưa lên trên.
typedef TtXemTruoc = ({Object? chu, int? tex, bool hien, double tiLe});

abstract class MayXemTruoc {
  ValueListenable<TtXemTruoc> get tt;
  ValueListenable<double> get tien; // đã chạy bao nhiêu phần của video, 0–1
  void batDau(Object chu, String id);
  void thoi(Object chu);
}

class XemTruoc {
  static MayXemTruoc? may;
  static Duration cho = const Duration(milliseconds: 250);
  static final _id = RegExp(r'^https://i\d*\.ytimg\.com/(?:vi|vi_webp|an_webp)/([\w-]{11})/');
  static String? idTuAnh(String url) => _id.firstMatch(url)?.group(1);
}

/// Lớp phủ lên ảnh bìa.
class LopXemTruoc extends StatefulWidget {
  final String id;
  final Widget con;
  const LopXemTruoc({super.key, required this.id, required this.con});

  /// Khung hình của ô [chu]: chưa có hình thì nằm dưới ảnh bìa (XT7), có rồi thì lên trên.
  static Widget lop(TtXemTruoc t, Object chu, Widget bia) {
    final hinh = t.chu != chu || t.tex == null
        ? null
        : Positioned.fill(
            key: const ValueKey('hinh'),
            child: ColoredBox(
              key: t.hien ? const Key('dangXemTruoc') : null,
              color: Colors.black,
              child: ClipRect(child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: 360 * t.tiLe, height: 360, child: Texture(textureId: t.tex!)))),
            ),
          );
    return Stack(fit: StackFit.passthrough, children: [if (hinh != null && !t.hien) hinh, bia, if (hinh != null && t.hien) hinh]);
  }

  @override
  State<LopXemTruoc> createState() => _LopXemTruocState();
}

class _LopXemTruocState extends State<LopXemTruoc> {
  final _chu = Object();
  Timer? _hen;

  void _vao() {
    if (context.findAncestorStateOfType<NoiVideoState>() != null && (context.size?.width ?? 0) <= NoiVideoState.oTo) return;
    _hen?.cancel();
    _hen = Timer(XemTruoc.cho, () => XemTruoc.may?.batDau(_chu, widget.id));
  }

  void _ra() {
    _hen?.cancel();
    XemTruoc.may?.thoi(_chu);
  }

  @override
  void didUpdateWidget(LopXemTruoc cu) {
    super.didUpdateWidget(cu);
    if (cu.id != widget.id) scheduleMicrotask(_ra); // ô được dùng lại cho video khác; XT11: không báo vẽ lại ngay giữa lúc đang dựng màn
  }

  @override
  void dispose() {
    _hen?.cancel();
    final m = XemTruoc.may, c = _chu;
    scheduleMicrotask(() => m?.thoi(c)); // không báo vẽ lại ngay giữa lúc đang gỡ ô
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = XemTruoc.may;
    if (m == null) return widget.con;
    final cha = context.findAncestorStateOfType<NoiVideoState>();
    if (cha != null) {
      cha.anh = context; // ô nằm trong NoiVideo: hình hiện ở thẻ nổi, không phát trong ô nhỏ
    }
    return MouseRegion(
      opaque: false,
      onEnter: (_) => _vao(),
      onExit: (_) => _ra(),
      child: Listener(
        onPointerDown: (_) => _ra(), // bấm mở video: nhường mạng cho video chính
        child: ValueListenableBuilder<TtXemTruoc>(
          valueListenable: m.tt,
          child: KeyedSubtree(key: const ValueKey('bia'), child: widget.con),
          builder: (_, t, bia) => LopXemTruoc.lop(t, _chu, bia!),
        ),
      ),
    );
  }
}
