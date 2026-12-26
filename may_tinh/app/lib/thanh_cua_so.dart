import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

class ThanhCuaSo extends StatefulWidget {
  const ThanhCuaSo({super.key});
  static const cao = 32.0;
  @override
  State<ThanhCuaSo> createState() => _ThanhCuaSoState();
}

class _ThanhCuaSoState extends State<ThanhCuaSo> with WindowListener {
  bool _to = false;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _xem();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _xem() async {
    try {
      final b = await windowManager.isMaximized();
      if (mounted) setState(() => _to = b);
    } catch (_) {}
  }

  @override
  void onWindowMaximize() => setState(() => _to = true);
  @override
  void onWindowUnmaximize() => setState(() => _to = false);

  Widget _nut(String khoa, String ten, IconData ic, VoidCallback bam, {Color re = const Color(0xFF4A4B56), double co = 16}) => Semantics(
        button: true,
        label: ten,
        child: InkWell(key: Key(khoa), hoverColor: re, canRequestFocus: false, onTap: bam, child: SizedBox(width: 46, height: ThanhCuaSo.cao, child: Icon(ic, size: co, color: const Color(0xFFF2F2F2)))),
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        height: ThanhCuaSo.cao,
        child: Material(
          color: const Color(0xFF141416),
          child: Row(children: [
            const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
            _nut('cuaThuNho', 'Thu nhỏ', Icons.remove, windowManager.minimize),
            _nut('cuaPhongTo', _to ? 'Trả cỡ cũ' : 'Phóng to', _to ? Icons.filter_none : Icons.crop_square, _to ? windowManager.unmaximize : windowManager.maximize, co: _to ? 13 : 16),
            _nut('cuaDong', 'Đóng', Icons.close, windowManager.close, re: const Color(0xFFC42B1C), co: 18),
          ]),
        ),
      );
}
