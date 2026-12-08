import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Nhân viên: đăng ký ca làm cho tuần sau.
/// - Chọn ca (nháp) -> bấm "Lưu và gửi quản lý".
/// - Ca đã lưu nhưng quản lý chưa chốt = lịch TẠM THỜI ("Chờ chốt").
/// - Ca quản lý đã chốt = khóa, không đổi được.
class ShiftRegisterPage extends StatefulWidget {
  const ShiftRegisterPage({super.key});

  @override
  State<ShiftRegisterPage> createState() => _ShiftRegisterPageState();
}

enum _ChipState { none, draft, pending, confirmed }

class _ShiftRegisterPageState extends State<ShiftRegisterPage> {
  // Màu theo trạng thái
  static const _amber = Color(0xFFFFB74D);
  static const _amberBg = Color(0xFFFFF3E0);
  static const _green = Color(0xFF2E7D32);

  DateTime? _start; // thứ Hai của tuần sau
  List<Map<String, dynamic>> _ca = [];
  Map<String, String> _server = {}; // 'yyyy-mm-dd|maca' -> trạng thái đã lưu
  final Set<String> _draft = {}; // ca đang chọn trên màn hình
  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _thu = [
    'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------- tiện ích ----------
  String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _dm(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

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
      // ca_xxx -> "Ca xxx"
        final t = maca.replaceAll('_', ' ').trim();
        return t.isEmpty ? maca : t[0].toUpperCase() + t.substring(1);
    }
  }

  String _hm(dynamic t) {
    final s = '$t';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  bool get _dirty {
    final saved = _server.keys.toSet();
    return saved.length != _draft.length || !saved.containsAll(_draft);
  }

  int get _pendingCount => _draft
      .where((k) => _server[k] != 'da_chot')
      .length;

  // ---------- tải / lưu ----------
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc(
        'nv_lich_tuan_sau',
        params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
      );
      final m = Map<String, dynamic>.from(res as Map);
      final ca = (m['ca'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final server = <String, String>{};
      for (final d in (m['dang_ky'] as List)) {
        final x = Map<String, dynamic>.from(d as Map);
        server['${x['ngaylam']}|${x['maca']}'] = '${x['trangthai']}';
      }
      if (!mounted) return;
      setState(() {
        _start = DateTime.parse('${m['tu_ngay']}');
        _ca = ca;
        _server = server;
        _draft
          ..clear()
          ..addAll(server.keys);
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

      final res = await Supabase.instance.client.rpc('nv_luu_lich_tuan_sau',
          params: {
            'p_sdt': AppSession.sdt,
            'p_password': AppSession.password,
            'p_ca': list,
          });
      final r = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      final sent = r['thongbao'] == true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(sent
            ? 'Đã lưu lịch và gửi thông báo cho quản lý'
            : 'Lịch không có thay đổi mới'),
      ));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggle(String key) {
    if (_server[key] == 'da_chot') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Ca này quản lý đã chốt, không thể thay đổi'),
      ));
      return;
    }
    setState(() {
      if (!_draft.remove(key)) _draft.add(key);
    });
  }

  _ChipState _stateOf(String key) {
    final status = _server[key];
    if (_draft.contains(key)) {
      if (status == 'da_chot') return _ChipState.confirmed;
      if (status == 'da_dang_ky') return _ChipState.pending;
      return _ChipState.draft;
    }
    return _ChipState.none;
  }

  // ---------- giao diện ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Đăng ký lịch tuần sau'),
      ),
      body: _body(),
      bottomNavigationBar: (_loading || _error != null || _start == null)
          ? null
          : _saveBar(),
    );
  }

  Widget _saveBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, -2)),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Đã chọn ${_draft.length} ca',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, color: AppStyle.ink)),
                  Text(
                    _dirty ? 'Có thay đổi chưa lưu' : 'Đã lưu, chờ quản lý chốt',
                    style: TextStyle(
                      fontSize: 12,
                      color: _dirty ? AppStyle.danger : AppStyle.soft,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppStyle.radius)),
              ),
              onPressed: (_dirty && !_saving) ? _save : null,
              icon: _saving
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
                  : const Icon(Icons.send),
              label: const Text('Lưu và gửi quản lý'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _start == null) {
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

    final start = _start!;
    final end = start.add(const Duration(days: 6));

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Tiêu đề tuần
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppStyle.radius),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_available, color: AppStyle.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tuần ${_dm(start)} – ${_dm(end)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: AppStyle.ink)),
                        const SizedBox(height: 2),
                        const Text('Chạm vào ca để chọn hoặc bỏ chọn, rồi bấm Lưu.',
                            style:
                            TextStyle(color: AppStyle.soft, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Ghi chú lịch tạm thời
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _amberBg,
                borderRadius: BorderRadius.circular(AppStyle.radius),
                border: Border.all(color: _amber),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.hourglass_top, size: 20, color: Color(0xFFE65100)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Lịch chưa được quản lý chốt chỉ là lịch tạm thời (demo) '
                          'và có thể thay đổi. Chỉ ca "Đã chốt" mới là lịch chính thức.',
                      style: TextStyle(fontSize: 13, color: AppStyle.ink),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _legend(),
            const SizedBox(height: 12),
            for (var i = 0; i < 7; i++) _dayCard(start.add(Duration(days: i)), i),
            const SizedBox(height: 8),
            if (_pendingCount > 0)
              Text('$_pendingCount ca đang chờ quản lý chốt.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppStyle.soft, fontSize: 12)),
          ],
        ),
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
        item(AppStyle.background, AppStyle.line, 'Chưa chọn'),
        item(const Color(0x1A6F4E37), AppStyle.primary, 'Đang chọn (chưa lưu)'),
        item(_amberBg, _amber, 'Chờ chốt (tạm)'),
        item(_green, _green, 'Đã chốt'),
      ],
    );
  }

  Widget _dayCard(DateTime day, int i) {
    final date = _dateKey(day);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_thu[i]} · ${_dm(day)}',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: AppStyle.primary)),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final cols = _ca.length <= 3 ? _ca.length : 2;
              final w = cols == 0 ? 0.0 : (box.maxWidth - 8.0 * (cols - 1)) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _ca) SizedBox(width: w, child: _chip(date, c)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _chip(String date, Map<String, dynamic> c) {
    final maca = '${c['maca']}';
    final key = '$date|$maca';
    final st = _stateOf(key);

    Color fill;
    Color border;
    Color text;
    IconData? icon;
    String? tag;
    switch (st) {
      case _ChipState.confirmed:
        fill = _green;
        border = _green;
        text = Colors.white;
        icon = Icons.lock;
        tag = 'Đã chốt';
        break;
      case _ChipState.pending:
        fill = _amberBg;
        border = _amber;
        text = AppStyle.ink;
        icon = Icons.hourglass_top;
        tag = 'Chờ chốt';
        break;
      case _ChipState.draft:
        fill = const Color(0x1A6F4E37);
        border = AppStyle.primary;
        text = AppStyle.ink;
        icon = Icons.edit;
        tag = 'Chưa lưu';
        break;
      case _ChipState.none:
        fill = AppStyle.background;
        border = AppStyle.line;
        text = AppStyle.ink;
        icon = null;
        tag = null;
        break;
    }

    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _toggle(key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_caName(maca),
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13, color: text)),
              Text('${_hm(c['giobatdau'])}–${_hm(c['gioketthuc'])}',
                  style: TextStyle(fontSize: 11, color: text)),
              SizedBox(
                height: 16,
                child: tag == null
                    ? null
                    : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 11, color: text),
                    const SizedBox(width: 3),
                    Text(tag,
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: text)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}