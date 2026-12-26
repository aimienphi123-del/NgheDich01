import 'package:flutter/material.dart';
import 'anh_mang.dart';
import 'chu.dart';
import 'phien_phat.dart' show PhienPhat;
import 'trang_k.dart' show MauK;
import 'youtube.dart';

class DemTiepNho extends StatelessWidget {
  final VideoYt v;
  final int conMs;
  final VoidCallback? phat, huy;
  const DemTiepNho({super.key, required this.v, required this.conMs, this.phat, this.huy});

  @override
  Widget build(BuildContext context) => Stack(key: const Key('demTiepNho'), fit: StackFit.expand, children: [
        AnhMang(v.anhNho, nen: Colors.black, xemTruoc: false),
        const ColoredBox(color: Color(0xB8000000)),
        LayoutBuilder(builder: (_, kt) {
          final cao = kt.maxHeight, vong = (cao * .44).clamp(40.0, 60.0);
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (cao >= 160 && v.ten.isNotEmpty)
                    Container(
                      width: (kt.maxWidth - 40).clamp(80.0, 420.0),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(v.ten, key: const Key('demTen'), maxLines: cao >= 230 ? 2 : 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.3, fontWeight: FontWeight.w600)),
                    ),
                  _vong(vong),
                  if (huy != null)
                    Padding(
                      padding: EdgeInsets.only(top: cao >= 160 ? 10 : 5),
                      child: OutlinedButton(
                        key: const Key('demHuy'),
                        onPressed: huy,
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: const Color(0x66000000),
                            side: const BorderSide(color: Color(0xFFB9BAC6)),
                            minimumSize: Size(76, cao >= 160 ? 36 : 30),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const StadiumBorder()),
                        child: const Text(Chu.huy),
                      ),
                    ),
                ]),
              ),
            ),
          );
        }),
      ]);

  Widget _vong(double co) => Semantics(
        button: phat != null,
        label: Chu.phatNgay,
        child: InkResponse(
          key: const Key('demPhatNgay'),
          onTap: phat,
          radius: co / 2,
          child: SizedBox(
            width: co,
            height: co,
            child: Stack(alignment: Alignment.center, children: [
              const DecoratedBox(decoration: BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle), child: SizedBox.expand()),
              TweenAnimationBuilder<double>(
                key: ValueKey('demNho_${v.id}'),
                tween: Tween(begin: 1 - (conMs / PhienPhat.msDemTiep).clamp(0.0, 1.0), end: 1),
                duration: Duration(milliseconds: conMs),
                builder: (_, p, __) => SizedBox(width: co, height: co, child: CircularProgressIndicator(key: const Key('demVong'), value: p, strokeWidth: 4, color: MauK.tienDo, backgroundColor: const Color(0x40FFFFFF))),
              ),
              Icon(Icons.play_arrow_rounded, color: Colors.white, size: co * .56),
            ]),
          ),
        ),
      );
}
