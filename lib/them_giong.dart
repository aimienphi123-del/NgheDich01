import 'dong_bang.dart';
import 'package:flutter/material.dart';
import 'bao_nhe.dart';
import 'cau_hinh.dart';
import 'chu.dart';
import 'dong_co.dart';
import 'hop_den.dart';
import 'man_hinh_youtube.dart' show chuDeToi;
import 'o_chon.dart' show DongKhiDoiCo;
import 'phien_phat.dart';

Future<void> _mo(BuildContext context, Widget man) => moGiuMan(context, (_) => Theme(data: chuDeToi(), child: man));

/// Trang cài đặt mở từ màn xem: video sang bài thì chỉ thay màn xem ở dưới, trang này không bị đóng ngang.
Future<void> moGiuMan(BuildContext context, WidgetBuilder dung) async {
  PhienPhat.ban.manGiuLai++;
  try {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: dung));
  } finally {
    PhienPhat.ban.manGiuLai--;
  }
}

Future<void> moThemGiong(BuildContext context) {
  HopDen.thaoTac('Mở Thêm giọng mới');
  return _mo(context, const ManThemGiong());
}

Future<void> moCaiGiongMay(BuildContext context) => _mo(context, const ManCaiGiongMay());

/// Hộp đổi tên. Để trống hoặc "Về tên cũ" → bỏ tên riêng.
Future<void> doiTenGiong(BuildContext context, String ma) async {
  final cu = tenGiongLt(ma), goc = tenGocGiongLt(ma), khoa = TenGiong.khoa(ma); // giữ đúng giọng dù danh sách đổi thứ tự lúc hộp đang mở
  final o = TextEditingController(text: cu)..selection = TextSelection(baseOffset: 0, extentOffset: cu.length);
  final moi = await showDialog<String>(
    context: context,
    builder: (d) => Theme(
      data: chuDeToi(),
      child: AlertDialog(
        scrollable: true,
        backgroundColor: const Color(0xFF2A2B30),
        title: const Text(Chu.doiTenGiong, style: TextStyle(color: MauRap.chu)),
        content: TextField(
          key: const Key('oTenGiong'),
          controller: o,
          autofocus: true,
          maxLength: 40,
          style: const TextStyle(color: MauRap.chu),
          decoration: const InputDecoration(counterText: ''),
          textInputAction: TextInputAction.done,
          onSubmitted: (s) => dongBang(d, s),
        ),
        actions: [
          if (cu != goc) TextButton(key: const Key('veTenCu'), onPressed: () => dongBang(d, ''), child: const Text(Chu.veTenCu)),
          FilledButton(key: const Key('luuTenGiong'), onPressed: () => dongBang(d, o.text), child: const Text(Chu.kLuu)),
        ],
      ),
    ),
  );
  if (moi != null) await PhienPhat.ban.datTenGiong(khoa, moi);
}

/// Nút ⋮ ở mỗi giọng. MenuAnchor (lớp nổi) chứ không phải màn riêng: xoay máy rồi bấm nhanh không đóng nhầm màn (như OC1).
class NutGiong extends StatelessWidget {
  final String ma;
  const NutGiong({super.key, required this.ma});
  @override
  Widget build(BuildContext context) {
    final pp = PhienPhat.ban;
    Widget muc(String khoa, IconData ic, String chu, VoidCallback bam) => MenuItemButton(
          key: Key('${khoa}_$ma'),
          leadingIcon: Icon(ic, size: 20, color: MauRap.chu),
          style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(190, 48)), foregroundColor: WidgetStatePropertyAll(MauRap.chu)),
          onPressed: () {
            if (context.mounted) bam();
          },
          child: Text(chu),
        );
    return MenuAnchor(
      style: const MenuStyle(backgroundColor: WidgetStatePropertyAll(Color(0xFF2A2B30))),
      menuChildren: [
        muc('doiTen', Icons.edit_outlined, Chu.doiTen, () => doiTenGiong(context, ma)),
        if (pp.vongLt.first != ma && pp.dungDuoc(ma)) muc('lenSo1', Icons.arrow_upward, Chu.duaLenSo1, () => pp.datGiongLt(giong: ma)),
        if (ma.startsWith('el:')) muc('boGiong', Icons.delete_outline, Chu.boGiong, () => pp.boGiongEl(ma)),
      ],
      builder: (_, m, __) => DongKhiDoiCo(menu: m, child: IconButton(
          key: Key('menuGiong_$ma'), tooltip: Chu.them, icon: const Icon(Icons.more_vert, color: MauRap.chuPhu), onPressed: () => m.isOpen ? m.close() : m.open())),
    );
  }
}

