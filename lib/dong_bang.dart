import 'package:flutter/widgets.dart';

bool dongBang<T extends Object?>(BuildContext c, [T? kq]) {
  if (!c.mounted || !(ModalRoute.of(c)?.isCurrent ?? false)) return false;
  Navigator.of(c).pop<T>(kq);
  return true;
}

Widget lopDoi(Widget? hien, List<Widget> cu) {
  final khoa = <Key?>{if (hien?.key != null) hien!.key};
  final giu = [for (final w in cu.reversed) if (w.key == null || khoa.add(w.key)) w];
  return Stack(alignment: Alignment.center, children: [...giu.reversed, if (hien != null) hien]);
}
