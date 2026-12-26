import 'package:flutter/material.dart';
import 'bao_nhe.dart';
import 'package:flutter/services.dart';
import 'cau_hinh.dart';
import 'chu.dart';
import 'dong_co.dart';
import 'hop_den.dart';

Future<void> moHopDen(BuildContext context) async {
  var daDong = false; // HD1 (1.9.15): bấm Copy/Đóng nhiều lần liền chỉ đóng bảng một lần, không đóng nhầm màn phía sau
  void dong(BuildContext ctx) {
    if (daDong || !ctx.mounted) return;
    daDong = true;
    Navigator.pop(ctx);
  }
  HopDen.thaoTac('Mở hộp đen');
  final may = await DongCo.thongTinMay();
  final loi = await DongCo.nhatKyLoi();
  final noiDung = HopDen.gop(thongTinMay: may, nhatKyLoi: loi);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => KhungDuoi(
      tieuDe: Chu.hopDen,
      noiDung: SingleChildScrollView(
        child: SelectableText(noiDung, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
      ),
      nut: [
        TextButton(onPressed: () => dong(ctx), child: const Text(Chu.dong)),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text(Chu.copy),
          onPressed: () async {
            if (daDong) return;
            await Clipboard.setData(ClipboardData(text: noiDung));
            if (daDong || !ctx.mounted) return;
            baoNhe(context, Chu.daCopy);
            dong(ctx);
          },
        ),
      ],
    ),
  );
}

/// Khung dùng chung cho mọi bảng trượt lên: tự chừa thanh điều hướng và bàn phím.
class KhungDuoi extends StatelessWidget {
  final String tieuDe;
  final Widget noiDung;
  final List<Widget> nut;
  const KhungDuoi({super.key, required this.tieuDe, required this.noiDung, required this.nut});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: KichThuoc.le,
        right: KichThuoc.le,
        top: KichThuoc.le,
        bottom: KichThuoc.le + mq.padding.bottom + mq.viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.75),
        child: LayoutBuilder(builder: (context, kt) {
          final chat = kt.maxHeight < 230 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
          final cot = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tieuDe, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: KichThuoc.khe),
              if (chat) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 200), child: noiDung) else Flexible(child: noiDung),
              const SizedBox(height: KichThuoc.khe),
              Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: nut),
            ],
          );
          return chat ? SingleChildScrollView(child: cot) : cot;
        }),
      ),
    );
  }
}
