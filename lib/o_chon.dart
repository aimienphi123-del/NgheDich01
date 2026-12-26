import 'package:flutter/material.dart';

class DongKhiDoiCo extends StatefulWidget {
  final MenuController menu;
  final Widget child;
  const DongKhiDoiCo({super.key, required this.menu, required this.child});
  @override
  State<DongKhiDoiCo> createState() => _DongKhiDoiCoState();
}

class _DongKhiDoiCoState extends State<DongKhiDoiCo> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _dong() {
    if (widget.menu.isOpen) widget.menu.close();
  }

  @override
  void didChangeMetrics() => _dong();
  @override
  void didChangeTextScaleFactor() => _dong();
  @override
  Widget build(BuildContext context) => widget.child;
}

class OChon<T> extends StatefulWidget {
  final String nhan;
  final T giaTri;
  final Map<T, String> ds;

  /// null = ô bị khoá (vd đang chạy dịch).
  final ValueChanged<T>? doi;

  const OChon({super.key, required this.nhan, required this.giaTri, required this.ds, required this.doi});

  @override
  State<OChon<T>> createState() => _OChonState<T>();
}

class _OChonState<T> extends State<OChon<T>> {
  final _menu = MenuController();
  bool _mo = false;

  void _bam() {
    if (widget.doi == null) return;
    _menu.isOpen ? _menu.close() : _menu.open();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dangMo = widget.doi != null;
    return LayoutBuilder(builder: (context, kt) {
      final rong = kt.maxWidth.isFinite ? kt.maxWidth : 320.0;
      return PopScope(
        canPop: !_mo,
        onPopInvokedWithResult: (daDong, _) {
          if (!daDong) _menu.close();
        },
        child: MenuAnchor(
        controller: _menu,
        onOpen: () => setState(() => _mo = true),
        onClose: () {
          if (mounted) setState(() => _mo = false);
        },
        alignmentOffset: const Offset(0, 4),
        style: MenuStyle(
          minimumSize: WidgetStatePropertyAll(Size(rong, 0)),
          maximumSize: WidgetStatePropertyAll(Size(rong, 420)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
        ),
        menuChildren: [
          for (final e in widget.ds.entries)
            MenuItemButton(
              key: Key('oChonMuc_${e.key}'),
              // như ô cũ: chọn lại mục đang chọn vẫn báo (lưu lại). OC2: màn đã đóng (bấm Quay lại rồi bấm nhanh vào mục) → bỏ qua
              onPressed: () {
                if (mounted) widget.doi?.call(e.key);
              },
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
                padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
                backgroundColor: WidgetStatePropertyAll(e.key == widget.giaTri ? cs.secondaryContainer : null),
              ),
              leadingIcon: SizedBox(
                width: 22,
                child: e.key == widget.giaTri ? Icon(Icons.check, size: 20, color: cs.primary) : null,
              ),
              child: SizedBox(
                width: rong - 78, // danh sách rộng bằng ô
                child: Text(e.value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.35)),
              ),
            ),
        ],
        builder: (context, _, __) => DongKhiDoiCo(menu: _menu, child: InkWell(
          onTap: dangMo ? _bam : null,
          borderRadius: BorderRadius.circular(4),
          child: InputDecorator(
            isFocused: _mo,
            decoration: InputDecoration(
              labelText: widget.nhan,
              border: const OutlineInputBorder(),
              enabled: dangMo,
              suffixIcon: AnimatedRotation(
                turns: _mo ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: const Icon(Icons.arrow_drop_down),
              ),
            ),
            child: Text(widget.ds[widget.giaTri] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        )),
      ));
    });
  }
}
