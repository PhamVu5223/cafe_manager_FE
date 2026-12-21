import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

/// Một dòng ca làm đang chỉnh sửa trên màn hình (chưa chắc đã lưu).
class _CaDraft {
  _CaDraft({
    required this.maca,
    required this.batdau,
    required this.ketthuc,
    required this.hesoca,
    this.soNguoiToiThieu = 1,
    this.isNew = false,
  });
  String maca;
  TimeOfDay batdau;
  TimeOfDay ketthuc;
  double hesoca;
  int soNguoiToiThieu;
  bool xoa = false;
  final bool isNew;
}

class AdminShiftTypesPage extends StatefulWidget {
  const AdminShiftTypesPage({super.key});

  @override
  State<AdminShiftTypesPage> createState() => _AdminShiftTypesPageState();
}

class _AdminShiftTypesPageState extends State<AdminShiftTypesPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  TimeOfDay _moCua = const TimeOfDay(hour: 6, minute: 0);
  TimeOfDay _dongCua = const TimeOfDay(hour: 23, minute: 0);
  late TimeOfDay _moCuaEdit = _moCua;
  late TimeOfDay _dongCuaEdit = _dongCua;

  final List<_CaDraft> _draft = [];
  int _newSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ad_xem_calam');
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res as Map);
        _resetDraftTuData();
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Dựng lại toàn bộ bản nháp đang sửa (_draft, _moCuaEdit, _dongCuaEdit)
  // từ dữ liệu đã tải (_data) - dùng chung cho cả _load() (tải mới từ máy
  // chủ) và _khoiPhuc() (chỉ bỏ thay đổi trên màn hình, không cần tải lại).
  void _resetDraftTuData() {
    final m = _data!;
    final ca = asList(m['ca']);
    _moCua = _toTod(m['gio_mo_cua']) ?? _moCua;
    _dongCua = _toTod(m['gio_dong_cua']) ?? _dongCua;
    _moCuaEdit = _moCua;
    _dongCuaEdit = _dongCua;
    _draft
      ..clear()
      ..addAll(ca.map((c) => _CaDraft(
        maca: '${c['maca']}',
        batdau: _toTod(c['giobatdau']) ?? const TimeOfDay(hour: 0, minute: 0),
        ketthuc: _toTod(c['gioketthuc']) ?? const TimeOfDay(hour: 0, minute: 0),
        hesoca: double.tryParse('${c['hesoca']}') ?? 1,
        soNguoiToiThieu: int.tryParse('${c['so_nguoi_toi_thieu']}') ?? 1,
      )));
    _lienKetGio();
  }

  // Có thay đổi nào CHƯA LƯU trên màn hình này so với dữ liệu đã tải không
  // (giờ hoạt động đang sửa, ca thêm/xóa/sửa giờ/hệ số/số người tối thiểu).
  // Dùng để bật/tắt nút "Khôi phục".
  bool get _coThayDoiCucBo {
    if (_data == null) return false;
    if (_moCuaEdit != _moCua || _dongCuaEdit != _dongCua) return true;
    final ca = asList(_data!['ca']);
    if (_draft.length != ca.length) return true;
    for (var i = 0; i < _draft.length; i++) {
      final r = _draft[i];
      if (r.isNew || r.xoa) return true;
      final c = ca[i];
      if (r.maca != '${c['maca']}') return true;
      if (r.batdau != (_toTod(c['giobatdau']) ?? r.batdau)) return true;
      if (r.ketthuc != (_toTod(c['gioketthuc']) ?? r.ketthuc)) return true;
      if (r.hesoca != (double.tryParse('${c['hesoca']}') ?? r.hesoca)) return true;
      if (r.soNguoiToiThieu !=
          (int.tryParse('${c['so_nguoi_toi_thieu']}') ?? r.soNguoiToiThieu)) {
        return true;
      }
    }
    return false;
  }

  // Bỏ hết thay đổi CHƯA LƯU trên màn hình, trả về đúng ca/giờ hoạt động
  // đang dùng hiện tại (không gọi lại máy chủ, dùng luôn dữ liệu đã có).
  Future<void> _khoiPhuc() async {
    final sure = await confirmDialog(context,
        title: 'Khôi phục như cũ?',
        message: 'Bỏ hết thay đổi chưa lưu trên màn hình này, giữ nguyên ca đang làm hiện tại.',
        okText: 'Khôi phục',
        danger: true);
    if (!sure) return;
    setState(_resetDraftTuData);
    if (mounted) showMsg(context, 'Đã khôi phục như cũ.');
  }

  bool get _coDeXuat => _data?['dexuat'] != null;

  // ---------- tiện ích giờ ----------
  TimeOfDay? _toTod(dynamic v) {
    if (v == null) return null;
    final p = '$v'.split(':');
    if (p.length < 2) return null;
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  int _mins(TimeOfDay t) => t.hour * 60 + t.minute;
  String _hm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  String _hms(TimeOfDay t) => '${_hm(t)}:00';

  /// Ca đầu ngày: ca còn dùng và kết thúc sớm nhất.
  _CaDraft? get _caDau {
    final ds = _draft.where((r) => !r.xoa);
    if (ds.isEmpty) return null;
    return ds.reduce((a, b) => _mins(b.ketthuc) < _mins(a.ketthuc) ? b : a);
  }

  /// Ca cuối ngày: ca còn dùng và bắt đầu muộn nhất.
  _CaDraft? get _caCuoi {
    final ds = _draft.where((r) => !r.xoa);
    if (ds.isEmpty) return null;
    return ds.reduce((a, b) => _mins(b.batdau) >= _mins(a.batdau) ? b : a);
  }

  /// Ca đầu bắt đầu lúc mở cửa, ca cuối kết thúc lúc đóng cửa.
  /// Hai điều kiện if ngăn ca bị ngược giờ (bắt đầu sau khi đã kết thúc).
  void _lienKetGio() {
    final dau = _caDau;
    if (dau != null && _mins(_moCuaEdit) < _mins(dau.ketthuc)) {
      dau.batdau = _moCuaEdit;
    }
    final cuoi = _caCuoi;
    if (cuoi != null && _mins(_dongCuaEdit) > _mins(cuoi.batdau)) {
      cuoi.ketthuc = _dongCuaEdit;
    }
  }

  DateTime _mondayThisWeek() {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return today.subtract(Duration(days: today.weekday - 1));
  }

  // ---------- kiểm tra giống phía server (để bật/tắt nút Lưu ngay trên màn hình) ----------
  String? _validate() {
    if (_moCuaEdit != _moCua || _dongCuaEdit != _dongCua) {
      return 'Giờ hoạt động đã đổi nhưng chưa lưu, hãy bấm "Lưu giờ hoạt động" trước.';
    }
    final active = _draft.where((r) => !r.xoa).toList()
      ..sort((a, b) => _mins(a.batdau).compareTo(_mins(b.batdau)));
    if (active.isEmpty) return 'Phải còn lại ít nhất 1 ca làm.';

    for (final r in active) {
      if (!RegExp(r'^[a-z][a-z0-9_]{1,19}$').hasMatch(r.maca)) {
        return 'Mã ca "${r.maca}" không hợp lệ (chữ thường, số, gạch dưới).';
      }
      if (_mins(r.batdau) >= _mins(r.ketthuc)) {
        return 'Ca "${r.maca}": giờ bắt đầu phải trước giờ kết thúc.';
      }
      if (r.hesoca <= 0) return 'Ca "${r.maca}": hệ số phải lớn hơn 0.';
    }
    for (var i = 1; i < active.length; i++) {
      if (_mins(active[i].batdau) == _mins(active[i - 1].batdau)) {
        return 'Có 2 ca cùng bắt đầu một giờ (${_hm(active[i].batdau)}).';
      }
    }
    if (_mins(active.first.batdau) != _mins(_moCua)) {
      return 'Ca đầu tiên ("${active.first.maca}") phải bắt đầu đúng giờ mở cửa (${_hm(_moCua)}).';
    }
    for (var i = 1; i < active.length; i++) {
      final prev = active[i - 1], cur = active[i];
      if (_mins(cur.batdau) > _mins(prev.ketthuc)) {
        return 'Có khoảng trống giữa ca "${prev.maca}" và ca "${cur.maca}".';
      }
      if (_mins(prev.ketthuc) - _mins(cur.batdau) > 30) {
        return 'Ca "${prev.maca}" và ca "${cur.maca}" đè lên nhau quá 30 phút (chỉ cho tối đa 30 phút để bàn giao).';
      }
    }
    if (_mins(active.last.ketthuc) != _mins(_dongCua)) {
      return 'Ca cuối ("${active.last.maca}") phải kết thúc đúng giờ đóng cửa (${_hm(_dongCua)}).';
    }
    return null;
  }

  // ---------- hành động ----------
  void _addRow() {
    setState(() {
      // Mã ca mới không được trùng mã nào đang có trong bản nháp
      // (kể cả ca đã lưu trước đó tên ca_moi_1, ca_moi_2...)
      final daCo = _draft.map((r) => r.maca).toSet();
      String ma;
      do {
        ma = 'ca_moi_${++_newSeq}';
      } while (daCo.contains(ma));
      _draft.add(_CaDraft(
        maca: ma,
        batdau: _dongCua,
        ketthuc: _dongCua,
        hesoca: 1,
        isNew: true,
      ));
      _lienKetGio();
    });
  }

  void _removeOrToggle(_CaDraft r) {
    setState(() {
      if (r.isNew) {
        _draft.remove(r);
      } else {
        r.xoa = !r.xoa;
      }
      _lienKetGio();
    });
  }


  Future<void> _saveDeXuat() async {
    final loi = _validate();
    if (loi != null) {
      showMsg(context, loi);
      return;
    }
    final minDate = _mondayThisWeek().add(const Duration(days: 14));
    final chosen = await showDatePicker(
      context: context,
      initialDate: minDate,
      firstDate: minDate,
      lastDate: minDate.add(const Duration(days: 365)),
      selectableDayPredicate: (d) => d.weekday == DateTime.monday,
      helpText: 'Chọn thứ Hai áp dụng (phải sau cả tuần sau)',
    );
    if (chosen == null || !mounted) return;

    final payload = _draft
        .map((r) => r.xoa
        ? {'maca': r.maca, 'xoa': true}
        : {
      'maca': r.maca,
      'xoa': false,
      'giobatdau': _hms(r.batdau),
      'gioketthuc': _hms(r.ketthuc),
      'hesoca': r.hesoca,
    })
        .toList();

    try {
      await callRpc('ad_de_xuat_doi_ca', {
        'p_thaydoi': payload,
        'p_hieuluc_tu':
        '${chosen.year.toString().padLeft(4, '0')}-${chosen.month.toString().padLeft(2, '0')}-${chosen.day.toString().padLeft(2, '0')}',
      });
      if (!mounted) return;
      showMsg(context,
          'Đã lưu đề xuất, áp dụng từ thứ Hai ${chosen.day}/${chosen.month}/${chosen.year}. Đã báo cho nhân viên.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _huyDeXuat() async {
    final sure = await confirmDialog(context,
        title: 'Hủy đề xuất?',
        message: 'Bỏ toàn bộ thay đổi ca làm đang chờ áp dụng.',
        okText: 'Hủy đề xuất',
        danger: true);
    if (!sure) return;
    try {
      await callRpc('ad_huy_dexuat_ca');
      if (!mounted) return;
      showMsg(context, 'Đã hủy đề xuất.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // Luu so nguoi toi thieu cua 1 ca - ap dung NGAY (khac voi de xuat doi
  // gio/he so, vi so nguoi can khong lam xao tron lich da dang ky).
  Future<void> _saveSoNguoi(_CaDraft r) async {
    try {
      await callRpc('ad_dat_so_nguoi_ca', {
        'p_maca': r.maca,
        'p_so_nguoi_toi_thieu': r.soNguoiToiThieu,
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu số người tối thiểu cho ca "${r.maca}".');
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _saveGioHoatDong() async {
    try {
      await callRpc('ad_luu_gio_hoatdong', {
        'p_mo': _hms(_moCuaEdit),
        'p_dong': _hms(_dongCuaEdit),
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu giờ hoạt động.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // ---------- giao diện ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Cài đặt ca làm'),
        actions: [
          IconButton(
            tooltip: 'Khôi phục như cũ (bỏ thay đổi chưa lưu)',
            icon: const Icon(Icons.restore),
            onPressed: (_loading || !_coThayDoiCucBo) ? null : _khoiPhuc,
          ),
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppStyle.primary,
        onPressed: _addRow,
        icon: const Icon(Icons.add),
        label: const Text('Thêm ca'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : _body(),
    );
  }

  Widget _body() {
    final loi = _validate();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          if (_coDeXuat) _deXuatBanner(),
          _gioHoatDongCard(),
          const SizedBox(height: 10),
          const InfoBanner(
              'Sửa ca KHÔNG áp dụng ngay: chọn ngày hiệu lực là một thứ Hai, phải '
                  'SAU CẢ TUẦN SAU (vì tuần sau nhân sự đã đăng ký lịch làm theo ca cũ '
                  'rồi, đổi sớm hơn sẽ xáo trộn lịch đó) rồi lưu thành đề xuất, nhân '
                  'viên sẽ được báo trước. '
                  'Các ca còn lại phải phủ kín từ giờ mở đến giờ đóng cửa, không được '
                  'có khoảng trống; 2 ca liền nhau được đè lên nhau tối đa 30 phút.'),
          const SizedBox(height: 10),
          for (final r in _draft) _row(r),
          const SizedBox(height: 10),
          if (loi != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(AppStyle.radius),
                border: Border.all(color: AppStyle.danger),
              ),
              child: Text(loi, style: const TextStyle(color: AppStyle.danger, fontSize: 13)),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary, minimumSize: const Size(0, 48)),
            onPressed: loi == null ? _saveDeXuat : null,
            icon: const Icon(Icons.event_available),
            label: Text(_coDeXuat
                ? 'Lưu đề xuất (thay thế đề xuất đang chờ)'
                : 'Lưu thành đề xuất & chọn ngày áp dụng'),
          ),
        ],
      ),
    );
  }

  Widget _deXuatBanner() {
    final dx = Map<String, dynamic>.from(_data!['dexuat'] as Map);
    final items = asList(dx['items']);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: kAmber),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, size: 18, color: kAmber),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Đang chờ áp dụng từ thứ Hai ${dm('${dx['hieuluc_tu']}')}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppStyle.ink)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final it in items)
            Text(
              it['xoa'] == true
                  ? '• Ngừng dùng ca "${it['maca']}"'
                  : '• ${it['maca']}: ${hm(it['giobatdau'])}-${hm(it['gioketthuc'])} · hệ số x${it['hesoca']}',
              style: const TextStyle(fontSize: 13, color: AppStyle.ink),
            ),
          const SizedBox(height: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: AppStyle.danger),
            onPressed: _huyDeXuat,
            child: const Text('Hủy đề xuất'),
          ),
        ],
      ),
    );
  }

  Widget _gioHoatDongCard() {
    final changed = _moCuaEdit != _moCua || _dongCuaEdit != _dongCua;
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Giờ hoạt động của quán',
              style: TextStyle(fontWeight: FontWeight.w700, color: AppStyle.primary)),
          const SizedBox(height: 2),
          Text(
            _coDeXuat
                ? 'Đang có đề xuất ca chờ áp dụng nên chưa đổi giờ hoạt động được.'
                : 'Áp dụng ngay. Các ca làm phải phủ kín đúng khoảng này.',
            style: const TextStyle(fontSize: 12, color: AppStyle.soft),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TimeField(
                  label: 'Mở cửa',
                  value: _moCuaEdit,
                  enabled: !_coDeXuat,
                  onPick: (t) => setState(() {
                    _moCuaEdit = t;
                    _lienKetGio();
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TimeField(
                  label: 'Đóng cửa',
                  value: _dongCuaEdit,
                  enabled: !_coDeXuat,
                  onPick: (t) => setState(() {
                    _dongCuaEdit = t;
                    _lienKetGio();
                  }),
                ),
              ),
            ],
          ),
          if (changed && !_coDeXuat) ...[
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: _saveGioHoatDong,
              child: const Text('Lưu giờ hoạt động'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(_CaDraft r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: r.xoa ? const Color(0xFFF5F5F5) : Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: r.isNew ? AppStyle.primary : AppStyle.line),
      ),
      child: Opacity(
        opacity: r.xoa ? 0.5 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: r.isNew
                      ? TextFormField(
                    initialValue: r.maca,
                    decoration: const InputDecoration(
                        labelText: 'Mã ca', helperText: 'VD: ca_dem'),
                    onChanged: (v) => r.maca = v.trim().toLowerCase(),
                  )
                      : Row(
                    children: [
                      Text(r.maca,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              decoration: null)),
                      if (r.xoa) ...[
                        const SizedBox(width: 8),
                        const Text('(sẽ ngừng dùng)',
                            style: TextStyle(fontSize: 12, color: AppStyle.danger)),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: r.isNew ? 'Bỏ ca mới này' : (r.xoa ? 'Phục hồi' : 'Ngừng dùng'),
                  icon: Icon(r.isNew
                      ? Icons.close
                      : (r.xoa ? Icons.undo : Icons.delete_outline)),
                  color: r.xoa ? AppStyle.primary : AppStyle.danger,
                  onPressed: () => setState(() => _removeOrToggle(r)),
                ),
              ],
            ),
            if (!r.xoa) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _TimeField(
                      label: 'Bắt đầu',
                      value: r.batdau,
                      enabled: r != _caDau,
                      onPick: (t) => setState(() {
                        r.batdau = t;
                        _lienKetGio();
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TimeField(
                      label: 'Kết thúc',
                      value: r.ketthuc,
                      enabled: r != _caCuoi,
                      onPick: (t) => setState(() {
                        r.ketthuc = t;
                        _lienKetGio();
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: TextFormField(
                      initialValue: '${r.hesoca}',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Hệ số'),
                      onChanged: (v) =>
                          setState(() => r.hesoca = double.tryParse(v.trim()) ?? r.hesoca),
                    ),
                  ),
                ],
              ),
            ],
            if (!r.xoa && !r.isNew) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextFormField(
                      initialValue: '${r.soNguoiToiThieu}',
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Số người tối thiểu',
                          helperText: 'Dùng cho xếp lịch tự động'),
                      onChanged: (v) => r.soNguoiToiThieu =
                          int.tryParse(v.trim()) ?? r.soNguoiToiThieu,
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => _saveSoNguoi(r),
                    child: const Text('Lưu'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField(
      {required this.label, required this.value, required this.onPick, this.enabled = true});
  final String label;
  final TimeOfDay value;
  final bool enabled;
  final void Function(TimeOfDay) onPick;

  String _text(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: !enabled
          ? null
          : () async {
        final picked = await showTimePicker(context: context, initialTime: value);
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, enabled: enabled),
        child: Text(_text(value),
            style: TextStyle(fontSize: 16, color: enabled ? AppStyle.ink : AppStyle.soft)),
      ),
    );
  }
}