class _Khung extends StatelessWidget {
  final String ten;
  final List<Widget> con;
  const _Khung({required this.ten, required this.con});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: MauRap.nen,
        appBar: AppBar(backgroundColor: MauRap.nen, foregroundColor: MauRap.chu, title: Text(ten)),
        body: SafeArea(top: false, child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: con)),
      );
}

class _Buoc extends StatelessWidget {
  final int so;
  final String chu;
  final Widget? nut;
  const _Buoc(this.so, this.chu, {this.nut});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Color(0xFF3A2A5C), shape: BoxShape.circle),
              child: MediaQuery.withNoTextScaling(child: Text('$so', style: const TextStyle(color: Color(0xFFB48CFF), fontWeight: FontWeight.w700)))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(chu, style: const TextStyle(color: MauRap.chu, fontSize: 15, height: 1.45))),
              if (nut != null) Padding(padding: const EdgeInsets.only(top: 10), child: nut!),
            ]),
          ),
        ]),
      );
}

Widget _nutVien(String khoa, String chu, VoidCallback? bam) => OutlinedButton(
    key: Key(khoa),
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: MauRap.chu, side: const BorderSide(color: Color(0xFF75767E))),
    onPressed: bam,
    child: Text(chu));
Widget _nutDac(String khoa, String chu, VoidCallback? bam) => FilledButton(
    key: Key(khoa), style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: MauRap.chu, foregroundColor: MauRap.nen), onPressed: bam, child: Text(chu));
Widget _bao(String s, bool loi) => s.isEmpty
    ? const SizedBox.shrink()
    : Row(key: const Key('baoThemGiong'), crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(loi ? Icons.error_outline : Icons.check_circle_outline, size: 22, color: loi ? const Color(0xFFFF8A8E) : const Color(0xFF7ECB57)),
        const SizedBox(width: 10),
        Expanded(child: Text(s, style: TextStyle(fontSize: 14.5, height: 1.4, color: loi ? const Color(0xFFFF8A8E) : MauRap.chu))),
      ]);

/// Ba cách thêm giọng.
class ManThemGiong extends StatelessWidget {
  const ManThemGiong({super.key});
  @override
  Widget build(BuildContext context) {
    Widget the(String khoa, IconData ic, String ten, String mo, Widget man) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: const Color(0xFF1F2024),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: Key(khoa),
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HopDen.thaoTac('Thêm giọng: $ten');
                _mo(context, man);
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(ic, size: 26, color: const Color(0xFFB48CFF)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ten, style: const TextStyle(color: MauRap.chu, fontSize: 15.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(mo, style: const TextStyle(color: MauRap.chuPhu, fontSize: 13.5, height: 1.4)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: MauRap.chuPhu),
                ]),
              ),
            ),
          ),
        );
    return _Khung(ten: Chu.themGiongMoi, con: [
      the('cachMay', Icons.smartphone, Chu.cachMay, Chu.cachMayMo, const ManCaiGiongMay()),
      the('cachEleven', Icons.cloud_outlined, Chu.cachEleven, Chu.cachElevenMo, const ManGiongEleven()),
      the('cachGemini', Icons.cloud_outlined, Chu.cachGemini, Chu.cachGeminiMo, const ManGiongGemini()),
    ]);
  }
}

