part of 'man_hinh_phat.dart';

extension _MayTinhPhat on _ManHinhPhatState {
  bool get _rapMay => _kieu == KieuPhat.b && _pp.phuDeBat && _theK == 'songngu';

  bool _phimMay(LogicalKeyboardKey k) {
    if (!mounted || _khoaMan || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    void nhay(int giay) {
      HopDen.thaoTac('Phím ${giay > 0 ? 'phải' : 'trái'} → ${giay > 0 ? '+' : ''}$giay giây');
      final tong = _tongMs;
      _tuaToi((_ms + giay * 1000).clamp(0, tong > 0 ? tong : 1 << 40));
      _hienNutMay();
    }

    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      _doiChay();
      _hienNutMay();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      nhay(-10);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      nhay(10);
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      _doiAmMay((_amLuong + (k == LogicalKeyboardKey.arrowUp ? 5 : -5)).clamp(0, 200).toDouble());
      _hienNutMay();
    } else if (k == LogicalKeyboardKey.keyM) {
      _doiAmMay(_pp.mucBamLoa);
      _hienNutMay();
    } else if (k == LogicalKeyboardKey.keyF) {
      _ngangBat ? _raNgang() : _vaoNgang();
    } else if (k == LogicalKeyboardKey.keyC) {
      _pp.datPhuDe(!_pp.phuDeBat);
    } else if (k == LogicalKeyboardKey.keyP) {
      _bamThuNho(); // khung nổi
    } else if (k == LogicalKeyboardKey.keyN) {
      _bamKe();
    } else if (k == LogicalKeyboardKey.escape) {
      if (_ngangBat) {
        _raNgang();
      } else if (_rapMay) {
        _doiKieuK(KieuPhat.a);
      } else {
        Navigator.of(context).maybePop();
      }
    } else {
      return false;
    }
    return true;
  }

  void _hienNutMay() {
    if (!_hienNut) _datK(() => _hienNut = true);
    _henAnNut();
  }

  void _doiAmMay(double v) {
    final h = hitAmLuong(v);
    _datK(() => _amLuong = h);
    _khung.datAmLuong(h.round());
    _luuAmLuong(h);
  }

