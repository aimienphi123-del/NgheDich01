import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SliverMultiBoxAdaptorParentData;
import 'anh_mang.dart';
import 'chu.dart';
import 'phien_phat.dart' show PhienPhat;
import 'thanh_phat_nho.dart' show ThanhPhatNho;
import 'trang_k.dart' show MauK;
import 'xem_truoc.dart';
import 'youtube.dart';

enum KieuNoi { ben, tai }

/// NV8: bọc quanh nút nằm trong ô video.
class NutTrongO extends StatelessWidget {
  final Widget child;
  const NutTrongO({super.key, required this.child});
  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onEnter: (_) => context.findAncestorStateOfType<NoiVideoState>()?._nghi(),
        onExit: (_) => context.findAncestorStateOfType<NoiVideoState>()?._vao(), // vẫn trong ô → chờ lại từ đầu; ra khỏi ô thì ô tự huỷ ngay sau đó
        child: child,
      );
}

class NoiVideo extends StatefulWidget {
  final VideoYt v;
  final KieuNoi kieu;
  final VoidCallback phat;
  final VoidCallback? menu; // chuột phải
  final Widget child;
  const NoiVideo({super.key, required this.v, required this.phat, required this.child, this.kieu = KieuNoi.ben, this.menu});
  @override
  State<NoiVideo> createState() => NoiVideoState();
}