class ManCaiGiongMay extends StatefulWidget {
  const ManCaiGiongMay({super.key});
  @override
  State<ManCaiGiongMay> createState() => _ManCaiGiongMayState();
}

class _ManCaiGiongMayState extends State<ManCaiGiongMay> {
  String _tin = '';
  bool _loi = false, _dang = false;

  @override
  void initState() {
    super.initState();
    PhienPhat.ban.taiDsGiongMay(); // mốc so sánh: bấm Tìm giọng mới chỉ đếm giọng cài thêm từ đây
  }

  Future<void> _tim() async {
    if (_dang) return;
    setState(() {
      _dang = true;
      _tin = '';
    });
    final pp = PhienPhat.ban;
    final them = await pp.taiDsGiongMay();
    if (!mounted) return;
    final n = pp.dsGiongMay.length;
    HopDen.ghi('TT', 'Tìm giọng mới trong máy: thêm $them, tổng $n');
    setState(() {
      _dang = false;
      _loi = them <= 0;
      _tin = them > 0
          ? '${Chu.coThem} $them ${Chu.giongMoiTrongDs}'
          : n == 0 || pp.giongMayRong
              ? Chu.mayChuaCoGiong
              : '${Chu.chuaThayGiongMoi} $n ${Chu.giongDem}';
    });
    if (them > 0 && pp.longTieng) pp.guiLaiLt(); // vừa có giọng → lồng tiếng chạy lại ngay
  }

  @override
  Widget build(BuildContext context) => _Khung(ten: Chu.cachMay, con: [
        _Buoc(1, Chu.may1, nut: _nutVien('moCaiGiong', Chu.moCaiGiong, DongCo.caiGiongDoc)),
        const _Buoc(2, Chu.may2),
        const _Buoc(3, Chu.may3),
        _Buoc(4, Chu.may4, nut: _nutVien('timGiongMoi', _dang ? Chu.dangTim : Chu.timGiongMoi, _dang ? null : _tim)),
        _bao(_tin, _loi),
      ]);
}

class ManGiongEleven extends StatefulWidget {
  const ManGiongEleven({super.key});
  @override
  State<ManGiongEleven> createState() => _ManGiongElevenState();
}

class _ManGiongElevenState extends State<ManGiongEleven> {
  final _pp = PhienPhat.ban;
  late final _khoa = TextEditingController(text: _pp.khoaEl);
  List<Map<String, String>> _ds = const [];
  String _tin = '';
  bool _loi = false, _dang = false;

  @override
  void dispose() {
    _khoa.dispose();
    super.dispose();
  }

