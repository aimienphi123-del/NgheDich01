import 'package:flutter/widgets.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'bao_nhe.dart';
import 'chu.dart';
import 'hop_den.dart';
import 'phien_phat.dart' show khoaDieuHuong;

class KhoAnToan extends SharedPreferencesStorePlatform {
  KhoAnToan(this._goc);
  final SharedPreferencesStorePlatform Function() _goc;
  static DateTime? _lucBao;

  static void khoi() {
    final goc = SharedPreferencesStorePlatform.instance;
    if (goc is! KhoAnToan) SharedPreferencesStorePlatform.instance = KhoAnToan(() => goc);
  }

  @visibleForTesting
  static void quenLanBao() => _lucBao = null;

  Future<bool> _ghi(Future<bool> Function() f) async {
    var ok = false;
    try {
      ok = await f();
    } catch (e) {
      HopDen.loi('Ghi bộ nhớ: ${e.runtimeType}');
    }
    if (!ok) _bao();
    return ok;
  }

  void _bao() {
    final gio = DateTime.now(), c = khoaDieuHuong.currentContext;
    if (c == null || (_lucBao != null && gio.difference(_lucBao!).inSeconds < 120)) return;
    _lucBao = gio;
    HopDen.loi('Không ghi được xuống máy (bộ nhớ đầy?)');
    baoNhe(c, Chu.boNhoDay, key: const Key('baoBoNhoDay'));
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) => _ghi(() => _goc().setValue(valueType, key, value));
  @override
  Future<bool> remove(String key) => _ghi(() => _goc().remove(key));
  @override
  Future<bool> clear() => _ghi(() => _goc().clear());
  @override
  Future<bool> clearWithParameters(ClearParameters parameters) => _ghi(() => _goc().clearWithParameters(parameters));
  @override
  Future<Map<String, Object>> getAll() => _goc().getAll();
  @override
  Future<Map<String, Object>> getAllWithParameters(GetAllParameters parameters) => _goc().getAllWithParameters(parameters);
}
