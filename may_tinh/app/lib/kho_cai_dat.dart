import 'dart:convert';
import 'dart:io';
import 'package:dich_song_ngu/hop_den.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

class KhoCaiDat extends SharedPreferencesStorePlatform {
  KhoCaiDat(this.tep);
  final File tep;
  File get _du => File('${tep.path}.du');
  Map<String, Object>? _m;
  Future<bool> _ghiCuoi = Future.value(true);
  bool _ban = false;

  static Future<void> khoi() async {
    final d = await PathProviderPlatform.instance.getApplicationSupportPath();
    if (d != null) SharedPreferencesStorePlatform.instance = KhoCaiDat(File('$d${Platform.pathSeparator}shared_preferences.json'));
  }

  static Map<String, Object>? _doc(File f) {
    try {
      if (!f.existsSync()) return null;
      return (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object>().map((k, v) => MapEntry(k, v is List ? v.cast<String>().toList() : v));
    } catch (_) {
      return null;
    }
  }

  Map<String, Object> _nap() {
    final cu = _m;
    if (cu != null) return cu;
    final chinh = _doc(tep);
    if (chinh != null) {
      try {
        tep.copySync(_du.path);
      } catch (_) {}
      return _m = chinh;
    }
    final co = tep.existsSync(), du = _doc(_du);
    if (co || du != null) HopDen.loi('Tệp cài đặt ${co ? 'hỏng' : 'mất'} → ${du == null ? 'bắt đầu trống' : 'lấy bản dự phòng'}');
    if (co) {
      try {
        tep.copySync('${tep.path}.hong');
      } catch (_) {}
    }
    return _m = du ?? {};
  }

  /// Nhiều lần đổi dồn dập chỉ ghi lần cuối.
  Future<bool> _ghi() {
    if (_ban) return _ghiCuoi;
    _ban = true;
    return _ghiCuoi = _ghiCuoi.then((_) async {
      _ban = false;
      final chu = jsonEncode(_m), moi = File('${tep.path}.moi');
      for (var i = 0; i < 4; i++) {
        try {
          await tep.parent.create(recursive: true);
          await moi.writeAsString(chu, flush: true);
          await moi.rename(tep.path);
          return true;
        } catch (e) {
          if (i == 3) HopDen.loi('Ghi cài đặt: ${e.runtimeType}');
          await Future<void>.delayed(Duration(milliseconds: 80 * (i + 1)));
        }
      }
      return false;
    });
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    _nap()[key] = value;
    return _ghi();
  }

  @override
  Future<bool> remove(String key) {
    _nap().remove(key);
    return _ghi();
  }

  @override
  Future<bool> clear() => clearWithParameters(ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));
  bool _dung(String k, PreferencesFilter f) => k.startsWith(f.prefix) && (f.allowList?.contains(k) ?? true);
  @override
  Future<bool> clearWithPrefix(String prefix) => clearWithParameters(ClearParameters(filter: PreferencesFilter(prefix: prefix)));
  @override
  Future<bool> clearWithParameters(ClearParameters parameters) {
    _nap().removeWhere((k, _) => _dung(k, parameters.filter));
    return _ghi();
  }

  @override
  Future<Map<String, Object>> getAll() => getAllWithParameters(GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));
  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) => getAllWithParameters(GetAllParameters(filter: PreferencesFilter(prefix: prefix)));
  @override
  Future<Map<String, Object>> getAllWithParameters(GetAllParameters parameters) async => {for (final e in _nap().entries) if (_dung(e.key, parameters.filter)) e.key: e.value};
}