  Future<void> _tai() async {
    final k = _khoa.text.trim();
    if (_dang) return;
    if (k.isEmpty) {
      setState(() {
        _tin = Chu.chuaDanKhoa;
        _loi = true;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _dang = true;
      _tin = '';
    });
    final r = await DongCo.dsGiongEleven(k);
    if (r.loi.isEmpty) await _pp.datKhoaEl(k); // khoá sai thì không lưu đè khoá cũ
    if (!mounted) return;
    setState(() {
      _dang = false;
      _ds = r.ds;
      _loi = r.loi.isNotEmpty || r.ds.isEmpty;
      _tin = r.loi.isNotEmpty ? r.loi : (r.ds.isEmpty ? Chu.taiKhoanChuaCoGiong : '');
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _pp,
        builder: (context, _) => _Khung(ten: Chu.cachEleven, con: [
          _Buoc(1, Chu.el1, nut: _nutVien('moEleven', Chu.moTrang, () => DongCo.moLink('https://elevenlabs.io/app/settings/api-keys'))),
          const _Buoc(2, Chu.taoKhoa2),
          _Buoc(3, Chu.taoKhoa3, nut: _oKhoa(_khoa, 'oKhoaEl')),
          _Buoc(4, Chu.el4, nut: _nutDac('taiGiongEl', _dang ? Chu.dangTaiGiong : Chu.taiGiong, _dang ? null : _tai)),
          _bao(_tin, _loi),
          for (final g in _ds)
            () {
              final ma = 'el:${g['id']}';
              final co = TenGiong.el.any((x) => x.ma == ma);
              return Row(key: Key('hangEl_${g['id']}'), children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g['ten'] ?? '', style: const TextStyle(color: MauRap.chu, fontSize: 15.5, fontWeight: FontWeight.w600)),
                      Text([if (g['gioiTinh'] == 'nu') Chu.ltNu else if (g['gioiTinh'] == 'nam') Chu.ltNam, if ((g['moTa'] ?? '').isNotEmpty) g['moTa']!].join(' · '),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MauRap.chuPhu, fontSize: 13)),
                    ]),
                  ),
                ),
                IconButton(
                    key: Key('ngheEl_${g['id']}'),
                    tooltip: Chu.ltNgheThu,
                    icon: const Icon(Icons.play_circle_outline, color: MauRap.chuPhu),
                    onPressed: () async {
                      final l = await _pp.ngheThuLt(ma);
                      if (context.mounted && l.isNotEmpty) baoNhe(context, l);
                    }),
                IconButton(
                    key: Key('themEl_${g['id']}'),
                    tooltip: co ? Chu.daThemGiong : Chu.themGiongMoi,
                    icon: Icon(co ? Icons.check_circle : Icons.add_circle_outline, color: co ? const Color(0xFF7ECB57) : MauRap.chu),
                    onPressed: co
                        ? null
                        : () async {
                            await _pp.themGiongEl(id: g['id'] ?? '', ten: g['ten'] ?? '', gt: g['gioiTinh'] ?? '');
                            if (context.mounted) baoNhe(context, '${Chu.ltDaThem}${g['ten']}');
                          }),
              ]);
            }(),
        ]),
      );
}

Widget _oKhoa(TextEditingController o, String khoa) => TextField(
      key: Key(khoa),
      controller: o,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      style: const TextStyle(color: MauRap.chu),
      decoration: const InputDecoration(hintText: Chu.danKhoa, hintStyle: TextStyle(color: MauRap.chuPhu), border: OutlineInputBorder()),
    );

class ManGiongGemini extends StatefulWidget {
  const ManGiongGemini({super.key});
  @override
  State<ManGiongGemini> createState() => _ManGiongGeminiState();
}

class _ManGiongGeminiState extends State<ManGiongGemini> {
  final _pp = PhienPhat.ban;
  late final _khoa = TextEditingController(text: _pp.khoaGem);
  String _tin = '';
  bool _loi = false, _dang = false;

  @override
  void dispose() {
    _khoa.dispose();
    super.dispose();
  }

  Future<void> _luu() async {
    final k = _khoa.text.trim();
    if (_dang) return;
    if (k.isEmpty) {
      setState(() {
        _tin = Chu.chuaDanKhoa;
        _loi = true;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _dang = true;
      _tin = '';
    });
    final l = await _pp.thuKhoaGem(k);
    if (!mounted) return;
    setState(() {
      _dang = false;
      _loi = l.isNotEmpty;
      _tin = l.isEmpty ? Chu.gemXong : l;
    });
  }

  @override
  Widget build(BuildContext context) => _Khung(ten: Chu.cachGemini, con: [
        _Buoc(1, Chu.gem1, nut: _nutVien('moGemini', Chu.moTrang, () => DongCo.moLink('https://aistudio.google.com/apikey'))),
        const _Buoc(2, Chu.taoKhoa2),
        _Buoc(3, Chu.taoKhoa3, nut: _oKhoa(_khoa, 'oKhoaGem')),
        _Buoc(4, Chu.gem4, nut: _nutDac('luuKhoaGem', _dang ? Chu.dangThuGiong : Chu.luuVaNghe, _dang ? null : _luu)),
        _bao(_tin, _loi),
      ]);
}
