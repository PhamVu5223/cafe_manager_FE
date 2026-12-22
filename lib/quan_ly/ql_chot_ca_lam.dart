import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';
import 'ql_quy_chuan_xeplich.dart'; // cùng thư mục quan_ly/, không đổi
import '../for_all/fa_bang_dang_luoi.dart';

/// Màn hình phân công ca & chốt lịch (chỉ vai trò quản lý).
/// Mặc định là tuần sau; chọn "Tuần này" khi quên chốt: chỉ ca chưa bắt đầu mới sửa/chốt được.
class ShiftAssignPage extends StatefulWidget {
  const ShiftAssignPage({super.key});

  @override
  State<ShiftAssignPage> createState() => _ShiftAssignPageState();
}

class _ShiftAssignPageState extends State<ShiftAssignPage> {
  bool _loading = true; // đang tải lần đầu
  bool _busy = false; // đang gửi một thao tác lên server (khóa nút, tránh bấm đúp)
  String? _error;

  /// 0 = tuần này (dùng khi quên chốt), 1 = tuần sau
  int _tuan = 1;

  // Dữ liệu tuần đang xem do server trả về
  String _tuNgay = '';
  DateTime? _bayGio; // giờ Việt Nam lúc tải, để biết ca nào đã bắt đầu
  String _denNgay = '';
  String _trangThai = 'trong'; // trong | du_kien | da_chot
  List<Map<String, dynamic>> _ca = []; // các ca trong ngày (sáng/chiều/tối...)
  List<Map<String, dynamic>> _nhansu = []; // người có thể xếp ca
  List<Map<String, dynamic>> _dangKy = []; // từng dòng "ai làm ca nào ngày nào"
  List<Map<String, dynamic>> _nghi = []; // khoảng ngày nghỉ phép đã duyệt
  List<Map<String, dynamic>> _yeuCau = []; // yêu cầu chỉnh sửa lịch của nhân viên

