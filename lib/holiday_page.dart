// lib/holiday_page.dart
// Quản lý/admin khai báo NGÀY LỄ: ngày nào + hệ số nhân mấy (vd x2 cho lương
// ngày Tết). Máy chủ tự nhân thêm tiền cho giờ làm đúng ngày đó khi tính lương
// tuần (xem SQL 21_quanly_luong.sql, hàm _tinh_luong_tuan).
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';

class HolidayPage extends StatefulWidget {
  const HolidayPage({super.key});

  @override
  State<HolidayPage> createState() => _HolidayPageState();
}

class _HolidayPageState extends State<HolidayPage> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;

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
      final res = await callRpc('ql_ds_ngayle');
      if (!mounted) return;
      setState(() => _all = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addOrEdit([Map<String, dynamic>? old]) async {
    DateTime ngay = old == null ? DateTime.now() : DateTime.parse('${old['ngay']}');
    final tenCtl = TextEditingController(text: old == null ? '' : '${old['ten']}');
    final hesoCtl =
    TextEditingController(text: old == null ? '2' : '${old['heso']}');
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(old == null ? 'Thêm ngày lễ' : 'Sửa ngày lễ'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ngày'),
                    subtitle: Text(thuNgay(isoOf(ngay))),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: ngay,
                        firstDate: DateTime.now().subtract(const Duration(days: 365)),
                        lastDate: DateTime.now().add(const Duration(days: 730)),
                      );
                      if (d != null) setD(() => ngay = d);
                    },
                  ),
                  TextFormField(
                    controller: tenCtl,
                    decoration: const InputDecoration(labelText: 'Tên ngày lễ'),
                    validator: (v) => (v ?? '').trim().length < 2
                        ? 'Nhập tên ngày lễ (tối thiểu 2 ký tự)'
                        : null,
                  ),
                  TextFormField(
                    controller: hesoCtl,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Hệ số nhân lương',
                        helperText: 'Ví dụ 2 = lương ca hôm đó nhân đôi'),
                    validator: (v) {
                      final x = double.tryParse((v ?? '').replaceAll(',', '.'));
                      if (x == null || x <= 0 || x > 10) {
                        return 'Hệ số phải lớn hơn 0 và tối đa 10';
                      }
                      return null;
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
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await callRpc('ql_luu_ngayle', {
        'p_ngay': isoOf(ngay),
        'p_ten': tenCtl.text.trim(),
        'p_heso': double.parse(hesoCtl.text.replaceAll(',', '.')),
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu ngày lễ ${thuNgay(isoOf(ngay))}');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> n) async {
    final ok = await confirmDialog(context,
        title: 'Xóa ngày lễ?',
        message:
        '${n['ten']} (${thuNgay('${n['ngay']}')}). Từ lúc xóa, giờ làm ngày này tính lương bình thường, không nhân hệ số nữa.',
        okText: 'Xóa',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await callRpc('ql_xoa_ngayle', {'p_ngay': n['ngay']});
      if (!mounted) return;
      showMsg(context, 'Đã xóa ngày lễ ${n['ten']}');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Ngày lễ'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Thêm ngày lễ'),
        onPressed: () => _addOrEdit(),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          const InfoBanner(
              'Giờ làm đúng ngày lễ sẽ tự được nhân thêm hệ số khi tính lương tuần, '
                  'cộng dồn với hệ số ca (ca tối, ca lễ... nếu có).'),
          const SizedBox(height: 12),
          if (_all.isEmpty)
            const EmptyNote('Chưa khai báo ngày lễ nào')
          else
            for (final n in _all)
              CardBox(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${n['ten']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppStyle.ink)),
                          const SizedBox(height: 2),
                          Text(thuNgay('${n['ngay']}'),
                              style: const TextStyle(
                                  fontSize: 12, color: AppStyle.soft)),
                        ],
                      ),
                    ),
                    StatusChip('Hệ số x${n['heso']}', kAmber),
                    IconButton(
                      icon: const Icon(Icons.edit, size: 20),
                      color: AppStyle.soft,
                      onPressed: () => _addOrEdit(n),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      color: AppStyle.danger,
                      onPressed: () => _delete(n),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}