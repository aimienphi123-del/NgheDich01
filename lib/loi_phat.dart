// LỜI BÁO KHI VIDEO ĐANG CHỜ MẠNG HOẶC KHÔNG PHÁT ĐƯỢC — dùng chung cho mọi nơi video có thể chạy (1.9.26).
// Trước đây chỉ bố cục thường của màn xem có báo; toàn màn hình, xem ngang, thanh nhỏ, khung nổi, cửa sổ nhỏ thì hình đứng im, không biết vì sao.
//  LB1 chờ mạng / đang thử đường khác → vòng xoay + chữ, không có nút
//  LB2 không phát được → chữ + Thử lại (chỗ bấm được)
//  LB3 khung quá nhỏ → bớt chữ, còn vòng xoay hoặc nút Thử lại
import 'package:flutter/material.dart';
import 'chu.dart';
import 'khung_phat_goc.dart' show laBiChan;

/// Đang tự xử lý, chưa phải lỗi.
bool dangChoPhat(String loi) => loi == 'choMang' || loi == 'duPhong' || loi == 'thuTk';
bool canThuLai(String loi) => loi.isNotEmpty && loi != 'hoiVien' && !dangChoPhat(loi);

/// Câu ngắn cho chỗ hẹp.
String chuBaoPhat(String loi) => switch (loi) {
      '' => '',
      'choMang' => Chu.matMangDangCho,
      'duPhong' => Chu.dangThuDuongKhac,
      'thuTk' => Chu.tkThuBangTk,
      'hoiVien' => Chu.loiHoiVien,
      _ => laBiChan(loi) ? Chu.biChanNgan : Chu.khongPhatDuoc,
    };

/// Lớp báo phủ trên khung video nhỏ. [thuLai] null = chỗ không bấm được (cửa sổ nhỏ của điện thoại).
class LopLoiNho extends StatelessWidget {
  final String loi;
  final VoidCallback? thuLai;
  const LopLoiNho({super.key, required this.loi, this.thuLai});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, kt) {
        final coChu = kt.maxHeight >= 90, cho = dangChoPhat(loi);
        return ColoredBox(
          key: const Key('lopLoiNho'),
          color: const Color(0xB8000000),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: (kt.maxWidth - 16).clamp(60.0, 360.0)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (cho) SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white, semanticsLabel: chuBaoPhat(loi))),
                    if (coChu || !cho && thuLai == null) ...[
                      if (cho) const SizedBox(height: 8),
                      Text(chuBaoPhat(loi), key: const Key('chuLoiNho'), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3)),
                    ],
                    if (canThuLai(loi) && thuLai != null)
                      Padding(
                        padding: EdgeInsets.only(top: coChu ? 8 : 0),
                        child: OutlinedButton.icon(
                          key: const Key('thuLaiNho'),
                          onPressed: thuLai,
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: const Color(0x66000000),
                              side: const BorderSide(color: Color(0xFFB9BAC6)),
                              minimumSize: const Size(76, 32),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: const StadiumBorder()),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text(Chu.thuLai),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        );
      });
}
