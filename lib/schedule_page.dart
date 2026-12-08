import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Xem lịch làm việc của cả quán: từ 3 tuần trước đến tuần sau.
/// Tuần sau có 2 trạng thái: DỰ KIẾN (chưa chốt) và ĐÃ CHỐT.
/// Khi lịch còn dự kiến, nhân viên gửi được yêu cầu chỉnh sửa cho quản lý.
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  static const _amber = Color(0xFFFFB74D);
  static const _amberBg = Color(0xFFFFF3E0);
  static const _green = Color(0xFF2E7D32);

  static const _tabs = [
    (-3, '3 tuần trước'),
    (-2, '2 tuần trước'),
    (-1, 'Tuần trước'),
    (0, 'Tuần này'),
    (1, 'Tuần sau'),
  ];

  static const _thu = [
    'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'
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

  // ---------- tiện ích ----------
  String _dm(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _caName(String maca) {
    switch (maca) {
      case 'ca_sang':
        return 'Ca sáng';
      case 'ca_chieu':
        return 'Ca chiều';
      case 'ca_trua':
        return 'Ca trưa';
      case 'ca_toi':
        return 'Ca tối';
      default:
        final t = maca.replaceAll('_', ' ').trim();
        return t.isEmpty ? maca : t[0].toUpperCase() + t.substring(1);
    }
  }

  String _hm(dynamic t) {
    final s = '$t';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  // ---------- tải dữ liệu ----------
  Future<void> _load() async {
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc(
        'nv_lich_quan',
        params: {
          'p_sdt': AppSession.sdt,
          'p_password': AppSession.password,
          'p_tuan': _tuan,
        },
      );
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
      await Supabase.instance.client.rpc('nv_gui_yeucau_sua_lich', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_tuan_tu_ngay': '$tu',
        'p_noidung': text,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi yêu cầu chỉnh sửa cho quản lý')),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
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
        title: const Text('Lịch làm việc'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              _weekTabs(),
              Expanded(child: _content()),
            ],
          ),
        ),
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null || _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Không tải được dữ liệu',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppStyle.danger)),
              const SizedBox(height: 12),
              FilledButton(
                style:
                FilledButton.styleFrom(backgroundColor: AppStyle.primary),
                onPressed: _load,
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final d = _data!;
    final start = DateTime.parse('${d['tu_ngay']}');
    final end = DateTime.parse('${d['den_ngay']}');
    final today = '${d['hom_nay']}';
    final me = d['toi'];
    final ca = (d['ca'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final entries = (d['dang_ky'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    // gom theo 'ngày|ca'
    final byCell = <String, List<Map<String, dynamic>>>{};
    for (final e in entries) {
      (byCell['${e['ngaylam']}|${e['maca']}'] ??= []).add(e);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text('Tuần ${_dm(start)} – ${_dm(end)}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: AppStyle.ink)),
          const SizedBox(height: 8),
          _statusBanner('${d['trangthai']}'),
          if (_tuan == 1) _requestsCard(d['yeu_cau'] as List),
          const SizedBox(height: 10),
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
          _legend(),
          const SizedBox(height: 10),
          for (var i = 0; i < 7; i++)
            _dayCard(start.add(Duration(days: i)), i, ca, byCell, me, today),
        ],
      ),
    );
  }

  Widget _statusBanner(String tt) {
    // Chỉ tuần sau mới có trạng thái dự kiến / đã chốt
    if (_tuan != 1) {
      final text = _tuan == 0 ? 'Tuần hiện tại' : 'Tuần đã qua';
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppStyle.radius),
        ),
        child: Row(
          children: [
            Icon(_tuan == 0 ? Icons.today : Icons.history,
                size: 18, color: AppStyle.soft),
            const SizedBox(width: 8),
            Text(text,
                style: const TextStyle(color: AppStyle.soft, fontSize: 13)),
          ],
        ),
      );
    }

    if (tt == 'du_kien') {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _amberBg,
          borderRadius: BorderRadius.circular(AppStyle.radius),
          border: Border.all(color: _amber),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.hourglass_top, size: 20, color: Color(0xFFE65100)),
                SizedBox(width: 8),
                Text('Lịch DỰ KIẾN',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppStyle.ink)),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Quản lý chưa chốt lịch này, có thể còn thay đổi. '
                  'Nếu thấy sai sót, bạn có thể gửi yêu cầu chỉnh sửa.',
              style: TextStyle(fontSize: 13, color: AppStyle.ink),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: _sendRequest,
              icon: const Icon(Icons.edit_note),
              label: const Text('Yêu cầu chỉnh sửa'),
            ),
          ],
        ),
      );
    }

    if (tt == 'da_chot') {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0x1A2E7D32),
          borderRadius: BorderRadius.circular(AppStyle.radius),
          border: Border.all(color: _green),
        ),
        child: const Row(
          children: [
            Icon(Icons.verified, size: 20, color: _green),
            SizedBox(width: 8),
            Expanded(
              child: Text('Lịch ĐÃ CHỐT, đây là lịch chính thức.',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.ink)),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
      ),
      child: const Text('Chưa có ca nào được đăng ký cho tuần này.',
          style: TextStyle(color: AppStyle.soft)),
    );
  }

  Widget _requestsCard(List raw) {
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

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
      ),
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
                    child: Text('${(r as Map)['noidung']}',
                        style: const TextStyle(
                            fontSize: 13, color: AppStyle.ink)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppStyle.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(label('${r['trangthai']}'),
                        style: const TextStyle(
                            fontSize: 11, color: AppStyle.primary)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _legend() {
    Widget item(Color fill, Color border, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border, width: 1.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(text,
            style: const TextStyle(fontSize: 12, color: AppStyle.ink)),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        item(AppStyle.primary, AppStyle.primary, 'Của bạn'),
        item(Colors.white, AppStyle.line, 'Đồng nghiệp (đã chốt)'),
        item(_amberBg, _amber, 'Dự kiến'),
      ],
    );
  }

  Widget _dayCard(
      DateTime day,
      int i,
      List<Map<String, dynamic>> ca,
      Map<String, List<Map<String, dynamic>>> byCell,
      dynamic me,
      String today,
      ) {
    final dk = _key(day);
    final isToday = dk == today;

    // các dòng ca có nội dung để hiển thị
    final rows = <Widget>[];
    for (final c in ca) {
      final maca = '${c['maca']}';
      var list = byCell['$dk|$maca'] ?? const <Map<String, dynamic>>[];
      if (_onlyMine) list = list.where((e) => e['manhansu'] == me).toList();
      if (_onlyMine && list.isEmpty) continue;

      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 92,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_caName(maca),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: AppStyle.ink)),
                  Text('${_hm(c['giobatdau'])}–${_hm(c['gioketthuc'])}',
                      style:
                      const TextStyle(fontSize: 11, color: AppStyle.soft)),
                ],
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Text('—', style: TextStyle(color: AppStyle.soft))
                  : Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final e in list) _pill(e, me)],
              ),
            ),
          ],
        ),
      ));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: isToday ? Border.all(color: AppStyle.primary, width: 1.5) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${_thu[i]} · ${_dm(day)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.primary)),
              if (isToday) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppStyle.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text('Hôm nay',
                      style: TextStyle(fontSize: 10, color: Colors.white)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('Không có ca',
                  style: TextStyle(color: AppStyle.soft, fontSize: 13)),
            )
          else
            ...rows,
        ],
      ),
    );
  }

  Widget _pill(Map<String, dynamic> e, dynamic me) {
    final mine = e['manhansu'] == me;
    final tentative = e['trangthai'] == 'da_dang_ky';

    Color fill;
    Color border;
    Color text;
    if (mine) {
      fill = AppStyle.primary;
      border = AppStyle.primary;
      text = Colors.white;
    } else if (tentative) {
      fill = _amberBg;
      border = _amber;
      text = AppStyle.ink;
    } else {
      fill = Colors.white;
      border = AppStyle.line;
      text = AppStyle.ink;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tentative) ...[
            Icon(Icons.hourglass_top, size: 11, color: text),
            const SizedBox(width: 3),
          ],
          Text('${e['ten']}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: mine ? FontWeight.w700 : FontWeight.w500,
                  color: text)),
        ],
      ),
    );
  }
}