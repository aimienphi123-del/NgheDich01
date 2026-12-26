import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'chu.dart';
import 'co_man.dart';
import 'dem_tiep.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'loi_phat.dart';
import 'lui_trang.dart';
import 'may_tinh.dart';
import 'man_hinh_phat.dart';
import 'man_hinh_youtube.dart' show MauYt;
import 'phien_phat.dart';

class ThanhPhatNho extends StatelessWidget {
  const ThanhPhatNho({super.key});
  /// T4: chiều cao thanh thẻ dưới của trang YouTube K (0 = không có).
  static final chanDuoi = ValueNotifier<double>(0);
  /// 1.9.8: phần mép dưới đang bị thanh thẻ + thanh phát nhỏ chiếm (để thông báo nhẹ nằm ngay trên, không bị che).
  static double get chiemDuoi {
    final p = PhienPhat.ban, cd = chanDuoi.value;
    final coMini = p.coMini && p.video != null && p.khung != null && !DongCo.dangThuNho.value && !noi.value;
    return coMini ? (cd > 0 ? cd + 62 : 78) : cd;
  }
  /// 1.9.15 TD1: nghe để màn tự chừa chỗ khi thanh phát nhỏ hiện / ẩn.
  static Listenable get thayDoi => Listenable.merge([PhienPhat.ban, DongCo.dangThuNho, chanDuoi, noi]);
  /// Mục 11: dạng khung nổi + vị trí (góc trên trái) + chiều rộng. null = chưa đặt (mặc định góc dưới phải).
  static final noi = ValueNotifier<bool>(false);
  static final viTri = ValueNotifier<Offset?>(null);
  static final rong = ValueNotifier<double>(200);
  static bool _doiCo = false;
  static Route<void>? _vuaMo;

  /// Máy tính: khung nổi bấm "Trở về app".
  static void moLaiMay() {
    if (PhienPhat.ban.manMo) return;
    const ThanhPhatNho()._moLai();
  }

  void _moLai() {
    final p = PhienPhat.ban;
    final v = p.video;
    final nav = khoaDieuHuong.currentState;
    if (v == null || nav == null) return;
    if (p.manMo || (_vuaMo?.isActive ?? false) && _vuaMo!.isCurrent) return;
    HopDen.thaoTac('Chạm thanh phát nhỏ → mở lại ${v.id}');
    nav.push(_vuaMo = MaterialPageRoute<void>(settings: const RouteSettings(name: 'phat'), builder: (_) => ManHinhPhat(pd: p.pd?.id == v.id ? p.pd! : PhuDeVideo(id: v.id, ten: v.ten), /* 1.9.9 HD1: phụ đề phải đúng video đang ở thanh nhỏ */ batDauMs: p.ms, goc: p.goc, dich: p.dich, video: v)));
    LuiTrang.ghiVideo(null, _vuaMo!, v, goc: p.goc, dich: p.dich); // LT-9
  }

