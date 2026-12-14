// lib/schedule_page.dart
//
// XEM LỊCH LÀM VIỆC CỦA CẢ QUÁN (từ 3 tuần trước đến tuần sau) - dạng BẢNG
// giống bảng đăng ký lịch (shift_register_page.dart) và bảng phân công/chốt
// lịch (shift_assign_page.dart): hàng = ca, cột = 7 ngày, dùng chung WeekGrid.
// Khác với 2 trang kia: đây CHỈ XEM, không chạm vào ô được (onCellTap = null).
// Tuần sau có 2 trạng thái: DỰ KIẾN (chưa chốt) và ĐÃ CHỐT.
// Khi lịch còn dự kiến, nhân viên gửi được yêu cầu chỉnh sửa cho quản lý.
//
// Dữ liệu: nv_lich_quan(p_tuan) - trả về cùng cấu trúc ca/dang_ky như bên
// shift_register_page.dart nên dùng chung được WeekGrid.
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';
import 'week_grid.dart';

/// Xem lịch làm việc của cả quán: từ 3 tuần trước đến tuần sau.
/// Tuần sau có 2 trạng thái: DỰ KIẾN (chưa chốt) và ĐÃ CHỐT.
/// Khi lịch còn dự kiến, nhân viên gửi được yêu cầu chỉnh sửa cho quản lý.
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  static const _tabs = [
    (-3, '3 tuần trước'),
    (-2, '2 tuần trước'),
    (-1, 'Tuần trước'),
    (0, 'Tuần này'),
    (1, 'Tuần sau'),
  ];

  int _tuan = 0;
  bool _onlyMine = false;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;
  int _reqId = 0; // bỏ qua kết quả của lần tải cũ khi bấm đổi tuần nhanh

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<String> get _days {
    final d0 = DateTime.tryParse('${_data?['tu_ngay']}');
    if (d0 == null) return [];
    return List.generate(7, (i) => isoOf(d0.add(Duration(days: i))));
  }

  // ---------- tải dữ liệu ----------
  Future<void> _load() async {
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('nv_lich_quan', {'p_tuan': _tuan});
      if (!mounted || id != _reqId) return;
      setState(() => _data = Map<String, dynamic>.from(res as Map));
    } catch (e) {
      if (mounted && id == _reqId) setState(() => _error = errText(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  void _selectWeek(int t) {
    if (t == _tuan) return;
    setState(() => _tuan = t);
    _load();
  }

  // ---------- gửi yêu cầu chỉnh sửa ----------
  Future<void> _sendRequest() async {
    final tu = _data?['tu_ngay'];
    if (tu == null) return;
    final ctl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yêu cầu chỉnh sửa lịch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Mô tả chỗ sai sót để quản lý xem xét. Ví dụ: "Thứ Tư thiếu người ca chiều", "Tôi bị xếp trùng ca".',
              style: TextStyle(fontSize: 13, color: AppStyle.soft),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              autofocus: true,
              minLines: 3,
              maxLines: 5,
              maxLength: 300,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Nội dung yêu cầu',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Gửi quản lý'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (text == null) return;

    try {
      await callRpc('nv_gui_yeucau_sua_lich', {
        'p_tuan_tu_ngay': '$tu',
        'p_noidung': text,
      });
      if (!mounted) return;
      showMsg(context, 'Đã gửi yêu cầu chỉnh sửa cho quản lý');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  /// Những người hiển thị trong một ô (ngày, ca) - có thể nhiều người cùng ca.
  /// Màu tên giống quy ước ở trang đăng ký/phân công: cam = chờ chốt, xanh =
  /// đã chốt; riêng tên của chính mình luôn tô màu chính (primary) và in đậm.
  List<GridPerson> _people(String day, String maca) {
    final d = _data;
    if (d == null) return const [];
    final me = d['toi'];
    var entries = asList(d['dang_ky'])
        .where((e) => '${e['ngaylam']}' == day && '${e['maca']}' == maca)
        .toList();
    if (_onlyMine) entries = entries.where((e) => e['manhansu'] == me).toList();

    return [
      for (final e in entries)
        GridPerson(
          e['manhansu'] == me ? 'Bạn' : '${e['ten']}',
          e['manhansu'] == me
              ? AppStyle.primary
              : (e['trangthai'] == 'da_dang_ky' ? kAmber : kGreen),
          bold: e['manhansu'] == me,
        ),
    ];
  }

  // ---------- giao diện ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Lịch làm việc'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          _weekTabs(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? ErrorView(_error!, _load)
                : _content(),
          ),
        ],
      ),
    );
  }

  Widget _weekTabs() {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (final t in _tabs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(t.$2),
                selected: _tuan == t.$1,
                selectedColor: AppStyle.primary,
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppStyle.line),
                labelStyle: TextStyle(
                  color: _tuan == t.$1 ? Colors.white : AppStyle.ink,
                  fontWeight: FontWeight.w600,
                ),
                showCheckmark: false,
                onSelected: (_) => _selectWeek(t.$1),
              ),
            ),
        ],
      ),
    );
  }

  Widget _content() {
    final d = _data;
    if (d == null) return const SizedBox.shrink();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          CardBox(
            child: Row(
              children: [
                const Icon(Icons.event_note, color: AppStyle.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tuần ${dm('${d['tu_ngay']}')} - ${dm('${d['den_ngay']}')}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppStyle.ink)),
                      const SizedBox(height: 2),
                      Text(_weekNote('${d['trangthai']}'),
                          style:
                          const TextStyle(color: AppStyle.soft, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_tuan == 1 && '${d['trangthai']}' == 'du_kien')
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const InfoBanner(
                      'Lịch DỰ KIẾN: quản lý chưa chốt, có thể còn thay đổi. '
                          'Nếu thấy sai sót, bạn có thể gửi yêu cầu chỉnh sửa.'),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
                    onPressed: _sendRequest,
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Yêu cầu chỉnh sửa'),
                  ),
                ],
              ),
            ),
          if (_tuan == 1) _requestsCard(asList(d['yeu_cau'] ?? const [])),
          Row(
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Cả quán')),
                  ButtonSegment(value: true, label: Text('Của tôi')),
                ],
                selected: {_onlyMine},
                onSelectionChanged: (s) => setState(() => _onlyMine = s.first),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Dot(AppStyle.primary, 'Bạn'),
              _Dot(kAmber, 'Đồng nghiệp (chờ chốt)'),
              _Dot(kGreen, 'Đồng nghiệp (đã chốt)'),
            ],
          ),
          const SizedBox(height: 10),
          WeekGrid(
            days: _days,
            ca: asList(d['ca']),
            peopleOf: _people,
            // chỉ xem, không chạm vào ô được
            onCellTap: null,
            highlight: (day, maca) => day == '${d['hom_nay']}',
          ),
        ],
      ),
    );
  }

  String _weekNote(String tt) {
    if (_tuan != 1) return _tuan == 0 ? 'Tuần hiện tại.' : 'Tuần đã qua.';
    if (tt == 'du_kien') return 'Lịch tuần sau - DỰ KIẾN, chưa chốt.';
    if (tt == 'da_chot') return 'Lịch tuần sau - ĐÃ CHỐT, là lịch chính thức.';
    return 'Chưa có ca nào được đăng ký cho tuần sau.';
  }

  Widget _requestsCard(List<Map<String, dynamic>> raw) {
    if (raw.isEmpty) return const SizedBox.shrink();
    String label(String s) {
      switch (s) {
        case 'da_xu_ly':
          return 'Đã xử lý';
        case 'tu_choi':
          return 'Từ chối';
        default:
          return 'Chờ xử lý';
      }
    }

    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Yêu cầu bạn đã gửi',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: AppStyle.primary)),
          const SizedBox(height: 6),
          for (final r in raw)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text('${r['noidung']}',
                        style: const TextStyle(
                            fontSize: 13, color: AppStyle.ink)),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                      label(r['trangthai']?.toString() ?? ''), AppStyle.primary),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Chấm màu + chữ chú thích (giống trang đăng ký/phân công lịch).
class _Dot extends StatelessWidget {
  const _Dot(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(fontSize: 12, color: AppStyle.ink)),
    ]);
  }
}