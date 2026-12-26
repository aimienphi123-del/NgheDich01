import 'package:flutter/widgets.dart';

class CoMan {
  static bool rong(BuildContext c) => MediaQuery.sizeOf(c).width >= 600;
  static bool thanhBen(BuildContext c) {
    final s = MediaQuery.sizeOf(c);
    return s.width >= 600 && s.width > s.height;
  }

  static bool thap(BuildContext c) => MediaQuery.sizeOf(c).height < 500;

  /// Số cột lưới cho bề rộng nội dung [rongNoiDung].
  static int soCot(double rongNoiDung) => (rongNoiDung / 200).floor().clamp(2, 6);
}
