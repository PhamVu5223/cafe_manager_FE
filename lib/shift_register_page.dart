import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Nhân viên: đăng ký ca làm cho tuần sau.
class ShiftRegisterPage extends StatefulWidget {
  const ShiftRegisterPage({super.key});

  @override
  State<ShiftRegisterPage> createState() => _ShiftRegisterPageState();
}

class _ShiftRegisterPageState extends State<ShiftRegisterPage> {
  DateTime? _start; // thứ Hai của tuần sau
  List<Map<String, dynamic>> _ca = [];
  final Set<String> _picked = {}; // 'yyyy-mm-dd|maca'
  final Set<String> _busy = {};
  bool _loading = true;
  String? _error;

  static const _thu = [
    'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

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
      case 'ca_toi':
        return 'Ca tối';
      default:
        return maca;
    }
  }

  String _hm(dynamic t) {
    final s = '$t';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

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
      final picked = <String>{};
      for (final d in (m['dang_ky'] as List)) {
        final x = Map<String, dynamic>.from(d as Map);
        picked.add('${x['ngaylam']}|${x['maca']}');
      }
      if (!mounted) return;
      setState(() {
        _start = DateTime.parse('${m['tu_ngay']}');
        _ca = ca;
        _picked
          ..clear()
          ..addAll(picked);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(String date, String maca, bool value) async {
    final key = '$date|$maca';
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await Supabase.instance.client.rpc('nv_dangky_ca', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_ngaylam': date,
        'p_maca': maca,
        'p_dangky': value,
      });
      if (!mounted) return;
      setState(() => value ? _picked.add(key) : _picked.remove(key));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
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
      body: _body(),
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
                    Text('Đã chọn ${_picked.length} ca. Chạm vào ca để chọn / bỏ chọn.',
                        style: const TextStyle(
                            color: AppStyle.soft, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 7; i++) _dayCard(start.add(Duration(days: i)), i),
      ],
    );
  }

  Widget _dayCard(DateTime day, int i) {
    final date = _dateKey(day);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _ca) _chip(date, c),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String date, Map<String, dynamic> c) {
    final maca = '${c['maca']}';
    final key = '$date|$maca';
    final selected = _picked.contains(key);
    final busy = _busy.contains(key);
    return FilterChip(
      selected: selected,
      showCheckmark: true,
      checkmarkColor: Colors.white,
      selectedColor: AppStyle.primary,
      backgroundColor: AppStyle.background,
      side: const BorderSide(color: AppStyle.line),
      label: busy
          ? const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      )
          : Text(
        '${_caName(maca)}  ${_hm(c['giobatdau'])}–${_hm(c['gioketthuc'])}',
        style: TextStyle(
          color: selected ? Colors.white : AppStyle.ink,
          fontSize: 13,
        ),
      ),
      onSelected: busy ? null : (v) => _toggle(date, maca, v),
    );
  }
}
