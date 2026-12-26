import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'cau_hinh.dart' show kHopDen;
import 'chu.dart';
import 'hop_den.dart';
import 'hop_den_sheet.dart' show moHopDen;
import 'logo.dart';
import 'lui_trang.dart';
import 'phien_phat.dart' show khoaDieuHuong;
import 'ung_ho.dart' show NutUngHoDap;

class MayTinh {
  static bool bat = false;
  static bool dung(BuildContext c) => bat && MediaQuery.sizeOf(c).width >= 860;

  /// Trang đang chọn: 0 Video, 1 Clip, 2 Kênh, 3 Của tôi, 4 Dịch.
  static final chamLai = ValueNotifier<int>(0); // bấm lại đúng mục đang mở → về đầu trang
  static final tab = ValueNotifier<int>(0);
  static final toanMan = ValueNotifier<bool>(false);
  static final manTren = ValueNotifier<String>(''); // tên màn đang ở trên cùng ('tim' = màn tìm)

  /// App máy tính đặt: mở màn tìm, khung nổi.
  static VoidCallback moTim = () {};
  static VoidCallback? moKhungNoi;
  static bool Function() khungNoiMo = () => false; // cửa sổ nhỏ của Windows đang mở
  static String Function()? cauLive; // khác null = màn trực tiếp đang giữ trình phát; trả câu phụ đề cho cửa sổ nhỏ

  /// Khung nổi bấm video trước / sau.
  static VoidCallback videoTruoc = () {}, videoSau = () {};
  static const cot = 240.0; // bề rộng mong muốn của một ô video
  static int soCot(double rong) => (rong / cot).round().clamp(2, 8);

  /// Các câu vừa dịch khi dịch tiếng đang phát trong máy (mới nhất ở cuối, giữ 300 câu).
  static final cauDich = ValueNotifier<List<({String goc, String dich})>>(const []);
  static final ttDich = ValueNotifier<String>('');

  /// Khung hình đang vẽ của mpv (Windows đổi số khung mỗi khi video đổi cỡ).
  static final tex = ValueNotifier<int?>(null);

  /// Phím tắt của màn đang xem (màn phát gắn vào khi mở, gỡ khi đóng). Trả true = đã xử lý.
  static final List<bool Function(LogicalKeyboardKey k)> phim = [];
}

/// Hình của trình phát. PC10: trên Windows số khung đổi khi video bắt đầu có cỡ → giữ số lúc mở thì khung video đen, chỉ khung nổi có hình.
Widget hinhVideo(Key khoa, int tex) =>
    !MayTinh.bat ? Texture(key: khoa, textureId: tex) : ValueListenableBuilder<int?>(valueListenable: MayTinh.tex, builder: (_, v, __) => Texture(key: khoa, textureId: v ?? tex));

/// Theo dõi màn trên cùng để ẩn ô tìm trùng ở menu.
class QuanSatMay extends NavigatorObserver {
  // LuiTrang.hen: nút Trở về sáng / mờ theo đúng số màn đang mở (kể cả bảng, hộp thoại)
  void _dat() => WidgetsBinding.instance.addPostFrameCallback((_) => MayTinh.manTren.value = LuiTrang.tenTren);
  @override
  void didPush(Route<dynamic> r, Route<dynamic>? cu) {
    LuiTrang.them(r);
    LuiTrang.hen();
    _dat();
  }
  @override
  void didPop(Route<dynamic> r, Route<dynamic>? cu) {
    LuiTrang.bot(r);
    LuiTrang.hen();
    _dat();
  }
  @override
  void didRemove(Route<dynamic> r, Route<dynamic>? cu) {
    LuiTrang.bot(r);
    LuiTrang.hen();
    _dat();
  }
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    LuiTrang.doi(oldRoute, newRoute);
    LuiTrang.hen();
    _dat();
  }
}

/// Menu trên cùng.
class MenuTren extends StatelessWidget {
  final void Function(int i) khiChon;
  const MenuTren({super.key, required this.khiChon});
  static const cao = 60.0;
  static const _nen = Color(0xFF141416), _vien = Color(0xFF2A2A2E), _chu = Color(0xFFF2F2F2), _phu = Color(0xFFB8B8BE), _tim = Color(0xFFB48CFF);

