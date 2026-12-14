// lib/admin_shift_types_page.dart
//
// CÀI ĐẶT HỆ THỐNG (admin): quản lý các CA LÀM của quán - giờ bắt đầu/kết
// thúc và hệ số lương từng ca (ca_sang/ca_chieu/ca_toi mặc định, có thể thêm
// ca mới hoặc sửa/xóa). Trước đây phải vào Supabase Table Editor sửa tay.
//
// Lưu ý: sửa giờ/hệ số của một ca đang dùng sẽ ảnh hưởng tới cách tính LƯƠNG
// DỰ KIẾN của những tuần có ca đó (vì tính theo giờ ca hiện tại), còn lương
// THỰC TẾ (theo giờ chấm công đã lưu) thì không đổi.
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';

class AdminShiftTypesPage extends StatefulWidget {
  const AdminShiftTypesPage({super.key});

  @override
  State<AdminShiftTypesPage> createState() => _AdminShiftTypesPageState();
}

class _AdminShiftTypesPageState extends State<AdminShiftTypesPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];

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
      final res = await callRpc('ad_ds_ca');
      if (!mounted) return;
      setState(() => _ds = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------- thêm mới / sửa ----------
  Future<void> _editDialog({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final macaCtl = TextEditingController(text: existing?['maca'] ?? '');
    final hesocaCtl =
    TextEditingController(text: '${existing?['hesoca'] ?? '1.00'}');
    TimeOfDay batdau = _toTod(existing?['giobatdau']) ??
        const TimeOfDay(hour: 6, minute: 0);
    TimeOfDay ketthuc = _toTod(existing?['gioketthuc']) ??
        const TimeOfDay(hour: 12, minute: 0);
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? 'Thêm ca làm' : 'Sửa "${existing['maca']}"'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: macaCtl,
                    enabled: isNew, // không đổi mã ca khi sửa (đang bị tham chiếu)
                    decoration: const InputDecoration(
                      labelText: 'Mã ca',
                      helperText: 'Chữ thường, số, dấu gạch dưới. VD: ca_sang',
                    ),
                    validator: (v) {
                      final s = (v ?? '').trim().toLowerCase();
                      if (!RegExp(r'^[a-z][a-z0-9_]{1,19}$').hasMatch(s)) {
                        return 'Mã ca không hợp lệ';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _TimeField(
                          label: 'Giờ bắt đầu',
                          value: batdau,
                          onPick: (t) => setD(() => batdau = t),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _TimeField(
                          label: 'Giờ kết thúc',
                          value: ketthuc,
                          onPick: (t) => setD(() => ketthuc = t),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: hesocaCtl,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Hệ số lương ca',
                      helperText: 'Tiền ca = số giờ × lương giờ × hệ số này',
                    ),
                    validator: (v) {
                      final x = num.tryParse((v ?? '').trim());
                      return (x == null || x <= 0) ? 'Hệ số phải lớn hơn 0' : null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                if (_todToMinutes(batdau) >= _todToMinutes(ketthuc)) {
                  showMsg(ctx,
                      'Giờ bắt đầu phải trước giờ kết thúc (chưa hỗ trợ ca qua đêm)');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await callRpc('ad_luu_ca', {
        'p_maca': macaCtl.text.trim().toLowerCase(),
        'p_giobatdau': _todToHms(batdau),
        'p_gioketthuc': _todToHms(ketthuc),
        'p_hesoca': num.parse(hesocaCtl.text.trim()),
      });
      if (!mounted) return;
      showMsg(context, isNew ? 'Đã thêm ca làm' : 'Đã lưu thay đổi');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    if (c['da_dung'] == true) {
      showMsg(context,
          'Ca này đã từng được đăng ký, không thể xóa (giữ lại lịch sử lịch làm/lương).');
      return;
    }
    final sure = await confirmDialog(context,
        title: 'Xóa ca "${c['maca']}"?',
        message: 'Ca chưa từng có ai đăng ký nên xóa được an toàn.',
        okText: 'Xóa',
        danger: true);
    if (!sure) return;
    try {
      await callRpc('ad_xoa_ca', {'p_maca': c['maca']});
      if (!mounted) return;
      showMsg(context, 'Đã xóa ca "${c['maca']}"');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // ---------- tiện ích giờ ----------
  TimeOfDay? _toTod(dynamic v) {
    if (v == null) return null;
    final s = '$v';
    final p = s.split(':');
    if (p.length < 2) return null;
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  int _todToMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  String _todToHms(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

  String _hm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _hmFromDb(dynamic v) => hm(v);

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
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppStyle.primary,
        onPressed: () => _editDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Thêm ca'),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);
    if (_ds.isEmpty) return const EmptyNote('Chưa có ca làm nào.');

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          const InfoBanner(
              'Sửa giờ/hệ số của ca đang dùng sẽ ảnh hưởng tới lương DỰ KIẾN của '
                  'các tuần có ca đó; lương THỰC TẾ (đã chấm công) thì không đổi. '
                  'Chỉ xóa được ca chưa từng ai đăng ký.'),
          const SizedBox(height: 10),
          for (final c in _ds) _row(c),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> c) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppStyle.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppStyle.radius),
        onTap: () => _editDialog(existing: c),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('${c['maca']}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: AppStyle.ink)),
                        if (c['da_dung'] == true) ...[
                          const SizedBox(width: 8),
                          const StatusChip('Đang dùng', kAmber),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                        '${_hmFromDb(c['giobatdau'])}–${_hmFromDb(c['gioketthuc'])} '
                            '· hệ số x${c['hesoca']}',
                        style: const TextStyle(fontSize: 13, color: AppStyle.soft)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Xóa',
                icon: const Icon(Icons.delete_outline),
                color:
                c['da_dung'] == true ? AppStyle.soft.withAlpha(120) : AppStyle.danger,
                onPressed: () => _delete(c),
              ),
            ],
          ),
        ),
      ),
    ).paddedBottom();
  }
}

/// Thêm khoảng cách dưới mỗi hàng (tránh lặp SizedBox khắp nơi).
extension on Widget {
  Widget paddedBottom() => Padding(
      padding: const EdgeInsets.only(bottom: 10), child: this);
}

class _TimeField extends StatelessWidget {
  const _TimeField(
      {required this.label, required this.value, required this.onPick});
  final String label;
  final TimeOfDay value;
  final void Function(TimeOfDay) onPick;

  String _text(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final picked = await showTimePicker(context: context, initialTime: value);
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(_text(value),
            style: const TextStyle(fontSize: 16, color: AppStyle.ink)),
      ),
    );
  }
}