class NoiVideoState extends State<NoiVideo> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static NoiVideoState? _mo;
  static final _dang = ValueNotifier<Object?>(null);
  static Timer? _henMo, _henTat;
  static NoiVideoState? _choMo;

  final _cua = OverlayPortalController();
  final _chu = Object();
  late final _dong = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), reverseDuration: const Duration(milliseconds: 120));
  BuildContext? anh; // ô ảnh bìa bên trong (LopXemTruoc báo lên)
  Rect _o = Rect.zero;
  Size _khung = Size.zero;
  ScrollPosition? _cuon;
  Animation<double>? _trang;
  bool _daLuu = false;

  bool get _co => XemTruoc.may != null && widget.v.id.length == 11 && !widget.v.id.startsWith('tep_');

  /// Ô vốn đã to (ảnh đầu trang, một cột) → phát ngay trong ô, không cần thẻ.
  static const oTo = 460.0;
  bool get _to => (anh?.mounted ?? false) && (anh!.size?.width ?? 0) > oTo;

  static bool _choVe = false;
  static void _huyMo() {
    _henMo?.cancel();
    _choVe = false;
  }

  void _hien() {
    _choVe = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _choVe && _choMo == this ? _hienThat() : null)
      ..ensureVisualUpdate();
  }

  /// Ô đã cuộn ra ngoài nhưng danh sách còn giữ lại (đang có hiệu ứng bấm) → không còn chỗ trên màn.
  bool get _ngoaiDs {
    for (RenderObject? o = context.findRenderObject(); o != null; o = o.parent) {
      final d = o.parentData;
      if (d is SliverMultiBoxAdaptorParentData && d.keptAlive) return true;
    }
    return false;
  }

  void _vao() {
    if (_to) return;
    _henTat?.cancel();
    if (_mo == this) {
      _huyMo();
      _dong.forward();
      return;
    }
    _huyMo();
    _choMo = this;
    _henMo = Timer(_mo != null ? const Duration(milliseconds: 90) : XemTruoc.cho, _hien);
  }

  void _nghi() {
    if (_choMo == this) _huyMo();
    if (_mo == this) _tatNgay();
  }

  void _ra() {
    if (_choMo == this) _huyMo();
    _henTat?.cancel();
    if (_mo != null) _henTat = Timer(const Duration(milliseconds: 160), () => _mo?.tat());
  }

  /// Chỗ thanh phát nhỏ đang chiếm ở đáy (NV7).
  static double get _day => PhienPhat.ban.coMini && !PhienPhat.ban.manMo && !ThanhPhatNho.noi.value ? 70 : 0;

  void _hienThat() {
    _choVe = false;
    if (!mounted || _ngoaiDs || !_co || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final a = (anh?.mounted ?? false ? anh! : context).findRenderObject(), k = Overlay.maybeOf(context)?.context.findRenderObject();
    if (a is! RenderBox || k is! RenderBox || !a.attached || !a.hasSize) return;
    _o = a.localToGlobal(Offset.zero, ancestor: k) & a.size;
    _khung = Size(k.size.width, k.size.height - _day);
    if (_khung.width < 320 || _khung.height < 240) return;
    if (_mo != this) _mo?._bo();
    _mo = this;
    _dang.value = _chu;
    _cuon = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    _cuon?.addListener(_tatNgay);
    _trang = ModalRoute.of(context)?.secondaryAnimation;
    _trang?.addStatusListener(_doiTrang);
    WidgetsBinding.instance.addObserver(this);
    _cua.show();
    _dong.forward(from: 0);
    XemTruoc.may!.batDau(_chu, widget.v.id);
    _docLuu();
  }

  Future<void> _docLuu() async {
    final co = (await KhoRieng.xemSau()).any((x) => x.id == widget.v.id);
    if (mounted && co != _daLuu) setState(() => _daLuu = co);
  }

  /// Gỡ thẻ của ô này, không đụng tới trạng thái chung (thẻ khác thay vào ngay).
  void _bo() {
    _cuon?.removeListener(_tatNgay);
    _trang?.removeStatusListener(_doiTrang);
    _cuon = _trang = null;
    WidgetsBinding.instance.removeObserver(this);
    XemTruoc.may?.thoi(_chu);
    if (mounted && _cua.isShowing) _cua.hide();
  }

  void _tatNgay() {
    _huyMo();
    _henTat?.cancel();
    if (_mo != this) return;
    _mo = null;
    _dang.value = null;
    _bo();
  }

  void tat() {
    if (_mo != this || !mounted) return;
    XemTruoc.may?.thoi(_chu);
    _dang.value = null;
    _dong.reverse().whenComplete(() {
      if (mounted && _mo == this && _dong.isDismissed) _tatNgay();
    });
  }

  void _doiTrang(AnimationStatus s) {
    if (s != AnimationStatus.dismissed) _tatNgay();
  }

  @override
  void didChangeMetrics() => _tatNgay();

  void _phat() {
    _tatNgay();
    widget.phat();
  }

  Future<void> _luu() async {
    final co = await KhoRieng.doiXemSau(widget.v);
    if (mounted) setState(() => _daLuu = co);
  }

  @override
  void didUpdateWidget(NoiVideo cu) {
    super.didUpdateWidget(cu);
    if (cu.v.id != widget.v.id && _mo == this) scheduleMicrotask(_tatNgay); // ô được dùng lại cho video khác
  }

  @override
  void dispose() {
    if (_choMo == this) {
      _huyMo();
      _choMo = null;
    }
    if (_mo == this) {
      _mo = null;
      _henTat?.cancel();
      _cuon?.removeListener(_tatNgay);
      _trang?.removeStatusListener(_doiTrang);
      WidgetsBinding.instance.removeObserver(this);
      final m = XemTruoc.may, c = _chu;
      scheduleMicrotask(() {
        m?.thoi(c); // không báo vẽ lại ngay giữa lúc đang gỡ ô
        if (_dang.value == c) _dang.value = null;
      });
    }
    _dong.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_co) return widget.child;
    return OverlayPortal(
      controller: _cua,
      overlayChildBuilder: _the,
      child: MouseRegion(
        opaque: false,
        onEnter: (_) => _vao(),
        onExit: (_) => _ra(),
        child: Listener(
          onPointerDown: (_) => _tatNgay(), // bấm mở video: nhường mạng cho video chính
          child: ValueListenableBuilder<Object?>(
            valueListenable: _dang,
            child: widget.child,
            builder: (_, d, c) => AnimatedOpacity(opacity: d == null || d == _chu ? 1 : 0.38, duration: const Duration(milliseconds: 180), child: c),
          ),
        ),
      ),
    );
  }

  Widget _the(BuildContext context) {
    const le = 12.0;
    final ben = widget.kieu == KieuNoi.ben, chu = MediaQuery.textScalerOf(context).scale(15) / 15;
    var w = ben ? (_o.width * 1.5).clamp(420.0, 640.0) : 380.0;
    w = math.max(260, math.min(w, math.min(_khung.width - le * 2, (_khung.height - le * 2 - 78 - 70 * chu) * 16 / 9)));
    double x;
    var phai = true;
    if (ben) {
      x = _o.right + 14;
      if (x + w > _khung.width - le) {
        phai = false;
        x = _o.left - w - 14;
        if (x < le) x = _o.center.dx - w / 2;
      }
    } else {
      x = _o.left - 4;
    }
    x = x.clamp(le, math.max(le, _khung.width - w - le));
    final goc = ben ? Alignment(phai ? -1 : 1, 0) : Alignment(((_o.center.dx - x) / w * 2 - 1).clamp(-1, 1), -0.35);
    final cham = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _ChoDat(x, ben ? null : _o.center.dy - w * 9 / 32, _o.center.dy, le, _khung.height),
        child: AnimatedBuilder(
          animation: _dong,
          builder: (_, c) {
            final t = cham ? 1.0 : const Cubic(.2, 1.25, .35, 1).transform(_dong.value), s0 = ben ? .9 : math.min(.9, _o.width / w);
            return Opacity(opacity: math.min(1, _dong.value * 3), child: Transform.scale(scale: s0 + (1 - s0) * t, alignment: goc, child: c));
          },
          child: SizedBox(width: w, child: _noiDung()),
        ),
      ),
    );
  }

  Widget _noiDung() {
    final v = widget.v, phu = [v.kenh, xemVaLuc(v)].where((s) => s.isNotEmpty).join(' · ');
    return MouseRegion(
      onEnter: (_) => _vao(),
      onExit: (_) => _ra(),
      child: Listener(
        onPointerSignal: (e) {
          if (e is! PointerScrollEvent) return;
          final c = _cuon;
          _tatNgay();
          c?.pointerScroll(e.scrollDelta.dy);
        },
        child: Material(
          key: const Key('theNoi'),
          color: MauK.the2,
          elevation: 18,
          shadowColor: Colors.black,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFF5A5C68))),
          child: InkWell(
            onTap: _phat,
            onSecondaryTap: widget.menu == null
                ? null
                : () {
                    _tatNgay();
                    widget.menu!();
                  },
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(aspectRatio: 16 / 9, child: _hinh()),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (v.ten.isNotEmpty)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Text(v.ten, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: MauK.chu))),
                      if (widget.kieu == KieuNoi.tai && widget.menu != null)
                        SizedBox(
                          width: 34,
                          height: 26,
                          child: IconButton(
                            key: const Key('noiMenu'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(width: 34, height: 26),
                            color: MauK.chu,
                            icon: const Icon(Icons.more_vert, size: 22, semanticLabel: Chu.them),
                            onPressed: () {
                              _tatNgay();
                              widget.menu!();
                            },
                          ),
                        ),
                    ]),
                  if (phu.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(phu, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: MauK.phu))),
                  SizedBox(height: v.ten.isEmpty && phu.isEmpty ? 0 : 12),
                  Row(children: [
                    Expanded(child: _nut(const Key('noiPhat'), Icons.play_arrow_rounded, Chu.noiPhat, true, _phat)),
                    const SizedBox(width: 10),
                    Expanded(child: _nut(const Key('noiXemSau'), _daLuu ? Icons.check_rounded : Icons.schedule_rounded, _daLuu ? Chu.kDaLuu : Chu.kXemSau, false, _luu)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _nut(Key k, IconData i, String s, bool chinh, VoidCallback f) => FilledButton(
        key: k,
        onPressed: f,
        style: FilledButton.styleFrom(
          backgroundColor: chinh ? MauK.chu : const Color(0xFF3A3B44),
          foregroundColor: chinh ? MauK.nen : MauK.chu,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(i, size: 21), const SizedBox(width: 7), Text(s, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))])),
      );

  Widget _hinh() {
    final m = XemTruoc.may, v = widget.v;
    return ColoredBox(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        if (m != null)
          ValueListenableBuilder<TtXemTruoc>(
            valueListenable: m.tt,
            child: Stack(key: const ValueKey('bia'), fit: StackFit.expand, children: [
              AnhMang(v.anhNho, nen: MauK.the2, xemTruoc: false),
              AnhMang('https://i.ytimg.com/vi/${v.id}/hq720.jpg', nen: Colors.transparent, choTai: false, xemTruoc: false),
            ]),
            builder: (_, t, bia) => LopXemTruoc.lop(t, _chu, bia!),
          ),
        if (v.giay > 0)
          Positioned(
              right: 8,
              bottom: 12,
              child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xD0000000), borderRadius: BorderRadius.circular(4)),
                  child: Text(doDai(v.giay), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)))),
        if (m != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 4,
            child: ValueListenableBuilder<TtXemTruoc>(
              valueListenable: m.tt,
              builder: (_, t, __) => t.chu != _chu || !t.hien
                  ? const SizedBox.shrink()
                  : ColoredBox(
                      color: const Color(0x59FFFFFF),
                      child: ValueListenableBuilder<double>(valueListenable: m.tien, builder: (_, p, __) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: p.clamp(0.0, 1.0), child: const ColoredBox(color: MauK.tienDo)))),
            ),
          ),
      ]),
    );
  }
}

/// NV1: đặt thẻ theo cỡ thật của nó, luôn nằm trọn trong cửa sổ.
class _ChoDat extends SingleChildLayoutDelegate {
  final double x, giua, le, cao;
  final double? y; // null = căn giữa theo ô
  const _ChoDat(this.x, this.y, this.giua, this.le, this.cao);
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();
  @override
  Offset getPositionForChild(Size s, Size con) => Offset(x, (y ?? giua - con.height / 2).clamp(le, math.max(le, cao - con.height - le)));
  @override
  bool shouldRelayout(_ChoDat c) => c.x != x || c.y != y || c.giua != giua || c.cao != cao;
}
