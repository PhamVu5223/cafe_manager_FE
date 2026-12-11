// lib/shift_register_page.dart
//
// TRANG ĐĂNG KÝ LỊCH TUẦN SAU (dành cho nhân viên) - dạng BẢNG như file Excel của quán.
// Cách dùng: hàng = ca, cột = ngày. Nhân viên CHỈ thấy ca của chính mình (không thấy người khác đăng ký);
// quản lý mới là người nhận lịch tổng hợp của mọi người.
// Chạm vào ô để chọn / bỏ chọn ca của MÌNH, xong bấm "Lưu và gửi quản lý".
// Màu tên:
//   - Cam   : ca đăng ký, chờ quản lý chốt (lịch tạm)
//   - Xanh  : ca quản lý đã chốt
//   - Nâu đậm, in đậm: ca bạn đang chọn nhưng chưa lưu
// Khi quản lý đã chốt lịch tuần sau thì bảng chỉ để xem, không sửa được nữa.
//
// Dữ liệu: nv_lich_quan(p_tuan = 1) để xem cả tuần của mọi người,
//          nv_luu_lich_tuan_sau để lưu danh sách ca của riêng mình.
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';
import 'week_grid.dart';

class ShiftRegisterPage extends StatefulWidget {
  const ShiftRegisterPage({super.key});

  @override
  State<ShiftRegisterPage> createState() => _ShiftRegisterPageState();
}

class _ShiftRegisterPageState extends State<ShiftRegisterPage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  String _tuNgay = '';
  String _denNgay = '';
  String _trangThai = 'trong'; // trong | du_kien | da_chot (cả tuần)
  int _toi = 0; // mã nhân sự của mình
  List<Map<String, dynamic>> _ca = [];
  List<Map<String, dynamic>> _dangKy = []; // đăng ký của RIÊNG MÌNH

  /// 'yyyy-MM-dd|maca' -> trạng thái đã lưu trên server của RIÊNG MÌNH
  Map<String, String> _mine = {};

  /// Các ca mình đang chọn trên màn hình (gồm cả ca đã lưu và ca mới chọn)
  final Set<String> _draft = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Quản lý đã chốt hết: nhân viên không được sửa nữa.
  bool get _locked => _trangThai == 'da_chot';

  /// Có thay đổi chưa lưu không (so sánh lựa chọn trên màn hình với bản trên server).
  bool get _dirty {
    final saved = _mine.keys.toSet();
    return saved.length != _draft.length || !saved.containsAll(_draft);
  }

  List<String> get _days {
    final d0 = DateTime.tryParse(_tuNgay);
    if (d0 == null) return [];
    return List.generate(7, (i) => isoOf(d0.add(Duration(days: i))));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final m = Map<String, dynamic>.from(
          await callRpc('nv_lich_quan', {'p_tuan': 1}) as Map);
      final toi = m['toi'] as int;
      // chỉ giữ đăng ký của chính mình, bỏ đăng ký của người khác
      final dk = asList(m['dang_ky']).where((x) => x['manhansu'] == toi).toList();
      final mine = <String, String>{};
      for (final x in dk) {
        if (x['manhansu'] == toi) mine['${x['ngaylam']}|${x['maca']}'] = '${x['trangthai']}';
      }
      if (!mounted) return;
      setState(() {
        _tuNgay = '${m['tu_ngay']}';
        _denNgay = '${m['den_ngay']}';
        _trangThai = '${m['trangthai']}';
        _toi = toi;
        _ca = asList(m['ca']);
        _dangKy = dk;
        _mine = mine;
        _draft
          ..clear()
          ..addAll(mine.keys);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final list = _draft.map((k) {
        final p = k.split('|');
        return {'ngaylam': p[0], 'maca': p[1]};
      }).toList();
      final r = Map<String, dynamic>.from(
          await callRpc('nv_luu_lich_tuan_sau', {'p_ca': list}) as Map);
      if (!mounted) return;
      showMsg(
          context,
          r['thongbao'] == true
              ? 'Đã lưu lịch và gửi thông báo cho quản lý'
              : 'Lịch không có thay đổi mới');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Chạm vào một ô: chọn / bỏ chọn ca của mình.
  void _tapCell(String day, String maca) {
    if (_locked) {
      showMsg(context, 'Quản lý đã chốt lịch tuần sau, bạn không thể sửa');
      return;
    }
    final key = '$day|$maca';
    if (_mine[key] == 'da_chot') {
      showMsg(context, 'Ca này đã được chốt, không thể bỏ. Hãy dùng Pass ca.');
      return;
    }
    setState(() {
      if (!_draft.remove(key)) _draft.add(key);
    });
  }

  /// Trong ô chỉ hiện chữ "Bạn" nếu mình đang chọn ca đó (theo lựa chọn hiện tại trên màn hình).
  List<GridPerson> _people(String day, String maca) {
    final key = '$day|$maca';
    final out = <GridPerson>[];
    if (_draft.contains(key)) {
      final st = _mine[key];
      // tên mình hiển thị là "Bạn" cho dễ nhận ra
      const ten = 'Bạn';
      out.insert(
          0,
          GridPerson(
              ten,
              st == 'da_chot'
                  ? kGreen
                  : st == 'da_dang_ky'
                  ? kAmber
                  : AppStyle.primary,
              bold: true));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Đăng ký lịch tuần sau'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : _content(),
      bottomNavigationBar:
      (_loading || _error != null || _locked) ? null : _saveBar(),
    );
  }

  Widget _content() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CardBox(
            child: Row(
              children: [
                const Icon(Icons.event_available, color: AppStyle.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tuần ${dm(_tuNgay)} - ${dm(_denNgay)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16, color: AppStyle.ink)),
                      const SizedBox(height: 2),
                      Text(
                        _locked
                            ? 'Quản lý đã chốt lịch tuần này.'
                            : 'Chạm vào ô để chọn hoặc bỏ ca của bạn, rồi bấm Lưu. Bạn chỉ thấy ca của mình.',
                        style: const TextStyle(color: AppStyle.soft, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!_locked)
            const InfoBanner(
                'Lịch chưa được quản lý chốt chỉ là lịch tạm thời và có thể thay đổi. '
                    'Chỉ ca màu xanh (đã chốt) mới là lịch chính thức.'),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Dot(AppStyle.primary, 'Bạn đang chọn (chưa lưu)'),
              _Dot(kAmber, 'Chờ chốt'),
              _Dot(kGreen, 'Đã chốt'),
            ],
          ),
          const SizedBox(height: 10),
          WeekGrid(
            days: _days,
            ca: _ca,
            peopleOf: _people,
            onCellTap: _tapCell,
            // tô nền ô mà mình đang đăng ký
            highlight: (d, m) => _draft.contains('$d|$m'),
          ),
        ],
      ),
    );
  }

  /// Thanh dưới: số ca đã chọn + nút lưu.
  Widget _saveBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, -2))],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Đã chọn ${_draft.length} ca',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppStyle.ink)),
                  Text(
                    _dirty ? 'Có thay đổi chưa lưu' : 'Đã lưu, chờ quản lý chốt',
                    style: TextStyle(
                        fontSize: 12, color: _dirty ? AppStyle.danger : AppStyle.soft),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                minimumSize: const Size(0, 48),
              ),
              onPressed: (_dirty && !_saving) ? _save : null,
              icon: _saving
                  ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send),
              label: const Text('Lưu và gửi quản lý'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chấm màu + chữ chú thích.
class _Dot extends StatelessWidget {
  const _Dot(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(fontSize: 12, color: AppStyle.ink)),
    ]);
  }
}