  @override
  Widget build(BuildContext context) => Material(
        color: _nen,
        child: Container(
          key: const Key('menuTren'),
          height: cao,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _vien))),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Row(children: [
              const _NutLui(),
              const SizedBox(width: 14),
              const ClipOval(child: LogoVet(co: 30)),
              const SizedBox(width: 10),
              const Text(Chu.tenApp, style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: _chu)),
              const SizedBox(width: 22),
              Expanded(
                child: ListenableBuilder(
                  listenable: MayTinh.tab,
                  builder: (_, __) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final (i, ten) in const [(0, Chu.pcVideo), (1, Chu.kClip), (2, Chu.kKenh), (4, Chu.pcDich), (3, Chu.kCuaToi)])
                        Semantics(
                          selected: MayTinh.tab.value == i,
                          button: true,
                          child: InkWell(
                            key: Key('menuTren_$i'),
                            onTap: () => khiChon(i),
                            child: Container(
                              height: cao - 1,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: MayTinh.tab.value == i ? _tim : Colors.transparent), top: const BorderSide(width: 3, color: Colors.transparent))),
                              child: Text(ten, style: TextStyle(fontSize: 15, color: MayTinh.tab.value == i ? _chu : _phu, fontWeight: MayTinh.tab.value == i ? FontWeight.w700 : FontWeight.w500)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: MayTinh.manTren,
                builder: (_, m, __) => m == 'tim'
                    ? const SizedBox.shrink() // màn tìm đã có ô tìm riêng
                    : InkWell(
                        key: const Key('menuTrenTim'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HopDen.thaoTac('Menu trên: tìm video');
                          MayTinh.moTim();
                        },
                        child: Container(
                          width: switch (MediaQuery.sizeOf(context).width) { < 1000 => 130, < 1200 => 220, _ => 300 }, // cửa sổ hẹp: nhường chỗ cho 5 mục menu
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(color: MauNutMay.nen, borderRadius: BorderRadius.circular(12), border: Border.all(color: MauNutMay.vien)),
                          child: const Row(children: [Icon(Icons.search, size: 21, color: Color(0xFFD5D5DB)), SizedBox(width: 10), Flexible(child: Text(Chu.pcTimVideo, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontSize: 14.5, color: Color(0xFFD5D5DB))))]),
                        ),
                      ),
              ),
              Padding(padding: const EdgeInsets.only(left: 12), child: NutUngHoDap(gon: MediaQuery.sizeOf(context).width < 1200)),
              if (kHopDen) const _NutHopDen(),
            ]),
          ),
        ),
      );
}

/// Nút Trở về trang trước (lui_trang.dart). Luôn nằm một chỗ; không còn gì để lùi thì mờ đi, không biến mất.
class _NutLui extends StatelessWidget {
  const _NutLui();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: LuiTrang.co,
        builder: (_, co, __) => Semantics(
          button: true,
          enabled: co,
          label: Chu.quayLai,
          child: InkWell(
            key: const Key('menuTrenLui'),
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(12),
            onTap: co ? LuiTrang.lui : null,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: co ? MauNutMay.nen : null, borderRadius: BorderRadius.circular(12), border: Border.all(color: co ? MauNutMay.vien : const Color(0xFF3A3B40))),
              child: Icon(Icons.arrow_back_rounded, size: 23, color: co ? Colors.white : const Color(0xFF85858D)),
            ),
          ),
        ),
      );
}

class _NutHopDen extends StatefulWidget {
  const _NutHopDen();
  @override
  State<_NutHopDen> createState() => _NutHopDenState();
}

class _NutHopDenState extends State<_NutHopDen> {
  bool _dangMo = false; // menu nằm ngoài lớp mờ của bảng → bấm nhiều lần không được chồng bảng
  Future<void> _mo() async {
    final c = khoaDieuHuong.currentContext;
    if (_dangMo || c == null) return;
    _dangMo = true;
    try {
      await moHopDen(c);
    } finally {
      _dangMo = false;
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 12),
        child: InkWell(
          key: const Key('menuTrenHopDen'),
          borderRadius: BorderRadius.circular(12),
          onTap: _mo,
          child: Container(
            height: 40,
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(color: MauNutMay.nen, borderRadius: BorderRadius.circular(12), border: Border.all(color: MauNutMay.vien)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.bug_report_outlined, size: 21, color: Colors.white, semanticLabel: Chu.hopDen),
              if (MediaQuery.sizeOf(context).width >= 1200) const Padding(padding: EdgeInsets.only(left: 8, right: 4), child: Text(Chu.hopDen, style: TextStyle(fontSize: 14.5, color: Colors.white))),
            ]),
          ),
        ),
      );
}