  void _tat() {
    HopDen.thaoTac('Tắt video ở thanh phát nhỏ');
    PhienPhat.ban.dong();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([PhienPhat.ban, DongCo.dangThuNho, chanDuoi, noi, viTri, rong]),
        builder: (context, _) {
          final p = PhienPhat.ban;
          final v = p.video;
          final kh = p.khung;
          if (!p.coMini || v == null || kh == null || DongCo.dangThuNho.value) return const SizedBox.shrink();
          final t = p.them;
          final dangChay = t?.dangChay ?? true;
          final tong = v.giay * 1000;
          final cau = p.cauTai(p.ms);
          final duoi = MediaQuery.paddingOf(context).bottom;
          final cd = chanDuoi.value;
          final ben = cd > 0 && CoMan.thanhBen(context);
          if (noi.value) return _khungNoi(context, p, kh, t, dangChay);
          final hep = MediaQuery.sizeOf(context).width < 600, ratHep = MediaQuery.sizeOf(context).width < 380; // máy hẹp: ảnh và nút gọn lại, nhường chỗ cho tên video
          // không dùng tooltip: thanh nằm ngoài Navigator nên không có Overlay
          Widget nut(String khoa, IconData ic, String nhan, VoidCallback? bam, {double? rong, double cao = 44, double co = 24}) => SizedBox(
                width: rong ?? (ratHep ? 36 : 40),
                height: cao,
                child: IconButton(
                    key: Key(khoa), padding: EdgeInsets.zero, constraints: const BoxConstraints(), color: MauYt.chu, disabledColor: const Color(0xFF6E6E76), icon: Icon(ic, size: co, semanticLabel: nhan), onPressed: bam),
              );
          void moNoi() {
            HopDen.thaoTac('Thanh nhỏ → khung nổi');
            final may = MayTinh.moKhungNoi; // máy tính: khung nổi thật của Windows, luôn trên cùng
            may != null ? may() : noi.value = true;
          }

          return Positioned(
            left: MayTinh.bat ? 0 : ben ? 85 + MediaQuery.paddingOf(context).left : (cd > 0 ? 0 : 8),
            right: MayTinh.bat || cd > 0 ? 0 : 8,
            bottom: MayTinh.bat || ben ? duoi : (cd > 0 ? duoi + cd : duoi + 8),
            height: cd > 0 ? 62 : 70,
            child: Dismissible(
              key: ValueKey('mini_${v.id}'),
              onDismissed: (_) => _tat(),
              // T9 (1.9.15 vòng B): chữ máy 1,6–2 lần → hai dòng chữ cao hơn thanh (cao cố định) → tràn 7–24 điểm. Thanh nhỏ giữ chữ tối đa 1,3 lần.
              child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Material(
                key: const Key('thanhPhatNho'),
                color: MauYt.the,
                elevation: 8,
                borderRadius: BorderRadius.circular(MayTinh.bat || cd > 0 ? 0 : 14),
                clipBehavior: Clip.antiAlias,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  LinearProgressIndicator(value: tong > 0 ? (p.ms / tong).clamp(0.0, 1.0) : 0, minHeight: 2, backgroundColor: MauYt.vach, color: const Color(0xFF65B53F)), // = MauK.tienDo (1.7.6)
                  InkWell(
                    onTap: _moLai,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(6, cd > 0 ? 3 : 6, 2, cd > 0 ? 3 : 6), // thanh liền mép cao 62 = 2 vạch + 54 ảnh + 6
                      child: Row(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(width: ratHep ? 76 : 96, height: ratHep ? 43 : 54, child: ColoredBox(color: Colors.black, child: Stack(fit: StackFit.expand, children: [
                            Center(child: kh.khung()),
                            if (p.sapTiep != null)
                              DemTiepNho(v: p.sapTiep!, conMs: p.conDemMs, phat: p.phatTiepNgay)
                            else if (dangChoPhat(p.loiPhat))
                              LopLoiNho(loi: p.loiPhat),
                          ]))),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text(p.sapTiep?.ten ?? (v.ten.isEmpty ? Chu.manVideo : v.ten), key: const Key('miniTen'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: MauYt.chu)),
                            const SizedBox(height: 3),
                            if (p.sapTiep != null || p.loiPhat.isNotEmpty) // 1.9.26: đang đếm 5 giây / chờ mạng / không phát được
                              Text(p.sapTiep != null ? Chu.phatTiepTheo : chuBaoPhat(p.loiPhat), key: const Key('miniBao'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: MauYt.chu))
                            else
                            Text(cau.isNotEmpty ? cau : v.kenh, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: cau.isNotEmpty ? const Color(0xFFFFD84D) : MauYt.chuPhu)),
                          ]),
                        ),
                        if (p.sapTiep != null)
                          TextButton(key: const Key('miniHuy'), style: TextButton.styleFrom(foregroundColor: MauYt.chu, minimumSize: const Size(56, 44), padding: const EdgeInsets.symmetric(horizontal: 10)), onPressed: p.huyPhatTiep, child: const Text(Chu.huy, style: TextStyle(fontWeight: FontWeight.w600)))
                        else if (t != null) ...[
                          // 1.9.27: bài trước · phát · bài sau
                          nut('miniTruoc', Icons.skip_previous_rounded, Chu.videoTruoc, p.luiTruoc),
                          if (canThuLai(p.loiPhat))
                            nut('miniThuLai', Icons.refresh_rounded, Chu.thuLai, p.thuLai)
                          else
                            nut('miniChay', dangChay ? Icons.pause_rounded : Icons.play_arrow_rounded, dangChay ? Chu.tamDung : Chu.tiepTuc, () {
                              HopDen.thaoTac(dangChay ? 'Thanh nhỏ: tạm dừng' : 'Thanh nhỏ: phát tiếp');
                              t.chay(!dangChay);
                              p.baoDoi();
                            }, co: 28),
                          nut('miniSau', Icons.skip_next_rounded, Chu.videoKe, p.coSau ? p.sangKe : null),
                        ],
                        // điện thoại: hai nút phụ xếp chồng ở mép phải để tên video còn đủ chỗ; màn rộng thì nằm ngang như cũ
                        if (hep)
                          Column(mainAxisSize: MainAxisSize.min, children: [
                            nut('miniTat', Icons.close, Chu.tatVideo, _tat, rong: ratHep ? 34 : 38, cao: 27, co: 20),
                            nut('miniNoi', Icons.picture_in_picture_outlined, Chu.khungNoi, moNoi, rong: ratHep ? 34 : 38, cao: 27, co: 17),
                          ])
                        else ...[
                          nut('miniNoi', Icons.picture_in_picture_outlined, Chu.khungNoi, moNoi, co: 20),
                          nut('miniTat', Icons.close, Chu.tatVideo, _tat, rong: 44),
                        ],
                      ]),
                    ),
                  ),
                ]),
              )),
            ),
          );
        },
      );

  /// Mục 11: khung video nổi — kéo để di chuyển, kéo góc dưới phải để đổi cỡ.
  Widget _khungNoi(BuildContext context, PhienPhat p, dynamic kh, dynamic t, bool dangChay) {
    final mq = MediaQuery.of(context);
    final tren = mq.padding.top + 8, duoi = mq.padding.bottom + chanDuoi.value + 8;
    final vuaNgang = mq.size.width - 16, vuaDoc = (mq.size.height - tren - duoi) * 16 / 9;
    final w = math.max(80.0, math.min(rong.value.clamp(140.0, 340.0), math.min(vuaNgang, vuaDoc)));
    final h = w * 9 / 16;
    Offset ghim(Offset o) => Offset(o.dx.clamp(8.0, math.max(8.0, mq.size.width - w - 8)), o.dy.clamp(tren, math.max(tren, mq.size.height - h - duoi)));
    final vt = ghim(viTri.value ?? Offset(mq.size.width - w - 12, mq.size.height - h - duoi - 8));
    return Positioned(
      left: vt.dx,
      top: vt.dy,
      width: w,
      height: h,
      child: GestureDetector(
        key: const Key('khungNoi'),
        // một bộ bắt cử chỉ: bắt đầu kéo ở góc dưới phải (40px) = đổi cỡ, chỗ khác = di chuyển
        onPanStart: (d) => _doiCo = d.localPosition.dx > w - 40 && d.localPosition.dy > h - 40,
        onPanUpdate: (d) {
          if (_doiCo) {
            rong.value = (rong.value.clamp(140.0, 340.0) + d.delta.dx).clamp(140.0, 340.0);
          } else {
            viTri.value = ghim((viTri.value ?? vt) + d.delta);
          }
        },
        onPanEnd: (_) {
          if (_doiCo) HopDen.thaoTac('Khung nổi đổi cỡ: ${rong.value.round()}');
          _doiCo = false;
        },
        onTap: _moLai,
        child: Material(
          elevation: 10,
          color: Colors.black,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            Center(child: kh.khung() as Widget),
            if (p.sapTiep != null)
              DemTiepNho(v: p.sapTiep!, conMs: p.conDemMs, phat: p.phatTiepNgay, huy: p.huyPhatTiep)
            else if (p.loiPhat.isNotEmpty)
              LopLoiNho(loi: p.loiPhat, thuLai: p.thuLai),
            // 1.9.11: nút lùi vào trong 6, cách nhau 6 — trước dính sát mép nên bị góc bo cắt mất một phần
            Positioned(
              top: 6,
              right: 6,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (p.sapTiep == null && !canThuLai(p.loiPhat)) ...[ // đang đếm / đang báo lỗi: chừa chỗ cho vòng đếm, Huỷ, Thử lại
                  _nutNho('noiVeThanh', Icons.view_agenda_outlined, Chu.veThanh, () {
                    HopDen.thaoTac('Khung nổi → thanh');
                    noi.value = false;
                  }),
                  const SizedBox(width: 6),
                ],
                _nutNho('noiTat', Icons.close, Chu.tatVideo, _tat),
              ]),
            ),
            if (t != null && p.sapTiep == null && !canThuLai(p.loiPhat))
              Positioned(
                left: 6,
                bottom: 6,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (w >= 170) ...[_nutNho('noiTruoc', Icons.skip_previous_rounded, Chu.videoTruoc, p.luiTruoc), const SizedBox(width: 6)],
                  _nutNho('noiChay', dangChay ? Icons.pause_rounded : Icons.play_arrow_rounded, dangChay ? Chu.tamDung : Chu.tiepTuc, () {
                    t.chay(!dangChay);
                    p.baoDoi();
                  }),
                  if (w >= 170 && p.coSau) ...[const SizedBox(width: 6), _nutNho('noiSau', Icons.skip_next_rounded, Chu.videoKe, p.sangKe)],
                ]),
              ),
            // T6: kéo góc để đổi cỡ
            Positioned(
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                key: const Key('noiDoiCo'),
                child: const SizedBox(width: 36, height: 36, child: Align(alignment: Alignment.bottomRight, child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.open_in_full, size: 16, color: Colors.white70)))),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _nutNho(String khoa, IconData ic, String nhan, VoidCallback bam) => SizedBox(
        width: 32,
        height: 32,
        child: IconButton(
          key: Key(khoa),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(backgroundColor: const Color(0x80000000)),
          icon: Icon(ic, size: 18, color: Colors.white, semanticLabel: nhan),
          onPressed: bam,
        ),
      );
}