  /// Nút viên: hình + chữ trên một hàng.
  Widget _nutVienMay(String chu, Widget hinh, VoidCallback bam, {bool bat = false, String? khoa, Key? khoaChu, required Color mau}) => Semantics(
        button: true,
        selected: bat,
        child: Material(
          color: bat ? MauK.timNen : nenNut(MauK.the2),
          shape: hinhNut(21, chon: bat),
          child: InkWell(
            key: khoa == null ? null : Key(khoa),
            borderRadius: BorderRadius.circular(21),
            onTap: bam,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 22, height: 22, child: Center(child: hinh)),
                const SizedBox(width: 8),
                Text(chu, key: khoaChu, maxLines: 1, style: TextStyle(fontSize: 14, height: 1.2, fontWeight: bat ? FontWeight.w700 : FontWeight.w500, color: mau)),
              ]),
            ),
          ),
        ),
      );

  Widget _hangNutMay() {
    final lt = _pp.longTieng, t = _them;
    return Padding(
      key: const Key('hangNutK'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Wrap(spacing: 9, runSpacing: 9, children: [
        _nutK(Chu.longTieng, lt ? Icons.record_voice_over : Icons.record_voice_over_outlined, _bamLongTiengK, bat: lt, khoa: 'nutLongTiengK', tt: _ttLongTiengK, mau: _ttLongTiengK.tt == TtNut.dang ? MauK.tim : null),
        _nutK(Chu.nutDich, Icons.translate, _bamDich, khoa: 'nutDich', tt: _ttDichK),
        if (t != null) _nutK(Chu.cuaSoNho, Icons.picture_in_picture_alt_outlined, _bamThuNho, khoa: 'nutThuNho'),
        if (!_laTep) _nutTaiK(),
        if (t != null) _nutK(Chu.nutPhatNen, Icons.headphones_outlined, _bamPhatNen, bat: t.nen, khoa: 'nutPhatNen'),
        if (_rapMay) _nutK(Chu.pcThoatRap, Icons.close_rounded, () => _doiKieuK(KieuPhat.a), khoa: 'nutThoatRap'),
        if (_tvDang) _nutK(Chu.ngatTv, Icons.cast_connected, _ngatTv, bat: true, khoa: 'nutNgatTv'),
        if (_coTheChuyenRieng) _nutK(Chu.riengTu, Icons.lock_outline, _chuyenRieng, khoa: 'nutChuyenRieng'),
      ]),
    );
  }

  /// Lớp nút trên video, kiểu máy tính.
  Widget _khungMay({bool toanMan = false}) {
    final t = _them;
    if (t == null || !t.laGoc) return _video_;
    final chay = _tvDang ? _tv['chay'] == true : t.dangChay;
    final hien = _hienNut || !chay;
    Widget nut(String khoa, IconData ic, String ten, VoidCallback? bam, {double co = 24}) => IconButton(key: Key(khoa), tooltip: ten, color: Colors.white, disabledColor: Colors.white38, icon: Icon(ic, size: co), onPressed: bam);
    return MouseRegion(
      cursor: hien ? MouseCursor.defer : SystemMouseCursors.none,
      onHover: (_) => _hienNutMay(),
      child: Stack(fit: toanMan ? StackFit.expand : StackFit.loose, alignment: Alignment.center, children: [
        GestureDetector(
          key: const Key('vungHinhMay'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _doiChay();
            _hienNutMay();
          },
          onDoubleTap: toanMan ? _raNgang : _vaoNgang,
          onLongPressStart: (_) => _batGiu2x(true),
          onLongPressEnd: (_) => _batGiu2x(false),
          onLongPressCancel: () => _batGiu2x(false),
          child: Center(heightFactor: toanMan ? null : 1, child: _video_),
        ),
        _lopVuotVa2x(),
        if (_tvDang) _lopTv(),
        if (hien) ...[lopToi(tren: true, cao: 84), lopToi(tren: false, cao: 130)], // 1.9.27: nằm DƯỚI phụ đề (trước đè lên làm chữ xỉn đi mỗi lần rê chuột)
        if (_pp.phuDeBat && !(_rapMay && !toanMan) && !_tvDang)
          Positioned.fill(
            child: LayoutBuilder(builder: (_, c) => Stack(children: [
                  AnimatedPositioned(
                    duration: Duration(milliseconds: _keoPd ? 0 : 160),
                    left: 20,
                    right: 20,
                    bottom: (hien ? 86 : 16) + _pdNangDoc,
                    child: _cuChiPhuDe(_phuDeTren(co: (c.maxWidth / 34).clamp(15.0, 34.0), choPhepHai: toanMan), doc: true, caoKhung: c.maxHeight),
                  ),
                ])),
          ),
        if (hien) ...[
          Positioned(right: 6, top: 6, child: Row(mainAxisSize: MainAxisSize.min, children: [_nutTv(), _nutChup()])),
          if (toanMan) Positioned(left: 20, right: 130, top: 18, child: IgnorePointer(child: Text(_video.ten, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)))),
          Positioned(
            left: 10,
            right: 10,
            bottom: 4,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: _thanhTua(cao: 4)),
              Row(children: [
                nut('nutTruocMay', Icons.skip_previous_rounded, Chu.videoTruoc, _coTruoc ? _bamTruoc : null),
                nut('nutChay', chay ? Icons.pause_rounded : Icons.play_arrow_rounded, chay ? Chu.tamDung : Chu.tiepTuc, () {
                  _doiChay();
                  _hienNutMay();
                }, co: 32),
                nut('nutKeMay', Icons.skip_next_rounded, Chu.videoKe, _videoKe == null ? null : _bamKe),
                nut('nutCamMay', _amLuong <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded, Chu.amLuongVideo, () => _doiAmMay(_pp.mucBamLoa)),
                if (MediaQuery.sizeOf(context).width >= 980) // cửa sổ hẹp: còn nút loa và phím mũi tên lên xuống
                SizedBox(
                  width: 92,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6), overlayShape: SliderComponentShape.noOverlay, activeTrackColor: Colors.white, thumbColor: Colors.white, inactiveTrackColor: Colors.white30),
                    child: Slider(key: const Key('amMay'), max: 100, value: _amLuong.clamp(0, 100).toDouble(), onChanged: (v) {
                      _doiAmMay(v);
                      _hienNutMay();
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('$_truocGio${gioPhut(_ms)} / ${_tongMs > 0 ? gioPhut(_tongMs) : '--:--'}', key: const Key('thoiGianDoc'), maxLines: 1, overflow: TextOverflow.clip, softWrap: false, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]))),
                _nutCC(),
                if (toanMan) _nutDichToan(),
                _nutBanhRang(),
                _nutMenuDangXem(),
                nut('nutXemNgang', toanMan ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, toanMan ? Chu.pcThoatToanMan : Chu.pcToanMan, toanMan ? _raNgang : _vaoNgang, co: 28),
              ]),
            ]),
          ),
        ],
        if (_chop) _lopChop(),
      ]),
    );
  }

  /// 1.9.27: toàn màn hình cũng bấm được Dịch; đang dịch thì vòng tiến độ chạy ngay trên nút.
  Widget _nutDichToan() {
    final tt = _ttDichK;
    return IconButton(
      key: const Key('nutDichToan'),
      tooltip: tt.nhan,
      color: switch (tt.tt) { TtNut.xong => MauK.tienDo, TtNut.loi => const Color(0xFFFF8A8E), _ => Colors.white },
      icon: tt.tt == TtNut.dang
          ? SizedBox(width: 24, height: 24, child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: tt.pt, strokeWidth: 2.6, color: MauK.cam, backgroundColor: const Color(0x55FFFFFF)),
              const Icon(Icons.translate, size: 13),
            ]))
          : const Icon(Icons.translate),
      onPressed: () {
        _bamDich();
        _hienNutMay();
      },
    );
  }

  Widget _veToanManMay() => Theme(
        data: chuDeToi(),
        child: Scaffold(
          key: const Key('toanManMay'),
          backgroundColor: Colors.black,
          body: KeyedSubtree(key: _khoaKhungVideoK, child: Stack(fit: StackFit.expand, children: [_khungMay(toanMan: true), _nhanGiong(), _lopTiepTheo(), _lopLoi()])),
        ),
      );

  Widget _veMayTinh({required List<Widget> giua, required Widget phai}) {
    final rap = _rapMay;
    final d = _i >= 0 && _i < _ds.length ? _ds[_i] : null;
    final chinhThuc = !(_them?.laGoc ?? false);
    Widget khung(double maxCao) => KeyedSubtree(
          key: _khoaKhungVideoK,
          child: ConstrainedBox(
            key: const ValueKey('khungVideo'),
            constraints: BoxConstraints(maxHeight: maxCao),
            child: ColoredBox(color: Colors.black, child: Stack(alignment: Alignment.center, children: [_khungMay(), _nhanGiong(), _lopTiepTheo()])),
          ),
        );
    return Theme(
      data: chuDeToi(),
      child: Scaffold(
        key: const Key('manXemMay'),
        backgroundColor: MauK.nen,
        body: LayoutBuilder(builder: (_, kt) {
          final trai = (kt.maxWidth * 0.2).clamp(236.0, 300.0), cotPhai = (kt.maxWidth * 0.26).clamp(300.0, 380.0);
          final hep = kt.maxWidth < 1180; // PC3: cửa sổ hẹp → ba cột ép video còn quá nhỏ, thanh nút tràn → danh sách Tiếp theo xuống dưới video
          if (rap) {
            final caoCau = _ds.isEmpty ? 0.0 : 96.0;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(heightFactor: 1, child: khung(math.max(180.0, kt.maxHeight - caoCau - (_loi.isNotEmpty ? 150 : 96)))),
              if (_ds.isNotEmpty)
                SizedBox(
                  height: caoCau,
                  child: Center(child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 60, vertical: 8), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(d == null ? '' : (_viCua(_i).isNotEmpty && !_pp.hocTap ? _viCua(_i) : d.chu), key: const Key('cauRapMay'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.w700, color: MauK.chu)),
                    if (d != null && _viCua(_i).isNotEmpty && !_pp.hocTap) Text(d.chu, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.35, color: MauK.phu)),
                  ]))),
                ),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: MauK.vien))),
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(24, 16, 0, 12), child: Text(_video.ten, key: const Key('tenVideoK'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.3, color: MauK.chu)))),
                        Flexible(flex: 2, child: Align(alignment: Alignment.topRight, child: _hangNutMay())),
                      ]),
                      if (_loi.isNotEmpty) _baoLoi(),
                      _khungTrangThaiK(),
                    ]),
                  ),
                ),
              ),
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!_laTep && !hep)
              Container(
                key: const Key('cotTiepTheo'),
                width: trai,
                decoration: const BoxDecoration(border: Border(right: BorderSide(color: MauK.vien))),
                child: _ngheCuonT(ListView(key: const Key('dsTiepMay'), padding: const EdgeInsets.fromLTRB(14, 18, 10, 18), children: [
                  const Padding(padding: EdgeInsets.fromLTRB(4, 0, 0, 12), child: Text(Chu.tiepTheo, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: MauK.chu))),
                  ..._dsTiepCon(),
                ])),
              ),
            Expanded(
              child: _ngheCuonT(ListView(key: const Key('dsTraiK'), padding: const EdgeInsets.fromLTRB(4, 18, 4, 20), children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: khung(math.max(200.0, kt.maxHeight - (chinhThuc ? 230 : 200)))),
                ),
                ...giua,
                if (!_laTep && hep) ...[
                  const Padding(key: Key('tiepTheoDuoi'), padding: EdgeInsets.fromLTRB(16, 18, 12, 12), child: Text(Chu.tiepTheo, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: MauK.chu))),
                  for (final w in _dsTiepCon()) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: w),
                ],
              ])),
            ),
            Container(key: const Key('cotPhaiMay'), width: cotPhai, decoration: const BoxDecoration(border: Border(left: BorderSide(color: MauK.vien))), child: phai),
          ]);
        }),
      ),
    );
  }

  Widget _oTiepMay(VideoYt v) => NoiVideo(
        v: v,
        kieu: KieuNoi.tai,
        phat: () => moVideoYt(context, v, goc: widget.goc, dich: widget.dich),
        menu: () => moMenuVideo(context, v, goc: widget.goc, dich: widget.dich),
        child: _oTiepMay1(v),
      );
  Widget _oTiepMay1(VideoYt v) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: InkWell(
            key: Key('tiepMay_${v.id}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => moVideoYt(context, v, goc: widget.goc, dich: widget.dich),
            onSecondaryTap: () => moMenuVideo(context, v, goc: widget.goc, dich: widget.dich),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 108, height: 61, child: Stack(fit: StackFit.expand, children: [
                  AnhMang(v.anhNho, nen: MauK.the2),
                  if (v.giay > 0) Positioned(right: 4, bottom: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1), decoration: BoxDecoration(color: const Color(0xD0000000), borderRadius: BorderRadius.circular(4)), child: Text(doDai(v.giay), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)))),
                ]))),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v.ten, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.3, fontWeight: FontWeight.w600, color: MauK.chu)),
                  Row(children: [
                    Expanded(child: Text(v.kenh, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: MauK.phu))),
                    NutTrongO(child: NutMenuK(v: v, goc: widget.goc, dich: widget.dich, mau: MauK.chu, co: const Size(28, 26))),
                  ]),
                  if (v.xem > 0) Text(luotXem(v.xem), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: MauK.phu)),
                ])),
              ]),
            ),
          ),
        );
}