  /// Các ca đang bị "XÓA TẠM" (làm mờ) - lưu theo madangky. Chưa xóa thật trên server,
  /// chỉ khi bấm "Lưu lịch" mới xóa hẳn (và không gửi thông báo cho nhân viên).
  final Set<int> _toDel = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Tải lại toàn bộ lịch tuần sau. [silent] = true thì không hiện vòng xoay
  /// (dùng sau mỗi thao tác để màn hình không bị nháy).
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = Map<String, dynamic>.from(await callRpc('ql_lich_tuan_sau', {'p_tuan': _tuan}) as Map);
      if (!mounted) return;
      setState(() {
        _tuNgay = '${r['tu_ngay']}';
        _denNgay = '${r['den_ngay']}';
        _trangThai = '${r['trangthai']}';
        _bayGio = DateTime.tryParse('${r['bay_gio']}');
        _ca = asList(r['ca']);
        _nhansu = asList(r['nhansu']);
        _dangKy = asList(r['dang_ky']);
        _nghi = asList(r['nghi']);
        _yeuCau = asList(r['yeu_cau']);
        // bỏ khỏi danh sách xóa tạm những ca không còn tồn tại
        final alive = _dangKy.map((x) => x['madangky'] as int).toSet();
        _toDel.removeWhere((id) => !alive.contains(id));
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Chạy một thao tác ghi dữ liệu: khóa nút -> gọi server -> báo kết quả -> tải lại.
  Future<void> _run(Future<dynamic> Function() action, {String? okMsg}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (okMsg != null && mounted) showMsg(context, okMsg);
      await _load(silent: true);
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------
  // Các hàm hỗ trợ tính toán trên dữ liệu đã tải
  // ---------------------------------------------------------------------

  /// 7 ngày của tuần sau, dạng 'yyyy-MM-dd'.
  List<String> get _days {
    final d0 = DateTime.tryParse(_tuNgay);
    if (d0 == null) return [];
    return List.generate(7, (i) => isoOf(d0.add(Duration(days: i))));
  }

  /// Những dòng đăng ký thuộc (ngày, ca) này.
  List<Map<String, dynamic>> _rowsOf(String ngay, String maca) => _dangKy
      .where((x) => '${x['ngaylam']}' == ngay && '${x['maca']}' == maca)
      .toList();
  /// Số giờ của một ca, tính từ giờ bắt đầu và kết thúc của ca đó.
  double _gioCuaCa(String maca) {
    final c = _ca.firstWhere((c) => '${c['maca']}' == maca,
        orElse: () => const {});
    if (c.isEmpty) return 0;
    int phut(dynamic t) {
      final p = '$t'.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }
    return (phut(c['gioketthuc']) - phut(c['giobatdau'])) / 60;
  }

  /// Giờ làm ước tính trong tuần của từng người (bỏ các ca đang xóa tạm).
  /// Trả về danh sách (tên, số ca, số giờ), xếp người nhiều giờ nhất lên đầu.
  List<(String, int, double)> get _gioTheoNguoi {
    final ten = <int, String>{};
    final soCa = <int, int>{};
    final gio = <int, double>{};
    for (final r in _dangKy) {
      if (_toDel.contains(r['madangky'])) continue;
      final ma = r['manhansu'] as int;
      ten[ma] = '${r['ten']}';
      soCa[ma] = (soCa[ma] ?? 0) + 1;
      gio[ma] = (gio[ma] ?? 0) + _gioCuaCa('${r['maca']}');
    }
    final ds = [for (final ma in ten.keys) (ten[ma]!, soCa[ma]!, gio[ma]!)];
    ds.sort((a, b) => b.$3.compareTo(a.$3));
    return ds;
  }

  /// Bảng "Giờ làm ước tính" hiện dưới lịch tuần.
  Widget _bangGio() {
    final ds = _gioTheoNguoi;
    if (ds.isEmpty) return const SizedBox.shrink();
    String h(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return CardBox(
      child: Column(
        children: [
          for (final (ten, soCa, gio) in ds)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(ten)),
                  Text('$soCa ca',
                      style: const TextStyle(color: AppStyle.soft)),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 60,
                    child: Text('${h(gio)} giờ',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          // quá 48 giờ (mức mặc định) thì tô đỏ để chú ý
                          color: gio > 48 ? AppStyle.danger : AppStyle.ink,
                        )),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
  /// Nhân sự này có đang nghỉ phép (đã duyệt) vào ngày [ngay] không?
  bool _onLeave(int manv, String ngay) => _nghi.any((x) =>
  x['manhansu'] == manv &&
      '${x['tungay']}'.compareTo(ngay) <= 0 &&
      '${x['denngay']}'.compareTo(ngay) >= 0);

  /// Nhân sự này đã có ca khác TRÙNG GIỜ với ca [maca] vào ngày [ngay] chưa?
  bool _overlap(int manv, String ngay, String maca) {
    final c0 = _ca.firstWhere((c) => '${c['maca']}' == maca);
    final s0 = hm(c0['giobatdau']), e0 = hm(c0['gioketthuc']);
    for (final x in _dangKy) {
      if (x['manhansu'] != manv || '${x['ngaylam']}' != ngay) continue;
      final c = _ca.firstWhere((c) => '${c['maca']}' == '${x['maca']}',
          orElse: () => <String, dynamic>{});
      if (c.isEmpty) continue;
      // chuỗi 'HH:MM' so sánh theo thứ tự chữ cái cũng đúng thứ tự thời gian
      if (hm(c['giobatdau']).compareTo(e0) < 0 && s0.compareTo(hm(c['gioketthuc'])) < 0) {
        return true;
      }
    }
    return false;
  }

  /// Ca (ngày, ca) đã bắt đầu chưa. Ca đã bắt đầu thì không thêm/bỏ/chốt nữa,
  /// nếu nhân viên đã làm thì sửa ở trang Chấm công.
  bool _daBatDau(String ngay, String maca) {
    if (_tuan == 1 || _bayGio == null) return false;
    final c = _ca.firstWhere((c) => '${c['maca']}' == maca, orElse: () => const {});
    final bd = DateTime.tryParse('$ngay ${hm(c['giobatdau'])}');
    return bd != null && !bd.isAfter(_bayGio!);
  }

  /// Số ca dự kiến còn chốt được (tuần này: chỉ ca chưa bắt đầu).
  int get _soDuKien => _dangKy
      .where((x) => x['trangthai'] == 'da_dang_ky' && x['da_bat_dau'] != true)
      .length;
  int get _soYeuCauCho => _yeuCau.where((x) => x['trangthai'] == 'cho_xu_ly').length;

  // ---------------------------------------------------------------------
  // Thao tác của quản lý
  // ---------------------------------------------------------------------

  /// Chạm vào chỗ trống của một ô: mở bảng chọn người để THÊM vào ca (ngày, ca).
  /// (Xóa / khôi phục thì chạm thẳng vào tên trong bảng, không cần mở cửa sổ.)
  Future<void> _openCell(String ngay, String maca) async {
    if (_daBatDau(ngay, maca)) {
      showMsg(context, 'Ca này đã bắt đầu, không xếp thêm được. Nếu nhân viên đã làm, hãy sửa ở trang Chấm công.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        // setSheet: vẽ lại danh sách sau khi dữ liệu trang chính đã tải lại
        builder: (ctx, setSheet) {
          final already = _rowsOf(ngay, maca).map((x) => x['manhansu']).toSet();
          return SafeArea(
            child: ConstrainedBox(
              constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Text('Thêm vào ${caName(maca).toLowerCase()} • ${thuNgay(ngay)}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                  for (final n in _nhansu)
                    _personTile(n, ngay, maca, already.contains(n['manhansu']), () async {
                      await _run(
                            () => callRpc('ql_gan_ca', {
                          'p_manhansu': n['manhansu'],
                          'p_maca': maca,
                          'p_ngaylam': ngay,
                        }),
                        okMsg: 'Đã thêm ${n['ten']} vào ca',
                      );
                      setSheet(() {});
                    }),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Một dòng người trong danh sách "Thêm người". Người không xếp được sẽ bị làm mờ kèm lý do.
  Widget _personTile(Map<String, dynamic> n, String ngay, String maca, bool inCa,
      VoidCallback onAdd) {
    final id = n['manhansu'] as int;
    String? why;
    if (inCa) {
      why = 'Đã trong ca này';
    } else if (_onLeave(id, ngay)) {
      why = 'Đang nghỉ phép';
    } else if (_overlap(id, ngay, maca)) {
      why = 'Đã có ca trùng giờ';
    }
    final isManager = n['vaitro'] == 'quan_ly';
    return ListTile(
      dense: true,
      enabled: why == null && !_busy,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: AppStyle.background,
        child: Icon(isManager ? Icons.manage_accounts : Icons.person,
            size: 18, color: AppStyle.primary),
      ),
      title: Text('${n['ten']}'),
      subtitle: Text(why ?? (isManager ? 'Quản lý' : 'Nhân viên')),
      trailing: why == null ? const Icon(Icons.add_circle_outline, color: kGreen) : null,
      onTap: (why == null && !_busy) ? onAdd : null,
    );
  }

  /// Chạm vào tên: bật/tắt "xóa tạm" (làm mờ). Chỉ đổi trên màn hình, chưa gửi lên server.
  void _toggleDel(Map<String, dynamic> r) {
    if (_busy) return;
    final madangky = r['madangky'] as int;
    if (r['da_bat_dau'] == true) {
      showMsg(context, 'Ca này đã bắt đầu, không bỏ được. Nếu cần, hãy sửa ở trang Chấm công.');
      return;
    }
    setState(() {
      if (!_toDel.remove(madangky)) _toDel.add(madangky);
    });
  }

  /// LƯU LỊCH: xóa hẳn các ca đang bị làm mờ. Không gửi thông báo cho nhân viên.
  Future<void> _saveDeletes() async {
    if (_toDel.isEmpty) return;
    await _run(
          () => callRpc('ql_luu_xoa_ca', {'p_ds': _toDel.toList()}),
      okMsg: 'Đã lưu lịch, đã xóa ${_toDel.length} ca',
    );
  }

  /// Chốt lịch tuần sau: mọi ca dự kiến chuyển thành đã chốt.
  Future<void> _chot() async {
    final ok = await confirmDialog(
      context,
      title: 'Chốt lịch tuần ${dm(_tuNgay)} - ${dm(_denNgay)}?',
      message: 'Có $_soDuKien ca dự kiến sẽ được chốt và nhân viên có ca sẽ nhận thông báo.\n\n'
          '${_tuan == 0 ? 'Đây là tuần đang chạy: chỉ chốt ca chưa bắt đầu. Ca đã qua mà nhân viên có làm thì sửa ở trang Chấm công.\n\n' : ''}'
          'Sau khi chốt, nhân viên không tự sửa lịch nữa (chỉ Pass ca hoặc nhờ quản lý).'
          '${_soYeuCauCho > 0 ? '\n\nLưu ý: còn $_soYeuCauCho yêu cầu chỉnh sửa chưa xử lý.' : ''}',
      okText: 'Chốt lịch',
    );
    if (!ok) return;
    await _run(() => callRpc('ql_chot_lich', {'p_tuan': _tuan}),
        okMsg: _tuan == 0 ? 'Đã chốt các ca chưa bắt đầu của tuần này' : 'Đã chốt lịch tuần sau');
  }

  /// Xử lý yêu cầu chỉnh sửa của nhân viên: đã xử lý (tuchoi=false) hoặc từ chối.
  Future<void> _handleRequest(Map<String, dynamic> y, bool tuChoi) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tuChoi ? 'Từ chối yêu cầu?' : 'Đánh dấu đã xử lý?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${y['ten']}: ${y['noidung']}'),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'Ghi chú (không bắt buộc)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Đóng')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: tuChoi ? AppStyle.danger : kGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tuChoi ? 'Từ chối' : 'Đã xử lý'),
          ),
        ],
      ),
    );
    final note = ctl.text.trim();
    ctl.dispose();
    if (ok != true) return;
    await _run(
          () => callRpc('ql_xuly_yeucau_sua', {
        'p_mayeucau': y['mayeucau'],
        'p_tuchoi': tuChoi,
        'p_ghichu': note.isEmpty ? null : note,
      }),
      okMsg: 'Đã cập nhật yêu cầu',
    );
  }

  // ---------------------------------------------------------------------
  // Giao diện
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        title: const Text('Phân công ca'),
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Quy định xếp lịch tự động',
            icon: const Icon(Icons.rule),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QuyDinhXepLichPage()),
            ),
          ),
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : () => _load(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, () => _load())
          : _content(),
      // Nút chốt lịch luôn nằm cuối màn hình
      bottomNavigationBar: (_loading || _error != null) ? null : _bottomBar(),
    );
  }

  /// Thanh dưới: "Lưu lịch" (xóa hẳn các tên đang mờ) và "Chốt lịch".
  /// Phải lưu xong các thay đổi rồi mới chốt được.
  Widget _bottomBar() {
    final hasDel = _toDel.isNotEmpty;
    final canChot = !_busy &&
        !hasDel &&
        (_soDuKien > 0 || (_tuan == 1 && _trangThai == 'du_kien'));
    final chotLabel = _soDuKien > 0
        ? 'Chốt lịch ($_soDuKien ca)'
        : switch (_trangThai) {
      'da_chot' => 'Đã chốt',
      'du_kien' => 'Chốt lịch',
      _ => 'Chưa có ca để chốt',
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: (hasDel && !_busy) ? _saveDeletes : null,
                  icon: const Icon(Icons.save),
                  label: Text(hasDel ? 'Lưu lịch (xóa ${_toDel.length})' : 'Lưu lịch'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
                  onPressed: canChot ? _chot : null,
                  icon: const Icon(Icons.lock_clock),
                  label: Text(hasDel ? 'Lưu lịch trước' : chotLabel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _header(),
          const SizedBox(height: 12),
          if (_yeuCau.isNotEmpty) ...[
            const SectionTitle('Yêu cầu chỉnh sửa lịch'),
            for (final y in _yeuCau) _requestCard(y),
            const SizedBox(height: 8),
          ],
          const SectionTitle('Bảng lịch tuần'),
          // Chạm vào ô để xem / thêm / bỏ người trong ca đó
          WeekGrid(
            days: _days,
            ca: _ca,
            peopleOf: _people,
            onCellTap: _openCell,
            noteOf: _thieuNguoi,
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.smart_toy_outlined, size: 14, color: AppStyle.soft),
              SizedBox(width: 6),
              Text('Biểu tượng robot = hệ thống tự động xếp (bù ca còn thiếu người)',
                  style: TextStyle(fontSize: 12, color: AppStyle.soft)),
            ],
          ),
          const SizedBox(height: 16),
          const SectionTitle('Giờ làm ước tính trong tuần'),
          _bangGio(),
          const SizedBox(height: 16),

        ],
      ),
    );
  }

  /// Đầu trang: tuần nào + trạng thái + chú thích màu.
  Widget _header() {
    final (text, color) = switch (_trangThai) {
      'da_chot' => ('Đã chốt', kGreen),
      'du_kien' => ('Dự kiến - chờ chốt', kAmber),
      _ => ('Chưa có đăng ký', AppStyle.soft),
    };
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chọn tuần: tuần này dùng khi quên chốt lịch
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Tuần này')),
              ButtonSegment(value: 1, label: Text('Tuần sau')),
            ],
            selected: {_tuan},
            onSelectionChanged: (_busy || _toDel.isNotEmpty)
                ? null
                : (v) {
                    setState(() => _tuan = v.first);
                    _load();
                  },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text('Tuần ${dm(_tuNgay)} - ${dm(_denNgay)}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700, color: AppStyle.ink)),
              ),
              StatusChip(text, color),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Chạm vào TÊN để xóa tạm (tên mờ đi), chạm lần nữa để khôi phục. Chạm chỗ trống của ô để thêm người. Bấm "Lưu lịch" để xóa hẳn các tên đang mờ (nhân viên không bị báo).',
            style: TextStyle(fontSize: 13, color: AppStyle.soft),
          ),
          if (_tuan == 0) ...[
            const SizedBox(height: 6),
            const Text(
              'Tuần đang chạy: chỉ thêm, bỏ, chốt được ca chưa bắt đầu.',
              style: TextStyle(fontSize: 13, color: kAmber, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: const [
              _Legend(kAmber, 'Dự kiến'),
              SizedBox(width: 16),
              _Legend(kGreen, 'Đã chốt'),
            ],
          ),
        ],
      ),
    );
  }

  /// Thẻ một yêu cầu chỉnh sửa lịch. Yêu cầu đang chờ có 2 nút xử lý.
  Widget _requestCard(Map<String, dynamic> y) {
    final cho = y['trangthai'] == 'cho_xu_ly';
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${y['ten']}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (!cho)
                StatusChip(y['trangthai'] == 'da_xu_ly' ? 'Đã xử lý' : 'Đã từ chối',
                    y['trangthai'] == 'da_xu_ly' ? kGreen : AppStyle.danger),
            ],
          ),
          const SizedBox(height: 4),
          Text('${y['noidung']}'),
          if (cho)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => _handleRequest(y, true),
                    child: const Text('Từ chối',
                        style: TextStyle(color: AppStyle.danger)),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: kGreen),
                    onPressed: _busy ? null : () => _handleRequest(y, false),
                    child: const Text('Đã xử lý'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Những người hiển thị trong ô: cam = dự kiến, xanh = đã chốt, mờ + gạch ngang = xóa tạm.
  /// Chạm vào tên để làm mờ / khôi phục ngay tại bảng. Biểu tượng robot = do
  /// hệ thống tự động xếp (xem sql/07_tu_dong_xep_lich.sql), không phải tự đăng ký.
  List<GridPerson> _people(String ngay, String maca) => [
    for (final r in _rowsOf(ngay, maca))
      GridPerson(
        '${r['ten']}',
        r['trangthai'] == 'da_chot' ? kGreen : kAmber,
        faded: _toDel.contains(r['madangky']),
        onTap: () => _toggleDel(r),
        icon: r['tu_dong'] == true ? Icons.smart_toy_outlined : null,
      ),
  ];

  /// "Thiếu N người" nếu số người đang xếp (chưa tính các dòng đang xóa tạm)
  /// còn ít hơn số người tối thiểu admin đã đặt cho ca này.
  String? _thieuNguoi(String ngay, String maca) {
    final c = _ca.firstWhere((c) => '${c['maca']}' == maca, orElse: () => const {});
    final toiThieu = int.tryParse('${c['so_nguoi_toi_thieu'] ?? 1}') ?? 1;
    final dangCo = _rowsOf(ngay, maca)
        .where((r) => !_toDel.contains(r['madangky']))
        .length;
    final thieu = toiThieu - dangCo;
    return thieu > 0 ? 'Thiếu $thieu người' : null;
  }
}

/// Chú thích màu nhỏ ở đầu trang (chấm màu + chữ).
class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              border: Border.all(color: color),
              borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
      ],
    );
  }
}
