import 'package:flutter/widgets.dart';

typedef Cau = ({int bd, int kt, String chu});

/// Câu đang nói tại thời điểm ms: câu cuối cùng đã bắt đầu (T1–T6). -1 khi chưa tới câu đầu.
int cauDangNoi(List<Cau> ds, int ms) {
  if (ds.isEmpty || ms < ds.first.bd) return -1;
  var lo = 0, hi = ds.length - 1;
  while (lo < hi) {
    final giua = (lo + hi + 1) >> 1;
    if (ds[giua].bd <= ms) {
      lo = giua;
    } else {
      hi = giua - 1;
    }
  }
  return lo;
}

/// Ba kiểu màn phát. Thêm kiểu mới = thêm một dòng (và một hàm vẽ trong man_hinh_phat.dart).
enum KieuPhat {
  a('Video trên, câu chạy dưới'),
  b('Kiểu rạp phim'),
  c('Câu đang nói to, rõ');

  final String ten;
  const KieuPhat(this.ten);

  KieuPhat get tiep => KieuPhat.values[(index + 1) % KieuPhat.values.length];

  static KieuPhat tu(String? s) => KieuPhat.values.firstWhere((k) => k.name == s, orElse: () => KieuPhat.a);
}

/// Khung phát video. Bản thật dùng trình phát YouTube chính thức (khung_phat_youtube.dart).
abstract class KhungPhat {
  /// Khung video (giữ nguyên khi đổi kiểu để video không tải lại).
  Widget khung();

  /// Vị trí đang phát (mili giây), báo khoảng 10 lần mỗi giây khi đang chạy.
  Stream<int> get viTriMs;

  /// Mã lỗi của trình phát (rỗng = không lỗi).
  Stream<String> get loi;

  void tuaToi(int ms);
  void datAmLuong(int phanTram);
  void dong();
}

typedef TaoKhungPhat = KhungPhat Function(String id, int batDauMs);