/// Bảng chọn: điện thoại = bảng kéo lên như cũ; máy tính = khung gọn sát góc dưới phải của video ([neo]).
Future<T?> moBangMay<T>({required BuildContext context, required WidgetBuilder builder, bool useSafeArea = true, bool isScrollControlled = false, Color? backgroundColor, ShapeBorder? shape, bool showDragHandle = false, GlobalKey? neo}) {
  if (!MayTinh.dung(context)) {
    return showModalBottomSheet<T>(context: context, useSafeArea: useSafeArea, isScrollControlled: isScrollControlled, backgroundColor: backgroundColor, shape: shape, showDragHandle: showDragHandle ? true : null, builder: builder);
  }
  Rect? o;
  final r = neo?.currentContext?.findRenderObject();
  if (r is RenderBox && r.hasSize) o = r.localToGlobal(Offset.zero, ancestor: Navigator.of(context, rootNavigator: true).context.findRenderObject()) & r.size;
  return showDialog<T>(
    context: context,
    barrierColor: const Color(0x33000000),
    builder: (ctx) => LayoutBuilder(builder: (_, kt) {
      final khung = Material(
        key: const Key('bangMay'),
        color: backgroundColor ?? const Color(0xFF2A2B30),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        elevation: 12,
        child: MediaQuery.removePadding(context: ctx, removeBottom: true, removeTop: true, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: builder(ctx))),
      );
      if (o == null) return Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 440, maxHeight: kt.maxHeight - 48), child: khung));
      // PC4: khung hình thấp → bảng chỉ còn vài dòng, phải cuộn mới thấy hết: cho bảng tràn xuống dưới tới khi đủ cao 560
      final duoi = math.min((kt.maxHeight - o.bottom + 62).clamp(8.0, kt.maxHeight - 220), math.max(8.0, kt.maxHeight - 8 - 560)), phai = (kt.maxWidth - o.right + 12).clamp(8.0, kt.maxWidth - 440);
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(padding: EdgeInsets.only(right: phai, bottom: duoi), child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 420, maxHeight: kt.maxHeight - duoi - 8), child: khung)),
      );
    }),
  );
}

class MauNutMay {
  static const nen = Color(0xFF4A4B56); // nền nút thường, chữ trắng trên đó 7,7:1
  static const vien = Color(0xFFA8A9B4); // viền: 7,9:1 trên nền trang, 3,7:1 trên nền nút
  static const vienChon = Color(0xFFB48CFF); // đang chọn: viền tím logo 7,1:1
}

Color chuTrenNut(Color m) => switch (m.toARGB32()) {
        0xFF65B53F => const Color(0xFF9BDB7A), // xong
        0xFFF08A3C => const Color(0xFFFFB070), // đang dịch
        0xFFFF8A8E => const Color(0xFFFFA9AC), // lỗi
        _ => m,
      };

Color nenNut([Color? cu]) => MauNutMay.nen;
BorderSide vienNut({bool chon = false}) => BorderSide(color: chon ? MauNutMay.vienChon : MauNutMay.vien);
ShapeBorder hinhNut(double bo, {bool chon = false}) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(bo), side: vienNut(chon: chon));

/// Viền các ô chọn (chip) trong mọi trang .
ChipThemeData chipMay() => ChipThemeData(selectedColor: const Color(0xFF6A3FC0), side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: s.contains(WidgetState.selected) ? MauNutMay.vienChon : MauNutMay.vien)));

/// Lớp tối dưới nút nằm trên hình video: đậm đều suốt chỗ có nút rồi mới nhạt dần, để video nền trắng vẫn thấy rõ nút trắng.
Widget lopToi({required bool tren, required double cao}) => Positioned(
    left: 0,
    right: 0,
    top: tren ? 0 : null,
    bottom: tren ? null : 0,
    height: cao,
    child: IgnorePointer(
        child: DecoratedBox(
            key: Key(tren ? 'lopToiTren' : 'lopToiDuoi'),
            decoration: BoxDecoration(gradient: LinearGradient(begin: tren ? Alignment.topCenter : Alignment.bottomCenter, end: tren ? Alignment.bottomCenter : Alignment.topCenter, colors: const [Color(0xCC000000), Color(0x99000000), Color(0x00000000)], stops: const [0, 0.68, 1])))));
