import 'package:shared_preferences/shared_preferences.dart';
import 'hop_den.dart';

class VuaHien {
  static const _khoa = 'trangChuVuaHien', toiDa = 800;
  static List<String>? _ds; // cũ → mới

  static List<String> get tap => _ds ?? const [];

  static Future<Set<String>> doc() async {
    try {
      _ds ??= (await SharedPreferences.getInstance()).getStringList(_khoa) ?? [];
    } catch (e) {
      HopDen.loi('Đọc video vừa hiện: $e');
      _ds ??= [];
    }
    return _ds!.toSet();
  }

  static Future<void> them(Iterable<String> ids) async {
    await doc();
    final m = ids.toSet();
    if (m.isEmpty) return;
    final l = [..._ds!.where((x) => !m.contains(x)), ...m];
    _ds = l.length > toiDa ? l.sublist(l.length - toiDa) : l;
    try {
      await (await SharedPreferences.getInstance()).setStringList(_khoa, _ds!);
    } catch (e) {
      HopDen.loi('Lưu video vừa hiện: $e');
    }
  }

  static void quen() => _ds = null;

  /// Video chưa hiện giữ nguyên thứ tự; chưa đủ [itNhat] thì bù bằng video cũ, hiện lâu nhất trước.
  static List<T> moiTruoc<T>(List<T> ds, String Function(T) id, {int itNhat = 0}) {
    final vt = {for (final (i, x) in (_ds ?? const <String>[]).indexed) x: i};
    final moi = [for (final v in ds) if (!vt.containsKey(id(v))) v];
    if (moi.length >= itNhat) return moi;
    final cu = [for (final v in ds) if (vt.containsKey(id(v))) v]..sort((a, b) => vt[id(a)]!.compareTo(vt[id(b)]!));
    return [...moi, ...cu.take(itNhat - moi.length)];
  }
}
